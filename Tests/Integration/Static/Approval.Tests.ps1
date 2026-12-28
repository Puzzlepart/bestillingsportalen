# Approval (GHSA-hqv3-3828-74v5): only orders an approver has approved in the list are
# provisioned, and the Teams template comes from 'Teams Templates', not from the order. The
# Logic Apps are read as JSON, and deploy.ps1 as a syntax tree.

Describe 'Godkjenning' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $source = Join-Path $root '..' '..' 'Source'
        $folder = Join-Path $source 'ARMTemplates' 'LogicApps'
        $provision = Get-BpLogicAppActions -Path (Join-Path $folder 'processprovisionrequest.json')
        $approval = Get-BpLogicAppActions -Path (Join-Path $folder 'processapprovalrequest.json')
        $template = Get-Content -LiteralPath (Join-Path $folder 'processprovisionrequest.json') -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
        $top = @($template.resources | Where-Object { $_.type -eq 'Microsoft.Logic/workflows' })[0].properties.definition.actions

        function ConvertTo-Text($Value) { $Value | ConvertTo-Json -Depth 40 -Compress }
        # An action without the steps inside it: an If's own condition, a leaf's own inputs
        function Get-OwnText($Action) {
            $own = [ordered]@{}
            foreach ($k in $Action.Keys) { if ($k -notin 'actions', 'else', 'cases', 'default') { $own[$k] = $Action[$k] } }
            return ConvertTo-Text $own
        }
        function Get-Parent([string]$Path) { if ($Path -match '^(.*)/[^/]+$') { $Matches[1] } else { '' } }
        # Writes to an order: a PATCH on the requests list, or ValidateUpdateListItem on it
        function Test-WritesOrder($Action) {
            $text = Get-OwnText $Action
            return ($text -match 'requestsListId' -and ($text -match '"method":"(?i:patch)"' -or $text -match 'ValidateUpdateListItem'))
        }
    }

    It 'STAT-APPR-01: ProcessProvisionRequest lager ingenting før Verify_approval har sett at bestillingen er godkjent i listen' {
        # Verify_approval is the only step that starts the run: every other step waits for it
        @($top.Keys | Where-Object { -not $top[$_].runAfter -or $top[$_].runAfter.Count -eq 0 }) | Should -Be @('Verify_approval')
        foreach ($name in @($top.Keys | Where-Object { $top[$_].runAfter -and $top[$_].runAfter.Contains('Verify_approval') })) {
            @($top[$name].runAfter['Verify_approval']) | Should -Be @('Succeeded') -Because "$name skal bare kjøre når Verify_approval lyktes"
        }

        # Approved means: content approval is on, the approval status is 0, Status is Approved,
        # and the order has not changed since the trigger read it
        $check = @($provision | Where-Object Name -eq 'Check_if_the_request_is_approved')[0]
        $check.Path | Should -Be 'Verify_approval/Check_if_the_request_is_approved'
        $expr = ConvertTo-Text $check.Action.expression
        $expr | Should -Match "EnableModeration'\]"
        $expr | Should -Match "OData__ModerationStatus'\]"
        $expr | Should -Match '"Approved"'
        $expr | Should -Match "Modified'\]"
        @($check.Action.actions.Keys).Count | Should -Be 0 -Because 'en godkjent bestilling går videre uten å gjøre noe her'

        # When it is not approved, the run ends without creating anything
        $notApproved = @($provision | Where-Object { $_.Path -like 'Verify_approval/Check_if_the_request_is_approved/else/*' })
        @($notApproved | Where-Object { $_.Action.type -eq 'Terminate' }).Count | Should -BeGreaterOrEqual 2
        @($notApproved | Where-Object { $_.Action.type -notin @('If', 'Terminate') -and -not (Test-WritesOrder $_.Action) } | ForEach-Object Path) | Should -BeNullOrEmpty
    }

    It 'STAT-APPR-02: ProcessApprovalRequest godkjenner bestillingen i listen som siste skriving' {
        $approves = @($approval | Where-Object { (Get-OwnText $_.Action) -match 'ValidateUpdateListItem' -and (Get-OwnText $_.Action) -match '_ModerationStatus\\",\\"FieldValue\\":\\"0' })
        $approves.Count | Should -BeGreaterOrEqual 1
        Write-BpTestFact -CaseId 'STAT-APPR-02' -Text "Godkjenner i listen i: $(($approves | ForEach-Object Name) -join ', ')"

        # Nothing that runs after the approval writes to the order: every write sets the approval
        # status back to Pending, and ProcessProvisionRequest would never start. The check climbs
        # from the approval through the scopes around it and looks at the steps that run after it
        # at each level. A Terminate after it ends the run. When RequiresApproval is set to false
        # after it, the branch of an If on RequiresApproval = true does not run.
        $problems = foreach ($a in $approves) {
            $path = $a.Path
            $ended = $false
            $noApproval = $false
            while (-not $ended) {
                $parent = Get-Parent $path
                $name = ($path -split '/')[-1]
                $siblings = @($approval | Where-Object { (Get-Parent $_.Path) -eq $parent -and $_.Name -ne $name })
                # The siblings that run after this one, directly or through another sibling
                $after = [System.Collections.Generic.HashSet[string]]::new()
                do {
                    $added = $false
                    foreach ($s in $siblings) {
                        if ($after.Contains($s.Name) -or -not $s.Action.runAfter) { continue }
                        if ($s.Action.runAfter.Contains($name) -or @($s.Action.runAfter.Keys | Where-Object { $after.Contains($_) })) { $null = $after.Add($s.Name); $added = $true }
                    }
                } while ($added)
                $next = @($siblings | Where-Object { $after.Contains($_.Name) })
                foreach ($s in $next) {
                    if ($s.Action.type -eq 'Terminate') { $ended = $true }
                    if ($s.Action.type -eq 'SetVariable' -and $s.Action.inputs.name -eq 'RequiresApproval' -and "$($s.Action.inputs.value)" -eq '@false') { $noApproval = $true }
                }
                foreach ($s in $next) {
                    $skip = $noApproval -and $s.Action.type -eq 'If' -and (Get-OwnText $s.Action) -match "variables\('RequiresApproval'\)"
                    foreach ($w in @($approval | Where-Object { $_.Path -eq $s.Path -or $_.Path -like "$($s.Path)/*" })) {
                        if ($skip -and $w.Path -notlike "$($s.Path)/else/*") { continue }
                        if (Test-WritesOrder $w.Action) { "$($w.Path) skriver til bestillingen etter $($a.Path)" }
                    }
                }
                # Up through If and Scope; stop at the top
                if (-not $parent) { break }
                $path = $parent
                if ($path -match '/else$') { $path = Get-Parent $path }
            }
        }
        $problems | Should -BeNullOrEmpty
    }

    It 'STAT-APPR-05: Et svar på godkjenningen brukes bare mens bestillingen venter på det (F25)' {
        # The approval can be handled elsewhere while the card or email waits: an owner approves
        # or rejects it in the list, or it is sent for approval again. An answer after that must
        # not change the order.
        foreach ($way in 'teams', 'email') {
            $read = "Get_request_-_after_response_$way"
            $checkName = "Check_if_the_request_is_still_pending_-_$way"
            $check = @($approval | Where-Object Name -eq $checkName)
            $check.Count | Should -Be 1 -Because "$checkName skal finnes"
            $check = $check[0]

            # It is the only step that runs right after the order is read again
            $parent = Get-Parent $check.Path
            @($approval | Where-Object { (Get-Parent $_.Path) -eq $parent -and $_.Action.runAfter -and $_.Action.runAfter.Contains($read) } | ForEach-Object Name) | Should -Be @($checkName)

            # The answer is ignored when Status is anything but Pending Approval
            (ConvertTo-Text $check.Action.expression) | Should -Be ('{"not":{"equals":["@body(''' + $read + ''')?[''Status'']?[''Value'']","Pending Approval"]}}')

            # Then the run tells the responder, ends, and writes nothing to the order
            $ignored = @($approval | Where-Object { $_.Path -like "$($check.Path)/*" -and $_.Path -notlike "$($check.Path)/else/*" })
            @($ignored | Where-Object { $_.Action.type -eq 'Terminate' }).Count | Should -Be 1
            @($ignored | Where-Object { (Get-OwnText $_.Action) -match '/v2/Mail' }).Count | Should -Be 1
            @($ignored | Where-Object { Test-WritesOrder $_.Action } | ForEach-Object Path) | Should -BeNullOrEmpty
            @($approval | Where-Object { $_.Path -like "$($check.Path)/else/*" }).Count | Should -Be 0

            # The check for changes, and so everything that writes the answer, waits for it
            $changed = @($approval | Where-Object Name -eq "Check_if_the_request_changed_while_pending_-_$way")[0]
            @($changed.Action.runAfter.Keys) | Should -Be @($checkName)
        }

        # A card or email that times out does not send a handled order for approval again, and
        # no reminder is sent for it: each write and each email in these steps is inside an If
        # that has just read the order and found it still Pending Approval
        $pending = '^\{"equals":\["@body\(''[^'']+''\)\?\[''Status''\]\?\[''Value''\]","Pending Approval"\]\}$'
        foreach ($rootName in 'Handle_card_timeout', 'Handle_approval_timeout', 'Until_approval_response') {
            $root = @($approval | Where-Object Name -eq $rootName)[0]
            $steps = @($approval | Where-Object { $_.Path -like "$($root.Path)/*" -and ((Test-WritesOrder $_.Action) -or (Get-OwnText $_.Action) -match '/v2/Mail') })
            $steps.Count | Should -BeGreaterOrEqual 1 -Because "$rootName skriver til bestillingen eller sender e-post"
            foreach ($s in $steps) {
                $segments = $s.Path -split '/'
                $guarded = $false
                for ($k = 0; $k -lt $segments.Count - 1; $k++) {
                    if ($segments[$k] -eq 'else' -or $segments[$k + 1] -eq 'else') { continue }
                    $if = @($approval | Where-Object Path -eq (($segments[0..$k]) -join '/'))[0]
                    if ($if.Action.type -eq 'If' -and (ConvertTo-Text $if.Action.expression) -match $pending) { $guarded = $true }
                }
                $guarded | Should -BeTrue -Because "$($s.Path) skal bare kjøre når bestillingen fortsatt venter på godkjenning"
            }
        }
    }

    It 'STAT-APPR-06: Kanalen for Teams-kortet kommer fra typen, ellers fra innstillingene' {
        function Get-Step([string]$Name) {
            $found = @($approval | Where-Object Name -eq $Name)
            $found.Count | Should -Be 1 -Because "$Name skal finnes nøyaktig én gang"
            return $found[0]
        }
        # The type is found by its title in all rows: the value on the order is never put in an
        # OData filter
        $get = Get-Step 'Get_provisioning_types'
        $get.Action.inputs.path | Should -Match "parameters\('provisioningTypesListId'\)"
        $get.Action.inputs.queries.Contains('$filter') | Should -BeFalse
        # Both names must match the same row: the requester can edit them separately, and
        # ProcessProvisionRequest creates what SpaceTypeInternal says
        $where = (Get-Step 'Filter_provisioning_types_by_requested_type').Action.inputs.where
        $where | Should -BeLike '@and(*'
        $where | Should -Match "equals\(toLower\(trim\(coalesce\(item\(\)\?\['Title'\], ''\)\)\), toLower\(trim\(coalesce\(triggerBody\(\)\?\['SpaceType'\]\?\['Value'\], ''"
        $where | Should -Match "equals\(toLower\(trim\(coalesce\(item\(\)\?\['InternalTitle'\], ''\)\)\), toLower\(trim\(coalesce\(triggerBody\(\)\?\['SpaceTypeInternal'\], ''"

        # The channel comes from the row, not from the order: the requester can edit the order
        $type = "first\(body\('Filter_provisioning_types_by_requested_type'\)\)"
        foreach ($set in @(
                @{ Step = 'Set_ChannelID_variable_-_from_type'; Variable = 'ChannelID'; Field = 'TeamsChannelID' }
                @{ Step = 'Set_TeamID_variable_-_from_type'; Variable = 'TeamID'; Field = 'TeamsTeamID' })) {
            $step = Get-Step $set.Step
            $step.Action.inputs.name | Should -Be $set.Variable
            $step.Action.inputs.value | Should -Match "$type\?\['$($set.Field)'\]"
        }
        @($approval | Where-Object { (Get-OwnText $_.Action) -match "triggerBody\(\)\?\['Teams(Channel|Team)ID'\]" } | ForEach-Object Path) | Should -BeNullOrEmpty

        # A team without a channel is not used: the default channel is not in that team
        $channel = Get-Step 'Check_if_the_type_has_its_own_channel'
        (Get-OwnText $channel.Action) | Should -Match "TeamsChannelID"
        (Get-Step 'Check_if_the_type_has_its_own_team').Path | Should -BeLike "$($channel.Path)/*"

        # The lookup runs before the card, and only when approvals go to Teams
        $uses = Get-Step 'Check_if_approvals_are_posted_to_Teams'
        (Get-OwnText $uses.Action) | Should -Match "variables\('PostToTeams'\)"
        $get.Path | Should -BeLike "$($uses.Path)/*"
        @((Get-Step 'Check_if_we_are_posting_to_Teams').Action.runAfter.Keys) | Should -Be @('Check_if_approvals_are_posted_to_Teams')

        # A lookup that fails, or a type that is not in the list, must not send the order to the approvers in the default channel
        $handler = Get-Step 'Handle_type_lookup_error'
        $known = Get-Step 'Check_if_the_approvers_are_known'
        @($known.Action.runAfter['Get_the_Teams_channel_for_the_type']) | Should -Be @('Succeeded', 'Failed', 'TimedOut')
        $expr = Get-OwnText $known.Action
        $expr | Should -Match "actions\('Get_the_Teams_channel_for_the_type'\)\?\['status'\]`",`"Succeeded"
        $expr | Should -Match "greater\(length\(coalesce\(body\('Filter_provisioning_types_by_requested_type'\)"
        $expr | Should -Match "equals\(length\(coalesce\(body\('Filter_provisioning_types_with_a_channel'\)"
        $handler.Path | Should -Be "$($known.Path)/else/Handle_type_lookup_error"
        (Get-Step 'Update_status_to_Not_Submitted_-_from_type_lookup').Action.inputs.body.Status.Value | Should -Be 'Not Submitted'
        $end = Get-Step 'Terminate_-_type_lookup_error'
        $end.Path | Should -BeLike "$($handler.Path)/*"
        $end.Action.inputs.runStatus | Should -Be 'Failed'

        # deploy.ps1 reads the list id in every way through the site step, and passes it on
        $deploy = Get-Content -LiteralPath (Join-Path $source 'Scripts' 'deploy.ps1') -Raw -Encoding utf8
        $ids = { param($Name) [regex]::Matches($deploy, "(?m)^\s+\`$global:$Name = \`$\w+\.Id").Count }
        (& $ids 'provisioningTypesListId') | Should -Be (& $ids 'requestsSettingsListId')
        @($deploy -split "`n" | Where-Object { $_ -match 'processapprovalrequest\.json' -and $_ -match '"provisioningTypesListId=\$global:provisioningTypesListId"' }).Count | Should -Be 1

        # The columns are in the list template
        [xml]$types = Get-Content -LiteralPath (Join-Path $source 'Templates' 'Objects' 'Lists' 'Provisioning Types.xml') -Raw -Encoding utf8
        foreach ($field in 'TeamsChannelID', 'TeamsTeamID') { @($types.GetElementsByTagName('Field') | Where-Object { $_.Name -eq $field -or $_.GetAttribute('Name') -eq $field }).Count | Should -Be 1 -Because "$field skal være i malen" }
    }

    It 'STAT-APPR-03: Teams-malen og teamet som klones, kommer fra Teams Templates' {
        $resolve = @($provision | Where-Object { $_.Path -like 'Resolve_Teams_template/*' })
        $get = @($resolve | Where-Object Name -eq 'Get_Teams_templates')
        $get.Count | Should -Be 1
        $get[0].Action.inputs.queries.Contains('$filter') | Should -BeFalse -Because 'verdien fra bestillingen skal aldri stå i et OData-filter'

        # The order's TeamsTemplate is only read where it is looked up, and the order's own
        # AdminCenterTemplate is not read at all
        # A check that the field is empty does not use its value
        $emptyCheck = [regex]::Escape('"@trim(coalesce(triggerBody()?[''TeamsTemplate''], ''''))",""')
        $users = @($provision | Where-Object { ((Get-OwnText $_.Action) -replace $emptyCheck, '') -match "\['TeamsTemplate'\]" } | ForEach-Object Path)
        @($users | Where-Object { $_ -notlike 'Resolve_Teams_template/*' }) | Should -BeNullOrEmpty
        @($provision | Where-Object { (Get-OwnText $_.Action) -match "triggerBody\(\)\?\['AdminCenterTemplate'\]" } | ForEach-Object Path) | Should -BeNullOrEmpty

        # The id that is cloned or used as template is the row's Template Id
        foreach ($set in @($resolve | Where-Object { $_.Action.type -eq 'SetVariable' -and $_.Action.inputs.name -eq 'TeamsTemplateId' })) {
            "$($set.Action.inputs.value)" | Should -Match "Filter_Teams_templates_by_requested_template"
        }
        $clone = @($provision | Where-Object Name -eq 'Clone_team')
        $clone.Count | Should -Be 1
        (ConvertTo-Text $clone[0].Action.inputs) | Should -Match "variables\('TeamsTemplateId'\)"
    }

    It 'STAT-APPR-04: deploy.ps1 sikrer Provisioning Requests også når områdetrinnet hoppes over' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $source 'Scripts' 'deploy.ps1'), [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0
        $calls = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'SecureRequestsList' }, $true))
        # A call in a clause and a call in the else of the same if: with and without the site step
        $covered = $false
        foreach ($c in $calls) {
            for ($if = $c.Parent; $if; $if = $if.Parent) {
                if ($if -isnot [System.Management.Automation.Language.IfStatementAst] -or -not $if.ElseClause) { continue }
                $else = $if.ElseClause.Extent
                $inElse = @($calls | Where-Object { $else.StartOffset -le $_.Extent.StartOffset -and $_.Extent.EndOffset -le $else.EndOffset })
                $inClause = @($calls | Where-Object { $call = $_; @($if.Clauses | Where-Object { $_.Item2.Extent.StartOffset -le $call.Extent.StartOffset -and $call.Extent.EndOffset -le $_.Item2.Extent.EndOffset }).Count -gt 0 })
                if ($inElse.Count -gt 0 -and $inClause.Count -gt 0) { $covered = $true }
            }
        }
        $covered | Should -BeTrue -Because 'SecureRequestsList skal kalles både når områdetrinnet kjører og når det hoppes over'
    }
}
