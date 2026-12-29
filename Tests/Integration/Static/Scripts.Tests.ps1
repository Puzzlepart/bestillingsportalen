# Functions in Source/Scripts, taken out of the scripts and run without a tenant.

Describe 'Test-Installation.ps1' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $path = Join-Path $root '..' '..' 'Source' 'Scripts' 'Test-Installation.ps1'
        . ([scriptblock]::Create((Get-BpScriptText -Path $path -Variable 'azStrictUtf8', 'azAnsi' -Function 'ConvertAzText')))
    }

    It 'STAT-F14-01: ConvertAzText gir Åpen både fra UTF-8 og fra ANSI' {
        # InvokeAz reads the output of az as Latin-1, which keeps every byte; ConvertAzText
        # must make the text again from those bytes.
        $asRead = { param([byte[]]$Bytes) [System.Text.Encoding]::Latin1.GetString($Bytes) }
        $utf8 = [System.Text.Encoding]::UTF8.GetBytes('["Åpen","Intern","Fortrolig"]')
        ConvertAzText (& $asRead $utf8) | Should -BeExactly '["Åpen","Intern","Fortrolig"]'
        ConvertAzText 'plain ascii' | Should -BeExactly 'plain ascii'
        ConvertAzText '' | Should -BeExactly ''

        # az writes in the Windows ANSI code page when its output is piped (cp1252 on a
        # Norwegian Windows). Only a machine with that code page can check it.
        if ([System.Text.Encoding]::GetEncoding(0).CodePage -ne 1252) {
            Set-ItResult -Skipped -Because "ANSI-kodetabellen her er $([System.Text.Encoding]::GetEncoding(0).CodePage), ikke 1252: UTF-8-delen er testet"
            return
        }
        $ansi = [System.Text.Encoding]::GetEncoding(1252).GetBytes('["Åpen","Intern"]')
        ConvertAzText (& $asRead $ansi) | Should -BeExactly '["Åpen","Intern"]'
    }

    It 'STAT-TI-01: SharePoint: approval channels per type viser kanalene og finner feil oppsett' {
        . ([scriptblock]::Create((Get-BpScriptText -Path $path -Function 'ReadTypeChannels', 'CheckApprover', 'CheckTypeApprovalChannels')))
        $provisioningTypesListName = 'Provisioning Types'
        $requestSettingsListName = 'Provisioning Request Settings'
        function RequireSiteConnection($Name) { $true }
        function RecordCheck { param($Name, $Status, $Detail, $Fix) $script:tiCheck = [pscustomobject]@{ Status = $Status; Detail = $Detail; Fix = $Fix } }
        function ReadSetting($Title) { $tiSettings[$Title] }
        function Get-PnPListItem { [CmdletBinding()] param($List, $PageSize, $Connection) $tiRows | ForEach-Object { [pscustomobject]@{ FieldValues = $_ } } }
        function New-Row($Title, $Channel, $Team, $Allowed = $true) { @{ Title = $Title; TeamsChannelID = $Channel; TeamsTeamID = $Team; Allowed = $Allowed } }

        $tiSettings = @{ PostToTeams = 'true'; TeamsTeamID = 'team-0'; TeamsChannelID = 'channel-0' }
        $tiRows = @((New-Row 'Prosjekt' $null $null), (New-Row 'Team' 'channel-1' $null), (New-Row 'Viva' 'channel-2' 'team-2'))
        CheckTypeApprovalChannels
        $tiCheck.Status | Should -Be 'OK'
        $tiCheck.Detail | Should -BeLike "*Team*Viva*"
        $tiCheck.Detail | Should -Not -BeLike "*Prosjekt*"

        # A team without a channel is not used by the Logic App
        $tiRows = @((New-Row 'Team' ' ' 'team-1'))
        CheckTypeApprovalChannels
        $tiCheck.Status | Should -Be 'WARNING'
        $tiCheck.Detail | Should -BeLike '*Team*'

        # A channel needs a team, on the type or in the settings
        $tiSettings = @{ PostToTeams = 'true' }
        $tiRows = @((New-Row 'Team' 'channel-1' $null))
        CheckTypeApprovalChannels
        $tiCheck.Status | Should -Be 'WARNING'

        $tiSettings = @{ PostToTeams = 'false' }
        CheckTypeApprovalChannels
        $tiCheck.Status | Should -Be 'WARNING'
        $tiCheck.Detail | Should -BeLike '*PostToTeams*'

        $tiRows = @((New-Row 'Prosjekt' $null $null))
        CheckTypeApprovalChannels
        $tiCheck.Status | Should -Be 'OK'

        # CheckApprover: no default channel and no ApproverEmail is fine when every type that
        # can be ordered has a channel and a team of its own
        $tiSettings = @{ PostToTeams = 'true' }
        $tiRows = @((New-Row 'Team' 'channel-1' 'team-1'), (New-Row 'Hub' $null $null $false))
        CheckApprover
        $tiCheck.Status | Should -Be 'OK'
        # Only the types without one are missing an approver
        $tiRows = @((New-Row 'Team' 'channel-1' 'team-1'), (New-Row 'Prosjekt' $null $null), (New-Row 'Viva' 'channel-2' $null))
        CheckApprover
        $tiCheck.Status | Should -Be 'MISSING'
        $tiCheck.Detail | Should -BeLike '*type Prosjekt, Viva gets*'
        # No channels anywhere: as before
        $tiRows = @((New-Row 'Prosjekt' $null $null))
        CheckApprover
        $tiCheck.Status | Should -Be 'MISSING'
        $tiCheck.Detail | Should -BeLike '*every order gets*'
    }
}

Describe 'deploy.ps1' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $source = Join-Path $root '..' '..' 'Source'
        $spfx = Join-Path $source 'SharePointFramework' 'ProvisionWebParts'
        . ([scriptblock]::Create((Get-BpScriptText -Path (Join-Path $source 'Scripts' 'deploy.ps1') -Function 'PublishTeamsApp')))
    }

    It 'STAT-TEAMS-01: Teams-pakken har tenantens egen SharePoint-vert i validDomains, uten jokertegn' {
        # The Teams admin center refused the package with the SPFx default list
        # (*.sharepoint.com, akamaihd.net and more). Built here as deploy.ps1 builds it,
        # from a copy of the solution's teams/ folder and package-solution.json.
        $solution = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'ProvisionWebParts')
        Copy-Item (Join-Path $spfx 'teams') -Destination $solution.FullName -Recurse
        New-Item -ItemType Directory -Path (Join-Path $solution.FullName 'config'), (Join-Path $solution.FullName 'sharepoint' 'solution') | Out-Null
        Copy-Item (Join-Path $spfx 'config' 'package-solution.json') -Destination (Join-Path $solution.FullName 'config')

        $recorded = [System.Collections.Generic.List[object]]::new()
        function RecordDeployStatus { param($Component, $Status, $Detail) $recorded.Add([pscustomobject]@{ Status = $Status; Detail = $Detail }) }
        $SkipTeamsApp = $false
        # As when the preflight found AppCatalog.ReadWrite.All missing: the zip is built, Graph is not called
        $script:teamsAppPublishScope = $false
        $savedTenantUrl = $global:tenantUrl
        $savedUploadZip = $global:teamsAppManualUploadZip
        try {
            $global:tenantUrl = 'https://contoso.sharepoint.com'
            PublishTeamsApp -Solution $solution 6>$null
        }
        finally {
            $global:tenantUrl = $savedTenantUrl
            $global:teamsAppManualUploadZip = $savedUploadZip
        }

        # The manual upload path, not the catch that reports a failure
        @($recorded).Count | Should -Be 1
        $recorded[0].Detail | Should -BeLike 'Manual upload required*'
        $zip = Join-Path $solution.FullName 'sharepoint' 'solution' 'bestillingsportalen-teams-app.zip'
        $zip | Should -Exist
        $unpacked = Join-Path $TestDrive 'unpacked'
        Expand-Archive -Path $zip -DestinationPath $unpacked
        $manifest = Get-Content (Join-Path $unpacked 'manifest.json') -Raw | ConvertFrom-Json

        @($manifest.validDomains) | Should -Be @('contoso.sharepoint.com', 'login.microsoftonline.com')
        @($manifest.validDomains | Where-Object { $_ -match '[*{}]' }) | Should -BeNullOrEmpty
        $solutionVersion = (Get-Content (Join-Path $spfx 'config' 'package-solution.json') -Raw | ConvertFrom-Json).solution.version
        $manifest.version | Should -BeExactly ((($solutionVersion -split '\.')[0..2]) -join '.')
        # The icons the manifest names are in the zip, next to it
        Join-Path $unpacked $manifest.icons.color | Should -Exist
        Join-Path $unpacked $manifest.icons.outline | Should -Exist
    }
}
