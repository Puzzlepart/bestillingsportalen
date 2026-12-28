# Orders against the test tenant. Each Context places its orders in BeforeAll, waits for
# all of them, and checks one order per It. The orders are Approved from the start, and
# New-BpTestOrder approves each one in the list, as ProcessApprovalRequest does after an
# approval (content approval, GHSA-hqv3-3828-74v5). EnableAutoApproval is never changed, so
# other people's orders in the same installation are not approved by the run.
#
# While a Context runs, the settings it needs are set for the whole installation. They are
# saved before they are changed, and Invoke-BpIntegrationTests.ps1 puts them back when the
# run ends, also after a failure.
#
# Run through Invoke-BpIntegrationTests.ps1, which connects to the test tenant and checks
# it before these tests start.

Describe 'Bestillinger' -Tag Provisioning {
    BeforeAll {
        if (-not (Get-Module BP.TestKit)) { throw 'Kjør testene med Invoke-BpIntegrationTests.ps1.' }
        $run = Get-BpTestRun
        $config = $run.Config
        $classes = @($config.Classifications)
        $classOpen = $classes[0]
        $classOther = if ($classes.Count -gt 1) { $classes[1] } else { $classes[0] }
        $unlisted = "BPTEST-Ø$($run.RunId)"
        $teamSettings = '{"memberSettings":{"allowCreateUpdateChannels":false},"funSettings":{"allowGiphy":false}}'
        $regional = Get-BpRegionalDefaults
        # Shared between the Contexts: the group of PROV-TEAM-01, which PROV-F10-03 clones
        $shared = @{}

        function Get-Facts([pscustomobject]$Order) {
            $facts = Get-BpSpaceFacts -Id $Order.Id -CaseId $Order.CaseId
            $text = "Bestilling $($Order.Id): $($facts.Status)"
            if ($facts.Template) { $text += ", mal $($facts.Template)" }
            if ($facts.GroupName) { $text += ", gruppe '$($facts.GroupName)'" }
            if ($facts.StatusReason -and $facts.Status -ne 'Space Created') { $text += ". $($facts.StatusReason)" }
            Write-BpTestFact -CaseId $Order.CaseId -Text $text
            return $facts
        }
        function Assert-Created($Facts) { $Facts.Status | Should -Be 'Space Created' -Because "StatusReason: $($Facts.StatusReason)" }
        function Assert-FailedFast([pscustomobject]$Order, $Done) {
            $Done.Status | Should -Be 'Space Creation Failed' -Because "StatusReason: $($Done.StatusReason)"
            $Done.SeenAt | Should -Not -BeNullOrEmpty
            $minutes = [Math]::Round(($Done.SeenAt - $Order.Created).TotalMinutes, 1)
            Write-BpTestFact -CaseId $Order.CaseId -Text "feilet etter ca. $minutes min"
            $minutes | Should -BeLessThan 10 -Because 'Graph avviser klassen med en gang, så bestillingen skal ikke prøve flere kandidater'
            # Nothing is left: no group with the alias, and no site
            (Get-BpGroupsByAlias -Alias $Order.Alias).Count | Should -Be 0
            Get-PnPTenantSite -Identity $Order.SiteUrl -Connection (Get-BpConnection) -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
    }

    Context 'Standardinnstillinger' {
        BeforeAll {
            Set-BpSetting -Title 'ApplyClassificationToSpace' -Value 'false'
            Set-BpSetting -Title 'UseNamingConventions' -Value 'true'
            Set-BpSetting -Title 'DefaultTeamSettings' -Value $teamSettings
            Set-BpSetting -Title 'SiteClassifications' -Value ($classes -join ',')

            $orders = [ordered]@{}
            $orders['PROV-GROUP-01'] = New-BpTestOrder -CaseId 'PROV-GROUP-01' -SpaceTypeInternal 'Office 365 Group' -Fields @{ Classification = $classOther }
            $orders['PROV-GROUP-02'] = New-BpTestOrder -CaseId 'PROV-GROUP-02' -SpaceTypeInternal 'Office 365 Group' -Fields @{ LCID = $null; TimeZoneId = $null }
            $orders['PROV-TEAM-01'] = New-BpTestOrder -CaseId 'PROV-TEAM-01' -SpaceTypeInternal 'Microsoft Teams Team'
            $orders['PROV-TEAM-02'] = New-BpTestOrder -CaseId 'PROV-TEAM-02' -SpaceTypeInternal 'Microsoft Teams Team' -Fields @{ TeamsTemplate = $config.AdminCenterTemplateId; TeamsTemplateTitle = 'BPTEST mal'; AdminCenterTemplate = $true }
            $orders['PROV-SITE-01'] = New-BpTestOrder -CaseId 'PROV-SITE-01' -SpaceTypeInternal 'Team Site'
            if ($config.HubSiteId) {
                $orders['PROV-HUB-01'] = New-BpTestOrder -CaseId 'PROV-HUB-01' -SpaceTypeInternal 'Office 365 Group' -Fields @{ JoinHub = $true; HubSite = $config.HubSiteId; HubSiteTitle = 'BPTEST hub' }
            }
            $orders['PROV-NAME-01'] = New-BpTestOrder -CaseId 'PROV-NAME-01' -SpaceTypeInternal 'Office 365 Group' -Fields @{ Prefix = 'BPT-'; Suffix = '-SFX' }
            $orders['PROV-CHAR-01'] = New-BpTestOrder -CaseId 'PROV-CHAR-01' -SpaceTypeInternal 'Office 365 Group' -TitleSuffix 'Æøå "sitat" \ og & <tegn>' -Fields @{ Description = "Linje 1 med `"anførselstegn`" og \bakstrek`nLinje 2: æøå ÆØÅ & <b>ikke html</b>" }

            $done = @{}
            foreach ($o in (Wait-BpTestOrder -Id @($orders.Values | ForEach-Object Id) -TimeoutMinutes $config.OrderTimeoutMinutes)) { $done[$o.Id] = $o }
        }

        It 'PROV-GROUP-01: gruppe med klasse får ikke klassen når ApplyClassificationToSpace er false' {
            $f = Get-Facts $orders['PROV-GROUP-01']
            Assert-Created $f
            $f.GroupVisibility | Should -Be 'Private'
            $f.GroupClassification | Should -BeNullOrEmpty
            $f.RequestClassification | Should -Be $classOther
            $f.WebLanguage | Should -Be $regional.Lcid
            $f.TimeZoneId | Should -Be $regional.TimeZoneId
        }

        It 'PROV-GROUP-02: gruppe uten språk og tidssone får standardverdiene' {
            $f = Get-Facts $orders['PROV-GROUP-02']
            Assert-Created $f
            $f.WebLanguage | Should -Be $regional.Lcid
            $f.TimeZoneId | Should -Be $regional.TimeZoneId
        }

        It 'PROV-TEAM-01: team uten mal får DefaultTeamSettings' {
            $f = Get-Facts $orders['PROV-TEAM-01']
            Assert-Created $f
            $shared.TeamGroupId = $f.GroupId
            $f.IsTeam | Should -BeTrue
            $f.TeamMemberSettings.allowCreateUpdateChannels | Should -BeFalse
            $f.TeamFunSettings.allowGiphy | Should -BeFalse
        }

        It 'PROV-TEAM-02: team fra mal har malens kanaler og DefaultTeamSettings' {
            $f = Get-Facts $orders['PROV-TEAM-02']
            Assert-Created $f
            $f.IsTeam | Should -BeTrue
            Write-BpTestFact -CaseId 'PROV-TEAM-02' -Text "kanaler: $($f.Channels -join ', ')"
            @($f.Channels).Count | Should -BeGreaterThan 1 -Because 'malen har flere kanaler enn General'
            $f.TeamMemberSettings.allowCreateUpdateChannels | Should -BeFalse
        }

        It 'PROV-SITE-01: teamområde uten gruppe har malen STS#3' {
            $f = Get-Facts $orders['PROV-SITE-01']
            Assert-Created $f
            $f.Template | Should -Be 'STS#3'
            $f.GroupId | Should -BeNullOrEmpty
        }

        It 'PROV-HUB-01: gruppe koblet til huben' {
            if (-not $orders.Contains('PROV-HUB-01')) { Set-ItResult -Skipped -Because 'HubSiteId er ikke satt i oppsettet'; return }
            $f = Get-Facts $orders['PROV-HUB-01']
            Assert-Created $f
            $f.StatusReason | Should -Not -Match 'Cannot get site'
            $f.HubSiteId | Should -Be $config.HubSiteId
        }

        It 'PROV-HUB-02: hubens områdemal er kjørt når bestillingen er ferdig' {
            # The same order as PROV-HUB-01
            if (-not $orders.Contains('PROV-HUB-01')) { Set-ItResult -Skipped -Because 'HubSiteId er ikke satt i oppsettet'; return }
            $conn = Get-BpConnection
            $hubSite = Get-PnPHubSite -Connection $conn | Where-Object { "$($_.SiteId)" -eq $config.HubSiteId } | Select-Object -First 1
            $designId = "$($hubSite.SiteDesignId)"
            if ($designId -in '', "$([guid]::Empty)") { Set-ItResult -Skipped -Because 'huben har ingen områdemal'; return }
            $title = "$((Get-PnPSiteDesign -Connection $conn | Where-Object { "$($_.Id)" -eq $designId } | Select-Object -First 1).Title)"
            $o = $done[$orders['PROV-HUB-01'].Id]
            $o.Status | Should -Be 'Space Created' -Because "StatusReason: $($o.StatusReason)"

            $runs = @(Get-PnPSiteDesignRun -WebUrl $o.SiteUrl -Connection $conn | Where-Object { "$($_.SiteDesignId)" -eq $designId })
            $tasks = @(Get-PnPSiteDesignTask -WebUrl $o.SiteUrl -Connection $conn | Where-Object { "$($_.SiteDesignId)" -eq $designId })
            Write-BpTestFact -CaseId 'PROV-HUB-02' -Text "mal '$title': $($runs.Count) kjøring(er), $($tasks.Count) i kø"
            $runs.Count | Should -BeGreaterThan 0
            $tasks.Count | Should -Be 0

            if ($title -eq 'Prosjektområde') {
                $spaceConnection = Connect-BpSpace -Url $o.SiteUrl
                $wizards = @(foreach ($scope in 'Web', 'Site') {
                        Get-PnPCustomAction -Scope $scope -Connection $spaceConnection | Where-Object { "$($_.ClientSideComponentId)" -eq 'ce34553d-ab47-4107-8dd1-e980d953996d' }
                    })
                Write-BpTestFact -CaseId 'PROV-HUB-02' -Text "$($wizards.Count) oppsettsveiviser(e)"
                $wizards.Count | Should -Be 1
            }
        }

        It 'PROV-NAME-01: gruppenavnet har prefiks og suffiks' {
            $f = Get-Facts $orders['PROV-NAME-01']
            Assert-Created $f
            $f.GroupName | Should -BeExactly "BPT-$($orders['PROV-NAME-01'].Title)-SFX"
        }

        It 'PROV-CHAR-01: spesialtegn i tittel og beskrivelse' {
            $f = Get-Facts $orders['PROV-CHAR-01']
            Assert-Created $f
            $f.GroupName | Should -BeExactly $orders['PROV-CHAR-01'].Title
        }
    }

    Context 'Klasse på området' {
        BeforeAll {
            Set-BpSetting -Title 'ApplyClassificationToSpace' -Value 'true'
            Set-BpSetting -Title 'EnableGroupLanguageRetry' -Value 'true'
            Set-BpSetting -Title 'SiteClassifications' -Value ($classes -join ',')

            $orders = [ordered]@{}
            $orders['PROV-CLASS-01'] = New-BpTestOrder -CaseId 'PROV-CLASS-01' -SpaceTypeInternal 'Communication Site' -Fields @{ Classification = $classOther }
            $orders['PROV-CLASS-02'] = New-BpTestOrder -CaseId 'PROV-CLASS-02' -SpaceTypeInternal 'Team Site' -Fields @{ Classification = $classOpen }
            $orders['PROV-F10-01'] = New-BpTestOrder -CaseId 'PROV-F10-01' -SpaceTypeInternal 'Office 365 Group' -Fields @{ Classification = $unlisted }
            if ($shared.TeamGroupId) {
                # A team is cloned only from a row in 'Teams Templates' (GHSA-hqv3-3828-74v5),
                # so the run adds a clone row for the team of PROV-TEAM-01
                $cloneTitle = "$((Get-BpTestName -CaseId 'PROV-F10-03').Title) klone"
                $cloneRow = Add-PnPListItem -List 'Teams Templates' -Values @{ Title = $cloneTitle; TemplateId = $shared.TeamGroupId; AdminCenterTemplate = $false } -Connection (Get-BpConnection)
                Add-BpLedgerEntry -Kind ListItem -CaseId 'PROV-F10-03' -Id "$($cloneRow.Id)" -List 'Teams Templates' -Title $cloneTitle
                $orders['PROV-F10-03'] = New-BpTestOrder -CaseId 'PROV-F10-03' -SpaceTypeInternal 'Microsoft Teams Team' -Fields @{ TeamsTemplate = $shared.TeamGroupId; TeamsTemplateTitle = 'BPTEST klone'; AdminCenterTemplate = $false; Classification = $unlisted }
            }
            $done = @{}
            foreach ($o in (Wait-BpTestOrder -Id @($orders.Values | ForEach-Object Id) -TimeoutMinutes $config.OrderTimeoutMinutes)) { $done[$o.Id] = $o }
        }

        It 'PROV-CLASS-01: kommunikasjonsområde får klassen' {
            $f = Get-Facts $orders['PROV-CLASS-01']
            Assert-Created $f
            $f.SiteClassification | Should -BeExactly $classOther
        }

        It 'PROV-CLASS-02: teamområde uten gruppe får klassen med Å' {
            $f = Get-Facts $orders['PROV-CLASS-02']
            Assert-Created $f
            $f.SiteClassification | Should -BeExactly $classOpen
        }

        It 'PROV-F10-01: klasse utenfor ClassificationList feiler raskt med Graph-feilen' {
            $order = $orders['PROV-F10-01']
            $null = Get-Facts $order
            $result = $done[$order.Id]
            Assert-FailedFast $order $result
            $result.StatusReason | Should -Match 'ClassificationList'
            [regex]::Matches($result.StatusReason, [regex]::Escape($unlisted)).Count | Should -Be 1 -Because 'klassen skal stå én gang i StatusReason'
        }

        It 'PROV-F10-03: kloning med klasse utenfor ClassificationList feiler raskt' {
            if (-not $orders.Contains('PROV-F10-03')) { Set-ItResult -Skipped -Because 'PROV-TEAM-01 laget ikke noe team å klone'; return }
            $order = $orders['PROV-F10-03']
            $null = Get-Facts $order
            $result = $done[$order.Id]
            Assert-FailedFast $order $result
            $result.StatusReason | Should -Match 'Failed to clone the team'
        }
    }

    # GHSA-hqv3-3828-74v5: Status is a field the requester can edit. Only an approval in the
    # list (content approval) lets ProcessProvisionRequest create anything, and the Teams
    # template comes from 'Teams Templates', not from the order.
    Context 'Godkjenning i listen' {
        BeforeAll {
            $contentApproval = Test-BpContentApproval
            $orders = [ordered]@{}
            if ($contentApproval) {
                # Status Approved without an approval in the list, as a requester can set it
                $orders['PROV-APPR-02'] = New-BpTestOrder -CaseId 'PROV-APPR-02' -SpaceTypeInternal 'Office 365 Group' -NotApprovedInList

                # Approved in the list while it was not sent in, then changed by the requester:
                # the change sets the approval back to Pending
                $orders['PROV-APPR-03'] = New-BpTestOrder -CaseId 'PROV-APPR-03' -SpaceTypeInternal 'Office 365 Group' -Status 'Not Submitted'
                Approve-BpListItem -Id $orders['PROV-APPR-03'].Id
                $approvedBefore = Get-BpModerationStatus -Id $orders['PROV-APPR-03'].Id
                Set-PnPListItem -List 'Provisioning Requests' -Identity $orders['PROV-APPR-03'].Id -Values @{ Status = 'Approved'; Stage = 'Approved' } -Connection (Get-BpConnection) | Out-Null
                $orders['PROV-APPR-03'].Created = Get-Date
                $pendingAfterEdit = Get-BpModerationStatus -Id $orders['PROV-APPR-03'].Id

                # A Teams template that is not in 'Teams Templates'
                $orders['PROV-TMPL-01'] = New-BpTestOrder -CaseId 'PROV-TMPL-01' -SpaceTypeInternal 'Microsoft Teams Team' -Fields @{ TeamsTemplate = "bptest-ukjent-mal-$((Get-BpTestRun).RunId)"; TeamsTemplateTitle = 'BPTEST ukjent mal'; AdminCenterTemplate = $false }
            }
            $done = @{}
            if ($orders.Contains('PROV-TMPL-01')) {
                foreach ($o in (Wait-BpTestOrder -Id @($orders['PROV-TMPL-01'].Id) -TimeoutMinutes $config.OrderTimeoutMinutes)) { $done[$o.Id] = $o }
            }

            # Not provisioned: the trigger starts a run, which stops at Verify_approval
            function Assert-NotProvisioned([pscustomobject]$Order) {
                $runs = Wait-BpLogicAppRunsForItem -Name 'ProcessProvisionRequest' -ItemId $Order.Id -Since $Order.Created
                Write-BpTestFact -CaseId $Order.CaseId -Text "Kjøringer i ProcessProvisionRequest: $(($runs | ForEach-Object { "$($_.Name) $($_.Status)" }) -join ', ')"
                foreach ($r in $runs) {
                    $r.Status | Should -Be 'Cancelled' -Because "kjøringen $($r.Name) skal stoppe i Verify_approval"
                    (Get-BpLogicAppAction -Name 'ProcessProvisionRequest' -RunName $r.Name -Action 'Terminate_-_not_approved').Status | Should -Be 'Succeeded'
                }
                $now = Get-BpTestOrder -Id $Order.Id
                $now.Status | Should -Be 'Approved' -Because 'bestillingen blir stående som den er'
                Get-BpModerationStatus -Id $Order.Id | Should -Be 2 -Because 'godkjenningsstatusen i listen er Venter'
                (Get-BpGroupsByAlias -Alias $Order.Alias).Count | Should -Be 0
                Get-PnPTenantSite -Identity $Order.SiteUrl -Connection (Get-BpConnection) -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            }
        }

        AfterAll {
            # The two orders that were not provisioned would otherwise stay Approved and show
            # in Test-Installation's list of orders that are Approved but not approved in the list
            foreach ($id in @('PROV-APPR-02', 'PROV-APPR-03')) {
                if ($orders -and $orders.Contains($id)) {
                    Set-PnPListItem -List 'Provisioning Requests' -Identity $orders[$id].Id -Values @{ Status = 'Rejected'; Stage = 'Rejected'; StatusReason = "Testbestilling $id fra integrasjonstestene: skulle ikke provisjoneres." } -Connection (Get-BpConnection) | Out-Null
                }
            }
        }

        It 'PROV-APPR-02: Status Approved uten godkjenning i listen provisjoneres ikke' {
            if (-not $contentApproval) { Set-ItResult -Skipped -Because 'innholdsgodkjenning er ikke slått på for Provisioning Requests (før 1.3.0)'; return }
            Assert-NotProvisioned $orders['PROV-APPR-02']
        }

        It 'PROV-APPR-03: en endring etter godkjenning i listen opphever godkjenningen' {
            if (-not $contentApproval) { Set-ItResult -Skipped -Because 'innholdsgodkjenning er ikke slått på for Provisioning Requests (før 1.3.0)'; return }
            $approvedBefore | Should -Be 0 -Because 'testen godkjente bestillingen i listen før endringen'
            $pendingAfterEdit | Should -Be 2 -Because 'en endring setter godkjenningsstatusen tilbake til Venter'
            Assert-NotProvisioned $orders['PROV-APPR-03']
        }

        It 'PROV-TMPL-01: en Teams-mal som ikke står i Teams Templates, feiler før noe blir opprettet' {
            if (-not $contentApproval) { Set-ItResult -Skipped -Because 'innholdsgodkjenning er ikke slått på for Provisioning Requests (før 1.3.0)'; return }
            $order = $orders['PROV-TMPL-01']
            $null = Get-Facts $order
            $result = $done[$order.Id]
            Assert-FailedFast $order $result
            $result.StatusReason | Should -Match 'Teams Templates'
        }
    }

    Context 'Synkronisering' {
        BeforeAll {
            $conn = Get-BpConnection
            function Get-Rows([string]$List) {
                @(Get-PnPListItem -List $List -PageSize 500 -Connection $conn | ForEach-Object {
                        [pscustomobject]@{ Id = [int]$_.Id; Title = "$($_.FieldValues['Title'])"; TemplateId = "$($_.FieldValues['TemplateId'])"; SiteTemplateId = "$($_.FieldValues['SiteTemplateId'])"; AdminCenterTemplate = "$($_.FieldValues['AdminCenterTemplate'])" -eq 'True'; PrefixText = "$($_.FieldValues['PrefixText'])" }
                    })
            }
            function Add-Row([string]$CaseId, [string]$List, [hashtable]$Values) {
                $item = Add-PnPListItem -List $List -Values $Values -Connection $conn
                Add-BpLedgerEntry -Kind ListItem -CaseId $CaseId -Id "$($item.Id)" -List $List -Title $Values.Title
                return [int]$item.Id
            }
        }

        It 'PROV-SYNC-01: GetTeamsTemplates sletter bare egne rader som Teams ikke har, og andre kjøring sletter ingenting' {
            $name = Get-BpTestName -CaseId 'PROV-SYNC-01'
            $cloneId = Add-Row 'PROV-SYNC-01' 'Teams Templates' @{ Title = "$($name.Title) klone"; TemplateId = [guid]::NewGuid().ToString(); AdminCenterTemplate = $false }
            $goneId = Add-Row 'PROV-SYNC-01' 'Teams Templates' @{ Title = "$($name.Title) finnes ikke"; TemplateId = "com.microsoft.teams.template.$($name.Alias)"; AdminCenterTemplate = $true }
            $template = @(Get-Rows 'Teams Templates' | Where-Object { $_.TemplateId -eq $config.AdminCenterTemplateId -and $_.AdminCenterTemplate })[0]
            if ($template) { Set-BpListValue -List 'Teams Templates' -ItemId $template.Id -Values @{ PrefixText = 'BPTEST-' } }

            $before = Get-Rows 'Teams Templates'
            $first = Start-BpLogicAppRun -Name 'GetTeamsTemplates'
            $first.Status | Should -Be 'Succeeded'
            $graph = (Get-BpLogicAppAction -Name 'GetTeamsTemplates' -RunName $first.Name -Action 'Get_teams_templates').Outputs.body
            $inGraph = @($graph.value | ForEach-Object { "$($_.id)" })
            $complete = $inGraph.Count -gt 0 -and -not $graph.'@odata.nextLink'
            $expected = if ($complete) { @($before | Where-Object { $_.AdminCenterTemplate -and $_.TemplateId -notin $inGraph } | ForEach-Object Id | Sort-Object) } else { @() }
            $afterFirst = Get-Rows 'Teams Templates'
            $deleted = @($before | Where-Object { $_.Id -notin $afterFirst.Id } | ForEach-Object Id | Sort-Object)
            Write-BpTestFact -CaseId 'PROV-SYNC-01' -Text "kjøring 1 slettet $($deleted.Count) rad(er), $($expected.Count) forventet"

            $deleted | Should -Be $expected
            if ($complete) { $deleted | Should -Contain $goneId }
            $afterFirst.Id | Should -Contain $cloneId
            if ($template) { @($afterFirst | Where-Object Id -eq $template.Id)[0].PrefixText | Should -BeExactly 'BPTEST-' }

            $second = Start-BpLogicAppRun -Name 'GetTeamsTemplates'
            $second.Status | Should -Be 'Succeeded'
            $afterSecond = Get-Rows 'Teams Templates'
            @($afterFirst | Where-Object { $_.Id -notin $afterSecond.Id }) | Should -BeNullOrEmpty -Because 'andre kjøring skal ikke slette noe'
        }

        It 'PROV-SYNC-02: GetSiteTemplates beholder en rad uten SiteTemplateId' {
            $name = Get-BpTestName -CaseId 'PROV-SYNC-02'
            $rowId = Add-Row 'PROV-SYNC-02' 'Site Templates' @{ Title = "$($name.Title) PnP"; ApplyPnPTemplate = $true; PnPTemplateURL = "$($run.WebUrl)/SiteAssets/$($name.Alias).xml, $($name.Title)" }
            $result = Start-BpLogicAppRun -Name 'GetSiteTemplates'
            $result.Status | Should -Be 'Succeeded'
            (Get-Rows 'Site Templates').Id | Should -Contain $rowId
        }

        It 'PROV-SYNC-03: SyncGroupSettings rører ikke SiteClassifications når ClassificationList er tom' {
            # Recorded first, so the run puts back what SyncGroupSettings may change
            $before = Get-BpSetting -Title 'SiteClassifications'
            Set-BpSetting -Title 'SiteClassifications' -Value $before
            $classificationList = Get-BpClassificationList
            $result = Start-BpLogicAppRun -Name 'SyncGroupSettings'
            $result.Status | Should -Be 'Succeeded'
            $after = Get-BpSetting -Title 'SiteClassifications'
            Write-BpTestFact -CaseId 'PROV-SYNC-03' -Text "ClassificationList '$classificationList', SiteClassifications '$before' -> '$after'"
            $normalize = { param($Text) @("$Text" -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique) -join ',' }
            if (-not (& $normalize $classificationList)) { $after | Should -BeExactly $before }
            else { (& $normalize $after) | Should -BeExactly (& $normalize $classificationList) }
        }
    }

    Context 'Innstillinger som gjelder alle bestillinger' -Tag Disruptive {
        It 'PROV-DTS-01: ugyldig DefaultTeamSettings stopper teambestillingen før gruppen lages' {
            $result = Use-BpSettings -Values ([ordered]@{ DefaultTeamSettings = '{"memberSettings":' }) -ScriptBlock {
                $order = New-BpTestOrder -CaseId 'PROV-DTS-01' -SpaceTypeInternal 'Microsoft Teams Team'
                @{ Order = $order; Done = (Wait-BpTestOrder -Id $order.Id -TimeoutMinutes 10)[0] }
            }
            $null = Get-Facts $result.Order
            $result.Done.Status | Should -Be 'Space Creation Failed'
            $result.Done.StatusReason | Should -Match 'Invalid DefaultTeamSettings'
            (Get-BpGroupsByAlias -Alias $result.Order.Alias).Count | Should -Be 0
        }

        It 'PROV-APPR-01: godkjenning uten mottaker gir Not Submitted, ikke Rejected' {
            $result = Use-BpSettings -Values ([ordered]@{ ApproverEmail = ''; PostToTeams = 'false' }) -ScriptBlock {
                $order = New-BpTestOrder -CaseId 'PROV-APPR-01' -SpaceTypeInternal 'Office 365 Group' -Status Submitted
                @{ Order = $order; Done = (Wait-BpTestOrder -Id $order.Id -TimeoutMinutes 10 -Until 'Not Submitted', 'Rejected', 'Approved', 'Space Created', 'Space Creation Failed')[0] }
            }
            Write-BpTestFact -CaseId 'PROV-APPR-01' -Text "$($result.Done.Status): $($result.Done.Comments)"
            $result.Done.Status | Should -Be 'Not Submitted'
            $result.Done.Comments | Should -BeLike 'Godkjenningen kunne ikke sendes*'
        }

        It 'PROV-F10-02: klasse utenfor ClassificationList uten språkrunbooken' {
            $result = Use-BpSettings -Values ([ordered]@{ EnableGroupLanguageRetry = 'false'; ApplyClassificationToSpace = 'true' }) -ScriptBlock {
                $order = New-BpTestOrder -CaseId 'PROV-F10-02' -SpaceTypeInternal 'Office 365 Group' -Fields @{ Classification = $unlisted }
                @{ Order = $order; Done = (Wait-BpTestOrder -Id $order.Id -TimeoutMinutes 10)[0] }
            }
            $null = Get-Facts $result.Order
            Assert-FailedFast $result.Order $result.Done
            $result.Done.StatusReason | Should -Match 'Failed to create the Microsoft 365 group'
            $result.Done.StatusReason | Should -Match 'ClassificationList'
        }
    }

    Context 'Hele tenanten' -Tag TenantWide {
        BeforeAll {
            $original = Get-BpClassificationList
            $available = $null -ne $original
            if ($available) {
                $merged = @(@("$original" -split ',') + $classes | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique) -join ','
                Set-BpClassificationList -Value $merged
                Set-BpSetting -Title 'SiteClassifications' -Value $merged
                Set-BpSetting -Title 'ApplyClassificationToSpace' -Value 'true'
                Set-BpSetting -Title 'EnableGroupLanguageRetry' -Value 'true'
                $orders = [ordered]@{}
                $orders['PROV-TW-01'] = New-BpTestOrder -CaseId 'PROV-TW-01' -SpaceTypeInternal 'Office 365 Group' -Fields @{ Classification = $classOpen }
                $orders['PROV-TW-02'] = New-BpTestOrder -CaseId 'PROV-TW-02' -SpaceTypeInternal 'Office 365 Group' -Fields @{ Classification = $unlisted }
                $done = @{}
                foreach ($o in (Wait-BpTestOrder -Id @($orders.Values | ForEach-Object Id) -TimeoutMinutes $config.OrderTimeoutMinutes)) { $done[$o.Id] = $o }
            }
        }

        AfterAll {
            # ClassificationList applies to the whole tenant: put it back now, not at the end of the run
            if ($available) { $null = Restore-BpChanges }
        }

        It 'PROV-TW-01: klasse i ClassificationList gir gruppe med klassen' {
            if (-not $available) { Set-ItResult -Skipped -Because 'tenanten har ingen Group.Unified-innstilling i Entra ID'; return }
            $f = Get-Facts $orders['PROV-TW-01']
            Assert-Created $f
            $f.GroupClassification | Should -BeExactly $classOpen
        }

        It 'PROV-TW-02: klasse utenfor en ClassificationList med verdier feiler raskt' {
            if (-not $available) { Set-ItResult -Skipped -Because 'tenanten har ingen Group.Unified-innstilling i Entra ID'; return }
            $order = $orders['PROV-TW-02']
            $null = Get-Facts $order
            Assert-FailedFast $order $done[$order.Id]
            $done[$order.Id].StatusReason | Should -Match 'ClassificationList'
        }

        It 'PROV-TW-03: Test-Installation godtar like klasselister med æøå' {
            if (-not $available) { Set-ItResult -Skipped -Because 'tenanten har ingen Group.Unified-innstilling i Entra ID'; return }
            $ti = Invoke-BpTestInstallation -Label 'classification' -Arguments @($config.TestInstallationArguments)
            $item = @($ti.Items | Where-Object Name -eq 'SharePoint: classification')
            $item.Count | Should -Be 1 -Because "sjekklisten skal ha punktet 'SharePoint: classification' (se $($ti.LogPath))"
            Write-BpTestFact -CaseId 'PROV-TW-03' -Text "$($item[0].Status): $($item[0].Detail)"
            $item[0].Status | Should -Be 'OK'
        }
    }
}
