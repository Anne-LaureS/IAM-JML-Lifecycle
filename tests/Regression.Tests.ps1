# Catalogue de provisioning rejoué à partir de l'audit des rôles (LDAP-App-Role-Audit), du mapping
# JML et de la criticité (IAM-Access-Recertification), dépôts voisins : Provisioning_Catalog.csv doit
# en être exactement le résultat.

BeforeDiscovery {
    $parent = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    $missing = -not ((Test-Path "$parent\LDAP-App-Role-Audit\LDAP_Applications_Roles_Audit.csv") -and
                     (Test-Path "$parent\IAM-Access-Recertification\app-criticality.json"))
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    $Root = $script:RepoRoot
}

Describe 'Catalogue de provisioning' -Skip:$missing {
    It 'Get-ProvisioningCatalog reproduit Provisioning_Catalog.csv' {
        $out = Join-Path $TestDrive 'catalogue.csv'
        Invoke-Script "$Root\Get-ProvisioningCatalog.ps1" @{ OutputCsv = $out } | Out-Null
        Get-RowSet $out | Should -BeExactly (Get-RowSet "$Root\Provisioning_Catalog.csv")
    }

    It 'classe ERP en Très élevé, comme la CMDB' {
        (Import-Csv "$Root\Provisioning_Catalog.csv" -Encoding UTF8 | Where-Object Application -eq 'ERP').Criticality | Should -Be 'Très élevé'
    }
}
