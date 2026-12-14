# ListViews.ps1 against fake PnP commands: each list ends with one standard view, at
# AllItems.aspx, and the views a site has made with other titles stay.

Describe 'ListViews.ps1' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        $source = Join-Path $root '..' '..' 'Source'
        $listViews = (Resolve-Path (Join-Path $source 'Scripts' 'ListViews.ps1')).Path

        $lv = @{}
        function Reset-Lv {
            $lv.Lists = @{}
            $lv.Calls = [System.Collections.Generic.List[string]]::new()
        }
        function Add-LvView([string]$List, [string]$Title, [string]$Url, [switch]$Default, [switch]$Hidden) {
            if (-not $lv.Lists.ContainsKey($List)) { $lv.Lists[$List] = [System.Collections.Generic.List[object]]::new() }
            $lv.Lists[$List].Add([pscustomobject]@{
                    Id = [guid]::NewGuid(); Title = $Title; DefaultView = [bool]$Default; Hidden = [bool]$Hidden; PersonalView = $false
                    ServerRelativeUrl = "/sites/bp/Lists/X/$Url"; ViewFields = @('LinkTitle'); ViewQuery = ''; RowLimit = 30
                    CustomFormatter = ''; Aggregations = ''; ViewType2 = ''; HtmlSchemaXml = '<View />'
                })
        }

        function Get-PnPWeb { [CmdletBinding()] param($Includes, $Connection) [pscustomobject]@{ Language = 1044 } }
        function Get-PnPList { [CmdletBinding()] param($Identity, $Connection) if ($lv.Lists.ContainsKey("$Identity")) { [pscustomobject]@{ Title = "$Identity" } } }
        function Get-PnPView { [CmdletBinding()] param($List, $Connection) $lv.Lists[$List.Title].ToArray() }
        function Get-PnPProperty { [CmdletBinding()] param($ClientObject, $Property, $Connection) }
        function Remove-PnPView {
            [CmdletBinding()] param($List, $Identity, [switch]$Force, $Connection)
            $view = $lv.Lists[$List.Title] | Where-Object Id -eq $Identity
            $lv.Lists[$List.Title].Remove($view) | Out-Null
            $lv.Calls.Add("Remove $($List.Title) / $($view.Title)")
        }

        function Invoke-ListViews([string]$Action, [hashtable]$Arguments = @{}) {
            @(& $listViews -Action $Action -SiteConnection 'CONN' -BackupFolder $TestDrive @Arguments 6>$null)
        }
        function Titles([string]$List) { @($lv.Lists[$List] | ForEach-Object Title) }
    }

    BeforeEach { Reset-Lv }

    It 'STAT-VIEW-01: før malen fjernes gamle standardvisninger og kopiene, andre visninger blir stående' {
        Add-LvView 'Provisioning Requests' 'Alle elementer (tilpasset)' 'AllItems1.aspx'
        Add-LvView 'Provisioning Requests' 'AllItems' 'AllItems.aspx'
        Add-LvView 'Provisioning Requests' 'Enkel visning' 'Enkel visning.aspx'
        Add-LvView 'Provisioning Requests' 'Godkjenn/avvis elementer' 'mod-view.aspx'
        Add-LvView 'Provisioning Requests' 'Alle elementer (tilpasset) 2' 'AllItems2.aspx'
        Add-LvView 'Provisioning Requests' 'Alle elementer' 'AllItems3.aspx' -Default
        Add-LvView 'Provisioning Requests' 'Alle elementer' 'hidden.aspx' -Hidden
        Add-LvView 'Hub Sites' 'All Items' 'AllItems.aspx'
        Add-LvView 'Hub Sites' 'Alle elementer' 'AllItems1.aspx' -Default

        $r = Invoke-ListViews BeforeTemplate

        Titles 'Provisioning Requests' | Should -Be @('Enkel visning', 'Godkjenn/avvis elementer', 'Alle elementer', 'Alle elementer')
        Titles 'Hub Sites' | Should -Be @('Alle elementer')
        $r.Count | Should -Be 1
        $r[0].Status | Should -Be 'OK'
        $r[0].Detail | Should -Match '^Removed 4: '
        @(Get-ChildItem -Path $TestDrive -Recurse -Filter '*.json').Count | Should -Be 4
    }

    It 'STAT-VIEW-02: -WhatIf fjerner ingenting' {
        Add-LvView 'Provisioning Requests' 'AllItems' 'AllItems.aspx'
        Add-LvView 'Provisioning Requests' 'Alle elementer' 'AllItems1.aspx' -Default

        Invoke-ListViews BeforeTemplate @{ WhatIf = $true } | Should -BeNullOrEmpty
        $lv.Calls | Should -BeNullOrEmpty
        Titles 'Provisioning Requests' | Should -Be @('AllItems', 'Alle elementer')
    }

    It 'STAT-VIEW-03: etter malen er én standardvisning på AllItems.aspx OK' {
        Add-LvView 'Provisioning Requests' 'Alle elementer' 'AllItems.aspx' -Default
        Add-LvView 'Provisioning Requests' 'Enkel visning' 'Enkel visning.aspx'
        Add-LvView 'PnP Templates' 'Alle dokumenter' 'AllItems.aspx' -Default

        $r = Invoke-ListViews AfterTemplate

        $r.Count | Should -Be 1
        $r[0].Status | Should -Be 'OK'
        $lv.Calls | Should -BeNullOrEmpty
    }

    It 'STAT-VIEW-04: etter malen gir feil adresse eller to standardvisninger WARNING' {
        Add-LvView 'Provisioning Requests' 'Alle elementer' 'AllItems1.aspx' -Default
        Add-LvView 'Provisioning Requests' 'Mine' 'AllItems.aspx'
        Add-LvView 'Hub Sites' 'Alle elementer' 'AllItems.aspx' -Default
        Add-LvView 'Hub Sites' 'AllItems' 'AllItems2.aspx'

        $r = Invoke-ListViews AfterTemplate

        $r.Count | Should -Be 2
        ($r | Where-Object Component -eq "'Provisioning Requests'").Detail | Should -Match 'not AllItems\.aspx'
        ($r | Where-Object Component -eq "'Hub Sites'").Detail | Should -Match '^2 standard views'
        @($r | ForEach-Object Status | Select-Object -Unique) | Should -Be @('WARNING')
    }

    It 'STAT-VIEW-05: hver liste i malen har én visning, standardvisningen på AllItems.aspx' {
        $folder = Join-Path $source 'Templates' 'Objects' 'Lists'
        $index = Get-Content -LiteralPath (Join-Path $folder '@.xml') -Raw -Encoding utf8
        $files = @([regex]::Matches($index, 'href="Objects/Lists/([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
        $files.Count | Should -BeGreaterThan 0
        foreach ($file in $files) {
            # The files are fragments without the namespace declaration, so they are read as text
            $text = Get-Content -LiteralPath (Join-Path $folder $file) -Raw -Encoding utf8
            $views = @([regex]::Matches($text, '<View\s[^>]*>') | ForEach-Object Value)
            $views.Count | Should -Be 1 -Because "$file skal ha én visning"
            $views[0] | Should -Match 'DefaultView="TRUE"' -Because "visningen i $file skal være standardvisningen"
            $views[0] | Should -Match 'DisplayName="\{parameter:(ListViewTitle|LibraryViewTitle)\}"' -Because "visningen i $file skal ha standardnavnet"
            $views[0] | Should -Match '\bUrl="[^"]*/AllItems\.aspx"' -Because "visningen i $file skal ligge på AllItems.aspx"
        }
    }
}
