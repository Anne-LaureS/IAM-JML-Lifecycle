# Authentification des scripts de synchronisation Okta (Sync-OktaJoiner, Sync-OktaMover, Sync-OktaLeaver).
#
# Voie par défaut : application de service OAuth 2.0 « iam-jml-provisioning » (okta-service-app.json),
# client_credentials avec private_key_jwt. La clé privée est chiffrée dans le coffre d'IAM-JIT-PAM ; chaque
# retrait est motivé et consigné. Le jeton d'accès dure une heure et ne porte que les autorisations
# accordées à l'application : gérer les utilisateurs et les groupes, rien d'autre (ni applications, ni
# politiques, ni rôles d'administration).
#
# Voie de repli : jeton d'API SSWS (-ApiToken), qui agit avec tous les droits de la personne qui l'a créé.

function ConvertTo-Base64Url([byte[]]$Bytes) {
    [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

function New-OktaClientAssertion {
    # JWT signé RS256 (RFC 7523) : iss = sub = client_id, aud = point de jeton, valable 5 minutes.
    param([string]$ClientId, [string]$TokenUrl, [string]$KeyId, [System.Security.Cryptography.RSA]$Rsa, [datetime]$Now = (Get-Date))
    $iat = [long]([DateTimeOffset]$Now.ToUniversalTime()).ToUnixTimeSeconds()
    $header = [ordered]@{ alg = 'RS256'; kid = $KeyId; typ = 'JWT' }
    $claims = [ordered]@{ iss = $ClientId; sub = $ClientId; aud = $TokenUrl; iat = $iat; exp = $iat + 300; jti = [guid]::NewGuid().ToString() }
    $enc = [Text.Encoding]::UTF8
    $unsigned = (ConvertTo-Base64Url $enc.GetBytes(($header | ConvertTo-Json -Compress))) + '.' +
                (ConvertTo-Base64Url $enc.GetBytes(($claims | ConvertTo-Json -Compress)))
    $sig = $Rsa.SignData($enc.GetBytes($unsigned), [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    "$unsigned.$(ConvertTo-Base64Url $sig)"
}

function Get-OktaServiceToken {
    # Jeton d'accès OAuth 2.0 : clé privée retirée du coffre (motif consigné), signée en mémoire, effacée.
    param([string]$OktaOrgUrl, [string]$ConfigJson, [string]$PamPath, [string]$Reason)
    $cfg = Get-Content $ConfigJson -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $cfg.ClientId) { throw "ClientId absent de $ConfigJson : créer l'application de service dans Okta (README, section V2)" }
    $vault = @{ VaultJson = Join-Path $PamPath 'Vault.json'; KeyFile = Join-Path $PamPath 'vault.key'; CheckoutLedgerCsv = Join-Path $PamPath 'Vault_Checkout_Ledger.csv' }
    $s = & (Join-Path $PamPath 'Get-VaultSecret.ps1') -SecretName $cfg.KeySecretName -Reason $Reason @vault 6> $null
    if ($s.Status -ne 'Success') { throw "Clé de l'application de service indisponible dans le coffre : $($s.Error)" }
    $rsa = [System.Security.Cryptography.RSA]::Create()
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s.Secret)
    try {
        $rsa.FromXmlString([Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr))
        $tokenUrl = "$($OktaOrgUrl.TrimEnd('/'))/oauth2/v1/token"
        $assertion = New-OktaClientAssertion -ClientId $cfg.ClientId -TokenUrl $tokenUrl -KeyId $cfg.KeyId -Rsa $rsa
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr); $s.Secret.Dispose(); $rsa.Dispose()
    }
    $body = @{
        grant_type            = 'client_credentials'
        scope                 = (@($cfg.Scopes) -join ' ')
        client_assertion_type = 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer'
        client_assertion      = $assertion
    }
    try { $r = Invoke-RestMethod -Method Post -Uri $tokenUrl -Body $body -ContentType 'application/x-www-form-urlencoded' }
    catch { throw "Jeton OAuth refusé par Okta : $($_.Exception.Message) $($_.ErrorDetails.Message)" }
    $r.access_token
}

function Get-OktaJmlHeaders {
    # -ApiToken : jeton SSWS (repli). Sinon : application de service OAuth 2.0 de okta-service-app.json.
    param([string]$OktaOrgUrl, [System.Security.SecureString]$ApiToken, [string]$ConfigJson, [string]$PamPath, [string]$Reason)
    if ($ApiToken) {
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($ApiToken)
        try { $auth = "SSWS $([Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr))" }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    } else {
        if (-not $ConfigJson) { $ConfigJson = Join-Path $PSScriptRoot 'okta-service-app.json' }
        if (-not $PamPath) { $PamPath = Join-Path $PSScriptRoot '..\..\IAM-JIT-PAM' }
        $auth = "Bearer $(Get-OktaServiceToken -OktaOrgUrl $OktaOrgUrl -ConfigJson $ConfigJson -PamPath $PamPath -Reason $Reason)"
    }
    @{ Authorization = $auth; Accept = 'application/json'; 'Content-Type' = 'application/json' }
}

Export-ModuleMember -Function ConvertTo-Base64Url, New-OktaClientAssertion, Get-OktaServiceToken, Get-OktaJmlHeaders
