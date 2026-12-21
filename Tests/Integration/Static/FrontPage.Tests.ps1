# FrontPage.ps1 against fake PnP commands: the cases from the test round for 1.3.0, where
# the script must never touch a customer's page, and must say what to do when it stops.

Describe 'FrontPage.ps1' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        $scripts = Join-Path $root '..' '..' 'Source' 'Scripts'
        $frontPage = (Resolve-Path (Join-Path $scripts 'FrontPage.ps1')).Path
        $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $scripts 'FrontPage.psd1')
        $fpIds = $manifest.RequiredWebParts
        $fpListId = '11111111-1111-1111-1111-111111111111'
        $fpViewId = '22222222-2222-2222-2222-222222222222'

        class FpFakeText { [int]$ControlType = 4; $Section; $Column; [int]$Order }
        class FpFakeWebPart { [string]$WebPartId; [string]$PropertiesJson = '{}'; [int]$ControlType = 3; $Section; $Column; [int]$Order }
        function New-FpWebPart($Id, $Properties = '{}') { $w = [FpFakeWebPart]::new(); $w.WebPartId = $Id; $w.PropertiesJson = $Properties; $w }
        # A page with the layout of a design in FrontPage.psd1 (Layouts), as the template makes it:
        # '<section type>:<background>:<web parts>' for each section, top to bottom
        function New-FpPage($ViewId, [int]$Design = $manifest.Design) {
            $controls = [System.Collections.Generic.List[object]]::new()
            $sections = "$($manifest.Layouts[$Design])" -split '\|'
            for ($s = 0; $s -lt $sections.Count; $s++) {
                $type, $background, $parts = $sections[$s] -split ':'
                $section = [pscustomobject]@{ Order = $s + 1; Type = $type; ZoneEmphasis = [int]$background }
                $names = @($parts -split ',')
                for ($c = 0; $c -lt $names.Count; $c++) {
                    $control = switch ($names[$c]) {
                        'Text' { [FpFakeText]::new() }
                        'List' { New-FpWebPart $fpIds.List "{`"selectedListId`":`"$fpListId`",`"selectedViewId`":`"$ViewId`"}" }
                        default { New-FpWebPart $fpIds[$_] }
                    }
                    $control.Section = $section; $control.Column = [pscustomobject]@{ Order = $c + 1 }; $control.Order = 1
                    $controls.Add($control)
                }
            }
            [pscustomobject]@{ Controls = $controls.ToArray() }
        }
        function New-FpHome { [pscustomobject]@{ Controls = @() } }

        # The site as the fakes see it, and what they were asked to do
        $fp = @{}
        function Reset-Fp {
            $fp.Clear()
            $fp.Lcid = 1044
            $fp.Pages = @{ 'Home.aspx' = (New-FpHome) }
            $fp.Views = [System.Collections.Generic.List[object]]::new()
            $fp.Home = 'SitePages/Home.aspx'
            $fp.Calls = [System.Collections.Generic.List[string]]::new()
            $fp.PageThrows = 0
            $fp.TemplateOmitsOrder = $false
            $fp.TemplateThrows = $false
            $fp.PageVersion = '1.0'
            $fp.WebUrl = 'https://contoso.sharepoint.com/sites/bestillingsportalen'
            $fp.Groups = @([pscustomobject]@{ Id = 7; Title = 'Bestillingsportalen-bestillere' })
            $fp.RequestersText = $null
        }

        function Get-PnPWeb { [CmdletBinding()] param($Includes, $Connection) [pscustomobject]@{ Language = $fp.Lcid; Url = $fp.WebUrl } }
        function Get-PnPGroup { [CmdletBinding()] param($Connection) $fp.Groups }
        function Get-PnPPage {
            [CmdletBinding()] param($Identity, $Connection)
            if ($fp.PageThrows -gt 0) { $fp.PageThrows--; Write-Error 'The operation has timed out'; return }
            if ($fp.Pages.ContainsKey("$Identity")) { return $fp.Pages["$Identity"] }
            Write-Error "Page '$Identity' does not exist"
        }
        function Get-PnPListItem {
            [CmdletBinding()] param($List, $Query, $Connection, $PageSize)
            $name = [regex]::Match("$Query", "<Value Type='File'>([^<]+)</Value>").Groups[1].Value
            if ($fp.Pages.ContainsKey($name)) { [pscustomobject]@{ FieldValues = @{ FileLeafRef = $name; _UIVersionString = $fp.PageVersion } } }
        }
        function Get-PnPList { [CmdletBinding()] param($Identity, $Connection) if ("$Identity" -in 'Provisioning Requests', $fpListId) { [pscustomobject]@{ Id = $fpListId; Title = 'Provisioning Requests' } } }
        function Get-PnPView { [CmdletBinding()] param($List, $Connection, $Identity) $fp.Views.ToArray() }
        function Get-PnPProperty { [CmdletBinding()] param($ClientObject, $Property, $Connection) $ClientObject.$Property }
        function Add-PnPView {
            [CmdletBinding()] param($List, $Title, $Fields, $Query, $RowLimit, [switch]$Paged, $Connection)
            $v = [pscustomobject]@{ Id = [guid]::NewGuid(); Title = $Title; PersonalView = $false }
            $fp.Views.Add($v); $fp.Calls.Add("Add-PnPView $Title rows=$RowLimit paged=$Paged"); $v
        }
        function Invoke-PnPSiteTemplate {
            [CmdletBinding()] param($Path, $Parameters, $Connection)
            $fp.Calls.Add("Invoke view=$($Parameters.RecentViewId) title=$($Parameters.FrontPageTitle)")
            $fp.RequestersText = $Parameters.RequestersText
            if (-not $fp.Pages.ContainsKey($manifest.PageName)) {
                $p = New-FpPage $Parameters.RecentViewId
                if ($fp.TemplateOmitsOrder) { $p.Controls = @($p.Controls | Where-Object { "$($_.WebPartId)" -ne $fpIds.Order }) }
                $fp.Pages[$manifest.PageName] = $p
            }
            if ($fp.TemplateThrows) { throw 'Template error X' }
        }
        function Remove-PnPPage { [CmdletBinding()] param($Identity, [switch]$Recycle, [switch]$Force, $Connection) $fp.Calls.Add("Remove-PnPPage $Identity recycle=$Recycle"); $fp.Pages.Remove("$Identity") }
        function Get-PnPRecycleBinItem { [CmdletBinding()] param([switch]$FirstStage, $Connection) }
        function Restore-PnPRecycleBinItem { [CmdletBinding()] param($Identity, [switch]$Force, $Connection) $fp.Calls.Add("Restore-PnPRecycleBinItem $Identity") }
        function Get-PnPHomePage { [CmdletBinding()] param($Connection) $fp.Home }
        function Set-PnPHomePage { [CmdletBinding()] param($RootFolderRelativeUrl, $Connection) $fp.Calls.Add("Set-PnPHomePage $RootFolderRelativeUrl"); $fp.Home = $RootFolderRelativeUrl }

        function Invoke-FrontPage([hashtable]$Arguments = @{}) {
            $results = @(& $frontPage -SiteConnection 'CONN' @Arguments 6>$null 3>$null)
            return [pscustomobject]@{
                All   = $results
                View  = $results | Where-Object Component -eq 'view'
                Page  = $results | Where-Object Component -eq 'page'
                Front = $results | Where-Object Component -eq 'front page'
                Calls = ($fp.Calls -join ';')
            }
        }
    }

    BeforeEach { Reset-Fp }

    It 'STAT-FP-01: ny installasjon lager visning, side og forside' {
        $r = Invoke-FrontPage
        $r.Calls | Should -Match "^Add-PnPView Enkel visning rows=10 paged=True;Invoke view=[0-9a-f-]{36} title=Bestillingsportalen;Set-PnPHomePage SitePages/$([regex]::Escape($manifest.PageName))$"
        $r.All.Count | Should -Be 3
        @($r.All | Where-Object Status -ne 'OK') | Should -BeNullOrEmpty
    }

    It 'STAT-FP-02: oppgradering med endret Home.aspx gjør siden til forside' {
        $fp.Pages['Home.aspx'].Controls += [FpFakeText]::new()
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $r.Calls | Should -Match "Set-PnPHomePage SitePages/$([regex]::Escape($manifest.PageName))$"
        $r.Front.Status | Should -Be 'OK'
        $r.Front.Detail | Should -Match '^Changed from SitePages/Home\.aspx '
    }

    It 'STAT-FP-03: oppgradering bruker visningen som finnes' {
        $fp.Views.Add([pscustomobject]@{ Id = [guid]$fpViewId; Title = 'Enkel visning'; PersonalView = $false })
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $r.Calls | Should -Match "^Invoke view=$fpViewId title=Bestillingsportalen;Set-PnPHomePage"
        $fp.Views.Count | Should -Be 1
    }

    It 'STAT-FP-04: side uten bestillingswebdelen legges i papirkurven' {
        $fp.TemplateOmitsOrder = $true
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $r.Calls | Should -Match "Remove-PnPPage $([regex]::Escape($manifest.PageName)) recycle=True"
        $r.Calls | Should -Not -Match 'Set-PnPHomePage'
        $r.Page.Status | Should -Be 'WARNING'
        $r.Page.Detail | Should -Match 'Order \(0 of 1\)'
        $r.Page.Detail | Should -Match 'FrontPage\.ps1 -IsUpgrade'
        $fp.Views.Count | Should -Be 1
    }

    It 'STAT-FP-05: -WhatIf endrer ingenting' {
        $r = Invoke-FrontPage @{ IsUpgrade = $true; WhatIf = $true }
        $fp.Calls.Count | Should -Be 0
        @($r.All | Where-Object Status -eq 'INFO').Count | Should -Be 3
    }

    It 'STAT-FP-06: siden finnes, men visningen er borte' {
        $fp.Pages[$manifest.PageName] = New-FpPage ([guid]::NewGuid())
        $fp.Home = "SitePages/$($manifest.PageName)"
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $fp.Calls.Count | Should -Be 0
        $r.Page.Detail | Should -Match '^Kept'
        $r.View.Status | Should -Be 'WARNING'
        $r.View.Detail | Should -Match 'FrontPage\.ps1 -IsUpgrade'
    }

    It 'STAT-FP-07: en feil fra Get-PnPPage rører ikke kundens side' {
        $page = New-FpPage ([guid]::NewGuid())
        $page.Controls = @($page.Controls | Select-Object -SkipLast 1)
        $fp.Pages[$manifest.PageName] = $page
        $fp.PageThrows = 1
        try { $null = Invoke-FrontPage @{ IsUpgrade = $true } } catch { }
        $fp.Calls | Should -Not -Match 'Remove-PnPPage|Invoke|Set-PnPHomePage'
        $fp.Pages.ContainsKey($manifest.PageName) | Should -BeTrue
    }

    It 'STAT-FP-08: et språk uten egne tekster får de engelske' {
        $fp.Lcid = 1053
        $r = Invoke-FrontPage
        $r.Calls | Should -Match 'Add-PnPView Simple view'
        $r.Page.Detail | Should -Match "LCID 1033: FrontPage\.psd1 has none for the site's LCID 1053"
    }

    It 'STAT-FP-09: en feil fra malen gir WARNING når siden er hel' {
        $fp.TemplateThrows = $true
        $r = Invoke-FrontPage
        $r.Page.Status | Should -Be 'WARNING'
        $r.Page.Detail | Should -Match 'Template error X'
        $r.Calls | Should -Match 'Set-PnPHomePage'
    }

    It 'STAT-FP-10: en urørt side med eldre design byttes ut, med samme visning' {
        $fp.Views.Add([pscustomobject]@{ Id = [guid]$fpViewId; Title = 'Enkel visning'; PersonalView = $false })
        $fp.Pages[$manifest.PageName] = New-FpPage $fpViewId -Design ($manifest.Design - 1)
        $fp.Home = "SitePages/$($manifest.PageName)"
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $r.Calls | Should -Match "^Remove-PnPPage $([regex]::Escape($manifest.PageName)) recycle=True;Invoke view=$fpViewId "
        $r.Page.Status | Should -Be 'OK'
        $r.Page.Detail | Should -Match "^Replaced .*design $($manifest.Design)"
        $fp.Views.Count | Should -Be 1
    }

    It 'STAT-FP-11: en endret side med eldre design beholdes, med INFO om -Replace' {
        $fp.Views.Add([pscustomobject]@{ Id = [guid]$fpViewId; Title = 'Enkel visning'; PersonalView = $false })
        $fp.Pages[$manifest.PageName] = New-FpPage $fpViewId -Design ($manifest.Design - 1)
        $fp.PageVersion = '2.0'
        $fp.Home = "SitePages/$($manifest.PageName)"
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $fp.Calls.Count | Should -Be 0
        $r.Page.Detail | Should -Match '^Kept'
        ($r.All | Where-Object Component -eq 'design').Status | Should -Be 'INFO'
        ($r.All | Where-Object Component -eq 'design').Detail | Should -Match '-Replace'
    }

    It 'STAT-FP-12: teksten om hvem som kan bestille, lenker til bestillergruppen' {
        $r = Invoke-FrontPage
        $fp.RequestersText | Should -Match "<a href='https://contoso\.sharepoint\.com/sites/bestillingsportalen/_layouts/15/people\.aspx\?MembershipGroupId=7'>Bestillingsportalen-bestillere</a>"
        $fp.RequestersText | Should -Not -Match '\[group\]|["\\]'
        @($r.All | Where-Object Status -ne 'OK') | Should -BeNullOrEmpty
    }

    It 'STAT-FP-13: uten bestillergruppen lenker teksten til tillatelsene, med INFO' {
        $fp.Groups = @([pscustomobject]@{ Id = 3; Title = 'Bestillingsportalen-eiere' })
        $r = Invoke-FrontPage
        $fp.RequestersText | Should -Match "<a href='https://contoso\.sharepoint\.com/sites/bestillingsportalen/_layouts/15/user\.aspx'>Bestillingsportalen-bestillere</a>"
        ($r.All | Where-Object Component -eq 'requesters group').Status | Should -Be 'INFO'
        $r.Page.Status | Should -Be 'OK'
    }

    It 'STAT-FP-14: oppgradering med en annen side som forside gjør siden til forside' {
        $fp.Home = 'SitePages/Startside.aspx'
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $r.Calls | Should -Match "Set-PnPHomePage SitePages/$([regex]::Escape($manifest.PageName))$"
        $r.Front.Status | Should -Be 'OK'
        $r.Front.Detail | Should -Match '^Changed from SitePages/Startside\.aspx '
    }

    It 'STAT-FP-15: siden finnes fra før og blir forside uten å bli skrevet over' {
        $fp.Views.Add([pscustomobject]@{ Id = [guid]$fpViewId; Title = 'Enkel visning'; PersonalView = $false })
        $fp.Pages[$manifest.PageName] = New-FpPage $fpViewId
        $fp.PageVersion = '2.0'
        $r = Invoke-FrontPage @{ IsUpgrade = $true }
        $r.Calls | Should -Be "Set-PnPHomePage SitePages/$($manifest.PageName)"
        $r.Page.Detail | Should -Match '^Kept'
        $r.Front.Status | Should -Be 'OK'
        $r.Front.Detail | Should -Match '^Changed from SitePages/Home\.aspx '
    }

    It 'STAT-FP-16: -WhatIf på en side som finnes, sier at den blir forside' {
        $fp.Views.Add([pscustomobject]@{ Id = [guid]$fpViewId; Title = 'Enkel visning'; PersonalView = $false })
        $fp.Pages[$manifest.PageName] = New-FpPage $fpViewId
        $r = Invoke-FrontPage @{ IsUpgrade = $true; WhatIf = $true }
        $fp.Calls.Count | Should -Be 0
        $r.Front.Status | Should -Be 'INFO'
        $r.Front.Detail | Should -Match "^Would be changed from SitePages/Home\.aspx to SitePages/$([regex]::Escape($manifest.PageName))$"
    }
}
