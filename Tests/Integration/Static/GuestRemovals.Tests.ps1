# Guest removal: only owners of a site can remove guests from it, and the result never claims
# more than the runbook has read back. RemoveGuestFromSite.ps1 runs against the fake tenant in
# Fakes/RemoveGuestFromSite.Scenarios.ps1. ProcessGuestRemoval is read as JSON, and the parts of
# deploy.ps1 and Test-Installation.ps1 for removals run against Fakes/GuestRemovalsPermissions.ps1.

Describe 'Fjerning av gjester' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $runbooks = Join-Path $root '..' '..' 'Source' 'Runbooks'
        $RunbookPath = Join-Path $runbooks 'RemoveGuestFromSite.ps1'
        $source = Join-Path $root '..' '..' 'Source'
        $deploy = Join-Path $source 'Scripts' 'deploy.ps1'
        $testInstallation = Join-Path $source 'Scripts' 'Test-Installation.ps1'
        $removalApp = Join-Path $source 'ARMTemplates' 'LogicApps' 'processguestremoval.json'
        $permissionFakes = Join-Path $PSScriptRoot 'Fakes' 'GuestRemovalsPermissions.ps1'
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

    It 'STAT-GUEST-22: RemoveGuestFromSite leser på nytt når SharePoint ikke svarer' {
        Assert-Scenarios 'STAT-GUEST-22'
    }

    It 'STAT-GUEST-24: to samtidige fjerninger av samme gjest blir begge fullført' {
        Assert-Scenarios 'STAT-GUEST-24'
    }

    It 'STAT-GUEST-10: eierkontrollen er lik i AddGuestToSite og RemoveGuestFromSite' {
        $add = Get-FunctionText 'AddGuestToSite.ps1'
        $remove = Get-FunctionText 'RemoveGuestFromSite.ps1'
        foreach ($name in 'ConvertTo-Text', 'Read-SharePoint', 'Get-EntraUserId', 'Get-AuthorObjectId', 'Test-AuthorInEntraGroup', 'Test-PrincipalIsAuthor', 'Get-SiteOwnerReason') {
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
            'Title:Text', 'GuestUserId:Text', 'GuestName:Text', 'SiteUrl:Text', 'SiteTitle:Text', 'RemovalScope:Choice',
            'SPGroupName:Text', 'Status:Choice', 'ResultMessage:Note')
        $byName = @{}
        foreach ($field in $fields) { $byName[$field.Name] = $field }
        # The columns the web part filters on. Above 5,000 items SharePoint refuses a filter without an index.
        $requestFields = @($requests.SelectNodes("//*[local-name()='Fields']/*[local-name()='Field']"))
        @($fields | Where-Object Indexed -eq 'TRUE' | ForEach-Object Name) | Should -Be @('Title', 'GuestUserId', 'SiteUrl', 'RemovalScope')
        @($requestFields | Where-Object Indexed -eq 'TRUE' | ForEach-Object Name) | Should -Be @('Title', 'SiteUrl', 'GuestId')
        foreach ($title in @($fields + $requestFields | Where-Object Name -eq 'Title')) {
            $title.ID | Should -BeExactly '{fa564e0f-0c70-4ab9-b863-0177e6ddd247}' -Because 'det er Title-kolonnen SharePoint lager selv'
        }
        @($byName.RemovalScope.CHOICES.CHOICE) | Should -BeExactly @('SPGroup', 'M365Group', 'Site', 'Account')
        @($byName.Status.CHOICES.CHOICE) | Should -BeExactly @('Pending', 'Removed', 'PartiallyRemoved', 'Failed')
        $byName.Status.Default | Should -BeExactly 'Pending'

        # The view is the log for administrators: newest first, with who asked and when
        $view = $removals.SelectSingleNode("//*[local-name()='View'][@DefaultView='TRUE']")
        @($view.ViewFields.FieldRef.Name) | Should -Contain 'Author'
        @($view.ViewFields.FieldRef.Name) | Should -Contain 'Created'
        $view.Query.OrderBy.FieldRef.Name | Should -BeExactly 'Created'
        $view.Query.OrderBy.FieldRef.Ascending | Should -BeExactly 'FALSE'

        $ids = @(@($removals, $requests) | ForEach-Object { $_.SelectNodes("//*[local-name()='Field'][@Name!='Title']") } |
                ForEach-Object { $_.ID.Trim('{', '}').ToLowerInvariant() })
        @($ids | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name) | Should -BeNullOrEmpty -Because 'felt-ID-ene skal være unike'

        [xml]$settings = Get-Content -LiteralPath (Join-Path $lists 'Provisioning Request Settings.xml') -Raw -Encoding utf8
        foreach ($name in 'EnableGuestRemoval', 'EnableGuestAccountDeletion') {
            $row = @($settings.SelectNodes("//*[local-name()='DataRow'][*[local-name()='DataValue'][@FieldName='Title']='$name']"))
            $row.Count | Should -Be 1 -Because "$name skal finnes én gang"
            $value = $row[0].SelectSingleNode("*[local-name()='DataValue'][@FieldName='Value']")
            $value.InnerText | Should -BeExactly 'false' -Because "$name skal være av som standard"
            $row[0].ParentNode.UpdateBehavior | Should -BeExactly 'Skip' -Because 'en oppgradering skal ikke slå av det administratoren har slått på'
        }
    }

    It 'STAT-GUEST-14: ProcessGuestRemoval sletter kontoen bare når en fullført runbook-jobb svarer deleteAccount' {
        $actions = Get-BpLogicAppActions -Path $removalApp
        $byName = @{}
        foreach ($a in $actions) {
            $byName.ContainsKey($a.Name) | Should -BeFalse -Because "navnet $($a.Name) skal være unikt"
            $byName[$a.Name] = $a
        }
        $text = { param($Value) $Value | ConvertTo-Json -Depth 30 -Compress }

        $workflow = (Get-Content -LiteralPath $removalApp -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable).resources[0]
        $workflow.name | Should -BeExactly 'ProcessGuestRemoval'
        $triggers = $workflow.properties.definition.triggers
        $triggers.Count | Should -Be 1
        $trigger = @($triggers.Values)[0]
        $trigger.inputs.path | Should -Match "parameters\('guestRemovalsListId'\).*/onnewitems"
        "$($trigger.conditions[0].expression)" | Should -Be "@equals(triggerBody()?['Status']?['Value'],'Pending')"
        @($actions | Where-Object { $_.Action.type -eq 'ApiConnection' -and $_.Action.inputs.method -eq 'GET' -and $_.Action.inputs.path -match '/tables/' }) |
            Should -BeNullOrEmpty -Because 'elementet leses bare av triggeren, og runbooken sammenligner det med listen'

        # The path to the deletion: completed job -> result on the last line -> deleteAccount
        $base = 'Try/Check_removal_status/Check_if_job_gave_a_result'
        $delete = $byName['Delete_guest_account']
        $delete.Path | Should -BeExactly "$base/Check_if_account_can_be_deleted/Delete_guest_account"
        (& $text $byName['Check_removal_status'].Action.expression) | Should -BeExactly '{"and":[{"equals":["@body(''Remove_Guest_From_Site'')?[''properties'']?[''status'']","Completed"]}]}'
        (& $text $byName['Check_if_job_gave_a_result'].Action.expression) | Should -BeExactly '{"and":[{"equals":["@startsWith(outputs(''Compose_last_output_line''), ''##RESULT##'')",true]}]}'
        (& $text $byName['Check_if_account_can_be_deleted'].Action.expression) | Should -BeExactly '{"and":[{"equals":["@outputs(''Parse_removal_result'')?[''deleteAccount'']",true]}]}'
        @($byName['Check_removal_status'].Action.runAfter['Remove_Guest_From_Site']) | Should -Be @('Succeeded')

        $delete.Action.inputs.method | Should -BeExactly 'DELETE'
        $delete.Action.inputs.uri | Should -BeExactly "https://graph.microsoft.com/v1.0/users/@{encodeUriComponent(outputs('Parse_removal_result')?['guestId'])}"
        @($actions | Where-Object { "$($_.Action.inputs.method)" -eq 'DELETE' }).Count | Should -Be 1

        # The marker: only the last line, and only inside the completed job. A refused job can
        # hold a forged marker in a value the requester wrote.
        $byName['Compose_last_output_line'].Action.inputs | Should -BeExactly "@trim(last(split(trim(string(body('Get_removal_output'))), decodeUriComponent('%0A'))))"
        $byName['Parse_removal_result'].Action.inputs | Should -BeExactly "@json(substring(outputs('Compose_last_output_line'), length('##RESULT##')))"
        foreach ($a in $actions) {
            $own = @{} + $a.Action
            foreach ($k in 'actions', 'else', 'description') { $own.Remove($k) }
            $ownText = & $text $own
            if ($ownText -match "##RESULT##|Get_removal_output|Compose_last_output_line|Parse_removal_result") {
                $a.Path | Should -BeLike 'Try/Check_removal_status/*'
                $a.Path | Should -Not -BeLike 'Try/Check_removal_status/else/*'
            }
            if ($ownText -match "body\('Get_removal_output'\)") { $a.Name | Should -BeExactly 'Compose_last_output_line' }
        }

        # The groups: a failed lookup is unknown groups, and does not stop the removal
        $byName['Get_guest_groups'].Action.inputs.uri | Should -BeExactly "https://graph.microsoft.com/v1.0/users/@{encodeUriComponent(coalesce(triggerBody()?['GuestUserId'], ''))}/transitiveMemberOf?`$select=id,displayName,groupTypes&`$top=999"
        "$($byName['Initialize_GuestGroupsBase64_variable'].Action.inputs.variables[0].value)" | Should -Match '"complete":false'
        $byName['Compose_guest_groups'].Action.inputs.complete | Should -Match "^@and\(.*@odata\.nextLink" -Because 'et uttrykk alene gir en ekte boolean'
        @($byName['Compose_guest_groups'].Action.runAfter['Get_guest_groups']) | Should -Be @('Succeeded')
        @($byName['Remove_Guest_From_Site'].Action.runAfter['Set_guest_groups'] | Sort-Object) | Should -Be @('Failed', 'Skipped', 'Succeeded', 'TimedOut')

        # The runbook gets each of its parameters, with what the trigger read
        $job = $byName['Remove_Guest_From_Site'].Action.inputs
        $job.queries.runbookName | Should -BeExactly 'RemoveGuestFromSite'
        $job.queries.wait | Should -BeTrue
        $passed = $job.body.properties.parameters
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($RunbookPath, [ref]$null, [ref]$null)
        @($passed.Keys | Sort-Object) | Should -Be @($ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath } | Sort-Object)
        foreach ($pair in @(@('siteUrl', "triggerBody()?['SiteUrl']"), @('guestUserId', "triggerBody()?['GuestUserId']"), @('scope', "triggerBody()?['RemovalScope']?['Value']"), @('spGroupName', "triggerBody()?['SPGroupName']"), @('requestItemId', "triggerBody()?['ID']"))) {
            $passed[$pair[0]] | Should -BeExactly "@{$($pair[1])}"
        }
        foreach ($name in 'requestsSiteUrl', 'guestRemovalsListId', 'guestRequestsListId', 'guestEntraGroup') { $passed[$name] | Should -BeExactly "[parameters('$name')]" }

        # What the site owner reads
        $deleted = $byName['Update_item_as_Account_Deleted'].Action.inputs.body
        $deleted.ResultMessage | Should -BeExactly "@{outputs('Compose_result_message')} Kontoen er slettet. En administrator kan gjenopprette den i 30 dager."
        (& $text $byName['Check_if_account_was_deleted'].Action.expression) | Should -Match '"@outputs\(''Delete_guest_account''\)\?\[''statusCode''\]",404\]'
        @($byName['Check_if_account_was_deleted'].Action.runAfter['Delete_guest_account']) | Should -Contain 'Failed'
        $byName['Update_item_as_Account_Not_Deleted'].Path | Should -BeLike '*/Check_if_account_was_deleted/else/*'
        $kept = $byName['Update_item_as_Account_Not_Deleted'].Action.inputs.body
        $kept.Status.Value | Should -BeExactly 'PartiallyRemoved'
        $kept.ResultMessage | Should -BeExactly "@{outputs('Compose_result_message')} Kontoen ble ikke slettet. Prøv igjen, eller kontakt administrator."
        $byName['Update_item_as_Runbook_Failed'].Path | Should -BeExactly 'Try/Check_removal_status/else/Update_item_as_Runbook_Failed'
        foreach ($name in 'Update_item_as_Runbook_Failed', 'Update_item_as_No_Result', 'Update_item_as_Failed') { $byName[$name].Action.inputs.body.Status.Value | Should -BeExactly 'Failed' }
        $byName['Update_item_as_Failed'].Action.inputs.body.ResultMessage | Should -BeExactly "Vi vet ikke om fjerningen ble fullført. Prøv igjen, eller kontakt administrator. @{outputs('Compose_error_message')}"
        # «Kontoen er ikke slettet.» is in remaining, and the message can go on with «, fordi …»
        $byName['Filter_remaining_not_in_message'].Action.inputs.where | Should -BeExactly "@not(or(contains(coalesce(outputs('Parse_removal_result')?['message'], ''), item()), and(equals(item(), 'Kontoen er ikke slettet.'), contains(coalesce(outputs('Parse_removal_result')?['message'], ''), 'Kontoen er ikke slettet'))))"
        Get-Content -LiteralPath $RunbookPath -Raw -Encoding utf8 | Should -Match "Add-Remaining 'Kontoen er ikke slettet\.'" -Because 'filteret ser etter akkurat den teksten'
        @($byName['Catch'].Action.runAfter['Try']) | Should -Be @('Failed', 'TimedOut')
    }

    It 'STAT-GUEST-15: deploy.ps1 og Test-Installation.ps1 har med listen, runbooken og Logic Appen for fjerning' {
        Get-Content -LiteralPath (Join-Path $source 'ARMTemplates' 'runbooks.bicep') -Raw -Encoding utf8 | Should -Match "name: 'RemoveGuestFromSite'"
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($deploy, [ref]$null, [ref]$null)
        $loops = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.ForEachStatementAst] -and $n.Condition.Extent.Text -match "'AddGuestToSite'" }, $true))
        $loops.Count | Should -Be 2
        foreach ($loop in $loops) { $loop.Condition.Extent.Text | Should -Match "'RemoveGuestFromSite'" }

        $installed = & {
            . ([scriptblock]::Create((Get-BpScriptText -Path $testInstallation -Variable 'requestSettingsListName', 'expectedLists', 'repoRunbooks', 'expectedLogicApps')))
            @{ Lists = $expectedLists; Runbooks = $repoRunbooks; LogicApps = $expectedLogicApps }
        }
        $installed.Lists | Should -Contain 'Guest Removals'
        $installed.Runbooks | Should -Contain 'RemoveGuestFromSite'
        $installed.LogicApps | Should -Contain 'ProcessGuestRemoval'

        # The id is read wherever the id of Guest Requests is
        $sets = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$global:guestRequestsListId' -and $n.Right.Extent.Text -ne '$null' }, $true))
        $sets.Count | Should -Be 3
        foreach ($set in $sets) {
            $block = @($set.Parent.Statements)
            $block[$block.IndexOf($set) + 1].Extent.Text | Should -BeExactly 'ReadGuestRemovalsListId'
        }

        # With and without the site step, and after the service account has its access
        $if = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -eq '-not $SkipSharepointSite' -and $n.Extent.Text -match 'ConfigureSharePointSite' }, $true)
        foreach ($block in $if.Clauses[0].Item2, $if.ElseClause) {
            $calls = @($block.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
            $calls | Should -Contain 'EnsureGuestRemovalsPermissions'
            $calls.IndexOf('EnsureGuestRemovalsPermissions') | Should -BeGreaterThan $calls.IndexOf('GrantServiceAccountAccess')
        }

        # Without the list, only ProcessGuestRemoval is skipped
        $run = {
            param($ListId)
            function Write-Host { }
            function RecordAzResult { }
            function RecordDeployStatus($Component, $Status, $Detail) { $script:recorded += "$Status $Component $Detail" }
            function az { $script:azCalls += , $args }
            $script:azCalls = @(); $script:recorded = @()
            $global:guestRemovalsListId = $ListId
            . ([scriptblock]::Create((Get-BpScriptText -Path $deploy -Function 'DeployLogicApps')))
            DeployLogicApps
            [pscustomobject]@{ Calls = $script:azCalls; Recorded = $script:recorded }
        }
        try {
            $with = & $run 'a-list-id'
            $without = & $run $null
        }
        finally { Remove-Variable -Name guestRemovalsListId -Scope Global -ErrorAction SilentlyContinue }
        $with.Calls.Count | Should -Be $installed.LogicApps.Count
        $with.Recorded | Should -BeNullOrEmpty
        $without.Calls.Count | Should -Be ($with.Calls.Count - 1)
        @($without.Calls | Where-Object { "$_" -match 'processguestremoval' }) | Should -BeNullOrEmpty
        $without.Recorded.Count | Should -Be 1
        $without.Recorded[0] | Should -Match '^WARNING .*ProcessGuestRemoval.*-Upgrade'

        # The template gets all its parameters, and no others: az stops on an unknown one
        $call = @($with.Calls | Where-Object { "$_" -match 'processguestremoval' })[0]
        $given = @($call | Where-Object { "$_" -match '^(\w+)=' } | ForEach-Object { ("$_" -split '=')[0] } | Sort-Object)
        $template = Get-Content -LiteralPath $removalApp -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
        $given | Should -Be @($template.parameters.Keys | Sort-Object)
        $call | Should -Contain 'guestRemovalsListId=a-list-id'
    }

    It 'STAT-GUEST-16: brukerne kan legge til fjerninger, men ikke endre dem, og en ny kjøring gir ingen mer tilgang' {
        $ensure = Get-BpScriptText -Path $deploy -Function 'EnsureGuestRemovalsPermissions'
        # Runs $Setup and then the function. With $Between: that, and the function once more
        $run = {
            param([scriptblock]$Setup = {}, [scriptblock]$Between)
            . $permissionFakes
            . ([scriptblock]::Create($ensure))
            . $Setup
            EnsureGuestRemovalsPermissions
            if ($Between) {
                . $Between
                $Site.Writes.Clear()
                EnsureGuestRemovalsPermissions
            }
            [pscustomobject]@{ Access = $Site.Access['Guest Removals']; Writes = @($Site.Writes); Status = $script:Reported.Status; Detail = $script:Reported.Detail; Level = @($Site.Roles | Where-Object Name -eq $addOnly) }
        }
        $only = 'Legg til uten å endre'

        $first = & $run
        $first.Status | Should -Be 'OK' -Because $first.Detail
        @($first.Level[0].BasePermissions.Names | Sort-Object) | Should -Be @('AddListItems', 'ViewListItems')
        $first.Access['Eiere'] | Should -Be @('Full kontroll')
        $first.Access['Medlemmer'] | Should -Be @('Rediger')
        $first.Access['Besøkende'] | Should -Be @('Lese')
        $first.Access['Alle ansatte'] | Should -Be @($only)
        # Everyone who can invite can remove, also those with access only to Guest Requests
        $first.Access['Bestillingsportalen-bestillere'] | Should -Be @('Lese', $only)
        $first.Access['kari@contoso.com'] | Should -Be @($only)
        $first.Access['Portaldrift'] | Should -Be @($only)

        $second = & $run -Between {}
        $second.Writes | Should -BeNullOrEmpty
        $second.Status | Should -Be 'OK' -Because $second.Detail

        # An administrator's tightening stays, and the run says who cannot remove guests
        $tightened = & $run -Between { $Site.Access['Guest Removals'].Remove('Alle ansatte'); $Site.Access['Guest Removals']['Bestillingsportalen-bestillere'] = @('Lese') }
        $tightened.Writes | Should -BeNullOrEmpty
        $tightened.Status | Should -Be 'WARNING'
        $tightened.Detail | Should -Match 'Alle ansatte'
        $tightened.Detail | Should -Match 'Bestillingsportalen-bestillere'

        $loosened = & $run -Between { $Site.Access['Guest Removals']['Alle ansatte'] = @('Bidra') }
        $loosened.Writes | Should -Be @("add Alle ansatte $only", 'remove Alle ansatte Bidra')

        # The account the Logic App writes with: untouched as site collection admin, and
        # otherwise with Edit, because WriteSecurity 2 stops Contribute on others' items
        $notAdmin = & $run -Setup { $Site.Admins = @(); $Site.Access.Web[$serviceAccount] = @('Bidra') }
        $notAdmin.Access['svc@contoso.com'] | Should -Be @('Bidra', 'Rediger')
        (& $run -Setup { $Site.Admins = @() } -Between {}).Writes | Should -BeNullOrEmpty
        (& $run -Setup { $script:serviceAccountDeferred = $true; $Site.Admins = @() }).Access.Contains('svc@contoso.com') | Should -BeFalse

        # Failures are warnings, and never leave a user without access
        $noAdd = & $run -Setup { $Site.FailOn = 'add Alle ansatte*' }
        $noAdd.Status | Should -Be 'WARNING'
        $noAdd.Access['Alle ansatte'] | Should -Be @('Bidra')
        $noAdd.Access['kari@contoso.com'] | Should -Be @($only)
        # A first run that broke the inheritance and then gave nobody the level is not an
        # administrator's choice: the next run gives what the first should have given
        $failedFirst = & $run -Setup { $Site.FailOn = 'add *' }
        $failedFirst.Status | Should -Be 'WARNING'
        @($failedFirst.Access.Values | ForEach-Object { $_ }) | Should -Not -Contain $only
        $repaired = & $run -Setup { $Site.FailOn = 'add *' } -Between { $Site.FailOn = '' }
        $repaired.Status | Should -Be 'OK' -Because $repaired.Detail
        foreach ($who in $first.Access.Keys) { @($repaired.Access[$who]) | Should -Be @($first.Access[$who]) -Because $who }
        # One who has the level is enough to leave the rest to the administrator
        $partly = & $run -Setup { $Site.FailOn = 'add Bestillingsportalen-bestillere*' } -Between { $Site.FailOn = '' }
        $partly.Writes | Should -BeNullOrEmpty
        $partly.Status | Should -Be 'WARNING'
        $noBreak = & $run -Setup { $Site.FailOn = 'break*' }
        $noBreak.Status | Should -Be 'WARNING'
        $noBreak.Access | Should -BeNullOrEmpty
        $wrongLevel = & $run -Setup { $Site.Roles.Add((New-FakeRole $addOnly 'None' @('AddListItems', 'EditListItems'))) }
        $wrongLevel.Status | Should -Be 'WARNING'
        $wrongLevel.Writes | Should -BeNullOrEmpty
        $noList = & $run -Setup { $Site.Lists = @('Guest Requests') }
        $noList.Status | Should -Be 'SKIPPED'
        $noList.Writes | Should -BeNullOrEmpty
    }

    It 'STAT-GUEST-17: Test-Installation.ps1 sier fra når brukerne kan endre loggen over fjernede gjester' {
        $ensure = Get-BpScriptText -Path $deploy -Function 'EnsureGuestRemovalsPermissions'
        $check = Get-BpScriptText -Path $testInstallation -Function 'CheckGuestRemovalsPermissions'
        $run = {
            param([scriptblock]$After = {})
            . $permissionFakes
            . ([scriptblock]::Create($ensure))
            . ([scriptblock]::Create($check))
            EnsureGuestRemovalsPermissions
            . $After
            $Site.Writes.Clear()
            CheckGuestRemovalsPermissions
            $Site.Writes | Should -BeNullOrEmpty
            $script:Reported
        }
        $ok = & $run
        $ok.Status | Should -Be 'OK' -Because $ok.Detail
        (& $run { $Site.Access['Guest Removals'][$serviceAccount] = @('Rediger') }).Status | Should -Be 'OK'
        foreach ($level in 'Bidra', 'Rediger', 'Full kontroll') {
            $found = & $run { $Site.Access['Guest Removals']['Bestillingsportalen-bestillere'] += $level }
            $found.Status | Should -Be 'MISSING'
            $found.Detail | Should -Match "Bestillingsportalen-bestillere.*$level"
        }
        (& $run { $Site.Access['Guest Removals']['Alle ansatte'] = @('Bidra') }).Status | Should -Be 'MISSING'
        (& $run { $Site.Access['Guest Removals'] = $null }).Status | Should -Be 'MISSING'
        (& $run { $Site.Access['Guest Removals']['Bestillingsportalen-bestillere'] = @('Lese') }).Status | Should -Be 'WARNING'
        (& $run { $Site.Lists = @('Guest Requests') }).Status | Should -Be 'SKIPPED'
    }

    It 'STAT-GUEST-18: diagnosen tar gjesten ut av gruppene for delingslenker med samme kall som runbooken' {
        foreach ($file in $RunbookPath, (Join-Path $source 'Diagnostics' 'Test-GuestRemoval.ps1')) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
            $calls = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Remove-PnPGroupMember' }, $true))
            $calls.Count | Should -BeGreaterThan 0
            foreach ($call in $calls) {
                @($call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] } | ForEach-Object ParameterName | Sort-Object) |
                    Should -Be @('Group', 'LoginName') -Because 'Remove-PnPGroupMember har ikke -Identity'
                $call.Extent.Text | Should -Match '-Group \(\[int\]' -Because 'en tekst blir lest som navnet på gruppen'
            }
        }
    }

    It 'STAT-GUEST-19: ProcessGuestRequest skriver hvem gjesten er på nytt sammen med statusen' {
        # The requester can edit their own row while the Logic App works. RemoveGuestFromSite trusts
        # GuestId and InviteRedeemUrl on a row the Logic App wrote last, so that write must set them.
        $actions = Get-BpLogicAppActions -Path (Join-Path $source 'ARMTemplates' 'LogicApps' 'processguestrequest.json')
        $writes = @($actions | Where-Object { $_.Action.type -eq 'ApiConnection' -and $_.Action.inputs.method -eq 'PATCH' })
        $invited = @($writes | Where-Object { "$($_.Action.inputs.body.Status.Value)" -eq 'Invited' })
        $invited.Count | Should -Be 1
        $body = $invited[0].Action.inputs.body
        $body.Title | Should -BeExactly "@triggerBody()?['Title']"
        $body.GuestId | Should -BeExactly "@{outputs('Set_first_guest_result')?['GuestId']}"
        $body.InviteRedeemUrl | Should -BeExactly "@{outputs('Set_first_guest_result')?['InviteRedeemUrl']}"
        # The guest can have got access before the request failed. RemoveGuestFromSite finds the
        # site by GuestId, so a failure must not leave what the requester wrote there.
        $byName = @{}
        foreach ($write in $writes) { $byName[$write.Name] = $write.Action.inputs.body }
        $byName['Update_item_as_Runbook_Failed'].GuestId | Should -BeExactly "@{outputs('Set_first_guest_result')?['GuestId']}"
        $byName['Update_item_as_Failed'].GuestId | Should -BeExactly "@{if(empty(outputs('Set_first_guest_result')?['GuestId']), triggerBody()?['GuestId'], outputs('Set_first_guest_result')?['GuestId'])}"
        # A later write that keeps Invited would vouch for whatever the row holds by then
        @($writes | Where-Object { -not $_.Action.inputs.body.Contains('Status') } | ForEach-Object Name) |
            Should -Be @('Store_guest_info') -Because 'ingen andre skriver på elementet uten å sette status'
    }
}
