# Guest invitations (GHSA-gh2j-hpwr-4jjg): only owners of a site can invite guests to it.
# AddGuestToSite.ps1 runs against the fake tenant in Fakes/AddGuestToSite.Scenarios.ps1,
# and the Logic Apps are read as JSON.

Describe 'Gjesteinvitasjon' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $folder = Join-Path $root '..' '..' 'Source' 'ARMTemplates' 'LogicApps'
        $RunbookPath = Join-Path $root '..' '..' 'Source' 'Runbooks' 'AddGuestToSite.ps1'
        $ErrorActionPreference = 'Stop'
        $fakes = Join-Path $PSScriptRoot 'Fakes' 'AddGuestToSite.Scenarios.ps1'
        # The scenario file defines these global functions; AfterAll removes them again
        $fakeFunctions = @([regex]::Matches((Get-Content -LiteralPath $fakes -Raw -Encoding utf8), 'function global:([\w-]+)') | ForEach-Object { $_.Groups[1].Value })
        . $fakes

        function Assert-Scenarios([string]$Group) {
            $mine = @($results | Where-Object Group -eq $Group)
            $mine.Count | Should -BeGreaterThan 0 -Because "Fakes/AddGuestToSite.Scenarios.ps1 skal ha scenarier for $Group"
            Write-BpTestFact -CaseId $Group -Text "$(@($mine | Where-Object Result -eq 'PASS').Count) av $($mine.Count) scenarier besto"
            @($mine | Where-Object Result -ne 'PASS' | ForEach-Object { "$($_.Scenario): $($_.Detail)" }) | Should -BeNullOrEmpty
        }
        function Get-Action([string]$LogicApp, [string]$Name) {
            $all = Get-BpLogicAppActions -Path (Join-Path $folder "$LogicApp.json")
            $found = @($all | Where-Object Name -eq $Name)
            $found.Count | Should -Be 1 -Because "$LogicApp skal ha nøyaktig ett steg som heter $Name"
            return $found[0]
        }
    }

    AfterAll {
        foreach ($f in $fakeFunctions) { if (Test-Path -LiteralPath "Function:\$f") { Remove-Item -LiteralPath "Function:\$f" } }
        Remove-Variable -Name S -Scope Global -ErrorAction SilentlyContinue
    }

    It 'STAT-GUEST-01: bare eiere av området kan invitere gjester' {
        Assert-Scenarios 'STAT-GUEST-01'
    }

    It 'STAT-GUEST-02: en eier kan ikke gi gjesten Full kontroll eller plass i en gruppe med administrative rettigheter' {
        Assert-Scenarios 'STAT-GUEST-02'
    }

    It 'STAT-GUEST-03: OneDrive, administrasjonssenteret, app-kataloger og Bestillingsportalen-området avvises' {
        Assert-Scenarios 'STAT-GUEST-03'
    }

    It 'STAT-GUEST-04: forespørselen må være uendret og sendt inn av den som opprettet den' {
        Assert-Scenarios 'STAT-GUEST-04'
    }

    It 'STAT-GUEST-23: AddGuestToSite leser på nytt når SharePoint ikke svarer' {
        Assert-Scenarios 'STAT-GUEST-23'
    }

    It 'STAT-GUEST-20: ProcessGuests gir fra seg invitasjonslenken også når profilen ikke er fullstendig' {
        # Graph refuses an empty givenName, and null clears what an existing guest has. Then the run stopped without an answer, the caller
        # tried again, and the new guest was taken for one that was there from before.
        $body = (Get-Action 'processguests' 'Send_user_profile_patch').Action.inputs.body
        $parts = foreach ($field in ([ordered]@{ givenName = 'FirstName'; surname = 'LastName'; companyName = 'Company' }).GetEnumerator()) {
            $value = "trim(coalesce(triggerBody()?['$($field.Value)'], ''))"
            "if(empty($value), json('{}'), setProperty(json('{}'), '$($field.Key)', $value))"
        }
        $body | Should -BeExactly "@union($($parts -join ', '))" -Because 'et tomt felt skal ikke sendes'
        # A profile that cannot be written must not lose the redeem URL
        $after = (Get-Action 'processguests' 'Append_invited_guest_to_Guests_variable').Action.runAfter
        @($after['Patch_user_profile'] | Sort-Object) | Should -Be @('Failed', 'Skipped', 'Succeeded', 'TimedOut')
        @($after['Parse_invitation_JSON']) | Should -Be @('Succeeded') -Because 'uten en invitasjon finnes det ingen gjest å melde fra om'
    }

    It 'STAT-GUEST-21: en invitasjon Entra ID avviser, gir årsaken på elementet' {
        $failed = (Get-Action 'processguests' 'Append_failed_invitation_to_Guests_variable').Action
        @($failed.runAfter['Send_guest_invitation'] | Sort-Object) | Should -Be @('Failed', 'TimedOut')
        $failed.inputs.value.GuestId | Should -BeExactly ''
        $failed.inputs.value.Error | Should -Match "body\('Send_guest_invitation'\)\?\['error'\]\?\['message'\]"
        # The answer is sent also when the invitation failed. Without it the caller only sees 502.
        $response = (Get-Action 'processguests' 'Response').Action.runAfter
        @($response['Check_if_Guest_exists'] | Sort-Object) | Should -Be @('Failed', 'Succeeded', 'TimedOut')
        @($response['Set_guest_sponsor'] | Sort-Object) | Should -Be @('Failed', 'Skipped', 'Succeeded', 'TimedOut')

        # Without an account the item fails with the reason, and nobody is added to the site
        $check = (Get-Action 'processguestrequest' 'Check_guest_account').Action
        @($check.runAfter.Keys) | Should -Be @('Set_first_guest_result')
        "$($check.expression.equals[0])" | Should -BeExactly "@empty(outputs('Set_first_guest_result')?['GuestId'])"
        $check.expression.equals[1] | Should -BeTrue
        $steps = $check.actions
        @($steps.Values | Where-Object { $_.type -eq 'Terminate' }).Count | Should -Be 1
        "$($steps['Compose_invitation_error'].inputs)" | Should -Match "\?\['Error'\]"
        $write = $steps['Update_item_as_Not_Invited'].inputs.body
        $write.Status.Value | Should -BeExactly 'Failed'
        # A retry carries the id from an earlier attempt, which can have given access
        $write.GuestId | Should -BeExactly "@{triggerBody()?['GuestId']}"
        $write.ErrorMessage | Should -BeExactly "@{outputs('Compose_invitation_error')}"
        $store = (Get-Action 'processguestrequest' 'Store_guest_info').Action.runAfter
        @($store.Keys) | Should -Be @('Check_guest_account')
        @($store['Check_guest_account']) | Should -Be @('Succeeded')
    }

    It 'STAT-GUEST-25: en gjest Entra ID avviser, stopper ikke bestillingen, og bestilleren får årsaken' {
        # ProcessGuests answers with an empty GuestId when Entra ID refuses the invitation
        $account = (Get-Action 'processprovisionrequest' 'Check_if_the_guest_has_an_account').Action
        @($account.runAfter.Keys) | Should -Be @('Parse_Guests_JSON')
        @($account.runAfter['Parse_Guests_JSON']) | Should -Be @('Succeeded') -Because 'svarer ikke ProcessGuests, skal bestillingen fortsatt feile'
        "$($account.expression.equals[0])" | Should -BeExactly "@empty(first(body('Parse_Guests_JSON'))?['GuestId'])"
        $account.expression.equals[1] | Should -BeFalse

        # Without an account the guest is only noted, with the address and the reason
        @($account.else.actions.Values).Count | Should -Be 1
        $note = @($account.else.actions.Values)[0]
        $note.type | Should -BeExactly 'AppendToArrayVariable'
        $note.inputs.name | Should -BeExactly 'GuestsNotInvited'
        "$($note.inputs.value)" | Should -Match "items\('Loop_through_Guests_-_invite'\)"
        "$($note.inputs.value)" | Should -Match "first\(body\('Parse_Guests_JSON'\)\)\?\['Error'\]"
        $all = Get-BpLogicAppActions -Path (Join-Path $folder 'processprovisionrequest.json')
        $guestWrites = @($all | Where-Object { $_.Action.type -eq 'AppendToArrayVariable' -and $_.Action.inputs.name -eq 'Guests' })
        $guestWrites.Count | Should -Be 1
        $guestWrites[0].Path | Should -Match '/Check_if_the_guest_has_an_account/[^/]+$' -Because 'bare gjester med konto skal i Guests'

        # The group gets the guests with an account, and a failure there still fails the order
        $toGroup = @($all | Where-Object { $_.Action.type -eq 'Foreach' -and $_.Action.actions.Contains('Add_guest_members_to_group') })
        $toGroup.Count | Should -Be 1
        $toGroup[0].Action.foreach | Should -BeExactly "@variables('Guests')"
        "$($guestWrites[0].Action.inputs.value.GuestId)" | Should -BeExactly "@{first(body('Parse_Guests_JSON'))?['GuestId']}"
        @((Get-Action 'processprovisionrequest' 'Handle_Error_Invite_guests').Action.runAfter['Invite_guests'] | Sort-Object) | Should -Be @('Failed', 'TimedOut')

        # The variable is set up at the top level, before the scope that uses it
        $init = @($all | Where-Object { $_.Action.type -eq 'InitializeVariable' -and $_.Action.inputs.variables[0].name -eq 'GuestsNotInvited' })
        $init.Count | Should -Be 1
        $init[0].Path | Should -Not -Match '/'
        $init[0].Action.inputs.variables[0].type | Should -BeExactly 'Array'
        @($all | Where-Object { $_.Path -notmatch '/' -and $_.Action.runAfter -and $_.Action.runAfter.Contains($init[0].Name) }).Count | Should -Be 1 -Because 'resten av kjøringen skal vente på variabelen'

        # The last write sets the reason, and clears one from an earlier attempt
        $created = "$((Get-Action 'processprovisionrequest' 'Update_status_to_Space_Created').Action.inputs.body.StatusReason)"
        $created | Should -Match "^@\{if\(empty\(variables\('GuestsNotInvited'\)\), '', "
        $created | Should -Match "join\(variables\('GuestsNotInvited'\), "
    }

    It 'STAT-GUEST-26: hver gjest i bestillingen inviteres for seg' {
        # The form sends the guests as one text with semicolons, and ProcessGuests takes one address
        $filter = (Get-Action 'processprovisionrequest' 'Filter_guest_addresses').Action
        $filter.type | Should -BeExactly 'Query'
        "$($filter.inputs.from)" | Should -BeExactly "@split(triggerBody()?['Guests'], ';')"
        "$($filter.inputs.where)" | Should -BeExactly '@not(empty(trim(item())))'

        $loop = (Get-Action 'processprovisionrequest' 'Loop_through_Guests_-_invite').Action
        $loop.type | Should -BeExactly 'Foreach'
        $loop.foreach | Should -BeExactly "@body('Filter_guest_addresses')"
        @($loop.runAfter['Filter_guest_addresses']) | Should -Be @('Succeeded')
        $loop.actions.Contains('Process_Guests') | Should -BeTrue
        "$($loop.actions['Process_Guests'].inputs.body.Guests)" | Should -BeExactly "@trim(items('Loop_through_Guests_-_invite'))"

        # body() of a step in a loop only gives one guest's answer inside the same loop
        $all = Get-BpLogicAppActions -Path (Join-Path $folder 'processprovisionrequest.json')
        $outside = @($all | Where-Object {
                $_.Path -notmatch '/Loop_through_Guests_-_invite/' -and -not $_.Action.actions -and
                ($_.Action | ConvertTo-Json -Depth 50 -Compress) -match "body\('(?:Parse_Guests_JSON|Process_Guests)'"
            })
        @($outside.Path) | Should -BeNullOrEmpty
    }

    It 'STAT-GUEST-05: ProcessGuestRequest kontrollerer forespørselen før gjesten blir invitert' {
        $authorize = Get-Action 'processguestrequest' 'Authorize_Guest_Request'
        $parameters = $authorize.Action.inputs.body.properties.parameters
        "$($parameters.authorizeOnly)" | Should -Be 'true'
        "$($parameters.requestItemId)" | Should -Match "triggerBody\(\)\?\['ID'\]"

        # A refused request ends the run before ProcessGuests is called
        $check = Get-Action 'processguestrequest' 'Check_authorization_status'
        @($check.Action.runAfter.Keys) | Should -Be @('Authorize_Guest_Request')
        @($check.Action.actions.Values | Where-Object { $_.type -eq 'Terminate' }).Count | Should -Be 1
        $process = Get-Action 'processguestrequest' 'Process_Guests'
        @($process.Action.runAfter.Keys) | Should -Be @('Check_authorization_status')
        @($process.Action.runAfter['Check_authorization_status']) | Should -Be @('Succeeded')

        # The runbook that grants access gets the same item, without authorizeOnly
        $add = Get-Action 'processguestrequest' 'Add_Guest_To_Site'
        "$($add.Action.inputs.body.properties.parameters.authorizeOnly)" | Should -Be 'false'
        "$($add.Action.inputs.body.properties.parameters.requestItemId)" | Should -Match "triggerBody\(\)\?\['ID'\]"
    }

    It 'STAT-GUEST-06: verdier fra forespørselen escapes i OData-filtre' {
        # A value from the request (triggerBody) in a $filter doubles its single quotes, and is
        # URL-encoded when the filter is part of a URL. Otherwise a quote in the value can
        # change what the filter finds.
        $checked = 0
        $problems = foreach ($file in Get-ChildItem -LiteralPath $folder -Filter '*.json') {
            # apiconnections.json and the other templates without a Logic App
            $template = Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
            if (-not @($template.resources | Where-Object { $_.type -eq 'Microsoft.Logic/workflows' })) { continue }
            foreach ($a in (Get-BpLogicAppActions -Path $file.FullName)) {
                $inputs = $a.Action.inputs
                if (-not $inputs) { continue }
                $filters = @()
                if ("$($inputs.uri)" -match '\$filter=') { $filters += [pscustomobject]@{ Text = "$($inputs.uri)"; InUrl = $true } }
                if ($inputs.queries -and $inputs.queries['$filter']) { $filters += [pscustomobject]@{ Text = "$($inputs.queries['$filter'])"; InUrl = $false } }
                foreach ($f in $filters) {
                    foreach ($m in [regex]::Matches($f.Text, "'@\{((?:[^{}]|\{[^{}]*\})*)\}'")) {
                        $expr = $m.Groups[1].Value
                        if ($expr -notmatch 'triggerBody\(\)') { continue }
                        $checked++
                        if ($expr -notmatch "replace\(" -or $expr -notmatch "'''',\s*''''''") { "$($file.Name) $($a.Path): enkle anførselstegn dobles ikke i $expr" }
                        elseif ($f.InUrl -and $expr -notmatch '^encodeUriComponent\(') { "$($file.Name) $($a.Path): verdien URL-kodes ikke i $expr" }
                    }
                }
            }
        }
        $checked | Should -BeGreaterOrEqual 3 -Because 'gjestesøket, sponsoroppslaget og søket etter områdeadressen har slike filtre'
        $problems | Should -BeNullOrEmpty
    }

    It 'STAT-GUEST-07: deploy.ps1 sikrer Guest Requests også når områdetrinnet hoppes over' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root '..' '..' 'Source' 'Scripts' 'deploy.ps1'), [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0
        $calls = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'EnsureGuestRequestsItemSecurity' }, $true))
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
        $covered | Should -BeTrue -Because 'EnsureGuestRequestsItemSecurity skal kalles både når områdetrinnet kjører og når det hoppes over'
    }
}
