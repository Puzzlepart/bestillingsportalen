# The guards in BP.TestKit.psm1, without a tenant: the PnP and Graph commands are fakes that
# record what they were asked to do.

Describe 'BP.TestKit' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        Import-Module (Join-Path $root 'BP.GuestKit.psm1') -Force

        $tenant = '11111111-1111-1111-1111-111111111111'
        $validConfig = {
            @{
                IsTestTenant   = $true
                TenantId       = $tenant
                TenantName     = 'contoso'
                SiteUrl        = 'https://contoso.sharepoint.com/sites/bestillingsportalen'
                PnPClientId    = '22222222-2222-2222-2222-222222222222'
                SubscriptionId = '33333333-3333-3333-3333-333333333333'
                ResourceGroup  = 'rg-bestillingsportalen'
                ParametersPath = 'parameters-contoso.json'
                AzureConfigDir = (Join-Path ([IO.Path]::GetTempPath()) 'bptest-az')
            }
        }

        # Fake PnP and Graph commands. The module finds them in the global scope.
        $global:BpFake = @{ Calls = [System.Collections.Generic.List[string]]::new(); Items = @{} }
        function global:New-BpFakeItem([int]$Id, [hashtable]$Values) { [pscustomobject]@{ Id = $Id; FieldValues = $Values } }
        function global:Get-PnPListItem {
            param($List, $Id, $Query, $PageSize, $Connection)
            $items = @($global:BpFake.Items["$List"])
            if ($PSBoundParameters.ContainsKey('Id')) { return $items | Where-Object Id -eq $Id }
            if ($Query -match "<Value Type='Text'>([^<]*)</Value>") { $t = [System.Net.WebUtility]::HtmlDecode($Matches[1]); return $items | Where-Object { $_.FieldValues['Title'] -eq $t } }
            return $items
        }
        function global:Set-PnPListItem {
            param($List, $Identity, [hashtable]$Values, $Connection)
            foreach ($k in $Values.Keys) {
                $global:BpFake.Calls.Add("Set $List #$Identity $k=$($Values[$k])")
                ($global:BpFake.Items["$List"] | Where-Object Id -eq $Identity).FieldValues[$k] = $Values[$k]
            }
        }
        function global:Invoke-PnPGraphMethod { param($Url, $Method, $Content, $Connection) $global:BpFake.Calls.Add("Graph $Method $Url") }
        function global:Remove-PnPTenantSite { param($Url, [switch]$Force, [switch]$SkipRecycleBin, $Connection) $global:BpFake.Calls.Add("Remove-PnPTenantSite $Url skip=$SkipRecycleBin") }
        function global:Remove-PnPListItem { param($List, $Identity, [switch]$Recycle, [switch]$Force, $Connection) $global:BpFake.Calls.Add("Remove-PnPListItem $List #$Identity recycle=$Recycle") }
        function global:Remove-PnPPage { param($Identity, [switch]$Recycle, [switch]$Force, $Connection) $global:BpFake.Calls.Add("Remove-PnPPage $Identity recycle=$Recycle") }

        function New-FakeRun {
            $run = Initialize-BpTestRun -Config (& $validConfig) -RunId '12121530' -Folder (Join-Path $TestDrive ([guid]::NewGuid().ToString('N')))
            $run.Connection = 'CONN'
            $global:BpFake.Calls.Clear()
            $global:BpFake.Items = @{
                'Provisioning Request Settings' = @(
                    (New-BpFakeItem 1 @{ Title = 'ApproverEmail'; Value = 'godkjenner@contoso.com' })
                    (New-BpFakeItem 2 @{ Title = 'DefaultTeamSettings'; Value = '{"memberSettings":{}}' })
                )
            }
            return $run
        }
    }

    AfterAll {
        foreach ($f in 'New-BpFakeItem', 'Get-PnPListItem', 'Set-PnPListItem', 'Invoke-PnPGraphMethod', 'Remove-PnPTenantSite', 'Remove-PnPListItem', 'Remove-PnPPage') {
            if (Test-Path -LiteralPath "Function:\$f") { Remove-Item -LiteralPath "Function:\$f" }
        }
        Remove-Variable -Name BpFake -Scope Global -ErrorAction SilentlyContinue
    }

    It 'STAT-KIT-01: tenantvakten stopper ved feil tenant, område eller abonnement' {
        $c = & $validConfig
        $ok = @{ Config = $c; PnPTenantId = $tenant.ToUpperInvariant(); WebUrl = "$($c.SiteUrl)/"; AzTenantId = $tenant; AzSubscriptionId = $c.SubscriptionId }
        { Assert-BpTenantMatch @ok } | Should -Not -Throw

        $other = '99999999-9999-9999-9999-999999999999'
        foreach ($change in @(
                @{ PnPTenantId = $other }, @{ AzTenantId = $other }, @{ AzSubscriptionId = $other },
                @{ WebUrl = 'https://contoso.sharepoint.com/sites/annet' }, @{ WebUrl = 'https://fabrikam.sharepoint.com/sites/bestillingsportalen' },
                @{ PnPTenantId = '' }, @{ AzSubscriptionId = '' }, @{ WebUrl = '' })) {
            $p = $ok.Clone()
            foreach ($k in $change.Keys) { $p[$k] = $change[$k] }
            { Assert-BpTenantMatch @p } | Should -Throw -ExpectedMessage 'Stopper før noe endres*' -Because ($change | ConvertTo-Json -Compress)
        }
    }

    It 'STAT-KIT-02: oppsett som ikke kan brukes, avvises' {
        Test-BpTestConfig -Config (& $validConfig) | Should -BeNullOrEmpty

        $cases = @(
            @{ Change = @{ IsTestTenant = $false }; Expect = 'IsTestTenant*' }
            @{ Change = @{ IsTestTenant = 'true' }; Expect = 'IsTestTenant*' }
            @{ Change = @{ TenantId = '' }; Expect = 'TenantId mangler' }
            @{ Change = @{ PnPClientId = 'min-app' }; Expect = 'PnPClientId er ikke en GUID*' }
            @{ Change = @{ SubscriptionId = '00000000-0000-0000-0000-000000000000' }; Expect = 'SubscriptionId er en plassholder' }
            @{ Change = @{ SiteUrl = 'https://fabrikam.sharepoint.com/sites/bestillingsportalen' }; Expect = 'SiteUrl må være et område i*' }
            @{ Change = @{ TenantName = 'Contoso.sharepoint.com' }; Expect = 'TenantName skal være*' }
            @{ Change = @{ AzureConfigDir = (Join-Path $HOME '.azure') }; Expect = 'AzureConfigDir kan ikke være standardmappen*' }
            @{ Change = @{ AzureConfigDir = '~/.azure/' }; Expect = 'AzureConfigDir kan ikke være standardmappen*' }
            @{ Change = @{ HubSiteId = 'hub' }; Expect = 'HubSiteId er ikke en GUID*' }
            @{ Change = @{ OrderTimeoutMinutes = 1 }; Expect = 'OrderTimeoutMinutes*' }
            @{ Change = @{ Tenantid2 = 'x' }; Expect = 'Tenantid2 er ikke en kjent innstilling' }
        )
        foreach ($case in $cases) {
            $c = & $validConfig
            foreach ($k in $case.Change.Keys) { $c[$k] = $case.Change[$k] }
            @((Test-BpTestConfig -Config $c) | Where-Object { $_ -like $case.Expect }).Count | Should -Be 1 -Because "$($case.Change | ConvertTo-Json -Compress) skal gi '$($case.Expect)'"
        }

        { Import-BpTestConfig -Path (Join-Path $TestDrive 'finnes-ikke.psd1') } | Should -Throw -ExpectedMessage '*tests.example.psd1*'
        $c = & $validConfig
        $c.IsTestTenant = $false
        $path = Join-Path $TestDrive 'ugyldig.psd1'
        "@{ $(($c.Keys | ForEach-Object { "$_ = '$($c[$_])'" }) -join '; ') }" -replace "'False'", '$false' | Set-Content -LiteralPath $path
        $err = { Import-BpTestConfig -Path $path } | Should -Throw -PassThru
        $err.Exception.Message | Should -Match 'kan ikke brukes'
        $err.Exception.Message | Should -Match 'IsTestTenant må være'
    }

    It 'STAT-KIT-03: navnene har kjørings-ID og test-ID' {
        New-BpRunId -Now ([datetime]::new(2026, 12, 3, 9, 5, 0)) | Should -Be '12030905'
        $name = Get-BpTestName -CaseId 'PROV-TEAM-01' -RunId '12121530'
        $name.Title | Should -Be 'BPTEST-12121530 PROV-TEAM-01'
        $name.Alias | Should -Be 'bptest12121530provteam01'
        $name.Alias | Should -MatchExactly '^[a-z0-9]+$'
        { Get-BpTestName -CaseId 'prov team' -RunId '12121530' } | Should -Throw
        { Get-BpTestName -CaseId 'PROV-TEAM-01' -RunId '1212' } | Should -Throw
    }

    It 'STAT-KIT-04: den første verdien lagres og settes tilbake én gang' {
        $run = New-FakeRun
        Get-BpSetting -Title 'ApproverEmail' | Should -Be 'godkjenner@contoso.com'
        Get-BpSetting -Title 'FinnesIkke' | Should -BeNullOrEmpty

        Set-BpSetting -Title 'ApproverEmail' -Value '' 6>$null
        Set-BpSetting -Title 'ApproverEmail' -Value 'annen@contoso.com' 6>$null
        { Set-BpSetting -Title 'FinnesIkke' -Value 'x' 6>$null } | Should -Throw -ExpectedMessage "*'FinnesIkke' finnes ikke*"

        $saved = @(Read-BpChanges -Path $run.ChangesPath)
        $saved.Count | Should -Be 1
        $saved[0].Original | Should -Be 'godkjenner@contoso.com'
        $saved[0].Restored | Should -BeFalse

        $global:BpFake.Calls.Clear()
        $restored = Restore-BpChanges
        @($restored).Count | Should -Be 1
        @($global:BpFake.Calls) | Should -Be @('Set Provisioning Request Settings #1 Value=godkjenner@contoso.com')
        @(Read-BpChanges -Path $run.ChangesPath)[0].Restored | Should -BeTrue
        Get-BpSetting -Title 'ApproverEmail' | Should -Be 'godkjenner@contoso.com'

        $global:BpFake.Calls.Clear()
        Restore-BpChanges | Should -BeNullOrEmpty
        $global:BpFake.Calls.Count | Should -Be 0

        # Use-BpSettings puts the value back also when the script block fails
        { Use-BpSettings -Values @{ DefaultTeamSettings = '{"memberSettings":' } -ScriptBlock { throw 'feil i testen' } 6>$null } | Should -Throw -ExpectedMessage 'feil i testen'
        Get-BpSetting -Title 'DefaultTeamSettings' | Should -Be '{"memberSettings":{}}'
    }

    It 'STAT-KIT-05: opprydningen krever ja og legger alt i papirkurven' {
        $run = New-FakeRun
        Add-BpLedgerEntry -Kind Request -CaseId 'PROV-TEAM-01' -Id '501' -List 'Provisioning Requests'
        Add-BpLedgerEntry -Kind Group -CaseId 'PROV-TEAM-01' -Id 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' -Url 'https://contoso.sharepoint.com/sites/bptest12121530provteam01'
        Add-BpLedgerEntry -Kind Site -CaseId 'PROV-TEAM-01' -Url 'https://contoso.sharepoint.com/sites/bptest12121530provteam01/'
        Add-BpLedgerEntry -Kind Group -CaseId 'PROV-TEAM-01' -Id 'AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA'
        Add-BpLedgerEntry -Kind Site -CaseId 'PROV-SITE-01' -Url 'https://contoso.sharepoint.com/sites/bptest12121530provsite01'
        Add-BpLedgerEntry -Kind ListItem -CaseId 'PROV-SYNC-01' -Id '77' -List 'Teams Templates'
        Add-BpLedgerEntry -Kind Page -CaseId 'MAN-WP-01' -Url 'BPTEST-12121530.aspx'

        $result = Invoke-BpTestCleanup -SkipDiscovery -ReadAnswer { 'Ja' } 6>$null
        $result.Approved | Should -BeFalse
        $global:BpFake.Calls.Count | Should -Be 0

        $result = Invoke-BpTestCleanup -SkipDiscovery -ReadAnswer { 'ja' } 6>$null
        $result.Approved | Should -BeTrue
        @($global:BpFake.Calls) | Should -Be @(
            'Graph Delete v1.0/groups/aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
            'Remove-PnPTenantSite https://contoso.sharepoint.com/sites/bptest12121530provsite01 skip=False'
            'Remove-PnPListItem Teams Templates #77 recycle=True'
            'Remove-PnPPage BPTEST-12121530.aspx recycle=True'
        )
        $result.Failed.Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $run.Folder 'cleanup.log') | Should -BeTrue
    }

    It 'STAT-KIT-06: rapporten har én rad per test og tåler loddrett strek og linjeskift' {
        $catalog = @{ Cases = @(
                @{ Id = 'STAT-F09-01'; Level = 'Static'; Title = 'Mal'; Expected = 'STS#3'; Guards = @('F9', '#99') }
                @{ Id = 'PROV-TEAM-01'; Level = 'Provisioning'; Title = 'Team'; Expected = 'Space Created'; Guards = @('#85') }
                @{ Id = 'PROV-HUB-01'; Level = 'Provisioning'; Title = 'Hub'; Expected = 'Koblet'; Guards = @('#86') }
                @{ Id = 'MAN-WP-01'; Level = 'Manual'; Title = 'Webdel'; Expected = 'Ser riktig ut'; Guards = @('#86'); Planned = $true }
            )
        }
        $at = [datetime]::new(2026, 12, 12, 15, 30, 0)
        $tests = @(
            [pscustomobject]@{ ExpandedName = 'STAT-F09-01: mal'; Result = 'Passed'; ExecutedAt = $at }
            [pscustomobject]@{ ExpandedName = 'PROV-TEAM-01: team'; Result = 'Failed'; ExecutedAt = $at; ErrorRecord = @([System.Management.Automation.ErrorRecord]::new([Exception]::new("Expected 'Space Created'`nbut got 'Space Creation Failed'"), 'x', 'NotSpecified', $null)) }
            [pscustomobject]@{ ExpandedName = 'PROV-HUB-01: hub'; Result = 'Skipped'; ExecutedAt = $at }
            [pscustomobject]@{ ExpandedName = 'PROV-HUB-01: hub'; Result = 'NotRun'; ExecutedAt = $at }
        )
        $facts = [ordered]@{ 'PROV-TEAM-01' = "Status a|b`nny linje" }
        $path = Export-BpTestReport -Tests $tests -Catalog $catalog -Facts $facts -Path (Join-Path $TestDrive 'resultater.md') -RunId '12121530'
        $lines = Get-Content -LiteralPath $path -Encoding utf8

        $lines[0] | Should -Be '# Resultater: integrasjonstester 12121530'
        $lines | Should -Contain '1 OK, 1 FEIL, 1 IKKE TESTET.'
        $lines | Should -Contain '| Tid | Sak | PR | Forventet | Faktisk | Status |'
        $lines | Should -Contain '| 12.12 15:30 | STAT-F09-01 Mal | F9 #99 | STS#3 | Som forventet | OK |'
        $lines | Should -Contain "| 12.12 15:30 | PROV-TEAM-01 Team | #85 | Space Created | Status a\|b ny linje. Feil: Expected 'Space Created' | FEIL |"
        $lines | Should -Contain '| 12.12 15:30 | PROV-HUB-01 Hub | #86 | Koblet |  | IKKE TESTET |'
        $lines | Should -Contain '## Ikke automatisert ennå'
        $lines | Should -Contain '| MAN-WP-01 Webdel | Manual | #86 | Ser riktig ut |'
        # Every table row has exactly the columns of its header
        foreach ($row in $lines | Where-Object { $_ -like '| 12.12*' }) { ([regex]::Matches($row, '(?<!\\)\|')).Count | Should -Be 7 -Because $row }
    }

    It 'STAT-KIT-07: sammenligningen skiller det kjøringen etterlot fra synkroniseringen' {
        $before = @{
            Settings = @{ ApproverEmail = 'a@contoso.com'; EnableAutoApproval = 'false' }
            Lists    = @{ 'Teams Templates' = 3; 'Provisioning Types' = 6 }
            Columns  = @{ 'Teams Templates' = @('AdminCenterTemplate', 'PrefixText', 'TemplateId') }
            Rows     = @{ 'Teams Templates' = @{
                    '1' = @{ Title = 'Klon'; AdminCenterTemplate = 'False'; TemplateId = 'clone' }
                    '2' = @{ Title = 'Arrangement'; AdminCenterTemplate = 'True'; PrefixText = 'ARR-'; TemplateId = 'event' }
                    '3' = @{ Title = 'Prosjekt'; AdminCenterTemplate = 'True'; TemplateId = 'project'; Description = 'gammel' }
                }
            }
            Pages    = @('Bestillingsportalen.aspx', 'Home.aspx')
        }
        $after = @{
            Settings = @{ ApproverEmail = 'a@contoso.com'; EnableAutoApproval = 'true' }
            Lists    = @{ 'Teams Templates' = 4; 'Provisioning Types' = 6 }
            Columns  = @{ 'Teams Templates' = @('AdminCenterTemplate', 'PrefixText', 'TemplateId') }
            Rows     = @{ 'Teams Templates' = @{
                    '2' = @{ Title = 'Arrangement'; AdminCenterTemplate = 'True'; PrefixText = ''; TemplateId = 'event' }
                    '3' = @{ Title = 'Prosjekt'; AdminCenterTemplate = 'True'; TemplateId = 'project'; Description = 'ny' }
                    '4' = @{ Title = 'Ny fra Teams'; AdminCenterTemplate = 'True'; TemplateId = 'new' }
                    '5' = @{ Title = 'BPTEST-12121530 PROV-SYNC-01'; AdminCenterTemplate = 'False'; TemplateId = 'x' }
                }
            }
            Pages    = @('Bestillingsportalen.aspx', 'Home.aspx', 'BPTEST.aspx')
        }
        $diff = Compare-BpSnapshot -Before $before -After $after -IgnoreRows @('Teams Templates|5') -IgnorePages @('BPTEST.aspx')
        $text = @($diff | ForEach-Object { "$($_.Severity) $($_.What): $($_.Detail)" })
        $text | Should -Contain "FEIL Innstilling EnableAutoApproval: 'false' -> 'true'"
        $text | Should -Contain 'FEIL Teams Templates #1 Klon: borte'
        $text | Should -Contain "FEIL Teams Templates #2 Arrangement: PrefixText 'ARR-' -> ''"
        $text | Should -Contain "INFO Teams Templates #3 Prosjekt: Description 'gammel' -> 'ny'"
        $text | Should -Contain 'INFO Teams Templates #4 Ny fra Teams: ny'
        $text.Count | Should -Be 5 -Because ($text -join "`n")
    }

    It 'STAT-KIT-11: en dato i et øyeblikksbilde er lik etter lagring' {
        $snapshot = @{
            Settings = @{ InstalledDate = '2026-12-12T20:54:44.4832010+01:00' }
            Lists    = @{}; Columns = @{}; Rows = @{}; Pages = @()
        }
        $path = Join-Path ([IO.Path]::GetTempPath()) "bptest-snapshot-$([guid]::NewGuid()).json"
        try {
            Save-BpSnapshot -Snapshot $snapshot -Path $path
            $before = Read-BpSnapshot -Path $path
            "$($before.Settings.InstalledDate)" | Should -Be '2026-12-12T20:54:44.4832010+01:00'
            Compare-BpSnapshot -Before $before -After (Read-BpSnapshot -Path $path) | Should -BeNullOrEmpty
        }
        finally { Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue }
    }

    It 'STAT-KIT-08: sjekklisten fra Test-Installation leses' {
        $lines = @(
            '################## POST-INSTALLATION CHECKLIST ###################'
            '  [OK     ] Lists - 8 of 8'
            '  [MISSING] Classification - Åpen is not in ClassificationList'
            '            Fix: Add the class in Entra ID'
            '  [WARNING] Front page - The view the list uses is gone'
            '  [UNKNOWN] Logic App runs'
            '  [SKIPPED] Manual: test order - End to end - the only test that covers it all'
            ''
            '  1 missing, 2 warning(s), 1 ok, 1 skipped'
        )
        $parsed = ConvertFrom-BpChecklist -Lines $lines
        $parsed.Items.Count | Should -Be 5
        $parsed.Items[1].Status | Should -Be 'MISSING'
        $parsed.Items[1].Name | Should -Be 'Classification'
        $parsed.Items[1].Detail | Should -Be 'Åpen is not in ClassificationList'
        $parsed.Items[3].Name | Should -Be 'Logic App runs'
        $parsed.Items[3].Detail | Should -Be ''
        $parsed.Items[4].Name | Should -Be 'Manual: test order'
        $parsed.Summary.Missing | Should -Be 1
        $parsed.Summary.Warnings | Should -Be 2
        $parsed.Summary.Ok | Should -Be 1
        $parsed.Summary.Skipped | Should -Be 1
        (ConvertFrom-BpChecklist -Lines @('ingen sjekkliste')).Summary | Should -BeNullOrEmpty
    }

    It 'STAT-KIT-09: funksjoner og variabler hentes ut av et skript uten å kjøre det' {
        $script = Join-Path $TestDrive 'skript.ps1'
        @'
param([string]$Mandatory = $(throw 'skal ikke kjøres'))
$script:pauses = @(1, 2)
function Get-Double([int]$X) { $X * 2 }
function Get-Pauses { $script:pauses }
throw 'skal ikke kjøres'
'@ | Set-Content -LiteralPath $script -Encoding utf8
        $text = Get-BpScriptText -Path $script -Function 'Get-Double', 'Get-Pauses' -Variable 'pauses'
        $text | Should -Not -Match 'throw'
        . ([scriptblock]::Create($text))
        Get-Double 21 | Should -Be 42
        Get-Pauses | Should -Be @(1, 2)
        { Get-BpScriptText -Path $script -Function 'Get-Triple' } | Should -Throw -ExpectedMessage '*Get-Triple*'
        { Get-BpScriptText -Path $script -Variable 'finnesIkke' } | Should -Throw -ExpectedMessage '*finnesIkke*'
    }

    It 'STAT-KIT-10: lister fra testverktøyet pakkes ikke inn en gang til' {
        # Functions in the module that return a list as one array: return , $list
        $isFunction = { param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] }
        $isCommaReturn = { param($a) $a -is [System.Management.Automation.Language.ReturnStatementAst] -and "$($a.Pipeline.Extent.Text)" -match '^\s*,' }
        $kitAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'BP.TestKit.psm1'), [ref]$null, [ref]$null)
        $listFunctions = @($kitAst.FindAll($isFunction, $true) | Where-Object { $_.Body.Find($isCommaReturn, $true) } | ForEach-Object Name)
        $listFunctions | Should -Contain 'Get-BpGroupsByAlias'
        $listFunctions | Should -Contain 'Restore-BpChanges'

        # @(Get-BpGroupsByAlias ...) and Get-BpGroupsByAlias ... | Where-Object get one item: the whole
        # list. Then .Count is always 1. Piping straight into Should is fine.
        $isPipeline = { param($a) $a -is [System.Management.Automation.Language.PipelineAst] }
        $found = foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File -Include '*.ps1', '*.psm1') {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($p in $ast.FindAll($isPipeline, $true)) {
                $first = $p.PipelineElements[0]
                if ($first -isnot [System.Management.Automation.Language.CommandAst] -or $first.GetCommandName() -notin $listFunctions) { continue }
                $wrapped = $p.Parent.Parent -is [System.Management.Automation.Language.ArrayExpressionAst] -and $p.Parent.Statements.Count -eq 1
                $piped = @($p.PipelineElements | Select-Object -Skip 1 | Where-Object { $_ -isnot [System.Management.Automation.Language.CommandAst] -or $_.GetCommandName() -ne 'Should' }).Count -gt 0
                if ($wrapped -or $piped) { "$($file.Name):$($p.Extent.StartLineNumber): $($p.Extent.Text)" }
            }
        }
        $found | Should -BeNullOrEmpty
    }

    It 'STAT-KIT-12: gjestetestene avviser oppsett, gjester og områder de ikke skal røre' {
        $good = @{ Owner1 = 'eier1@contoso.com'; Owner2 = 'eier2@contoso.com'; GuestAddressPattern = 'navn-{0}@example.com'; ExistingGuestAddress = 'fast@example.com' }
        Test-BpGuestConfig -Config $good | Should -BeNullOrEmpty
        $cases = @(
            @{ Change = @{ Owner1 = '' }; Expect = 'Owner1 mangler' }
            @{ Change = @{ Owner2 = 'eier1@contoso.com' }; Expect = 'Owner1 og Owner2*' }
            @{ Change = @{ GuestAddressPattern = 'navn@example.com' }; Expect = 'GuestAddressPattern*' }
            @{ Change = @{ GuestAddressPattern = 'navn@{0}.example.com' }; Expect = 'GuestAddressPattern*' }
            @{ Change = @{ GuestAddressPattern = 'navn+{0}@example.com' }; Expect = 'GuestAddressPattern*+*' }
            @{ Change = @{ ExistingGuestAddress = 'eier1@contoso.com' }; Expect = 'ExistingGuestAddress*' }
        )
        foreach ($case in $cases) {
            $c = $good.Clone()
            foreach ($k in $case.Change.Keys) { $c[$k] = $case.Change[$k] }
            @(Test-BpGuestConfig -Config $c | Where-Object { $_ -like $case.Expect }).Count | Should -Be 1 -Because "$($case.Change | ConvertTo-Json -Compress) skal gi '$($case.Expect)'"
        }

        $run = New-FakeRun
        foreach ($k in $good.Keys) { $run.Config[$k] = $good[$k] }
        Get-BpGuestAddress 'inv' | Should -Be 'navn-bp12121530inv@example.com'
        Get-BpRefusedAddress 'inv' | Should -Be 'bptest-bp12121530inv@contoso.com' -Because 'Entra ID avviser adresser i tenantens eget domene'
        foreach ($ok in 'navn-bp12121530inv@example.com', 'fast@example.com') { { Assert-BpTestGuest $ok } | Should -Not -Throw }
        foreach ($bad in 'navn@example.com', 'navn-bp12121529inv@example.com', 'annen-bp12121530inv@example.com', "$(Get-BpGuestAddress 'inv').contoso.com", '') {
            { Assert-BpTestGuest $bad } | Should -Throw -Because "'$bad' er ikke en testgjest"
        }
        $run.Config.ExistingGuestAddress = ''
        { Assert-BpTestGuest '' } | Should -Throw

        { New-BpRemoval -Owner 1 -Guest 'navn@example.com' -GuestUserId 'x' -Site A } | Should -Throw -ExpectedMessage '*ikke en testgjest*'
        { New-BpRemoval -Owner 1 -Guest 'navn-bp12121530inv@example.com' -GuestUserId 'x' -Site A } | Should -Throw -ExpectedMessage '*ikke laget av denne kjøringen*'
        { Set-BpRequestFailed -Id 5 } | Should -Throw -ExpectedMessage '*ikke laget av denne kjøringen*'
        $global:BpFake.Calls.Count | Should -Be 0
    }

    It 'STAT-KIT-13: gjestetestene skriver bare felt som finnes i listene' {
        $repo = Split-Path -Parent (Split-Path -Parent $root)
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'BP.GuestKit.psm1'), [ref]$null, [ref]$null)
        foreach ($pair in @{ Function = 'New-BpInvitation'; List = 'Guest Requests' }, @{ Function = 'New-BpRemoval'; List = 'Guest Removals' }) {
            [xml]$list = Get-Content -LiteralPath (Join-Path $repo 'Source' 'Templates' 'Objects' 'Lists' "$($pair.List).xml") -Raw -Encoding utf8
            $fields = @($list.SelectNodes("//*[local-name()='Field']") | ForEach-Object { $_.GetAttribute('Name') }) + 'Title'
            $function = $ast.Find({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $pair.Function }, $true)
            $table = $function.Body.EndBlock.Find({ param($a) $a -is [System.Management.Automation.Language.HashtableAst] }, $true)
            $written = @($table.KeyValuePairs | ForEach-Object { "$($_.Item1.Extent.Text)" -replace '^RequestedById$', 'RequestedBy' })
            $written.Count | Should -BeGreaterThan 4
            @($written | Where-Object { $_ -notin $fields }) | Should -BeNullOrEmpty -Because "$($pair.List) skal ha feltene"
        }
    }

    It 'STAT-KIT-14: opprydningen sletter bare gjester fra kjøringen' {
        $null = New-FakeRun
        $mine = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
        $other = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
        $member = 'dddddddd-dddd-dddd-dddd-dddddddddddd'
        foreach ($id in $mine, $mine, $other, $member) { Add-BpLedgerEntry -Kind User -Id $id -Title $id }
        $global:BpFake.Users = @{
            $mine   = @{ userType = 'Guest'; mail = 'navn+bp12121530inv@example.com' }
            $other  = @{ userType = 'Guest'; mail = 'navn@example.com' }
            $member = @{ userType = 'Member'; mail = 'navn+bp12121530inv@example.com' }
        }
        Mock -ModuleName BP.TestKit Invoke-BpEntraGraph {
            $id = ($Path -split '[/?]')[1]
            if ($Method -eq 'Delete') { $global:BpFake.Calls.Add("Delete $id") } else { [pscustomobject]$global:BpFake.Users[$id] }
        }
        $result = Invoke-BpTestCleanup -SkipDiscovery -ReadAnswer { 'ja' } 6>$null
        @($global:BpFake.Calls) | Should -Be @("Delete $mine")
        $result.Failed.Count | Should -Be 2
    }

    It 'STAT-KIT-15: en ødelagt Logic App settes tilbake slik den var' {
        $run = New-FakeRun
        $global:BpFake.Workflow = '{"id":"/x","location":"norwayeast","tags":{"a":"b"},"properties":{"provisioningState":"Succeeded","state":"Enabled","parameters":{"$connections":{"value":{}}},"definition":{"actions":{"Try":{"type":"Scope","actions":{"Get_guest_groups":{"type":"Http","inputs":{"uri":"https://graph.microsoft.com/v1.0/æøå","method":"GET"}}}}}}}}'
        $global:BpFake.Puts = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName BP.TestKit Get-BpWorkflowPath { 'wf' }
        Mock -ModuleName BP.TestKit Invoke-BpArm { if ($Method -eq 'Put') { $global:BpFake.Puts.Add($Body) } else { $global:BpFake.Workflow } }

        { Set-BpWorkflowInput -Name 'ProcessGuestRemoval' -Action 'Finnes_ikke' -Property uri -Value 'x' } | Should -Throw -ExpectedMessage '*ingen handling*'
        @(Read-BpChanges -Path $run.ChangesPath).Count | Should -Be 0
        Set-BpWorkflowInput -Name 'ProcessGuestRemoval' -Action 'Get_guest_groups' -Property uri -Value 'https://graph.microsoft.com/v1.0/feil'
        $null = Restore-BpChanges

        $global:BpFake.Puts.Count | Should -Be 2
        $broken, $restored = $global:BpFake.Puts | ForEach-Object { $_ | ConvertFrom-Json -Depth 100 }
        $broken.properties.definition.actions.Try.actions.Get_guest_groups.inputs.uri | Should -Be 'https://graph.microsoft.com/v1.0/feil'
        $original = $global:BpFake.Workflow | ConvertFrom-Json -Depth 100
        foreach ($k in 'definition', 'parameters', 'state') {
            # The order of the keys does not matter
            ($restored.properties.$k | ConvertTo-Json -Depth 100 | ConvertFrom-Json -AsHashtable | ConvertTo-Json -Depth 100).Length | Should -Be ($original.properties.$k | ConvertTo-Json -Depth 100 | ConvertFrom-Json -AsHashtable | ConvertTo-Json -Depth 100).Length
        }
        $restored.properties.definition.actions.Try.actions.Get_guest_groups.inputs.uri | Should -Be 'https://graph.microsoft.com/v1.0/æøå'
        $restored.location | Should -Be 'norwayeast'
        $restored.properties.PSObject.Properties.Name | Should -Not -Contain 'provisioningState'
    }

    It 'STAT-KIT-16: et POST-kall uten innhold sender et tomt objekt' {
        # Without a body PnP.PowerShell 3.5 sends an empty one, and SharePoint answers
        # InvalidClientQueryException
        $null = New-FakeRun
        $global:BpFake.Rest = [System.Collections.Generic.List[object]]::new()
        function global:Invoke-PnPSPRestMethod { param($Url, $Method, $Content, $ContentType, $Connection) $global:BpFake.Rest.Add([pscustomobject]@{ Method = $Method; Content = $Content; ContentType = $ContentType }) }
        try {
            InModuleScope BP.GuestKit {
                $script:Sites['Kit16'] = [pscustomobject]@{ Name = 'Kit16'; Url = 'https://contoso.sharepoint.com/sites/kit16' }
                try {
                    Add-BpSiteRole -Site Kit16 -PrincipalId 12 -Role Read
                    $null = Invoke-BpSiteRest -Site Kit16 -Path '/_api/web/sitegroups' -Method Post -Body @{ Title = 'x' }
                    $null = Invoke-BpSiteRest -Site Kit16 -Path '/_api/web'
                }
                finally { $script:Sites.Remove('Kit16') }
            }
        }
        finally { Remove-Item -LiteralPath 'Function:\Invoke-PnPSPRestMethod' }

        $role, $group, $read = $global:BpFake.Rest
        $role.Method | Should -Be 'Post'
        $role.Content -is [hashtable] | Should -BeTrue
        $role.Content.Count | Should -Be 0
        $role.ContentType | Should -Be 'application/json;odata=nometadata'
        $group.Content.Title | Should -Be 'x'
        $read.Content | Should -BeNullOrEmpty
    }

    It 'STAT-KIT-17: rapporten får med feil i oppsettet til testene' {
        $record = { param($m) [System.Management.Automation.ErrorRecord]::new([Exception]::new($m), 'x', 'NotSpecified', $null) }
        $result = [pscustomobject]@{
            FailedBlocks     = @([pscustomobject]@{ ExpandedPath = 'Gjester'; ErrorRecord = @((& $record "Område A`nlinje to")) }, [pscustomobject]@{ ExpandedPath = 'Uten feil'; ErrorRecord = @() })
            FailedContainers = @([pscustomobject]@{ ErrorRecord = @((& $record 'Filen kan ikke leses')) })
        }
        Get-BpSetupErrors -Result $result | Should -Be @('**Oppsettet feilet i «Gjester»:** Område A linje to', '**Testfilen feilet:** Filen kan ikke leses')
    }

    It 'STAT-KIT-18: et nytt listeelement gir ID-en sin, også når svaret har både Id og ID' {
        # Invoke-RestMethod gives such an answer back as text, and the id was lost
        $run = New-FakeRun
        Mock -ModuleName BP.GuestKit Invoke-RestMethod { '{"Id":50,"Title":"x","ID":50}' }
        $item = InModuleScope BP.GuestKit {
            $script:Owners[9] = @{ Token = 'x'; Refresh = 'x'; Expires = (Get-Date).AddHours(1) }
            try { Invoke-BpOwnerRest -Owner 9 -Path '/_api/web/lists/items' -Method Post -Body @{ Title = 'x' } }
            finally { $script:Owners.Remove(9) }
        }
        $item.Id | Should -Be 50
        $item.Title | Should -Be 'x'
    }

    It 'STAT-KIT-19: gjenoppretting av en konto sendes som JSON' {
        # Without a body Invoke-RestMethod sends a Post as a form, and Graph answers 415
        $null = New-FakeRun
        $global:BpFake.Graph = [System.Collections.Generic.List[object]]::new()
        Mock -ModuleName BP.TestKit Get-BpAzToken { 'x' }
        Mock -ModuleName BP.TestKit Invoke-RestMethod { $global:BpFake.Graph.Add([pscustomobject]@{ Uri = "$Uri"; Method = "$Method"; Body = $Body; ContentType = $ContentType }) }
        InModuleScope BP.GuestKit { Restore-BpAccount -Id 'abc' }
        $null = Test-BpAccount -Id 'abc'

        $restore, $read = $global:BpFake.Graph
        $restore.Uri | Should -BeLike '*/directory/deletedItems/abc/restore'
        $restore.Method | Should -Be 'Post'
        $restore.ContentType | Should -Be 'application/json; charset=utf-8'
        [Text.Encoding]::UTF8.GetString($restore.Body) | Should -Be '{}'
        $read.Body | Should -BeNullOrEmpty
    }
}
