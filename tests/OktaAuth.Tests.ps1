# Authentification de la synchronisation JML vers Okta (okta/OktaAuth.psm1) : assertion JWT de
# l'application de service, demande du jeton OAuth 2.0 avec une clé lue dans un coffre de test, repli SSWS.
# Aucun appel réseau : Invoke-RestMethod est remplacé par un double de test.

BeforeAll {
    $root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'okta\OktaAuth.psm1') -Force

    function ConvertFrom-Base64Url([string]$Text) {
        $s = $Text.Replace('-', '+').Replace('_', '/')
        switch ($s.Length % 4) { 2 { $s += '==' } 3 { $s += '=' } }
        [Convert]::FromBase64String($s)
    }
    function Split-Jwt([string]$Jwt) {
        $p = $Jwt.Split('.')
        $utf8 = [Text.Encoding]::UTF8
        [PSCustomObject]@{
            Header    = $utf8.GetString((ConvertFrom-Base64Url $p[0])) | ConvertFrom-Json
            Claims    = $utf8.GetString((ConvertFrom-Base64Url $p[1])) | ConvertFrom-Json
            Unsigned  = "$($p[0]).$($p[1])"
            Signature = ConvertFrom-Base64Url $p[2]
            Parts     = $p
        }
    }
    function Test-JwtSignature($Jwt, [string]$PublicXml) {
        $pub = [System.Security.Cryptography.RSA]::Create()
        try {
            $pub.FromXmlString($PublicXml)
            $pub.VerifyData([Text.Encoding]::UTF8.GetBytes($Jwt.Unsigned), $Jwt.Signature,
                [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        } finally { $pub.Dispose() }
    }

    # Paire de clés de test : la privée va dans le coffre de test, la publique sert à vérifier.
    $rsa = [System.Security.Cryptography.RSA]::Create(2048)
    $script:PrivateXml = $rsa.ToXmlString($true)
    $script:PublicXml = $rsa.ToXmlString($false)
    $rsa.Dispose()
}

Describe 'ConvertTo-Base64Url' {
    It 'encode sans remplissage et avec l''alphabet URL (RFC 4648 §5)' {
        ConvertTo-Base64Url ([byte[]](251, 255, 191)) | Should -BeExactly '-_-_'
        ConvertTo-Base64Url ([byte[]](1)) | Should -BeExactly 'AQ'
    }
}

Describe 'New-OktaClientAssertion' {
    BeforeAll {
        $rsa = [System.Security.Cryptography.RSA]::Create()
        $rsa.FromXmlString($script:PrivateXml)
        $now = [datetime]::new(2026, 11, 29, 20, 0, 0, [DateTimeKind]::Utc)
        $p = @{ ClientId = '0oaTEST'; TokenUrl = 'https://lab.okta.com/oauth2/v1/token'; KeyId = 'kid-test'; Rsa = $rsa; Now = $now }
        $script:Jwt = Split-Jwt (New-OktaClientAssertion @p)
        $script:Jwt2 = Split-Jwt (New-OktaClientAssertion @p)
        $rsa.Dispose()
    }

    It 'a trois parties en base64url, sans remplissage' {
        $Jwt.Parts.Count | Should -Be 3
        ($Jwt.Parts -join '.') | Should -Match '^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$'
    }

    It 'annonce RS256 et le kid de la clé déclarée dans Okta' {
        $Jwt.Header.alg | Should -Be 'RS256'
        $Jwt.Header.kid | Should -Be 'kid-test'
    }

    It 'porte iss = sub = client_id et aud = point de jeton (RFC 7523)' {
        $Jwt.Claims.iss | Should -Be '0oaTEST'
        $Jwt.Claims.sub | Should -Be '0oaTEST'
        $Jwt.Claims.aud | Should -Be 'https://lab.okta.com/oauth2/v1/token'
    }

    It 'est valable 5 minutes à partir de l''heure donnée' {
        $Jwt.Claims.iat | Should -Be ([DateTimeOffset]::new(2026, 11, 29, 20, 0, 0, [TimeSpan]::Zero).ToUnixTimeSeconds())
        ($Jwt.Claims.exp - $Jwt.Claims.iat) | Should -Be 300
    }

    It 'a un jti unique : Okta refuse le rejeu d''une assertion' {
        $Jwt.Claims.jti | Should -Not -BeNullOrEmpty
        $Jwt.Claims.jti | Should -Not -Be $Jwt2.Claims.jti
    }

    It 'a une signature vérifiable avec la clé publique' {
        Test-JwtSignature $Jwt $script:PublicXml | Should -BeTrue
    }

    It 'a une signature invalide si le contenu est modifié' {
        $forged = [PSCustomObject]@{ Unsigned = $Jwt.Unsigned + 'x'; Signature = $Jwt.Signature }
        Test-JwtSignature $forged $script:PublicXml | Should -BeFalse
    }
}

Describe 'Get-OktaServiceToken et Get-OktaJmlHeaders' {
    BeforeAll {
        # Coffre de test : un faux Get-VaultSecret.ps1 renvoie la clé privée de test et consigne le motif.
        $script:Pam = Join-Path $TestDrive 'pam'
        New-Item -ItemType Directory $script:Pam | Out-Null
        $script:Ledger = Join-Path $script:Pam 'ledger.txt'
        [IO.File]::WriteAllText((Join-Path $script:Pam 'key.xml'), $script:PrivateXml)
        Set-Content (Join-Path $script:Pam 'Get-VaultSecret.ps1') -Encoding UTF8 -Value @'
param($SecretName, $Reason, $VaultJson, $KeyFile, $CheckoutLedgerCsv)
Add-Content (Join-Path $PSScriptRoot 'ledger.txt') "$SecretName|$Reason" -Encoding UTF8
if ($SecretName -ne 'okta-test') { return [PSCustomObject]@{ Status = 'Failed'; Error = 'Secret introuvable' } }
$s = New-Object System.Security.SecureString
foreach ($c in ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'key.xml'))).ToCharArray()) { $s.AppendChar($c) }
[PSCustomObject]@{ Status = 'Success'; Secret = $s }
'@
        $script:Config = Join-Path $TestDrive 'app.json'
        @{ Application = 'test'; ClientId = '0oaTEST'; KeyId = 'kid-test'; KeySecretName = 'okta-test'
           Scopes = @('okta.apps.read', 'okta.policies.read') } | ConvertTo-Json | Set-Content $script:Config -Encoding UTF8
    }

    BeforeEach {
        if (Test-Path $script:Ledger) { [IO.File]::Delete($script:Ledger) }
        Mock -ModuleName OktaAuth Invoke-RestMethod { [PSCustomObject]@{ access_token = 'jeton-de-test'; token_type = 'Bearer' } }
    }

    It 'demande un jeton client_credentials avec l''assertion signée et les autorisations configurées' {
        Get-OktaServiceToken -OktaOrgUrl 'https://lab.okta.com' -ConfigJson $Config -PamPath $Pam -Reason 'Test' | Should -Be 'jeton-de-test'
        Should -Invoke -ModuleName OktaAuth Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $Uri -eq 'https://lab.okta.com/oauth2/v1/token' -and $Method -eq 'Post' -and
            $Body.grant_type -eq 'client_credentials' -and $Body.scope -eq 'okta.apps.read okta.policies.read' -and
            $Body.client_assertion_type -eq 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer' -and
            (Test-JwtSignature (Split-Jwt $Body.client_assertion) $script:PublicXml) -and
            (Split-Jwt $Body.client_assertion).Claims.aud -eq 'https://lab.okta.com/oauth2/v1/token'
        }
    }

    It 'retire la clé du coffre avec un motif, consigné' {
        Get-OktaServiceToken -OktaOrgUrl 'https://lab.okta.com' -ConfigJson $Config -PamPath $Pam -Reason 'Contrôle MFA' | Out-Null
        Get-Content $Ledger -Encoding UTF8 | Should -Be 'okta-test|Contrôle MFA'
    }

    It 'renvoie un en-tête Bearer quand une application de service est configurée' {
        $h = Get-OktaJmlHeaders -OktaOrgUrl 'https://lab.okta.com' -ConfigJson $Config -PamPath $Pam -Reason 'Test'
        $h.Authorization | Should -Be 'Bearer jeton-de-test'
    }

    It 'refuse sans ClientId, sans appeler Okta' {
        $empty = Join-Path $TestDrive 'empty.json'
        @{ Application = 'test'; ClientId = ''; KeySecretName = 'okta-test' } | ConvertTo-Json | Set-Content $empty -Encoding UTF8
        { Get-OktaServiceToken -OktaOrgUrl 'https://lab.okta.com' -ConfigJson $empty -PamPath $Pam -Reason 'Test' } | Should -Throw '*ClientId absent*'
        Should -Invoke -ModuleName OktaAuth Invoke-RestMethod -Times 0 -Exactly
    }

    It 'refuse si la clé est absente du coffre, sans appeler Okta' {
        $other = Join-Path $TestDrive 'other.json'
        @{ Application = 'test'; ClientId = '0oaTEST'; KeyId = 'k'; KeySecretName = 'absent'; Scopes = @('okta.apps.read') } | ConvertTo-Json | Set-Content $other -Encoding UTF8
        { Get-OktaServiceToken -OktaOrgUrl 'https://lab.okta.com' -ConfigJson $other -PamPath $Pam -Reason 'Test' } | Should -Throw '*indisponible dans le coffre*'
        Should -Invoke -ModuleName OktaAuth Invoke-RestMethod -Times 0 -Exactly
    }

    It 'n''expose ni la clé ni l''assertion dans le message d''erreur quand Okta refuse' {
        Mock -ModuleName OktaAuth Invoke-RestMethod { throw 'invalid_client' }
        $err = { Get-OktaServiceToken -OktaOrgUrl 'https://lab.okta.com' -ConfigJson $Config -PamPath $Pam -Reason 'Test' } | Should -Throw '*Jeton OAuth refusé*' -PassThru
        $err.Exception.Message | Should -Not -Match 'RSAKeyValue|Modulus|eyJ'
    }

    It 'utilise le jeton SSWS seulement s''il est fourni, sans appeler le point de jeton' {
        $tok = New-Object System.Security.SecureString
        foreach ($c in 'ssws-de-test'.ToCharArray()) { $tok.AppendChar($c) }
        (Get-OktaJmlHeaders -OktaOrgUrl 'https://lab.okta.com' -ApiToken $tok).Authorization | Should -Be 'SSWS ssws-de-test'
        Should -Invoke -ModuleName OktaAuth Invoke-RestMethod -Times 0 -Exactly
    }

    It 'demande les seules autorisations de la configuration publiée : utilisateurs et groupes' {
        $published = Get-Content (Join-Path $root 'okta\okta-service-app.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        @($published.Scopes) | Should -Be @('okta.users.manage', 'okta.groups.manage')
    }
}
