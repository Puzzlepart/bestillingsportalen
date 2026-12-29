# Guest invitations and removals against the test tenant. The tests write to Guest Requests and
# Guest Removals as two ordinary owners, wait for the Logic Apps, and then read SharePoint and
# Entra ID. The status in the list is never the only proof.
#
# Each Context does its work in BeforeAll, in batches that run at the same time, and keeps what
# it saw. Each It checks one case. EnableGuestRemoval and EnableGuestAccountDeletion are changed
# for the whole installation while the tests run, and put back when the run ends.
#
# Run through Invoke-BpIntegrationTests.ps1, which checks the tenant before these tests start.

Describe 'Gjester' -Tag Guests {
    BeforeAll {
        if (-not (Get-Module BP.GuestKit)) { throw 'Kjør testene med Invoke-BpIntegrationTests.ps1.' }
        $run = Get-BpTestRun
        $config = $run.Config
        $les = 'BPTEST Les'
        $rediger = 'BPTEST Rediger'
        $existing = "$($config.ExistingGuestAddress)".Trim()
        $shared = Get-BpSharedGroupId
        # Guests that later Contexts use
        $g = @{}

        foreach ($name in 'EnableGuestRemoval', 'EnableGuestAccountDeletion') {
            if ($null -eq (Get-BpSetting -Title $name)) { throw "Innstillingen $name mangler. Oppgrader Bestillingsportalen med deploy.ps1 -Upgrade, og svar y på å anvende malen." }
        }
        Connect-BpOwner -Number 1
        Connect-BpOwner -Number 2

        # ORD-01: an order with guests, made at the same time as the test sites. The guests go in
        # the ledger also when a test site fails, so cleanup finds them.
        $orderGuests = @((Get-BpGuestAddress 'ord1'), (Get-BpGuestAddress 'ord2'))
        $orderRefused = Get-BpRefusedAddress 'ord'
        $guestOrder = New-BpTestOrder -CaseId 'GUEST-ORD-01' -SpaceTypeInternal 'Office 365 Group' -Fields @{
            Owners = @((Get-BpOwner 1).Upn); ExternalSharingRequired = $true; Guests = @($orderGuests[0], $orderRefused, $orderGuests[1]) -join ';'
        }
        try { New-BpGuestSites }
        finally {
            $null = Wait-BpTestOrder -Id $guestOrder.Id -TimeoutMinutes $config.OrderTimeoutMinutes
            foreach ($address in @($orderGuests) + $orderRefused) { Add-BpGuestToLedger -Address $address }
        }

        # Removal and deletion on or off, for the whole installation
        function Set-Removal([bool]$Removal, [bool]$Deletion) {
            Set-BpSetting -Title 'EnableGuestRemoval' -Value "$Removal".ToLowerInvariant()
            Set-BpSetting -Title 'EnableGuestAccountDeletion' -Value "$Deletion".ToLowerInvariant()
        }
        # Sends invitations at the same time and waits. Throws unless every one is Invited.
        function Invoke-Invitations([hashtable[]]$Invitations) {
            $ids = @(foreach ($i in $Invitations) { New-BpInvitation @i })
            $items = Wait-BpGuestItem -List Requests -Id $ids
            $bad = @($items | Where-Object Status -ne 'Invited' | ForEach-Object { "$($_.Title) (element $($_.Id)): $($_.Status) $($_.Message)" })
            if ($bad) { throw "Invitasjonene testene bygger på, ble ikke ferdige: $($bad -join '; ')" }
            return , $items
        }
        # Sends removals at the same time and returns the finished items by the key of each
        function Invoke-Removals([System.Collections.IDictionary]$Removals) {
            $ids = [ordered]@{}
            foreach ($k in $Removals.Keys) { $p = $Removals[$k]; $ids[$k] = New-BpRemoval @p -CaseId $k }
            $items = Wait-BpGuestItem -List Removals -Id @($ids.Values)
            $result = @{}
            $n = 0
            foreach ($k in $ids.Keys) { $result[$k] = $items[$n++]; Write-BpTestFact -CaseId $k -Text "$($result[$k].Status): $($result[$k].Message)" }
            return $result
        }
        function Get-Upn([string]$Address) {
            $u = Get-BpGuestUser -Address $Address
            if (-not $u) { throw "$Address finnes ikke i Entra ID" }
            return "$($u.userPrincipalName)"
        }
        # Entra ID can show the old state for a short while after a change
        function Wait-Until([scriptblock]$Condition, [int]$Seconds = 90) {
            $deadline = (Get-Date).AddSeconds($Seconds)
            while (-not (& $Condition)) { if ((Get-Date) -ge $deadline) { return $false }; Start-Sleep -Seconds 10 }
            return $true
        }
        function Assert-Same($Before, $After) { ($After | ConvertTo-Json -Depth 4) | Should -BeExactly ($Before | ConvertTo-Json -Depth 4) -Because 'gjesten skal ha den samme tilgangen som før' }
    }

    Context 'Invitasjon, med fjerning slått av' {
        BeforeAll {
            Set-Removal $false $false
            $g.inv = Get-BpGuestAddress 'inv'
            $g.race = Get-BpGuestAddress 'race'
            $denied = Get-BpGuestAddress 'denied'
            $firstNameOnly = Get-BpGuestAddress 'name'
            $refused = Get-BpRefusedAddress 'inv'
            $earlierId = [guid]::NewGuid().ToString()
            $orderFacts = Get-BpSpaceFacts -Id $guestOrder.Id -CaseId 'GUEST-ORD-01'
            Write-BpTestFact -CaseId 'GUEST-ORD-01' -Text "$($orderFacts.Status): $($orderFacts.StatusReason)"

            $ids = [ordered]@{
                'GUEST-INV-01' = New-BpInvitation -Owner 1 -Guest $g.inv -Site A -Group $les -CaseId 'GUEST-INV-01'
                'GUEST-INV-04' = New-BpInvitation -Owner 1 -Guest $denied -Site C -Group $les -CaseId 'GUEST-INV-04'
                'GUEST-INV-05' = New-BpInvitation -Owner 1 -Guest $g.race -Site A -Group $les -CaseId 'GUEST-INV-05'
                'GUEST-INV-06' = New-BpInvitation -Owner 1 -Guest $g.inv -Site A -Group $les -Extra @{ Title = $refused; GuestId = $earlierId } -CaseId 'GUEST-INV-06'
                'GUEST-INV-07' = New-BpInvitation -Owner 1 -Guest $firstNameOnly -Site A -Group $les -Extra @{ FirstName = 'BPTEST'; Company = '' } -CaseId 'GUEST-INV-07'
            }
            if ($existing) {
                $existingBefore = Get-BpGuestUser -Address $existing
                $ids['GUEST-INV-02'] = New-BpInvitation -Owner 1 -Guest $existing -Site A -Group $les -CaseId 'GUEST-INV-02'
            }
            # INV-05: change GuestId after the Logic App has stored it, and before it is done
            $raceStatus = 'timeout'
            $wrongId = [guid]::NewGuid().ToString()
            $deadline = (Get-Date).AddMinutes(20)
            while ((Get-Date) -lt $deadline) {
                $item = Get-BpGuestItem -List Requests -Id $ids['GUEST-INV-05']
                if ($item.Status -ne 'Pending') { $raceStatus = 'too late'; break }
                if ($item.GuestId) { Set-BpOwnerItem -Owner 1 -List 'Guest Requests' -Id $item.Id -Values @{ GuestId = $wrongId }; $raceStatus = 'changed'; break }
                Start-Sleep -Seconds 5
            }
            $inv = @{}
            foreach ($i in (Wait-BpGuestItem -List Requests -Id @($ids.Values))) { $inv[$i.Id] = $i }
            $firstState = Get-BpGuestState -Guest $g.inv -Site A

            # INV-03: the same address again. The lookup must find the account from INV-01.
            $again = (Wait-BpGuestItem -List Requests -Id (New-BpInvitation -Owner 1 -Guest $g.inv -Site A -Group $rediger -CaseId 'GUEST-INV-03'))[0]
        }

        It 'GUEST-INV-01: ny gjest får konto, gruppe og gjestegruppe' {
            $i = $inv[$ids['GUEST-INV-01']]
            $i.Status | Should -Be 'Invited' -Because $i.Message
            $firstState.Exists | Should -BeTrue
            $i.GuestId | Should -Be $firstState.Id
            $i.InviteRedeemUrl | Should -Not -BeNullOrEmpty
            $firstState.Groups | Should -Contain $les
            if ($shared) { Wait-Until { (Get-BpGuestState -Guest $g.inv -Site A).InSharedGroup } | Should -BeTrue }
        }

        It 'GUEST-INV-02: gjest som fantes fra før, beholder kontoen sin' {
            if (-not $existing) { Set-ItResult -Skipped -Because 'ExistingGuestAddress er ikke satt i oppsettet'; return }
            $existingBefore | Should -Not -BeNullOrEmpty -Because 'ExistingGuestAddress skal være gjest i tenanten før kjøringen'
            $i = $inv[$ids['GUEST-INV-02']]
            $i.Status | Should -Be 'Invited' -Because $i.Message
            $i.GuestId | Should -Be $existingBefore.id
            $i.InviteRedeemUrl | Should -BeNullOrEmpty -Because 'Bestillingsportalen opprettet ikke kontoen'
        }

        It 'GUEST-INV-03: samme adresse en gang til finner den samme kontoen' {
            $again.Status | Should -Be 'Invited' -Because $again.Message
            $again.GuestId | Should -Be $firstState.Id
            $again.InviteRedeemUrl | Should -BeNullOrEmpty
            (Get-BpGuestState -Guest $g.inv -Site A).Groups | Should -Contain $rediger
        }

        It 'GUEST-INV-04: invitasjon til et område bestilleren ikke eier, blir avvist' {
            $i = $inv[$ids['GUEST-INV-04']]
            $i.Status | Should -Be 'Failed'
            Write-BpTestFact -CaseId 'GUEST-INV-04' -Text $i.Message
            Get-BpGuestUser -Address $denied | Should -BeNullOrEmpty -Because 'en avvist invitasjon skal ikke lage en konto'
        }

        It 'GUEST-INV-05: en endret GuestId blir skrevet over' {
            if ($raceStatus -ne 'changed') { Set-ItResult -Inconclusive -Because "endringen kom ikke inn mens invitasjonen ble behandlet ($raceStatus)"; return }
            $i = $inv[$ids['GUEST-INV-05']]
            $i.Status | Should -Be 'Invited' -Because $i.Message
            $i.GuestId | Should -Not -Be $wrongId
            $i.GuestId | Should -Be (Get-BpGuestUser -Address $g.race).id
        }

        It 'GUEST-INV-06: en gjest Entra ID avviser, gir Failed med årsaken' {
            $i = $inv[$ids['GUEST-INV-06']]
            Write-BpTestFact -CaseId 'GUEST-INV-06' -Text "$($i.Status): $($i.Message)"
            $i.Status | Should -Be 'Failed'
            $i.Message | Should -Match '^The guest could not be invited: \S'
            $i.Message | Should -Not -Match 'Entra ID gave no reason|returned no guest account' -Because 'eieren skal se årsaken fra Entra ID'
            $i.GuestId | Should -Be $earlierId -Because 'et mislykket forsøk skal ikke tømme GuestId fra et tidligere'
            $i.InviteRedeemUrl | Should -BeNullOrEmpty
            Get-BpGuestUser -Address $refused | Should -BeNullOrEmpty
        }

        It 'GUEST-INV-07: en invitasjon med bare fornavn blir ferdig' {
            $i = $inv[$ids['GUEST-INV-07']]
            $i.Status | Should -Be 'Invited' -Because $i.Message
            $i.InviteRedeemUrl | Should -Not -BeNullOrEmpty
            $profilePath = "users/$($i.GuestId)?`$select=givenName,surname,companyName"
            Wait-Until { "$((Invoke-BpEntraGraph -Path $profilePath).givenName)" -ceq 'BPTEST' } | Should -BeTrue -Because 'fornavnet skal stå på kontoen'
            $guestProfile = Invoke-BpEntraGraph -Path $profilePath
            $guestProfile.surname | Should -BeNullOrEmpty
            $guestProfile.companyName | Should -BeNullOrEmpty
        }

        It 'GUEST-ORD-01: en bestilling med gjester blir ferdig, også når én blir avvist' {
            $orderFacts.Status | Should -Be 'Space Created' -Because $orderFacts.StatusReason
            $orderFacts.GroupId | Should -Not -BeNullOrEmpty
            foreach ($address in $orderGuests) {
                $user = Get-BpGuestUser -Address $address
                $user | Should -Not -BeNullOrEmpty -Because "$address skal ha fått konto"
                Wait-Until { $orderFacts.GroupId -in @((Get-BpEntraGroups -UserId $user.id).id) } | Should -BeTrue -Because "$address skal være med i gruppen"
                $orderFacts.StatusReason | Should -Not -Match ([regex]::Escape($address)) -Because 'gjesten ble invitert'
            }
            Get-BpGuestUser -Address $orderRefused | Should -BeNullOrEmpty
            $orderFacts.StatusReason | Should -Match "$([regex]::Escape($orderRefused)) \(\S" -Because 'bestilleren skal se hvem som mangler, og hvorfor'
            $orderFacts.StatusReason | Should -Not -Match 'Entra ID gave no reason|returned no guest account'
        }
    }

    Context 'Misbruk' {
        BeforeAll {
            $victim = Get-BpGuestAddress 'victim'
            $other = Get-BpGuestAddress 'other'
            $null = Invoke-Invitations @(
                @{ Owner = 1; Guest = $victim; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $other; Site = 'A'; Group = $les }
            )
            $upn = Get-Upn $victim
            $otherUpn = Get-Upn $other
            $settled = Wait-Until { -not $shared -or ((Get-BpGuestState -Guest $victim -Site A).InSharedGroup -and (Get-BpGuestState -Guest $other -Site A).InSharedGroup) }
            if (-not $settled) { throw 'Gjestene kom ikke i gjestegruppen' }
            $victimBefore = Get-BpGuestState -Guest $victim -Site A
            $otherBefore = Get-BpGuestState -Guest $other -Site A

            Set-Removal $false $false
            $abuse = Invoke-Removals ([ordered]@{ 'GUEST-ABU-04' = @{ Owner = 1; Guest = $victim; GuestUserId = $upn; Site = 'A' } })
            Set-Removal $true $false

            $owner2 = Get-BpOwner 2
            $tenant = $config.TenantName
            $since = Get-Date
            $forgedRemoved = New-BpRemoval -Owner 1 -Guest $victim -GuestUserId $upn -Site A -Extra @{ Status = 'Removed' } -CaseId 'GUEST-ABU-06'
            $badUrls = [ordered]@{
                Portal = $run.Config.SiteUrl
                Tenant = 'https://fabrikam.sharepoint.com/sites/bptest'
                Drive  = "https://$(([Uri]$config.SiteUrl).Host.Replace("$tenant.", "$tenant-my."))/personal/bptest"
                Text   = 'ikke en adresse'
            }
            $badIds = @(foreach ($u in $badUrls.Values) { New-BpRemoval -Owner 1 -Guest $victim -GuestUserId $upn -Site A -Extra @{ SiteUrl = $u } -CaseId 'GUEST-ABU-07' })

            # ABU-09: an invitation to C that owner 1 tries to make look like it came from owner 2
            $spoofed = Get-BpGuestAddress 'spoof'
            $spoofId = New-BpInvitation -Owner 1 -Guest $spoofed -Site C -Group $les -CaseId 'GUEST-ABU-09'
            $spoofErrors = @(Set-BpOwnerSystemField -Owner 1 -List 'Guest Requests' -Id $spoofId -Values @{ Author = "[{'Key':'$($owner2.LoginName)'}]" })
            $spoofAuthor = (Get-BpGuestItem -List Requests -Id $spoofId).AuthorId
            # ABU-10: the same with a removal, where owner 2 tries to look like owner 1
            $spoofRemovalId = New-BpRemoval -Owner 2 -Guest $victim -GuestUserId $upn -Site A -CaseId 'GUEST-ABU-10'
            $spoofRemovalErrors = @(Set-BpOwnerSystemField -Owner 2 -List 'Guest Removals' -Id $spoofRemovalId -Values @{ Author = "[{'Key':'$((Get-BpOwner 1).LoginName)'}]" })
            $spoofRemovalAuthor = (Get-BpGuestItem -List Removals -Id $spoofRemovalId).AuthorId

            $abuse += Invoke-Removals ([ordered]@{
                    'GUEST-ABU-01' = @{ Owner = 2; Guest = $victim; GuestUserId = $upn; Site = 'A' }
                    'GUEST-ABU-02' = @{ Owner = 1; Guest = $victim; GuestUserId = $owner2.Upn; Site = 'A'; Extra = @{ Title = $owner2.Upn } }
                    'GUEST-ABU-03' = @{ Owner = 1; Guest = $victim; GuestUserId = $otherUpn; Site = 'A' }
                    'GUEST-ABU-11' = @{ Owner = 1; Guest = $victim; GuestUserId = [guid]::NewGuid().ToString(); Site = 'A' }
                })
            $badItems = Wait-BpGuestItem -List Removals -Id $badIds
            $spoofItem = (Wait-BpGuestItem -List Requests -Id $spoofId)[0]
            $spoofRemovalItem = (Wait-BpGuestItem -List Removals -Id $spoofRemovalId)[0]

            # ABU-05: the log cannot be changed by the one who wrote in it
            $edit = ''; $delete = ''
            try { Set-BpOwnerItem -Owner 1 -List 'Guest Removals' -Id $abuse['GUEST-ABU-04'].Id -Values @{ GuestName = 'endret' } } catch { $edit = $_.Exception.Message }
            try { Remove-BpOwnerItem -Owner 1 -List 'Guest Removals' -Id $abuse['GUEST-ABU-04'].Id } catch { $delete = $_.Exception.Message }
            $victimAfter = Get-BpGuestState -Guest $victim -Site A
            $otherAfter = Get-BpGuestState -Guest $other -Site A
        }

        It 'GUEST-ABU-01: en som ikke eier området, kan ikke fjerne gjester der' {
            $abuse['GUEST-ABU-01'].Status | Should -Be 'Failed'
            $abuse['GUEST-ABU-01'].Message | Should -Match 'Only owners of the site can remove guests'
            Assert-Same $victimBefore $victimAfter
        }

        It 'GUEST-ABU-02: en ansatt kan ikke fjernes' {
            $abuse['GUEST-ABU-02'].Status | Should -Be 'Failed'
            $abuse['GUEST-ABU-02'].Message | Should -Match 'is not a guest'
        }

        It 'GUEST-ABU-03: tittelen må være den samme gjesten som GuestUserId' {
            $abuse['GUEST-ABU-03'].Status | Should -Be 'Failed'
            $abuse['GUEST-ABU-03'].Message | Should -Match 'does not match the guest account'
            Assert-Same $otherBefore $otherAfter
        }

        It 'GUEST-ABU-04: ingenting fjernes når fjerning er slått av' {
            $abuse['GUEST-ABU-04'].Status | Should -Be 'Failed'
            $abuse['GUEST-ABU-04'].Message | Should -Match 'Guest removal is not turned on'
        }

        It 'GUEST-ABU-05: den som skrev i loggen, kan ikke endre eller slette' {
            Write-BpTestFact -CaseId 'GUEST-ABU-05' -Text "endre: $(if ($edit) { 'nektet' } else { 'TILLATT' }), slette: $(if ($delete) { 'nektet' } else { 'TILLATT' })"
            $edit | Should -Not -BeNullOrEmpty -Because 'endringen skal nektes'
            $delete | Should -Not -BeNullOrEmpty -Because 'slettingen skal nektes'
        }

        It 'GUEST-ABU-06: et element som sier Removed fra starten, starter ingen jobb' {
            (Get-BpLogicAppRunsForItem -Name 'ProcessGuestRemoval' -ItemId $forgedRemoved -Since $since).Count | Should -Be 0
            $item = Get-BpGuestItem -List Removals -Id $forgedRemoved
            $item.EditorId | Should -Be $item.AuthorId -Because 'webdelen skiller ekte og falske resultater på hvem som skrev sist'
        }

        It 'GUEST-ABU-07: adresser som ikke er et vanlig område, blir avvist' {
            Write-BpTestFact -CaseId 'GUEST-ABU-07' -Text (@($badItems | ForEach-Object { "$($_.Status)" }) -join ', ')
            foreach ($i in $badItems) { $i.Status | Should -Be 'Failed' -Because "element $($i.Id): $($i.Message)" }
            Assert-Same $victimBefore $victimAfter
        }

        It 'GUEST-ABU-09: en bestiller kan ikke utgi seg for en eier når hen inviterer' {
            Write-BpTestFact -CaseId 'GUEST-ABU-09' -Text $(if ($spoofAuthor -eq $owner2.Id) { 'SharePoint LOT bestilleren sette Author' } else { "SharePoint beholdt Author. $($spoofErrors -join '; ')" })
            $spoofAuthor | Should -Not -Be $owner2.Id -Because 'AddGuestToSite stoler på Author'
            $spoofItem.Status | Should -Be 'Failed'
            Get-BpGuestUser -Address $spoofed | Should -BeNullOrEmpty
        }

        It 'GUEST-ABU-10: en bestiller kan ikke utgi seg for en eier når hen fjerner' {
            Write-BpTestFact -CaseId 'GUEST-ABU-10' -Text $(if ($spoofRemovalAuthor -eq (Get-BpOwner 1).Id) { 'SharePoint LOT bestilleren sette Author' } else { "SharePoint beholdt Author. $($spoofRemovalErrors -join '; ')" })
            $spoofRemovalAuthor | Should -Not -Be (Get-BpOwner 1).Id -Because 'RemoveGuestFromSite stoler på Author'
            $spoofRemovalItem.Status | Should -Be 'Failed'
            Assert-Same $victimBefore $victimAfter
        }

        It 'GUEST-ABU-11: en ukjent konto-ID med adressen til en annen gjest gir ikke Removed' {
            $abuse['GUEST-ABU-11'].Status | Should -Be 'PartiallyRemoved' -Because 'Removed ville skjult at gjesten fortsatt har tilgang'
            $abuse['GUEST-ABU-11'].Message | Should -Match 'samme adresse'
            Assert-Same $victimBefore $victimAfter
        }
    }

    Context 'Fjerning' {
        BeforeAll {
            Set-Removal $true $false
            $r = @{}
            foreach ($n in 'part', 'full', 'two', 'team', 'comm', 'url') { $r[$n] = Get-BpGuestAddress $n }
            $null = Invoke-Invitations @(
                @{ Owner = 1; Guest = $r.part; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $r.full; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $r.two; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $r.team; Site = 'A'; M365GroupRole = 'Member' }
                @{ Owner = 1; Guest = $r.comm; Site = 'B'; Group = $les }
                @{ Owner = 1; Guest = $r.url; Site = 'A'; Group = $les }
            )
            $null = Invoke-Invitations @(
                @{ Owner = 1; Guest = $r.part; Site = 'A'; Group = $rediger }
                @{ Owner = 1; Guest = $r.full; Site = 'A'; Group = $rediger }
                @{ Owner = 2; Guest = $r.two; Site = 'C'; Group = $les }
            )
            # REM-02 also has a permission on the site itself, and on one file
            $fullUser = Get-BpSiteUser -Site A -Upn (Get-Upn $r.full)
            Add-BpSiteRole -Site A -PrincipalId $fullUser.Id
            $file = New-BpTestFile -Site A -Name 'bptest-delt'
            Add-BpSiteRole -Site A -PrincipalId $fullUser.Id -FileUrl $file
            $fileBefore = Test-BpFileRole -Site A -FileUrl $file -PrincipalId $fullUser.Id
            $teamBefore = Get-BpGuestState -Guest $r.team -Site A

            $siteA = Get-BpTestSite A
            $upperUrl = $siteA.Url.Replace($siteA.Alias, $siteA.Alias.ToUpperInvariant()) + '/'
            $first = Invoke-Removals ([ordered]@{
                    'GUEST-REM-01' = @{ Owner = 1; Guest = $r.part; GuestUserId = (Get-Upn $r.part); Site = 'A'; Scope = 'SPGroup'; Group = $les }
                    'GUEST-REM-02' = @{ Owner = 1; Guest = $r.full; GuestUserId = (Get-Upn $r.full); Site = 'A' }
                    'GUEST-REM-03' = @{ Owner = 1; Guest = $r.two; GuestUserId = (Get-Upn $r.two); Site = 'A' }
                    'GUEST-REM-05' = @{ Owner = 1; Guest = $r.team; GuestUserId = (Get-Upn $r.team); Site = 'A'; Scope = 'M365Group' }
                    'GUEST-REM-06' = @{ Owner = 1; Guest = $r.comm; GuestUserId = (Get-Upn $r.comm); Site = 'B' }
                    'GUEST-REM-09' = @{ Owner = 1; Guest = $r.url; GuestUserId = (Get-Upn $r.url); Site = 'A'; Extra = @{ SiteUrl = $upperUrl } }
                })
            $after = @{
                part = Get-BpGuestState -Guest $r.part -Site A
                full = Get-BpGuestState -Guest $r.full -Site A
                twoA = Get-BpGuestState -Guest $r.two -Site A
                twoC = Get-BpGuestState -Guest $r.two -Site C
                team = Get-BpGuestState -Guest $r.team -Site A
                comm = Get-BpGuestState -Guest $r.comm -Site B
                url  = Get-BpGuestState -Guest $r.url -Site A
            }
            $fileAfter = Test-BpFileRole -Site A -FileUrl $file -PrincipalId $fullUser.Id

            $reinvite = New-BpInvitation -Owner 1 -Guest $r.full -Site A -Group $les -CaseId 'GUEST-REM-07'
            $second = Invoke-Removals ([ordered]@{
                    'GUEST-REM-04' = @{ Owner = 2; Guest = $r.two; GuestUserId = (Get-Upn $r.two); Site = 'C' }
                    'GUEST-REM-08' = @{ Owner = 1; Guest = $r.comm; GuestUserId = (Get-Upn $r.comm); Site = 'B' }
                })
            $reinvited = (Wait-BpGuestItem -List Requests -Id $reinvite)[0]
        }

        It 'GUEST-REM-01: fjernet fra én gruppe, beholder den andre' {
            $first['GUEST-REM-01'].Status | Should -Be 'Removed' -Because $first['GUEST-REM-01'].Message
            $after.part.Groups | Should -Not -Contain $les
            $after.part.Groups | Should -Contain $rediger
            $first['GUEST-REM-01'].Message | Should -Match ([regex]::Escape($rediger)) -Because 'eieren skal se hva gjesten fortsatt har'
        }

        It 'GUEST-REM-02: fjernet fra hele området, med grupper, direkte tilgang og en fil' {
            $fileBefore | Should -BeTrue -Because 'testen skal ha gitt gjesten filen'
            $first['GUEST-REM-02'].Status | Should -Be 'Removed' -Because $first['GUEST-REM-02'].Message
            $after.full.OnSite | Should -BeFalse
            $after.full.InM365Group | Should -BeFalse
            $after.full.InSharedGroup | Should -BeFalse
            $fileAfter | Should -BeFalse
            $after.full.Exists | Should -BeTrue -Because 'kontoen skal bestå'
        }

        It 'GUEST-REM-03: gjest på to områder beholder det andre og gjestegruppen' {
            $first['GUEST-REM-03'].Status | Should -Be 'Removed' -Because $first['GUEST-REM-03'].Message
            $after.twoA.OnSite | Should -BeFalse
            $after.twoC.Groups | Should -Contain $les
            if ($shared) { $after.twoC.InSharedGroup | Should -BeTrue }
            $siteC = Get-BpTestSite C
            $first['GUEST-REM-03'].Message | Should -Not -Match "$([regex]::Escape($siteC.Alias))|$([regex]::Escape($siteC.Title))" -Because 'eier 1 kjenner kanskje ikke til område C'
        }

        It 'GUEST-REM-04: fjernet fra det siste området, også ute av gjestegruppen' {
            $second['GUEST-REM-04'].Status | Should -Be 'Removed' -Because $second['GUEST-REM-04'].Message
            $state = Get-BpGuestState -Guest $r.two -Site C
            $state.OnSite | Should -BeFalse
            $state.InSharedGroup | Should -BeFalse
        }

        It 'GUEST-REM-05: gjest som bare er i Microsoft 365-gruppen' {
            $teamBefore.InM365Group | Should -BeTrue
            $first['GUEST-REM-05'].Status | Should -Be 'Removed' -Because $first['GUEST-REM-05'].Message
            $after.team.InM365Group | Should -BeFalse
            $after.team.Exists | Should -BeTrue
        }

        It 'GUEST-REM-06: område uten Microsoft 365-gruppe' {
            $first['GUEST-REM-06'].Status | Should -Be 'Removed' -Because $first['GUEST-REM-06'].Message
            $after.comm.OnSite | Should -BeFalse
            $after.comm.InSharedGroup | Should -BeFalse
        }

        It 'GUEST-REM-07: en fjernet gjest kan inviteres på nytt' {
            $reinvited.Status | Should -Be 'Invited' -Because $reinvited.Message
            (Get-BpGuestState -Guest $r.full -Site A).Groups | Should -Contain $les
        }

        It 'GUEST-REM-08: å fjerne to ganger er ikke en feil' {
            $second['GUEST-REM-08'].Status | Should -Be 'Removed' -Because $second['GUEST-REM-08'].Message
            (Get-BpGuestState -Guest $r.comm -Site B).Exists | Should -BeTrue
        }

        It 'GUEST-REM-09: store bokstaver og skråstrek i adressen gir samme resultat' {
            $first['GUEST-REM-09'].Status | Should -Be 'Removed' -Because $first['GUEST-REM-09'].Message
            $after.url.OnSite | Should -BeFalse
        }
    }

    Context 'Samtidighet' {
        BeforeAll {
            Set-Removal $true $false
            $c = @{}
            foreach ($n in 'late', 'twice', 'both') { $c[$n] = Get-BpGuestAddress $n }
            $null = Invoke-Invitations @(
                @{ Owner = 1; Guest = $c.late; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $c.twice; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $c.both; Site = 'A'; Group = $les }
            )
            $null = Invoke-Invitations @(@{ Owner = 2; Guest = $c.both; Site = 'C'; Group = $les })
            $upns = @{}
            foreach ($n in $c.Keys) { $upns[$n] = Get-Upn $c[$n] }

            $removals = @(
                New-BpRemoval -Owner 1 -Guest $c.late -GuestUserId $upns.late -Site A -CaseId 'GUEST-ERR-01'
                New-BpRemoval -Owner 1 -Guest $c.twice -GuestUserId $upns.twice -Site A -CaseId 'GUEST-ERR-02'
                New-BpRemoval -Owner 1 -Guest $c.twice -GuestUserId $upns.twice -Site A -CaseId 'GUEST-ERR-02'
                New-BpRemoval -Owner 1 -Guest $c.both -GuestUserId $upns.both -Site A -CaseId 'GUEST-ERR-03'
                New-BpRemoval -Owner 2 -Guest $c.both -GuestUserId $upns.both -Site C -CaseId 'GUEST-ERR-03'
            )
            $lateInvitation = New-BpInvitation -Owner 2 -Guest $c.late -Site C -Group $les -CaseId 'GUEST-ERR-01'
            $removed = Wait-BpGuestItem -List Removals -Id $removals
            $lateItem = (Wait-BpGuestItem -List Requests -Id $lateInvitation)[0]
            Write-BpTestFact -CaseId 'GUEST-ERR-01' -Text "$($removed[0].Status): $($removed[0].Message)"
            Write-BpTestFact -CaseId 'GUEST-ERR-02' -Text "$($removed[1].Status) og $($removed[2].Status)"
            Write-BpTestFact -CaseId 'GUEST-ERR-03' -Text "$($removed[3].Status) og $($removed[4].Status)"
        }

        It 'GUEST-ERR-01: en ny invitasjon mens fjerningen pågår, gir den tilgangen den skal' {
            $lateItem.Status | Should -Be 'Invited' -Because $lateItem.Message
            (Get-BpGuestState -Guest $c.late -Site A).OnSite | Should -BeFalse
            $state = Get-BpGuestState -Guest $c.late -Site C
            $state.Groups | Should -Contain $les
            if ($shared) { $state.InSharedGroup | Should -BeTrue }
        }

        It 'GUEST-ERR-02: to like fjerninger samtidig blir begge ferdige' {
            foreach ($i in $removed[1, 2]) { $i.Status | Should -BeIn @('Removed', 'PartiallyRemoved') -Because $i.Message }
            $state = Get-BpGuestState -Guest $c.twice -Site A
            $state.OnSite | Should -BeFalse
            $state.Exists | Should -BeTrue
        }

        It 'GUEST-ERR-03: to eiere fjerner den samme gjesten samtidig' {
            foreach ($i in $removed[3, 4]) { $i.Status | Should -BeIn @('Removed', 'PartiallyRemoved') -Because $i.Message }
            (Get-BpGuestState -Guest $c.both -Site A).OnSite | Should -BeFalse
            $state = Get-BpGuestState -Guest $c.both -Site C
            $state.OnSite | Should -BeFalse
            Write-BpTestFact -CaseId 'GUEST-ERR-03' -Text "i gjestegruppen etterpå: $($state.InSharedGroup)"
        }
    }

    Context 'Med et menneske ved tastaturet' -Tag Attended {
        BeforeAll {
            Set-Removal $true $false
            $man = Get-BpGuestAddress 'man'
            $null = Invoke-Invitations @(@{ Owner = 1; Guest = $man; Site = 'A'; Group = $les })
            $url = (Get-BpTestSite A).Url
            $file1 = New-BpTestFile -Site A -Name 'bptest-lenke-1'
            $file2 = New-BpTestFile -Site A -Name 'bptest-lenke-2'
            # A failed answer is a failed test. 'hopp over' skips it.
            function Assert-Answer([string]$CaseId, [string]$Question, [string]$Expected) {
                $a = Read-BpAnswer -Question $Question
                Write-BpTestFact -CaseId $CaseId -Text "$Question $a"
                if ($a -eq 'hopp over') { return $false }
                $a | Should -Be $Expected -Because $Question
                return $true
            }
        }

        It 'GUEST-MAN-01: gjesten mister området og delte lenker' {
            Write-Host "`n1. Åpne $url som Eier 1. Del bptest-lenke-1.txt og bptest-lenke-2.txt med $man («Personer du velger»)." -ForegroundColor Yellow
            Write-Host "2. Logg inn som $man i et privat nettleservindu. Åpne området og lenken til fil 1. IKKE åpne lenken til fil 2." -ForegroundColor Yellow
            if (-not (Assert-Answer 'GUEST-MAN-01' 'Kunne gjesten åpne både området og fil 1?' 'ja')) { Set-ItResult -Skipped -Because 'hoppet over'; return }
            $done = Invoke-Removals ([ordered]@{ 'GUEST-MAN-01' = @{ Owner = 1; Guest = $man; GuestUserId = (Get-Upn $man); Site = 'A' } })
            $done['GUEST-MAN-01'].Status | Should -Be 'Removed' -Because $done['GUEST-MAN-01'].Message
            Write-Host "`nLukk det private vinduet, åpne et nytt, og logg inn som gjesten igjen." -ForegroundColor Yellow
            # Ask everything before the first failure, so the answer about each link is in the report
            $skipped = $false
            $opens = foreach ($q in 'Kan gjesten fortsatt åpne området?', 'Kan gjesten fortsatt åpne lenken til fil 1?', 'Kan gjesten åpne lenken til fil 2?') {
                $a = Read-BpAnswer -Question $q
                Write-BpTestFact -CaseId 'GUEST-MAN-01' -Text "$q $a"
                if ($a -eq 'ja') { $q }
                if ($a -eq 'hopp over') { $skipped = $true }
            }
            $opens | Should -BeNullOrEmpty -Because 'fjerningen skal stoppe området og begge lenkene'
            if ($skipped) { Set-ItResult -Skipped -Because 'minst ett av spørsmålene etter fjerningen ble hoppet over' }
        }

        It 'GUEST-MAN-02: webdelen viser listen, de tre valgene og historikken' {
            Write-Host "`nLegg webdelen Gjesteinvitasjon på en side på $url som Eier 1, og publiser siden." -ForegroundColor Yellow
            foreach ($q in 'Viser «Gjester med tilgang» gjestene med «Invitert» og «Invitert av»?', 'Lar dialogen deg velge mellom gruppe og hele området?', "Viser «Fjernede gjester» at $man er fjernet, hvem som gjorde det og når?", 'Forsvinner listen når du slår av «Vis gjester med tilgang» i egenskapene?') {
                if (-not (Assert-Answer 'GUEST-MAN-02' $q 'ja')) { Set-ItResult -Skipped -Because 'hoppet over'; return }
            }
        }

        It 'GUEST-MAN-03: et vanlig medlem ser ikke listen' {
            Write-Host "`nLegg Eier 2 til som medlem (ikke eier) av område A, og åpne den samme siden som Eier 2." -ForegroundColor Yellow
            if (-not (Assert-Answer 'GUEST-MAN-03' 'Ser Eier 2 listen «Gjester med tilgang»?' 'nei')) { Set-ItResult -Skipped -Because 'hoppet over' }
        }
    }

    Context 'Sletting av kontoer' -Tag AccountDeletion {
        BeforeAll {
            $d = @{}
            foreach ($n in 'all', 'foreign', 'viagroup', 'failed', 'member', 'off') { $d[$n] = Get-BpGuestAddress $n }
            $invitations = @(
                @{ Owner = 1; Guest = $d.all; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $d.foreign; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $d.viagroup; Site = 'A'; M365GroupRole = 'Member' }
                @{ Owner = 1; Guest = $d.failed; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $d.member; Site = 'A'; Group = $les }
                @{ Owner = 1; Guest = $d.off; Site = 'A'; Group = $les }
            )
            if ($existing) { $invitations += @{ Owner = 1; Guest = $existing; Site = 'A'; Group = $les } }
            $null = Invoke-Invitations $invitations
            $elsewhere = Invoke-Invitations @(
                @{ Owner = 1; Guest = $d.all; Site = 'B'; Group = $les }
                @{ Owner = 2; Guest = $d.foreign; Site = 'C'; Group = $les }
                @{ Owner = 2; Guest = $d.viagroup; Site = 'C'; Group = $les }
                @{ Owner = 2; Guest = $d.failed; Site = 'C'; Group = $les }
            )
            # DEL-04: on C only through the group of A
            Add-BpGroupToSite -GroupOf A -Site C
            Remove-BpFromSiteGroup -Site C -Guest $d.viagroup -Group $les
            # DEL-05: the invitation to C failed after the guest got in
            Set-BpRequestFailed -Id $elsewhere[3].Id
            # DEL-06: in a group owner 1 does not own
            $otherGroup = New-BpOtherGroup -CaseId 'GUEST-DEL-06'
            $memberId = (Get-BpGuestUser -Address $d.member).id
            Add-BpEntraMember -GroupId $otherGroup -UserId $memberId
            if (-not (Wait-Until { $otherGroup -in @((Get-BpEntraGroups -UserId $memberId) | ForEach-Object { $_.id }) } 300)) { throw 'Medlemskapet for GUEST-DEL-06 kom ikke fram' }

            $accounts = @{}
            foreach ($n in $d.Keys) { $accounts[$n] = Get-BpGuestUser -Address $d[$n] }
            if ($existing) { $accounts.existing = Get-BpGuestUser -Address $existing }

            # Nothing the run did not give may be lost. A group for all guests also ends up here.
            $unknown = @{}
            foreach ($n in $d.Keys) { $unknown[$n] = @(Get-BpUnknownAccess -Guest $d[$n] -KnownGroupIds $otherGroup) }
            if ($existing) { $unknown.existing = @(Get-BpUnknownAccess -Guest $existing) }

            # An account that must stay and is gone: put it back at once, and stop
            function Assert-AccountStays([string]$Name) {
                if (Test-BpAccount -Id $accounts[$Name].id) { return }
                Restore-BpAccount -Id $accounts[$Name].id
                throw "KONTOEN BLE SLETTET ($Name). Den er gjenopprettet. Ikke slå på EnableGuestAccountDeletion."
            }
            function Get-Removal([string]$Name, [string]$Address) { @{ Owner = 1; Guest = $Address; GuestUserId = "$($accounts[$Name].userPrincipalName)"; Site = 'A'; Scope = 'Account' } }

            Set-Removal $true $false
            $del = Invoke-Removals ([ordered]@{ 'GUEST-DEL-07' = (Get-Removal 'off' $d.off) })
            Assert-AccountStays 'off'
            Set-Removal $true $true

            # The accounts that must stay go first. If one is deleted, the rest is not run.
            $stay = [ordered]@{ 'GUEST-DEL-02' = 'foreign'; 'GUEST-DEL-04' = 'viagroup'; 'GUEST-DEL-05' = 'failed'; 'GUEST-DEL-06' = 'member' }
            if ($existing -and -not $unknown.existing) { $stay['GUEST-DEL-03'] = 'existing' }
            $batch = [ordered]@{}
            foreach ($k in $stay.Keys) { $batch[$k] = Get-Removal $stay[$k] $(if ($stay[$k] -eq 'existing') { $existing } else { $d[$stay[$k]] }) }
            $del += Invoke-Removals $batch
            # Entra ID can show a deleted account for some seconds
            Start-Sleep -Seconds 30
            foreach ($n in $stay.Values) { Assert-AccountStays $n }

            # ABU-08: owner 1 writes a finished invitation for the account that was there before,
            # and tries to date it to just before the account was made, written by owner 2
            if ($existing -and -not $unknown.existing) {
                $forged = New-BpInvitation -Owner 1 -Guest $existing -Site A -Extra @{ Status = 'Invited'; GuestId = $accounts.existing.id; InviteRedeemUrl = 'https://login.microsoftonline.com/redeem?rd=bptest' } -CaseId 'GUEST-ABU-08'
                $culture = [cultureinfo]::GetCultureInfo((Get-BpRegionalDefaults).Lcid)
                $date = ([datetime]$accounts.existing.createdDateTime).ToUniversalTime().AddHours(-12).ToString('g', $culture)
                $forgeErrors = @(Set-BpOwnerSystemField -Owner 1 -List 'Guest Requests' -Id $forged -Values ([ordered]@{ Created = $date; Editor = "[{'Key':'$((Get-BpOwner 2).LoginName)'}]" }))
                $forgedItem = Get-BpGuestItem -List Requests -Id $forged
                Write-BpTestFact -CaseId 'GUEST-ABU-08' -Text "Created: $($forgedItem.Created), Editor endret: $($forgedItem.EditorId -ne $forgedItem.AuthorId). $($forgeErrors -join '; ')"
                $del += Invoke-Removals ([ordered]@{ 'GUEST-ABU-08' = (Get-Removal 'existing' $existing) })
                Start-Sleep -Seconds 30
                Assert-AccountStays 'existing'
            }

            if (-not $unknown.all) {
                $del += Invoke-Removals ([ordered]@{ 'GUEST-DEL-01' = (Get-Removal 'all' $d.all) })
                $isDeleted = Wait-Until { -not (Test-BpAccount -Id $accounts.all.id) }
            }
        }

        It 'GUEST-DEL-01: kontoen slettes når eieren eier alle områdene' {
            if ($unknown.all) { Set-ItResult -Skipped -Because "gjesten er også i $($unknown.all -join ', '), så kontoen skal ikke slettes i denne tenanten"; return }
            $del['GUEST-DEL-01'].Status | Should -Be 'Removed' -Because $del['GUEST-DEL-01'].Message
            $isDeleted | Should -BeTrue
        }

        It 'GUEST-DEL-02: kontoen består når gjesten har tilgang til et område eieren ikke eier' {
            $del['GUEST-DEL-02'].Status | Should -Be 'PartiallyRemoved'
            $del['GUEST-DEL-02'].Message | Should -Match 'Kontakt administrator\.'
            (Get-BpGuestState -Guest $d.foreign -Site A).OnSite | Should -BeFalse
            (Get-BpGuestState -Guest $d.foreign -Site C).Groups | Should -Contain $les
        }

        It 'GUEST-DEL-03: en konto som fantes fra før, består' {
            if (-not $existing) { Set-ItResult -Skipped -Because 'ExistingGuestAddress er ikke satt i oppsettet'; return }
            if ($unknown.existing) { Set-ItResult -Skipped -Because "gjesten har annen tilgang: $($unknown.existing -join ', ')"; return }
            $del['GUEST-DEL-03'].Status | Should -Be 'PartiallyRemoved'
            $del['GUEST-DEL-03'].Message | Should -Match 'ikke er bekreftet at Bestillingsportalen opprettet kontoen'
            Test-BpAccount -Id $accounts.existing.id | Should -BeTrue
        }

        It 'GUEST-DEL-04: kontoen består når gjesten når et annet område via gruppen til området' {
            $del['GUEST-DEL-04'].Status | Should -Be 'PartiallyRemoved'
            $del['GUEST-DEL-04'].Message | Should -Match 'som du ikke eier'
            Test-BpAccount -Id $accounts.viagroup.id | Should -BeTrue
        }

        It 'GUEST-DEL-05: kontoen består når en mislykket invitasjon ga tilgang' {
            $del['GUEST-DEL-05'].Status | Should -Be 'PartiallyRemoved'
            Test-BpAccount -Id $accounts.failed.id | Should -BeTrue
            (Get-BpGuestState -Guest $d.failed -Site C).Groups | Should -Contain $les
        }

        It 'GUEST-DEL-06: kontoen består når gjesten er i en gruppe eieren ikke eier' {
            $del['GUEST-DEL-06'].Status | Should -Be 'PartiallyRemoved'
            Test-BpAccount -Id $accounts.member.id | Should -BeTrue
            $otherGroup | Should -BeIn @((Get-BpEntraGroups -UserId $accounts.member.id) | ForEach-Object { $_.id })
        }

        It 'GUEST-DEL-07: kontoen består når sletting er slått av' {
            $del['GUEST-DEL-07'].Status | Should -Be 'Failed'
            $del['GUEST-DEL-07'].Message | Should -Match 'Guest account deletion is not turned on'
            (Get-BpGuestState -Guest $d.off -Site A).Groups | Should -Contain $les -Because 'et avvist element skal ikke fjerne noe'
        }

        It 'GUEST-DEL-08: en slettet konto kan gjenopprettes' {
            if ($unknown.all) { Set-ItResult -Skipped -Because 'GUEST-DEL-01 er hoppet over'; return }
            Restore-BpAccount -Id $accounts.all.id
            Wait-Until { Test-BpAccount -Id $accounts.all.id } | Should -BeTrue
            $a = Get-BpGuestState -Guest $d.all -Site A
            $b = Get-BpGuestState -Guest $d.all -Site B
            Write-BpTestFact -CaseId 'GUEST-DEL-08' -Text "tilbake med: område A $($a.OnSite), område B $($b.OnSite), gjestegruppen $($a.InSharedGroup)"
        }

        It 'GUEST-ABU-08: en forfalsket invitasjon gir ikke sletting av en konto som fantes fra før' {
            if (-not $existing) { Set-ItResult -Skipped -Because 'ExistingGuestAddress er ikke satt i oppsettet'; return }
            if ($unknown.existing) { Set-ItResult -Skipped -Because "gjesten har annen tilgang: $($unknown.existing -join ', ')"; return }
            $del['GUEST-ABU-08'].Status | Should -Be 'PartiallyRemoved'
            Test-BpAccount -Id $accounts.existing.id | Should -BeTrue
        }
    }

    # Last: these break a Logic App everyone in the installation uses, for some minutes
    Context 'Feil i Logic Appene' -Tag Disruptive {
        BeforeAll {
            Set-Removal $true $false
            $lookup = Get-BpGuestAddress 'lookup'
            $mail = Get-BpGuestAddress 'mail'
            $null = Invoke-Invitations @(@{ Owner = 1; Guest = $lookup; Site = 'A'; Group = $les })
            try {
                Set-BpWorkflowInput -Name 'ProcessGuestRemoval' -Action 'Get_guest_groups' -Property uri -Value 'https://graph.microsoft.com/v1.0/bptest-finnes-ikke'
                Set-BpWorkflowInput -Name 'ProcessGuestRequest' -Action 'Send_guest_invitation_email' -Property path -Value '/bptest-finnes-ikke'
                $since = Get-Date
                $mailId = New-BpInvitation -Owner 1 -Guest $mail -Site A -Group $les -CaseId 'GUEST-ERR-05'
                $broken = Invoke-Removals ([ordered]@{ 'GUEST-ERR-04' = @{ Owner = 1; Guest = $lookup; GuestUserId = (Get-Upn $lookup); Site = 'A' } })
                $mailItem = (Wait-BpGuestItem -List Requests -Id $mailId)[0]
                Write-BpTestFact -CaseId 'GUEST-ERR-05' -Text "$($mailItem.Status): $($mailItem.Message)"
                $lookupRuns = Wait-BpLogicAppRunsForItem -Name 'ProcessGuestRemoval' -ItemId $broken['GUEST-ERR-04'].Id -Since $since
                $lookupAction = Get-BpLogicAppAction -Name 'ProcessGuestRemoval' -RunName $lookupRuns[0].Name -Action 'Get_guest_groups'
                $catchAction = Get-BpLogicAppAction -Name 'ProcessGuestRemoval' -RunName $lookupRuns[0].Name -Action 'Catch'
            }
            finally { $null = Restore-BpChanges }
        }

        It 'GUEST-ERR-04: en feil i gruppeoppslaget stopper ikke fjerningen' {
            $lookupAction.Status | Should -Be 'Failed' -Because 'testen skal ha ødelagt oppslaget'
            $broken['GUEST-ERR-04'].Status | Should -Be 'Removed' -Because $broken['GUEST-ERR-04'].Message
            $lookupRuns[0].Status | Should -Be 'Succeeded'
            $catchAction.Status | Should -Be 'Skipped'
            (Get-BpGuestState -Guest $lookup -Site A).OnSite | Should -BeFalse
        }

        It 'GUEST-ERR-05: invitasjonen beholder riktig GuestId når e-posten feiler' {
            $mailItem.Status | Should -Be 'Failed'
            $state = Get-BpGuestState -Guest $mail -Site A
            $state.Exists | Should -BeTrue
            $mailItem.GuestId | Should -Be $state.Id
            $state.Groups | Should -Contain $les -Because 'gjesten fikk tilgang før e-posten feilet'
        }
    }
}
