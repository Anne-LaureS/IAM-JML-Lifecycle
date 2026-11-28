<#
.SYNOPSIS
    Recense, application par application, comment les accès sont attribués et retirés
    (provisioning / déprovisioning), à partir des faits : l'audit des rôles et le mapping JML.

.DESCRIPTION
    Le recensement n'est pas déclaratif : il se déduit de ce que fait réellement le cycle JML.

      Attribution (provisioning)
        Un rôle présent dans department-group-mapping.json est attribué AUTOMATIQUEMENT à
        l'arrivée (New-Joiner.ps1) et recalculé au mouvement (Update-Mover.ps1). Tout autre rôle
        est attribué MANUELLEMENT, sur demande. Pour chaque application :
          Automatique  toutes les attributions observées viennent de rôles de département ;
          Mixte        une partie seulement ;
          Manuelle     aucune.
        La part d'attributions automatiques est calculée sur les membres réels de l'audit.

      Retrait (déprovisioning)
        Départ       automatique pour toute application gérée par des groupes de l'annuaire :
                     Disable-Leaver.ps1 retire tous les groupes.
        Mouvement    automatique pour les rôles de département ; les autres rôles sont signalés
                     « à revoir » par Update-Mover.ps1, pas retirés.

      Priorité de convergence (vers des rôles automatiques, ou au moins revus)
        Haute    application Très élevé dont au moins la moitié des attributions sont manuelles ;
        Moyenne  autre application Très élevé, ou application Élevé majoritairement manuelle ;
        Basse    le reste.

    Une application de l'audit absente de la criticité est signalée (« Non classée »).

.PARAMETER AuditCsv
    Audit des rôles, membres directs (..\LDAP-App-Role-Audit\LDAP_Applications_Roles_Audit.csv
    par défaut).

.PARAMETER GroupMappingJson
    Mapping département -> rôles de base (department-group-mapping.json par défaut).

.PARAMETER AppCriticalityJson
    (Facultatif) Criticité des applications (..\IAM-Access-Recertification\app-criticality.json
    par défaut, ignorée si absente).

.PARAMETER OutputCsv
    Catalogue produit (Provisioning_Catalog.csv par défaut).

.EXAMPLE
    .\Get-ProvisioningCatalog.ps1
#>

[CmdletBinding()]
param(
    [string]$AuditCsv,
    [string]$GroupMappingJson,
    [string]$AppCriticalityJson,
    [string]$OutputCsv = "Provisioning_Catalog.csv"
)

# Valeurs par défaut calculées ici : sous Windows PowerShell 5.1, $PSScriptRoot est vide dans le
# bloc param.
if (-not $AuditCsv)           { $AuditCsv           = Join-Path $PSScriptRoot "..\LDAP-App-Role-Audit\LDAP_Applications_Roles_Audit.csv" }
if (-not $GroupMappingJson)   { $GroupMappingJson   = Join-Path $PSScriptRoot "department-group-mapping.json" }
if (-not $AppCriticalityJson) { $AppCriticalityJson = Join-Path $PSScriptRoot "..\IAM-Access-Recertification\app-criticality.json" }

foreach ($f in $AuditCsv, $GroupMappingJson) {
    if (-not (Test-Path $f)) { Write-Host "Fichier introuvable : $f" -ForegroundColor Red; exit 1 }
}
$csvEncoding = if ($PSVersionTable.PSVersion.Major -ge 6) { 'utf8BOM' } else { 'UTF8' }

$mapping = Get-Content $GroupMappingJson -Raw -Encoding UTF8 | ConvertFrom-Json
$birthright = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($p in $mapping.PSObject.Properties) { foreach ($g in @($p.Value)) { [void]$birthright.Add($g) } }

$criticality = @{}
if (Test-Path $AppCriticalityJson) {
    foreach ($a in (Get-Content $AppCriticalityJson -Raw -Encoding UTF8 | ConvertFrom-Json).Applications) { $criticality[$a.Application] = $a.Criticality }
} else {
    Write-Host "Criticité absente ($AppCriticalityJson) : priorités calculées sans elle." -ForegroundColor Yellow
}

$audit = @(Import-Csv $AuditCsv | Where-Object { $_.Role })
$catalog = foreach ($app in ($audit.Application | Sort-Object -Unique)) {
    $roles = @($audit | Where-Object Application -eq $app)
    $auto = 0; $manual = 0
    foreach ($r in $roles) {
        $n = @($r.Members -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ }).Count
        if ($birthright.Contains($r.Role)) { $auto += $n } else { $manual += $n }
    }
    $total = $auto + $manual
    $autoRoles = @($roles | Where-Object { $birthright.Contains($_.Role) } | ForEach-Object Role)
    $method = if ($total -eq 0) { 'Aucune attribution' } elseif ($manual -eq 0) { 'Automatique' } elseif ($auto -eq 0) { 'Manuelle' } else { 'Mixte' }
    $share = if ($total) { [math]::Round(100 * $auto / $total) } else { 0 }
    $crit = if ($criticality.ContainsKey($app)) { $criticality[$app] } else { 'Non classée' }
    $priority = if ($crit -eq 'Très élevé' -and $total -and $manual / $total -ge 0.5) { 'Haute' }
                elseif ($crit -eq 'Très élevé' -or ($crit -eq 'Élevé' -and $total -and $manual / $total -gt 0.5)) { 'Moyenne' }
                else { 'Basse' }
    [PSCustomObject][ordered]@{
        Application        = $app
        Criticality        = $crit
        Provisioning       = $method
        AutomaticShare     = $share
        AutomaticRoles     = $autoRoles -join '; '
        ManualRoles        = @($roles | Where-Object { -not $birthright.Contains($_.Role) } | ForEach-Object Role) -join '; '
        Assignments        = $total
        ManualAssignments  = $manual
        DeprovLeaver       = 'Automatique (Disable-Leaver retire tous les groupes)'
        DeprovMover        = if ($manual -eq 0) { 'Automatique (rôles de département)' } elseif ($auto -eq 0) { 'Revue (Update-Mover signale, ne retire pas)' } else { 'Automatique pour les rôles de département, revue pour les autres' }
        ConvergencePriority = $priority
    }
}

$order = @{ 'Haute' = 0; 'Moyenne' = 1; 'Basse' = 2 }
$catalog | Sort-Object @{ Expression = { $order[$_.ConvergencePriority] } }, @{ Expression = 'ManualAssignments'; Descending = $true } |
    Export-Csv $OutputCsv -NoTypeInformation -Encoding $csvEncoding

$all = @($catalog)
$sumAuto = ($all | Measure-Object -Property Assignments -Sum).Sum - ($all | Measure-Object -Property ManualAssignments -Sum).Sum
$sumTotal = ($all | Measure-Object -Property Assignments -Sum).Sum
Write-Host "=== Catalogue de provisioning : $($all.Count) applications recensées -> $OutputCsv ===" -ForegroundColor Green
$all | Group-Object Provisioning | Sort-Object Name | ForEach-Object { Write-Host ("  {0,-20} {1,2} : {2}" -f $_.Name, $_.Count, (($_.Group.Application) -join ', ')) }
Write-Host ("  Attributions automatiques : {0} sur {1} ({2} %)" -f $sumAuto, $sumTotal, $(if ($sumTotal) { [math]::Round(100 * $sumAuto / $sumTotal) } else { 0 }))
$all | Group-Object ConvergencePriority | Sort-Object { $order[$_.Name] } |
    ForEach-Object { Write-Host ("  Priorité {0,-8} {1,2} : {2}" -f $_.Name, $_.Count, (($_.Group.Application) -join ', ')) }
$unclassified = @($all | Where-Object Criticality -eq 'Non classée')
if ($unclassified) { Write-Host "Criticité à établir : $(($unclassified.Application) -join ', ')" -ForegroundColor Yellow }
