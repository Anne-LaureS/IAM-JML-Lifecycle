# Cycle de vie Joiner / Mover / Leaver et statut des postes, sur un annuaire simulé.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Install-AdDouble
    $cred = New-TestCredential 'SOCIETY\operateur'
}

AfterAll { Remove-AdDouble }

Describe 'Cycle de vie JML' {

BeforeEach {
    Initialize-Directory
    Add-DirectoryUser 'jdupont' 'Jean Dupont' 'IT' @('IT-Standard')
    Add-DirectoryUser 'jdupont2' 'Julie Dupont' 'RH' @('RH-Standard')
    Add-DirectoryUser 'dfabre' 'David Fabre' 'Paiements' @('Paiements-Initiateur', 'CoreBanking-Consultation', 'Monetique-Consultation', 'VPN-Utilisateurs')
    Add-DirectoryUser 'kbenatia' 'Karim Benatia' 'RH' @('RH-Standard', 'VPN-Utilisateurs')
    $global:Dir.Computers['LAPTOP-KBENATIA'] = [PSCustomObject]@{ Enabled = $true; Description = '' }
    $sb = New-JmlSandbox
    Push-Location $sb
}

AfterEach { Pop-Location }

Describe 'Joiner (New-Joiner)' {
    It 'crée le compte selon la convention (accents retirés) avec l''accès de son département' {
        $r = (Invoke-Script "$sb\New-Joiner.ps1" @{ FirstName = 'Élodie'; LastName = 'Lefèvre'; Department = 'CRM'; Credential = $cred }).Output
        $r.Status | Should -Be 'Success'
        $r.SamAccountName | Should -Be 'elefevre'
        $u = $global:Dir.Users['elefevre']
        $u.Enabled | Should -BeTrue
        $u.Department | Should -Be 'CRM'
        $u.DistinguishedName | Should -BeLike '*,OU=Utilisateurs,DC=society,DC=local'
        $u.Groups -join ',' | Should -Be 'CRM-Lecture'
    }

    It 'évite les homonymes (jdupont, jdupont2 existent déjà)' {
        (Invoke-Script "$sb\New-Joiner.ps1" @{ FirstName = 'Jeanne'; LastName = 'Dupont'; Department = 'IT'; Credential = $cred }).Output.SamAccountName | Should -Be 'jdupont3'
    }

    It 'donne un mot de passe temporaire de 14 caractères, 4 catégories, celui posé dans l''annuaire' {
        $r = (Invoke-Script "$sb\New-Joiner.ps1" @{ FirstName = 'Alice'; LastName = 'Fontaine'; Department = 'ERP'; Credential = $cred }).Output
        $r.TempPassword | Should -BeExactly $global:Dir.LastPassword
        $r.TempPassword.Length | Should -Be 14
        $r.TempPassword | Should -MatchExactly '[A-Z]'
        $r.TempPassword | Should -MatchExactly '[a-z]'
        $r.TempPassword | Should -Match '[0-9]'
        $r.TempPassword | Should -Match '[^A-Za-z0-9]'
    }

    It 'n''utilise pas Get-Random, prévisible, pour un mot de passe' -ForEach @(
        @{ Script = 'New-Joiner.ps1' }, @{ Script = 'Expand-LabApplications.ps1' }
    ) {
        @(Get-Content "$sb\$Script" | Where-Object { $_ -notmatch '^\s*#' -and ($_ -replace '#.*$', '') -match 'Get-Random' }).Count | Should -Be 0
    }

    It 'crée le compte sans groupe pour un département absent du mapping' {
        $r = (Invoke-Script "$sb\New-Joiner.ps1" @{ FirstName = 'Paul'; LastName = 'Martin'; Department = 'Inconnu'; Credential = $cred }).Output
        $r.Status | Should -Be 'Success'
        $global:Dir.Users['pmartin'].Groups.Count | Should -Be 0
    }

    It 'en simulation (-WhatIf), n''écrit rien' {
        (Invoke-Script "$sb\New-Joiner.ps1" @{ FirstName = 'Alice'; LastName = 'Fontaine'; Department = 'ERP'; Credential = $cred; WhatIf = $true }).Output.Status | Should -Be 'WhatIf'
        $global:Dir.Users.ContainsKey('afontaine') | Should -BeFalse
    }

    It 'échoue, sans attribuer de groupe, si l''annuaire refuse la création' {
        $global:Dir.Fail['New-ADUser'] = 'NonBloquante'
        $r = (Invoke-Script "$sb\New-Joiner.ps1" @{ FirstName = 'Alice'; LastName = 'Fontaine'; Department = 'ERP'; Credential = $cred }).Output
        $r.Status | Should -Be 'Failed'
        $global:Dir.Calls | Should -Not -Contain 'Add-ADPrincipalGroupMembership'
    }
}

Describe 'Mover (Update-Mover)' {
    It 'retire l''accès de l''ancien département, ajoute le nouveau, garde l''accès commun' {
        $r = (Invoke-Script "$sb\Update-Mover.ps1" @{ SamAccountName = 'dfabre'; OldDepartment = 'Paiements'; NewDepartment = 'Credit'; Credential = $cred }).Output
        $r.Status | Should -Be 'Success'
        $g = $global:Dir.Users['dfabre'].Groups
        $g | Should -Not -Contain 'Paiements-Initiateur'
        $g | Should -Contain 'Credit-Analyste'
        $g | Should -Contain 'CoreBanking-Consultation'
        $global:Dir.Users['dfabre'].Department | Should -Be 'Credit'
    }

    It 'signale, sans le retirer, un accès applicatif que le nouveau poste ne justifie pas' {
        $r = (Invoke-Script "$sb\Update-Mover.ps1" @{ SamAccountName = 'dfabre'; OldDepartment = 'Paiements'; NewDepartment = 'Credit'; Credential = $cred }).Output
        $r.UnjustifiedGroups | Should -Be 'Monetique-Consultation'
        $r.UnjustifiedAction | Should -Be 'À revoir'
        $global:Dir.Users['dfabre'].Groups | Should -Contain 'Monetique-Consultation'
        $r.UnjustifiedGroups | Should -Not -Match 'VPN' -Because 'seuls les groupes applicatifs sont passés en revue'
    }

    It 'retire l''accès non justifié avec -RemoveUnjustified' {
        $r = (Invoke-Script "$sb\Update-Mover.ps1" @{ SamAccountName = 'dfabre'; OldDepartment = 'Paiements'; NewDepartment = 'Credit'; Credential = $cred; RemoveUnjustified = $true }).Output
        $r.UnjustifiedAction | Should -Be 'Retirés'
        $global:Dir.Users['dfabre'].Groups | Should -Not -Contain 'Monetique-Consultation'
    }

    It 'en simulation, calcule la revue sans rien modifier' {
        $r = (Invoke-Script "$sb\Update-Mover.ps1" @{ SamAccountName = 'dfabre'; OldDepartment = 'Paiements'; NewDepartment = 'Credit'; Credential = $cred; WhatIf = $true }).Output
        $r.Status | Should -Be 'WhatIf'
        $r.UnjustifiedGroups | Should -Be 'Monetique-Consultation'
        $global:Dir.Users['dfabre'].Groups | Should -Contain 'Paiements-Initiateur'
    }

    It 'échoue clairement pour un compte introuvable' {
        $r = (Invoke-Script "$sb\Update-Mover.ps1" @{ SamAccountName = 'inconnu'; OldDepartment = 'RH'; NewDepartment = 'CRM'; Credential = $cred }).Output
        $r.Status | Should -Be 'Failed'
        $r.Error | Should -Be 'Compte introuvable : inconnu'
    }

    It 'n''annonce pas un succès si l''annuaire refuse un ajout' {
        $global:Dir.Fail['Add-ADPrincipalGroupMembership'] = 'NonBloquante'
        (Invoke-Script "$sb\Update-Mover.ps1" @{ SamAccountName = 'dfabre'; OldDepartment = 'Paiements'; NewDepartment = 'Credit'; Credential = $cred }).Output.Status | Should -Be 'Failed'
    }
}

Describe 'Leaver (Disable-Leaver)' {
    BeforeEach {
        $leaver = @{ SamAccountName = 'kbenatia'; Credential = $cred; EvidenceCsv = "$sb\Leaver_Evidence.csv" }
    }

    It 'désactive le compte, retire tous ses groupes, le déplace en OU=Leavers (créée au besoin)' {
        (Invoke-Script "$sb\Disable-Leaver.ps1" $leaver).Output.Status | Should -Be 'Success'
        $u = $global:Dir.Users['kbenatia']
        $u.Enabled | Should -BeFalse
        $u.Groups.Count | Should -Be 0
        $u.DistinguishedName | Should -Be 'CN=Karim Benatia,OU=Leavers,DC=society,DC=local'
        $u.Description | Should -Match 'Leaver \(Fin de contrat\)'
    }

    It 'coupe l''accès avant toute autre modification' {
        Invoke-Script "$sb\Disable-Leaver.ps1" $leaver | Out-Null
        $writes = @($global:Dir.Calls | Where-Object { $_ -ne 'Get-ADUser' })
        $writes[0] | Should -Be 'Disable-ADAccount'
    }

    It 'consigne la preuve : heure, opérateur, motif, délai et cible de 24 h (<Case>)' -ForEach @(
        @{ Case = 'respectée'; Hours = 2; Expected = 'Oui' }
        @{ Case = 'dépassée'; Hours = 30; Expected = 'Non' }
    ) {
        $leaver.EventDate = (Get-Date).AddHours(-$Hours); $leaver.Reason = 'Rupture anticipée'
        Invoke-Script "$sb\Disable-Leaver.ps1" $leaver | Out-Null
        $e = @(Import-Csv "$sb\Leaver_Evidence.csv")
        $e.Count | Should -Be 1
        $e[0].PerformedBy | Should -Be 'SOCIETY\operateur'
        $e[0].Reason | Should -Be 'Rupture anticipée'
        [double]$e[0].DelayHours | Should -BeGreaterOrEqual $Hours
        $e[0].SlaRespected | Should -Be $Expected
    }

    It 'désactive aussi le poste non rendu' {
        $leaver.AssetTag = 'LAPTOP-KBENATIA'; $leaver.EquipmentReturned = $false
        (Invoke-Script "$sb\Disable-Leaver.ps1" $leaver).Output.DeviceAction | Should -Be 'LAPTOP-KBENATIA -> Disabled (Success)'
        $global:Dir.Computers['LAPTOP-KBENATIA'].Enabled | Should -BeFalse
    }

    It 'ne consigne aucune preuve si la désactivation est refusée, et ne touche à rien d''autre' {
        $global:Dir.Fail['Disable-ADAccount'] = 'NonBloquante'
        (Invoke-Script "$sb\Disable-Leaver.ps1" $leaver).Output.Status | Should -Be 'Failed'
        Test-Path "$sb\Leaver_Evidence.csv" | Should -BeFalse
        $global:Dir.Users['kbenatia'].Groups.Count | Should -Be 2
    }

    It 'laisse le compte désactivé, sans preuve de départ complet, si le retrait d''un groupe échoue' {
        $global:Dir.Fail['Remove-ADPrincipalGroupMembership'] = 'NonBloquante'
        (Invoke-Script "$sb\Disable-Leaver.ps1" $leaver).Output.Status | Should -Be 'Failed'
        $global:Dir.Users['kbenatia'].Enabled | Should -BeFalse
        Test-Path "$sb\Leaver_Evidence.csv" | Should -BeFalse
    }

    It 'en simulation, ne modifie rien et ne consigne rien' {
        $leaver.WhatIf = $true
        (Invoke-Script "$sb\Disable-Leaver.ps1" $leaver).Output.Status | Should -Be 'WhatIf'
        $global:Dir.Users['kbenatia'].Enabled | Should -BeTrue
        Test-Path "$sb\Leaver_Evidence.csv" | Should -BeFalse
    }
}

Describe 'Postes (Set-DeviceStatus)' {
    It 'désactive un poste perdu, réactive un poste retrouvé' {
        (Invoke-Script "$sb\Set-DeviceStatus.ps1" @{ AssetTag = 'LAPTOP-KBENATIA'; Reason = 'Perdu'; Credential = $cred }).Output.Action | Should -Be 'Disabled'
        $global:Dir.Computers['LAPTOP-KBENATIA'].Enabled | Should -BeFalse
        $global:Dir.Computers['LAPTOP-KBENATIA'].Description | Should -BeLike 'Statut: Perdu - *'
        (Invoke-Script "$sb\Set-DeviceStatus.ps1" @{ AssetTag = 'LAPTOP-KBENATIA'; Reason = 'Retrouve'; Credential = $cred }).Output.Action | Should -Be 'Enabled'
        $global:Dir.Computers['LAPTOP-KBENATIA'].Enabled | Should -BeTrue
    }

    It 'échoue pour un poste inconnu' {
        (Invoke-Script "$sb\Set-DeviceStatus.ps1" @{ AssetTag = 'LAPTOP-INCONNU'; Reason = 'Perdu'; Credential = $cred }).Output.Status | Should -Be 'Failed'
    }
}

Describe 'Lot RH (Invoke-JMLBatch)' {
    BeforeEach {
        $global:Dir.Computers['LAPTOP-PERDU'] = [PSCustomObject]@{ Enabled = $true; Description = '' }
        $feed = "$sb\feed.csv"
        @(
            [PSCustomObject]@{ ActionType = 'Joiner'; FirstName = 'Élodie'; LastName = 'Lefèvre'; SamAccountName = ''; Department = 'CRM'; OldDepartment = ''; NewDepartment = ''; AssetTag = ''; EquipmentReturned = ''; Reason = ''; EventDate = '' }
            [PSCustomObject]@{ ActionType = 'Mover'; FirstName = 'David'; LastName = 'Fabre'; SamAccountName = 'dfabre'; Department = ''; OldDepartment = 'Paiements'; NewDepartment = 'Credit'; AssetTag = ''; EquipmentReturned = ''; Reason = ''; EventDate = '' }
            [PSCustomObject]@{ ActionType = 'Leaver'; FirstName = 'Karim'; LastName = 'Benatia'; SamAccountName = 'kbenatia'; Department = ''; OldDepartment = ''; NewDepartment = ''; AssetTag = 'LAPTOP-KBENATIA'; EquipmentReturned = 'non'; Reason = 'Rupture anticipée'; EventDate = (Get-Date).AddHours(-3).ToString('yyyy-MM-dd HH:mm') }
            [PSCustomObject]@{ ActionType = 'DeviceLost'; FirstName = ''; LastName = ''; SamAccountName = ''; Department = ''; OldDepartment = ''; NewDepartment = ''; AssetTag = 'LAPTOP-PERDU'; EquipmentReturned = ''; Reason = ''; EventDate = '' }
            [PSCustomObject]@{ ActionType = 'Promotion'; FirstName = 'X'; LastName = 'Y'; SamAccountName = 'xy'; Department = ''; OldDepartment = ''; NewDepartment = ''; AssetTag = ''; EquipmentReturned = ''; Reason = ''; EventDate = '' }
        ) | Export-Csv $feed -NoTypeInformation -Encoding UTF8
        Invoke-Script "$sb\Invoke-JMLBatch.ps1" @{ HRFeedCsv = $feed; Credential = $cred; GroupMappingJson = "$sb\department-group-mapping.json"; OutputReportCsv = "$sb\rapport.csv" } | Out-Null
        $report = @(Import-Csv "$sb\rapport.csv")
        function Get-Line($type) { $report | Where-Object ActionType -eq $type }
    }

    It 'traite chaque ligne avec le script adapté' {
        $report.Count | Should -Be 5
        (Get-Line 'Joiner').Status | Should -Be 'Success'
        (Get-Line 'Joiner').SamAccountName | Should -Be 'elefevre'
        (Get-Line 'Mover').Status | Should -Be 'Success'
        (Get-Line 'Leaver').Status | Should -Be 'Success'
        (Get-Line 'DeviceLost').Status | Should -Be 'Success'
        $global:Dir.Computers['LAPTOP-PERDU'].Enabled | Should -BeFalse
    }

    It 'signale un type d''action inconnu sans arrêter le lot' {
        (Get-Line 'Promotion').Status | Should -Be 'Failed'
        (Get-Line 'Promotion').Error | Should -Match 'ActionType inconnu'
    }

    It 'transmet au Leaver le motif et la date de l''évènement RH, et le poste non rendu' {
        $e = @(Import-Csv "$sb\Leaver_Evidence.csv")
        $e[0].Reason | Should -Be 'Rupture anticipée'
        $e[0].SlaRespected | Should -Be 'Oui'
        $global:Dir.Computers['LAPTOP-KBENATIA'].Enabled | Should -BeFalse
    }

    It 'écrit les colonnes Mover lues par la micro-certification' {
        $m = Get-Line 'Mover'
        $m.OldDepartment | Should -Be 'Paiements'
        $m.NewDepartment | Should -Be 'Credit'
        $m.UnjustifiedGroups | Should -Be 'Monetique-Consultation'
        $m.UnjustifiedAction | Should -Be 'À revoir'
    }

    It 'ne met jamais le mot de passe temporaire dans le rapport' {
        $global:Dir.LastPassword | Should -Not -BeNullOrEmpty
        (Get-Content "$sb\rapport.csv" -Raw).Contains($global:Dir.LastPassword) | Should -BeFalse
    }
}
}
