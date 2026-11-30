<#
.SYNOPSIS
    Génère la paire de clés de l'application de service OAuth 2.0 de la synchronisation JML vers Okta :
    clé privée au coffre d'IAM-JIT-PAM, clé publique (JWK) à déclarer dans Okta.

.DESCRIPTION
    La clé privée RSA 2048 ne quitte jamais la mémoire autrement que chiffrée dans le coffre
    (Add-VaultSecret.ps1, secret KeySecretName de okta-service-app.json). La clé publique est écrite
    dans <application>.jwk.json, publiable, et affichée : à coller dans Okta, onglet « General » de
    l'application, « Public keys ». L'identifiant de la clé (kid, empreinte SHA-256 de la clé publique)
    est enregistré dans okta-service-app.json.

    Rotation : relancer le script crée une nouvelle clé, avec un nouveau kid ; déclarer la nouvelle clé
    publique dans Okta, vérifier, puis désactiver et supprimer l'ancienne.

.EXAMPLE
    .\New-OktaServiceKey.ps1
#>

[CmdletBinding()]
param(
    [string]$ConfigJson,
    [string]$PamPath
)

$ErrorActionPreference = 'Stop'
if (-not $ConfigJson) { $ConfigJson = Join-Path $PSScriptRoot 'okta-service-app.json' }
if (-not $PamPath)    { $PamPath    = Join-Path $PSScriptRoot '..\..\IAM-JIT-PAM' }
Import-Module (Join-Path $PSScriptRoot 'OktaAuth.psm1') -Force
$cfg = Get-Content $ConfigJson -Raw -Encoding UTF8 | ConvertFrom-Json

# Taille donnée à la création : sous Windows PowerShell 5.1, KeySize est en lecture seule ensuite.
$rsa = [System.Security.Cryptography.RSA]::Create(2048)
try {
    $pub = $rsa.ExportParameters($false)
    $kid = ConvertTo-Base64Url ([Security.Cryptography.SHA256]::Create().ComputeHash([byte[]]($pub.Modulus + $pub.Exponent)))
    $jwk = [ordered]@{ kty = 'RSA'; kid = $kid; use = 'sig'; alg = 'RS256'; e = (ConvertTo-Base64Url $pub.Exponent); n = (ConvertTo-Base64Url $pub.Modulus) }

    # Clé privée : directement en SecureString, puis au coffre.
    $secure = New-Object System.Security.SecureString
    foreach ($ch in $rsa.ToXmlString($true).ToCharArray()) { $secure.AppendChar($ch) }
    $secure.MakeReadOnly()
    $vault = @{ VaultJson = Join-Path $PamPath 'Vault.json'; KeyFile = Join-Path $PamPath 'vault.key' }
    $r = & (Join-Path $PamPath 'Add-VaultSecret.ps1') -SecretName $cfg.KeySecretName -SamAccountName $cfg.Application -Password $secure @vault 6> $null
    if ($r.Status -ne 'Success') { throw "Clé privée non stockée au coffre : $($r.Error)" }
} finally { $rsa.Dispose() }

$cfg.KeyId = $kid
[IO.File]::WriteAllText($ConfigJson, ($cfg | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
$jwkPath = Join-Path $PSScriptRoot "$($cfg.Application).jwk.json"
[IO.File]::WriteAllText($jwkPath, ($jwk | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))

Write-Host "=== Clé privée au coffre ($($cfg.KeySecretName)), clé publique -> $jwkPath (kid $kid) ===" -ForegroundColor Green
Write-Host "Clé publique à coller dans Okta (Applications > $($cfg.Application) > General > Public keys > Add key) :" -ForegroundColor Cyan
$jwk | ConvertTo-Json -Compress
