<#
.SYNOPSIS
    V2 — Désactive l'utilisateur Okta correspondant à un Leaver AD.

.DESCRIPTION
    Complément de Disable-Leaver.ps1 : équivalent fonctionnel de Disable-ADAccount côté Okta —
    l'utilisateur est désactivé (récupérable via réactivation), pas supprimé. Pas besoin de
    retirer les groupes explicitement : un utilisateur désactivé perd tout accès de fait.

.PARAMETER Login
    Login/UPN Okta de la personne (doit déjà exister côté Okta).

.PARAMETER OktaOrgUrl
    URL de base du tenant Okta (ex: "https://dev-12345.okta.com"), sans slash final.

.PARAMETER ApiToken
    Facultatif. Jeton d'API Okta (SSWS), en SecureString : il agit avec tous les droits de la personne
    qui l'a créé. Sans lui (voie par défaut), le script passe par l'application de service OAuth 2.0
    iam-jml-provisioning (okta/okta-service-app.json) : clé privée au coffre d'IAM-JIT-PAM, jeton d'une
    heure, autorisations limitées aux utilisateurs et aux groupes.

.EXAMPLE
    .\Sync-OktaLeaver.ps1 -Login "kbenatia@society.local" -OktaOrgUrl "https://dev-12345.okta.com"

.NOTES
    Testé contre le tenant Okta du lab (README, section V2).
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Login,

    [Parameter(Mandatory)]
    [string]$OktaOrgUrl,

    [System.Security.SecureString]$ApiToken
)

Import-Module (Join-Path $PSScriptRoot 'okta\OktaAuth.psm1') -Force

function Get-OktaUserIdByLogin {
    param([string]$OktaOrgUrl, [hashtable]$Headers, [string]$Login)
    $user = Invoke-RestMethod -Uri "$OktaOrgUrl/api/v1/users/$Login" -Headers $Headers -Method Get -ErrorAction Stop
    return $user.id
}

$result = [PSCustomObject]@{
    Login  = $Login
    Status = "Failed"
    Error  = ""
}

try {
    $headers = Get-OktaJmlHeaders -OktaOrgUrl $OktaOrgUrl -ApiToken $ApiToken -Reason "Synchronisation JML vers Okta : Leaver $Login"
    $userId = Get-OktaUserIdByLogin -OktaOrgUrl $OktaOrgUrl -Headers $headers -Login $Login

    Invoke-RestMethod -Uri "$OktaOrgUrl/api/v1/users/$userId/lifecycle/deactivate" -Headers $headers -Method Post -ErrorAction Stop

    $result.Status = "Success"
    Write-Host "=== Sync Okta Leaver OK : $Login désactivé ===" -ForegroundColor Green
}
catch {
    $result.Error = $_.Exception.Message
    Write-Host "ERREUR Sync Okta Leaver $Login : $($_.Exception.Message)" -ForegroundColor Red
}

$result
