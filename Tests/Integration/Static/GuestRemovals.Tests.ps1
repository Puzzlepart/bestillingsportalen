# Guest removal: only owners of a site can remove guests from it, and the result never claims
# more than the runbook has read back. RemoveGuestFromSite.ps1 runs against the fake tenant in
# Fakes/RemoveGuestFromSite.Scenarios.ps1.

Describe 'Fjerning av gjester' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $runbooks = Join-Path $root '..' '..' 'Source' 'Runbooks'
        $RunbookPath = Join-Path $runbooks 'RemoveGuestFromSite.ps1'
        $ErrorActionPreference = 'Stop'
        $fakes = Join-Path $PSScriptRoot 'Fakes' 'RemoveGuestFromSite.Scenarios.ps1'
        # The scenario file defines these global functions; AfterAll removes them again
        $fakeFunctions = @([regex]::Matches((Get-Content -LiteralPath $fakes -Raw -Encoding utf8), 'function global:([\w-]+)') | ForEach-Object { $_.Groups[1].Value })
        . $fakes

        function Assert-Scenarios([string]$Group) {
            $mine = @($results | Where-Object Group -eq $Group)
            $mine.Count | Should -BeGreaterThan 0 -Because "Fakes/RemoveGuestFromSite.Scenarios.ps1 skal ha scenarier for $Group"
            Write-BpTestFact -CaseId $Group -Text "$(@($mine | Where-Object Result -eq 'PASS').Count) av $($mine.Count) scenarier besto"
            @($mine | Where-Object Result -ne 'PASS' | ForEach-Object { "$($_.Scenario): $($_.Detail)" }) | Should -BeNullOrEmpty
        }
        # The text of each function in a runbook, by name
        function Get-FunctionText([string]$Name) {
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $runbooks $Name), [ref]$null, [ref]$errors)
            @($errors).Count | Should -Be 0 -Because "$Name skal kunne leses"
            $text = @{}
            foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $text[$f.Name] = $f.Extent.Text }
            return $text
        }
    }

    AfterAll {
        foreach ($f in $fakeFunctions) { if (Test-Path -LiteralPath "Function:\$f") { Remove-Item -LiteralPath "Function:\$f" } }
        Remove-Variable -Name S -Scope Global -ErrorAction SilentlyContinue
    }

    It 'STAT-GUEST-08: en ugyldig fjerning avvises uten at noe fjernes' {
        Assert-Scenarios 'STAT-GUEST-08'
    }

    It 'STAT-GUEST-09: gjesten fjernes fra gruppen eller området, og resultatet sier hva som gjenstår' {
        Assert-Scenarios 'STAT-GUEST-09'
    }

    It 'STAT-GUEST-11: gjesten mister den felles gjestegruppen bare når ingen annen tilgang kan finnes' {
        Assert-Scenarios 'STAT-GUEST-11'
    }

    It 'STAT-GUEST-12: kontoen kan slettes bare når alle kontrollene er bestått og alt er fjernet' {
        Assert-Scenarios 'STAT-GUEST-12'
    }

    It 'STAT-GUEST-10: eierkontrollen er lik i AddGuestToSite og RemoveGuestFromSite' {
        $add = Get-FunctionText 'AddGuestToSite.ps1'
        $remove = Get-FunctionText 'RemoveGuestFromSite.ps1'
        foreach ($name in 'ConvertTo-Text', 'Get-EntraUserId', 'Get-AuthorObjectId', 'Test-AuthorInEntraGroup', 'Test-PrincipalIsAuthor', 'Get-SiteOwnerReason') {
            $add[$name] | Should -Not -BeNullOrEmpty -Because "AddGuestToSite.ps1 skal ha $name"
            $remove[$name] | Should -BeExactly $add[$name] -Because "$name skal være lik i begge runbookene"
        }
    }

    It 'STAT-GUEST-13: listen Guest Removals og innstillingene for fjerning er med i malen' {
        $lists = Join-Path $root '..' '..' 'Source' 'Templates' 'Objects' 'Lists'
        [xml]$removals = Get-Content -LiteralPath (Join-Path $lists 'Guest Removals.xml') -Raw -Encoding utf8
        [xml]$requests = Get-Content -LiteralPath (Join-Path $lists 'Guest Requests.xml') -Raw -Encoding utf8
        Get-Content -LiteralPath (Join-Path $lists '@.xml') -Raw -Encoding utf8 |
            Should -Match 'href="Objects/Lists/Guest Removals\.xml"' -Because 'ellers lages ikke listen'

        $list = $removals.DocumentElement
        $list.Title | Should -BeExactly 'Guest Removals'
        $list.Url | Should -BeExactly 'Lists/GuestRemovals'
        $list.EnableVersioning | Should -BeExactly 'true'
        $list.OnQuickLaunch | Should -BeExactly 'true'

        $fields = @($removals.SelectNodes("//*[local-name()='Fields']/*[local-name()='Field']"))
        @($fields | ForEach-Object { "$($_.Name):$($_.Type)" }) | Should -Be @(
            'GuestUserId:Text', 'GuestName:Text', 'SiteUrl:Text', 'SiteTitle:Text', 'RemovalScope:Choice',
            'SPGroupName:Text', 'Status:Choice', 'ResultMessage:Note')
        $byName = @{}
        foreach ($field in $fields) { $byName[$field.Name] = $field }
        @($byName.RemovalScope.CHOICES.CHOICE) | Should -BeExactly @('SPGroup', 'M365Group', 'Site', 'Account')
        @($byName.Status.CHOICES.CHOICE) | Should -BeExactly @('Pending', 'Removed', 'PartiallyRemoved', 'Failed')
        $byName.Status.Default | Should -BeExactly 'Pending'

        # The view is the log for administrators: newest first, with who asked and when
        $view = $removals.SelectSingleNode("//*[local-name()='View'][@DefaultView='TRUE']")
        @($view.ViewFields.FieldRef.Name) | Should -Contain 'Author'
        @($view.ViewFields.FieldRef.Name) | Should -Contain 'Created'
        $view.Query.OrderBy.FieldRef.Name | Should -BeExactly 'Created'
        $view.Query.OrderBy.FieldRef.Ascending | Should -BeExactly 'FALSE'

        $ids = @(@($removals, $requests) | ForEach-Object { $_.SelectNodes("//*[local-name()='Field']") } |
                ForEach-Object { $_.ID.Trim('{', '}').ToLowerInvariant() })
        @($ids | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name) | Should -BeNullOrEmpty -Because 'felt-ID-ene skal være unike'

        [xml]$settings = Get-Content -LiteralPath (Join-Path $lists 'Provisioning Request Settings.xml') -Raw -Encoding utf8
        foreach ($name in 'EnableGuestRemoval', 'EnableGuestAccountDeletion') {
            $row = @($settings.SelectNodes("//*[local-name()='DataRow'][*[local-name()='DataValue'][@FieldName='Title']='$name']"))
            $row.Count | Should -Be 1 -Because "$name skal finnes én gang"
            $value = $row[0].SelectSingleNode("*[local-name()='DataValue'][@FieldName='Value']")
            $value.InnerText | Should -BeExactly 'false' -Because "$name skal være av som standard"
        }
    }
}
