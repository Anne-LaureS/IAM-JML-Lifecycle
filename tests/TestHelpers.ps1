# Fonctions communes aux tests (chargées par BeforeAll).
#
# L'annuaire n'est pas joignable depuis GitHub Actions : les tests le remplacent par un annuaire en
# mémoire (comptes, groupes, OU, postes) et par des doublures des commandes du module ActiveDirectory,
# qui le lisent et le modifient. Une fonction l'emporte sur une commande de même nom : la doublure
# est appelée à la place. Chaque commande peut être mise en échec, y compris par une erreur « non
# bloquante », comme le module ActiveDirectory en produit (droits insuffisants, par exemple).

$script:RepoRoot = Split-Path $PSScriptRoot -Parent

function Get-RowSet {
    param([string]$Path)
    $rows = @(Import-Csv $Path -Encoding UTF8 | ForEach-Object {
        (@($_.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" })) -join '|' })
    [string[]]$sorted = $rows
    [Array]::Sort($sorted, [StringComparer]::Ordinal)
    $sorted -join "`n"
}

function Invoke-Script {
    param([string]$Path, [hashtable]$Parameters = @{})
    $global:LASTEXITCODE = 0
    $output = & $Path @Parameters 6> $null 3> $null
    [PSCustomObject]@{ Output = $output; ExitCode = $global:LASTEXITCODE }
}

function New-TestCredential([string]$UserName = 'SOCIETY\operateur') {
    New-Object System.Management.Automation.PSCredential($UserName, (ConvertTo-SecureString 'non-utilise' -AsPlainText -Force))
}

function New-JmlSandbox {
    # Copie des scripts et du mapping : les preuves et rapports s'écrivent dans le dossier de test.
    $dir = Join-Path $TestDrive ([guid]::NewGuid())
    New-Item -ItemType Directory $dir | Out-Null
    Copy-Item "$script:RepoRoot\*.ps1", "$script:RepoRoot\department-group-mapping.json" $dir
    $dir
}

if (-not ('ADIdentityNotFoundException' -as [type])) {
    Add-Type -TypeDefinition 'public class ADIdentityNotFoundException : System.Exception { public ADIdentityNotFoundException(string m) : base(m) { } }'
}

function global:Get-GroupDn([string]$Name) {
    if ($Name -like 'CN=*') { return $Name }
    $ou = if ($Name -eq 'VPN-Utilisateurs') { 'OU=Groupes' } else { 'OU=Applications' }
    "CN=$Name,$ou,DC=society,DC=local"
}

function global:Get-CnPart([string]$Value) { if ($Value -like 'CN=*') { ($Value -split ',')[0] -replace '^CN=', '' } else { $Value } }

function Initialize-Directory {
    $global:Dir = [PSCustomObject]@{
        Users = @{}; Computers = @{}; Calls = [System.Collections.Generic.List[object]]::new(); Fail = @{}
        OUs = [System.Collections.Generic.HashSet[string]]::new([string[]]@('OU=Utilisateurs,DC=society,DC=local'))
        LastPassword = $null
    }
}

function Add-DirectoryUser([string]$Sam, [string]$Name, [string]$Department, [string[]]$Groups = @()) {
    $global:Dir.Users[$Sam] = [PSCustomObject]@{
        SamAccountName = $Sam; Name = $Name; Department = $Department; Enabled = $true; Description = ''
        DistinguishedName = "CN=$Name,OU=Utilisateurs,DC=society,DC=local"
        Groups = [System.Collections.Generic.List[string]]::new([string[]]$Groups)
    }
}

function Install-AdDouble {
    function global:Test-AdFailure([string]$Command) {
        $global:Dir.Calls.Add($Command)
        switch ($global:Dir.Fail[$Command]) {
            'NonBloquante' { Write-Error "Droits insuffisants ($Command)"; return $true }
            'Bloquante'    { throw "Le serveur ne répond pas ($Command)" }
        }
        $false
    }
    function global:Get-ADUser {
        [CmdletBinding()] param($Identity, $Filter, $Properties, $Server, $Credential)
        if ($Filter) {
            $sam = [regex]::Match($Filter, "'([^']+)'").Groups[1].Value
            $u = $global:Dir.Users[$sam]
        } else { $u = $global:Dir.Users[$Identity] }
        if (-not $u) {
            if ($Filter) { return }
            throw (New-Object ADIdentityNotFoundException "Compte introuvable : $Identity")
        }
        [PSCustomObject]@{ SamAccountName = $u.SamAccountName; DistinguishedName = $u.DistinguishedName; Enabled = $u.Enabled
            MemberOf = @($u.Groups | ForEach-Object { Get-GroupDn $_ }) }
    }
    function global:New-ADUser {
        [CmdletBinding(SupportsShouldProcess)]
        param($Name, $GivenName, $Surname, $SamAccountName, $UserPrincipalName, $Path, $Department, $AccountPassword,
              $ChangePasswordAtLogon, $Enabled, $Server, $Credential)
        if (Test-AdFailure 'New-ADUser') { return }
        $global:Dir.LastPassword = (New-Object System.Management.Automation.PSCredential('x', $AccountPassword)).GetNetworkCredential().Password
        if ($WhatIfPreference) { return }
        Add-DirectoryUser $SamAccountName $Name $Department
        $global:Dir.Users[$SamAccountName].DistinguishedName = "CN=$Name,$Path"
        $global:Dir.Users[$SamAccountName].Enabled = [bool]$Enabled
    }
    function global:Set-ADUser {
        [CmdletBinding(SupportsShouldProcess)] param($Identity, $Department, $Description, $Server, $Credential)
        if ((Test-AdFailure 'Set-ADUser') -or $WhatIfPreference) { return }
        if ($Department) { $global:Dir.Users[$Identity].Department = $Department }
        if ($Description) { $global:Dir.Users[$Identity].Description = $Description }
    }
    function global:Disable-ADAccount {
        [CmdletBinding(SupportsShouldProcess)] param($Identity, $Server, $Credential)
        if ((Test-AdFailure 'Disable-ADAccount') -or $WhatIfPreference) { return }
        $key = if ($Identity.SamAccountName) { $Identity.SamAccountName } else { $Identity }
        if ($global:Dir.Users[$key]) { $global:Dir.Users[$key].Enabled = $false } else { $global:Dir.Computers[$key].Enabled = $false }
    }
    function global:Enable-ADAccount {
        [CmdletBinding(SupportsShouldProcess)] param($Identity, $Server, $Credential)
        if ((Test-AdFailure 'Enable-ADAccount') -or $WhatIfPreference) { return }
        $global:Dir.Computers[$Identity.SamAccountName].Enabled = $true
    }
    function global:Add-ADPrincipalGroupMembership {
        [CmdletBinding(SupportsShouldProcess)] param($Identity, $MemberOf, $Server, $Credential)
        if ((Test-AdFailure 'Add-ADPrincipalGroupMembership') -or $WhatIfPreference) { return }
        $global:Dir.Users[$Identity].Groups.Add((Get-CnPart $MemberOf))
    }
    function global:Remove-ADPrincipalGroupMembership {
        [CmdletBinding(SupportsShouldProcess)] param($Identity, $MemberOf, $Server, $Credential)
        if ((Test-AdFailure 'Remove-ADPrincipalGroupMembership') -or $WhatIfPreference) { return }
        [void]$global:Dir.Users[$Identity].Groups.Remove((Get-CnPart $MemberOf))
    }
    function global:Get-ADOrganizationalUnit {
        [CmdletBinding()] param($Identity, $Server, $Credential)
        if (-not $global:Dir.OUs.Contains($Identity)) { throw (New-Object ADIdentityNotFoundException "OU introuvable : $Identity") }
        [PSCustomObject]@{ DistinguishedName = $Identity }
    }
    function global:New-ADOrganizationalUnit {
        [CmdletBinding(SupportsShouldProcess)] param($Name, $Path, $Server, $Credential)
        if ((Test-AdFailure 'New-ADOrganizationalUnit') -or $WhatIfPreference) { return }
        [void]$global:Dir.OUs.Add("OU=$Name,$Path")
    }
    function global:Move-ADObject {
        [CmdletBinding(SupportsShouldProcess)] param($Identity, $TargetPath, $Server, $Credential)
        if ((Test-AdFailure 'Move-ADObject') -or $WhatIfPreference) { return }
        $u = $global:Dir.Users.Values | Where-Object DistinguishedName -eq $Identity
        $u.DistinguishedName = "$(($Identity -split ',')[0]),$TargetPath"
    }
    function global:Get-ADComputer {
        [CmdletBinding()] param($Identity, $Server, $Credential)
        if (-not $global:Dir.Computers[$Identity]) { throw (New-Object ADIdentityNotFoundException "Poste introuvable : $Identity") }
        [PSCustomObject]@{ SamAccountName = $Identity; Name = $Identity }
    }
    function global:Set-ADComputer {
        [CmdletBinding(SupportsShouldProcess)] param($Identity, $Description, $Server, $Credential)
        if ((Test-AdFailure 'Set-ADComputer') -or $WhatIfPreference) { return }
        $global:Dir.Computers[$Identity.SamAccountName].Description = $Description
    }
}

function Remove-AdDouble {
    foreach ($f in 'Test-AdFailure', 'Get-ADUser', 'New-ADUser', 'Set-ADUser', 'Disable-ADAccount', 'Enable-ADAccount',
                   'Add-ADPrincipalGroupMembership', 'Remove-ADPrincipalGroupMembership', 'Get-ADOrganizationalUnit',
                   'New-ADOrganizationalUnit', 'Move-ADObject', 'Get-ADComputer', 'Set-ADComputer') {
        Remove-Item "function:global:$f" -ErrorAction SilentlyContinue
    }
}
