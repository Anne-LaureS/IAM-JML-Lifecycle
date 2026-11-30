<#
.SYNOPSIS
    V2 — Met à jour les groupes Okta d'un Mover : retire ceux de l'ancien
    département, ajoute ceux du nouveau.

.DESCRIPTION
    Complément d'Update-Mover.ps1, même logique de diff que le script AD : seuls les groupes
    réellement propres à l'ancien département sont retirés, ceux communs aux deux départements
    restent en place. Résout les groupes Okta par nom via department-group-mapping.json (les
    noms de groupe Okta doivent être identiques aux noms de groupe AD).

.PARAMETER Login
    Login/UPN Okta de la personne (doit déjà exister côté Okta).

.PARAMETER OldDepartment
.PARAMETER NewDepartment
.PARAMETER OktaOrgUrl
    URL de base du tenant Okta (ex: "https://dev-12345.okta.com"), sans slash final.

.PARAMETER ApiToken
    Facultatif. Jeton d'API Okta (SSWS), en SecureString : il agit avec tous les droits de la personne
    qui l'a créé. Sans lui (voie par défaut), le script passe par l'application de service OAuth 2.0
    iam-jml-provisioning (okta/okta-service-app.json) : clé privée au coffre d'IAM-JIT-PAM, jeton d'une
    heure, autorisations limitées aux utilisateurs et aux groupes.

.PARAMETER GroupMappingJson
    Fichier JSON Département -> liste de groupes (department-group-mapping.json par défaut).

.EXAMPLE
    .\Sync-OktaMover.ps1 -Login "afontaine@society.local" -OldDepartment "CRM" -NewDepartment "ERP" -OktaOrgUrl "https://dev-12345.okta.com"

.NOTES
    Testé contre le tenant Okta du lab (README, section V2).
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Login,

    [Parameter(Mandatory)]
    [string]$OldDepartment,

    [Parameter(Mandatory)]
    [string]$NewDepartment,

    [Parameter(Mandatory)]
    [string]$OktaOrgUrl,

    [System.Security.SecureString]$ApiToken,

    [string]$GroupMappingJson = "department-group-mapping.json"
)

Import-Module (Join-Path $PSScriptRoot 'okta\OktaAuth.psm1') -Force

function Get-OktaUserIdByLogin {
    param([string]$OktaOrgUrl, [hashtable]$Headers, [string]$Login)
    $user = Invoke-RestMethod -Uri "$OktaOrgUrl/api/v1/users/$Login" -Headers $Headers -Method Get -ErrorAction Stop
    return $user.id
}

function Get-OktaGroupIdByName {
    param([string]$OktaOrgUrl, [hashtable]$Headers, [string]$GroupName)
    $encoded = [uri]::EscapeDataString($GroupName)
    $groups = Invoke-RestMethod -Uri "$OktaOrgUrl/api/v1/groups?q=$encoded" -Headers $Headers -Method Get -ErrorAction Stop
    $match = $groups | Where-Object { $_.profile.name -eq $GroupName } | Select-Object -First 1
    if (-not $match) { throw "Groupe Okta introuvable pour le nom '$GroupName' — vérifier qu'il existe avec exactement ce nom dans Okta." }
    return $match.id
}

$result = [PSCustomObject]@{
    Login         = $Login
    OldDepartment = $OldDepartment
    NewDepartment = $NewDepartment
    GroupsRemoved = ""
    GroupsAdded   = ""
    Status        = "Failed"
    Error         = ""
}

try {
    if (-not (Test-Path $GroupMappingJson)) {
        throw "Fichier de mapping introuvable : $GroupMappingJson"
    }
    $mapping = Get-Content $GroupMappingJson -Raw | ConvertFrom-Json
    $oldGroups = @($mapping.$OldDepartment)
    $newGroups = @($mapping.$NewDepartment)

    $headers = Get-OktaJmlHeaders -OktaOrgUrl $OktaOrgUrl -ApiToken $ApiToken -Reason "Synchronisation JML vers Okta : Mover $Login"
    # Get-OktaUserIdByLogin lève une exception explicite si l'utilisateur n'existe pas — pas de
    # -ErrorAction SilentlyContinue ici (piège déjà rencontré côté AD : ça masquerait l'échec
    # réel derrière un message générique).
    $userId = Get-OktaUserIdByLogin -OktaOrgUrl $OktaOrgUrl -Headers $headers -Login $Login

    $groupsToRemove = $oldGroups | Where-Object { $_ -and ($newGroups -notcontains $_) }
    $groupsToAdd    = $newGroups | Where-Object { $_ -and ($oldGroups -notcontains $_) }

    foreach ($groupName in $groupsToRemove) {
        $groupId = Get-OktaGroupIdByName -OktaOrgUrl $OktaOrgUrl -Headers $headers -GroupName $groupName
        Invoke-RestMethod -Uri "$OktaOrgUrl/api/v1/groups/$groupId/users/$userId" -Headers $headers -Method Delete -ErrorAction Stop
    }
    foreach ($groupName in $groupsToAdd) {
        $groupId = Get-OktaGroupIdByName -OktaOrgUrl $OktaOrgUrl -Headers $headers -GroupName $groupName
        Invoke-RestMethod -Uri "$OktaOrgUrl/api/v1/groups/$groupId/users/$userId" -Headers $headers -Method Put -ErrorAction Stop
    }

    $result.GroupsRemoved = ($groupsToRemove -join "; ")
    $result.GroupsAdded   = ($groupsToAdd -join "; ")
    $result.Status = "Success"
    Write-Host "=== Sync Okta Mover $Login : $OldDepartment -> $NewDepartment (retiré: $($result.GroupsRemoved) / ajouté: $($result.GroupsAdded)) ===" -ForegroundColor Green
}
catch {
    $result.Error = $_.Exception.Message
    Write-Host "ERREUR Sync Okta Mover $Login : $($_.Exception.Message)" -ForegroundColor Red
}

$result
