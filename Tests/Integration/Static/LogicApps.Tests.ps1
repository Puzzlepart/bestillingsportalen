# The Logic App definitions in Source/ARMTemplates/LogicApps, read as JSON. Each test pins
# the shape of a fix, so a later change that undoes it fails here before it reaches a tenant.

Describe 'Logic Apps' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $folder = Join-Path $root '..' '..' 'Source' 'ARMTemplates' 'LogicApps'
        $actions = @{}
        foreach ($name in 'processprovisionrequest', 'getteamstemplates', 'getsitetemplates') {
            $actions[$name] = Get-BpLogicAppActions -Path (Join-Path $folder "$name.json")
        }
        function Get-Action([string]$LogicApp, [string]$Name) {
            $found = @($actions[$LogicApp] | Where-Object Name -eq $Name)
            $found.Count | Should -Be 1 -Because "$LogicApp skal ha nøyaktig ett steg som heter $Name"
            return $found[0]
        }
        function ConvertTo-Text($Value) { $Value | ConvertTo-Json -Depth 30 -Compress }
    }

    It 'STAT-F09-01: malen for gruppeområde velges ut fra SpaceTypeInternal' {
        $init = Get-Action 'processprovisionrequest' 'Initialize_WebTemplate_variable'
        $value = $init.Action.inputs.variables[0].value
        $value | Should -Match "triggerBody\(\)\?\['SpaceTypeInternal'\]"
        $value | Should -Match "'Team Site'"
        $value | Should -Match "'STS#3'"
        $value | Should -Not -Match "\['SpaceType'\]"

        # The web part writes the type's display name in SpaceType: no Logic App may compare
        # it with an internal name
        $internal = 'Team Site|Communication Site|Hub Site|Office 365 Group|Microsoft Teams Team|Project'
        $compare = "\['SpaceType'\](\?\['Value'\])?\s*,\s*'($internal)'"
        $hits = foreach ($file in Get-ChildItem -LiteralPath $folder -Filter '*.json') {
            foreach ($m in [regex]::Matches((Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8), $compare)) { "$($file.Name): $($m.Value)" }
        }
        $hits | Should -BeNullOrEmpty
    }

    It 'STAT-F10-03: feil i Provision_Group og Clone_team gir Graph-feilen i StatusReason' {
        foreach ($step in @(
                @{ Call = 'Provision_Group'; Reason = 'Failed to create the Microsoft 365 group: ' }
                @{ Call = 'Clone_team'; Reason = 'Failed to clone the team: ' })) {
            $compose = Get-Action 'processprovisionrequest' "Compose_$($step.Call)_error"
            $compose.Action.type | Should -Be 'Compose'
            @($compose.Action.runAfter[$step.Call]) | Should -Be @('Failed', 'TimedOut')
            $compose.Action.inputs | Should -Match "actions\('$($step.Call)'\)\?\['outputs'\]\?\['body'\]\?\['error'\]\?\['message'\]"
            $compose.Action.inputs | Should -Match 'ClassificationList'

            $update = Get-Action 'processprovisionrequest' "Update_status_to_Space_Creation_Failed_$($step.Call)"
            @($update.Action.runAfter.Keys) | Should -Be @("Compose_$($step.Call)_error")
            $update.Action.inputs.body.Status.Value | Should -Be 'Space Creation Failed'
            $update.Action.inputs.body.StatusReason | Should -Be "$($step.Reason)@{outputs('Compose_$($step.Call)_error')}"

            $terminate = Get-Action 'processprovisionrequest' "Terminate_$($step.Call)_failed"
            @($terminate.Action.runAfter.Keys) | Should -Be @("Update_status_to_Space_Creation_Failed_$($step.Call)")
            $terminate.Action.type | Should -Be 'Terminate'
            $terminate.Action.inputs.runStatus | Should -Be 'Failed'
        }
    }

    It 'STAT-DESC-01: beskrivelsen til Microsoft 365 er alltid 1-1024 tegn' {
        # Graph answers 400 InvalidLength for an empty description and for one over 1024 characters
        $expression = (Get-Action 'processprovisionrequest' 'Compose_space_description').Action.inputs
        function Get-Description($Text, [bool]$Naming = $false) {
            Invoke-BpLogicAppExpression $expression -Variables @{ UseNamingConventions = $Naming } -Trigger @{
                Title = 'Innkjøp'; Prefix = 'T-'; Suffix = $null; Description = $Text
            }
        }
        Get-Description 'Team for innkjøp' | Should -BeExactly 'Team for innkjøp'

        # Empty: the name of the space, with the prefix and suffix the space itself gets
        foreach ($blank in '', $null, '   ', "`r`n") { Get-Description $blank | Should -BeExactly 'Innkjøp' }
        Get-Description '' $true | Should -BeExactly 'T-Innkjøp'

        # Too long: cut to 1024 characters, with an ellipsis. Exactly 1024 is not changed.
        Get-Description ('a' * 1024) | Should -BeExactly ('a' * 1024)
        Get-Description ('a' * 1025) | Should -BeExactly (('a' * 1021) + '...')
        Get-Description ('a' * 5000) | Should -BeExactly (('a' * 1021) + '...')
    }

    It 'STAT-DESC-02: alle kall som lager gruppe, team eller fellesskap, bruker den gyldige beskrivelsen' {
        foreach ($name in 'Set_MembersRequestBody_variable', 'Set_MembersRequestBody_variable_-_no_members', 'Clone_team', 'Create_Viva_engage_community') {
            $text = (Get-Action 'processprovisionrequest' $name).Action.inputs | ConvertTo-Json -Depth 30 -EscapeHandling Default
            $text | Should -Match "outputs\('Compose_space_description'\)" -Because $name
            $text | Should -Not -Match "triggerBody\(\)\?\['Description'\]" -Because $name
        }
        # The step has run before the space is created
        $create = Get-Action 'processprovisionrequest' 'Check_space_type'
        @($create.Action.runAfter['Compose_space_description']) | Should -Be @('Succeeded')
    }

    It 'STAT-USER-01: eiere og medlemmer slås opp på påloggingsnavnet fra Claims' {
        foreach ($loop in @(
                @{ Name = 'Loop_through_Owners'; Lookup = 'Get_owner_user_profile' }
                @{ Name = 'Loop_through_Members'; Lookup = 'Get_member_user_profile' })) {
            $path = (Get-Action 'processprovisionrequest' $loop.Lookup).Action.inputs.path
            $item = [regex]::Escape("items('$($loop.Name)')")
            $claims = "coalesce\($item\?\['Claims'\], ''\)"

            # The sign-in name from a membership claim comes first. Graph finds a user by id or
            # sign-in name, not by an e-mail address that differs from it
            $path | Should -Match "^/codeless/v1\.0/users/@\{encodeURIComponent\(if\(contains\($claims, '\|membership\|'\), last\(split\($claims, '\|'\)\), "
            # E-mail only for other claims
            $path | Should -Match "coalesce\($item\?\['Email'\], last\(split\($claims, '\|'\)\)\)\)\)\}$"
            # No split() on a Claims that can be null
            $path | Should -Not -Match "split\($item\?\['Claims'\]"
        }
    }

    It 'STAT-USER-02: feil i oppslaget av eiere og medlemmer leses fra iterasjonen som feilet' {
        foreach ($loop in 'Loop_through_Owners', 'Loop_through_Members') {
            (Get-Action 'processprovisionrequest' $loop).Action.type | Should -Be 'Foreach'

            $actionsFilter = Get-Action 'processprovisionrequest' "Filter_failed_actions_$loop"
            $actionsFilter.Action.inputs.from | Should -Be "@result('$loop')"

            # result() on a Foreach gives outputs as an array with one result per iteration
            $iterations = Get-Action 'processprovisionrequest' "Filter_failed_iterations_$loop"
            $iterations.Action.type | Should -Be 'Query'
            @($iterations.Action.runAfter["Filter_failed_actions_$loop"]) | Should -Be @('Succeeded')
            $outputs = [regex]::Escape("coalesce(first(body('Filter_failed_actions_$loop'))?['outputs'], json('[]'))")
            $iterations.Action.inputs.from | Should -Match "^@if\(startsWith\(string\($outputs\), '\['\), $outputs, createArray\($outputs\)\)$"
            $iterations.Action.inputs.where | Should -Be "@equals(item()?['status'], 'Failed')"

            $compose = Get-Action 'processprovisionrequest' "Compose_error_message_$loop"
            @($compose.Action.runAfter.Keys) | Should -Be @("Filter_failed_iterations_$loop")
            $iteration = [regex]::Escape("first(body('Filter_failed_iterations_$loop'))")
            $compose.Action.inputs | Should -Match "$iteration\?\['outputs'\]\?\['body'\]\?\['error'\]\?\['message'\]"
            # The message on the entry for the action comes after the iteration's, before the codes
            $entry = [regex]::Escape("first(body('Filter_failed_actions_$loop'))")
            $compose.Action.inputs | Should -Match "$iteration\?\['code'\], $entry\?\['error'\]\?\['message'\], $entry\?\['code'\], 'no error detail available'\)"
            # Never a property of outputs on the entry for the action: it is an array
            $compose.Action.inputs | Should -Not -Match ([regex]::Escape("first(body('Filter_failed_actions_$loop'))?['outputs']?["))

            $update = Get-Action 'processprovisionrequest' "Update_status_to_Space_Creation_Failed_$loop"
            @($update.Action.runAfter.Keys) | Should -Be @("Compose_error_message_$loop")
            $update.Action.inputs.body.Status.Value | Should -Be 'Space Creation Failed'
        }
    }

    It 'STAT-F12-01: sletteløkken i GetTeamsTemplates har ingen felles variabel' {
        (Get-Content -LiteralPath (Join-Path $folder 'getteamstemplates.json') -Raw) | Should -Not -Match 'TeamsTemplateExists'
        $loop = Get-Action 'getteamstemplates' 'Loop_through_teams_templates_list_items'
        $inside = @($actions['getteamstemplates'] | Where-Object { $_.Path -like "$($loop.Path)/*" })
        @($inside | Where-Object { $_.Action.type -in 'SetVariable', 'AppendToArrayVariable', 'IncrementVariable' }) | Should -BeNullOrEmpty
        $find = Get-Action 'getteamstemplates' 'Find_teams_template_in_Graph'
        $find.Path | Should -BeLike "$($loop.Path)/*"
        $find.Action.type | Should -Be 'Query'
        $find.Action.inputs.from | Should -Match "body\('Parse_teams_templates_JSON'\)\?\['value'\]"
    }

    It 'STAT-F03-01: GetTeamsTemplates sletter bare egne rader, og bare med et helt svar fra Graph' {
        $check = Get-Action 'getteamstemplates' 'Check_if_teams_template_exists'
        $conditions = @($check.Action.expression.and | ForEach-Object { ConvertTo-Text $_.equals })
        $conditions | Should -Contain (ConvertTo-Text @("@items('Loop_through_teams_templates_list_items')?['AdminCenterTemplate']", '@true'))
        $conditions | Should -Contain (ConvertTo-Text @("@empty(body('Find_teams_template_in_Graph'))", '@true'))
        $conditions | Should -Contain (ConvertTo-Text @("@empty(body('Parse_teams_templates_JSON')?['value'])", '@false'))
        $conditions | Should -Contain (ConvertTo-Text @("@empty(body('Parse_teams_templates_JSON')?['@odata.nextLink'])", '@true'))
        $check.Action.expression.Keys | Should -Be @('and')
        $delete = Get-Action 'getteamstemplates' 'Delete_teams_template_list_item'
        $delete.Path | Should -Be "$($check.Path)/Delete_teams_template_list_item"
        @($actions['getteamstemplates'] | Where-Object { $_.Name -like 'Delete*' }).Count | Should -Be 1
    }

    It 'STAT-SYNC-01: GetSiteTemplates sletter bare rader med SiteTemplateId, én om gangen' {
        $check = Get-Action 'getsitetemplates' 'Check_if_site_template_exists'
        $text = ConvertTo-Text $check.Action.expression
        $text | Should -Match ([regex]::Escape("@empty(trim(coalesce(items('Loop_through_site_templates_list_items')?['SiteTemplateId'], '')))"))
        $text | Should -Match ([regex]::Escape("@variables('SiteTemplateExists')"))
        $delete = Get-Action 'getsitetemplates' 'Delete_site_template_list_item'
        $delete.Path | Should -Be "$($check.Path)/Delete_site_template_list_item"
        # The loop shares the variable SiteTemplateExists, so its rounds must not run at the same time
        $loop = Get-Action 'getsitetemplates' 'Loop_through_site_templates_list_items'
        $loop.Action.runtimeConfiguration.concurrency.repetitions | Should -Be 1
    }
}
