# CreateGroupWithLanguage.ps1 without Azure: the functions are taken out of the runbook and
# run against a fake Graph. Start-Sleep and Invoke-Graph are replaced in each test.

Describe 'CreateGroupWithLanguage' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $runbook = Join-Path $root '..' '..' 'Source' 'Runbooks' 'CreateGroupWithLanguage.ps1'
        $text = Get-BpScriptText -Path $runbook -Variable 'notFoundPauses' -Function 'Log', 'Get-ErrorText', 'Test-NotFound', 'Test-BadRequest', 'Invoke-WithNotFoundRetry', 'Remove-GroupsPermanently'
        . ([scriptblock]::Create($text))

        # As PnP.PowerShell 3.x words a Graph error
        $notFound = "Call to Microsoft Graph URL https://graph.microsoft.com/v1.0/groups/abc failed with status code NotFound: Resource 'abc' does not exist or one of its queried reference-property objects are not present."
        $badRequest = "Call to Microsoft Graph URL https://graph.microsoft.com/v1.0/groups failed with status code BadRequest: Property 'classification' value 'Hemmelig' is not valid."
    }

    BeforeEach {
        $sleeps = [System.Collections.Generic.List[int]]::new()
        $calls = [System.Collections.Generic.List[string]]::new()
        function Start-Sleep([int]$Seconds) { $sleeps.Add($Seconds) }
    }

    It 'STAT-F08-01: to svar med 404 gir tre forsøk med 5 og 10 sekunders pause' {
        function Invoke-Graph([string]$Method, [string]$Url, $Content) {
            $calls.Add("$Method $Url")
            if ($calls.Count -le 2) { throw [Exception]::new($notFound) }
            if ($Method -eq 'Get') { return [pscustomobject]@{ id = 'abc' } }
        }
        $chunk = @('https://graph.microsoft.com/v1.0/directoryObjects/u1')
        $out = @(Invoke-WithNotFoundRetry 'Adding members' { Invoke-Graph Patch 'v1.0/groups/abc' @{ 'members@odata.bind' = [string[]]$chunk } | Out-Null })

        $calls.Count | Should -Be 3
        @($sleeps) | Should -Be @(5, 10)
        $out.Count | Should -Be 3
        $out[0] | Should -Match 'Adding members got 404 from Graph on attempt 1 of 6, trying again in 5 s'
        $out[1] | Should -Match 'attempt 2 of 6, trying again in 10 s'
        $out[2] | Should -Match 'Adding members succeeded on attempt 3$'

        # A result reaches the caller through a script variable, and only log lines are output
        $calls.Clear(); $sleeps.Clear()
        $script:group = $null
        $out = @(Invoke-WithNotFoundRetry 'Reading the group' { $script:group = Invoke-Graph Get 'v1.0/groups/abc' })
        $script:group.id | Should -Be 'abc'
        $out.Count | Should -Be 3
    }

    It 'STAT-F08-02: en annen feil enn 404 kastes med en gang, uendret' {
        function Invoke-Graph { $calls.Add('call'); throw [Exception]::new('Forbidden: Insufficient privileges') }
        $caught = $null
        try { Invoke-WithNotFoundRetry 'Adding members' { Invoke-Graph Patch 'x' | Out-Null } | Out-Null } catch { $caught = Get-ErrorText $_ }
        $calls.Count | Should -Be 1
        $sleeps.Count | Should -Be 0
        $caught | Should -Be 'Exception: Forbidden: Insufficient privileges'
    }

    It 'STAT-F08-03: 404 som ikke går over, gir seks forsøk og så den opprinnelige feilen' {
        function Invoke-Graph { $calls.Add('call'); throw [Exception]::new($notFound) }
        $caught = $null
        try { Invoke-WithNotFoundRetry 'Adding members' { Invoke-Graph Patch 'x' | Out-Null } | Out-Null } catch { $caught = Get-ErrorText $_ }
        $calls.Count | Should -Be 6
        ($sleeps | Measure-Object -Sum).Sum | Should -Be 80
        $caught | Should -Be "Exception: $notFound"
    }

    It 'STAT-F08-04: opprydningen tar ikke 404 for en ny gruppe som at den er borte' {
        $script:deletedGroupIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $states = [System.Collections.Generic.Queue[string]]::new([string[]]@('Gone', 'Gone', 'Live', 'Deleted', 'Gone'))
        function Get-GroupState([string]$Id) { $states.Dequeue() }
        function Invoke-Graph([string]$Method, [string]$Url, $Content) { $calls.Add("$Method $Url") }

        $left = Remove-GroupsPermanently @('g1')
        @($left).Count | Should -Be 0
        @($calls) | Should -Be @('Delete v1.0/groups/g1', 'Delete v1.0/directory/deletedItems/g1')
        $sleeps.Count | Should -Be 4

        # A group the runbook has seen deleted is gone at once, whatever the case of its id
        $states.Enqueue('Gone')
        $sleeps.Clear()
        $left = Remove-GroupsPermanently @('G1')
        $left.Count | Should -Be 0
        $sleeps.Count | Should -Be 0

        # A group Graph never sees is reported as not confirmed, not taken as gone
        function Get-GroupState([string]$Id) { 'Gone' }
        function Get-Date { [datetime]::new(2026, 12, 11).AddSeconds($sleeps.Count * 5) }
        $sleeps.Clear()
        $left = Remove-GroupsPermanently @('g2') 30
        @($left) | Should -Be @('g2')
    }

    It 'STAT-F10-01: Test-BadRequest kjenner igjen 400 fra Graph og ingenting annet' {
        $record = { param($Message, $Inner) $ex = if ($Inner) { [Exception]::new('Wrapper', [Exception]::new($Message)) } else { [Exception]::new($Message) }; [System.Management.Automation.ErrorRecord]::new($ex, 'x', 'NotSpecified', $null) }
        Test-BadRequest (& $record $badRequest) | Should -BeTrue
        Test-BadRequest (& $record $badRequest -Inner $true) | Should -BeTrue
        Test-BadRequest (& $record 'Response status code does not indicate success: 400 (Bad Request).') | Should -BeTrue
        Test-BadRequest (& $record 'failed with status code 400') | Should -BeTrue
        Test-BadRequest (& $record $notFound) | Should -BeFalse
        Test-BadRequest (& $record 'failed with status code Forbidden: Insufficient privileges') | Should -BeFalse
        Test-BadRequest (& $record 'The request timed out after 4000 ms') | Should -BeFalse
        Test-NotFound (& $record $badRequest) | Should -BeFalse
    }

    It 'STAT-F10-02: runbooken stopper ved første BadRequest og forklarer ClassificationList' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $runbook).Path, [ref]$null, [ref]$null)
        # The catch around POST /groups: it calls Test-BadRequest and throws, so no more
        # candidates are tried
        $tries = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.TryStatementAst] -and $n.Body.Extent.Text -match "Invoke-Graph Post 'v1\.0/groups'" }, $true))
        $tries.Count | Should -BeGreaterThan 0
        $post = $tries | Sort-Object { $_.Extent.Text.Length } | Select-Object -First 1
        $catch = $post.CatchClauses[0].Body
        $check = $catch.Find({ param($n) $n -is [System.Management.Automation.Language.IfStatementAst] -and $n.Clauses[0].Item1.Extent.Text -match '^Test-BadRequest \$_$' }, $true)
        $check | Should -Not -BeNullOrEmpty
        $thenText = $check.Clauses[0].Item2.Extent.Text
        $thenText | Should -Match 'throw \$badRequestReason'
        $thenText | Should -Match '400 Bad Request'
        $thenText | Should -Match 'ClassificationList'
        # The outer catch deletes the candidates and throws the same reason, not a generic one
        $ast.Extent.Text | Should -Match 'if \(\$badRequestReason\) \{ throw \$badRequestReason \}'
    }
}

# The step WaitForHubSiteDesign in ConfigureSpace.ps1, run through the real Invoke-Step
# against a fake SharePoint. The fakes check that each cmdlet is called on the right
# connection, and Connect-Admin and Connect-Site write a line, as Connect-WithRetry does
# after a failed attempt: a line that ends up in a return value breaks the tests.
Describe 'ConfigureSpace: WaitForHubSiteDesign' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $runbook = Join-Path $root '..' '..' 'Source' 'Runbooks' 'ConfigureSpace.ps1'
        $workaround = Join-Path $root '..' '..' 'Source' 'Scripts' 'provisioning-workaround' 'New-PPSiteWithLanguageRetry.ps1'
        $text = Get-BpScriptText -Path $runbook -Variable 'projectSiteDesignTitle', 'setupWizard' -Function 'Set-SpaceCreationFailed', 'Skip-Step', 'Invoke-Step', 'Get-FailedSiteDesignAction', 'Get-SetupWizardAction', 'Set-SingleSetupWizard', 'JoinOrRegisterHubSite', 'WaitForHubSiteDesign', 'ApplySiteDesign'
        . ([scriptblock]::Create($text))

        # Names the runbook does not use. The fakes run inside its functions, so a name like
        # $design would give them the runbook's own variable.
        $testDesign = '11111111-1111-1111-1111-111111111111'
        $otherDesign = '22222222-2222-2222-2222-222222222222'
        $testHub = '33333333-3333-3333-3333-333333333333'
        $testSite = '44444444-4444-4444-4444-444444444444'
        $otherSite = '55555555-5555-5555-5555-555555555555'
        $wizardId = 'ce34553d-ab47-4107-8dd1-e980d953996d'

        function New-Wizard([string]$Id, [int]$Sequence, [string]$Scope = 'Web') {
            [pscustomobject]@{ Id = $Id; Sequence = $Sequence; Scope = $Scope; ClientSideComponentId = [guid]$wizardId }
        }
        function Assert-Context([string]$Expected) {
            if ($sp.Context -ne $Expected) { throw "Fake SharePoint: the connection is '$($sp.Context)', not '$Expected'" }
        }

        function Start-Sleep([int]$Seconds) { $sp.Sleeps.Add($Seconds); $sp.Log.Add("sleep $Seconds") }
        function Connect-Admin { $sp.Context = 'admin'; $sp.Connects++; Write-Output 'Connection warm-up (admin)' }
        function Connect-Site { $sp.Context = 'site'; $sp.Connects++; Write-Output 'Connection warm-up (site)' }
        function Get-PnPHubSite { Assert-Context admin; [pscustomobject]@{ SiteId = [guid]$testHub; SiteUrl = 'https://contoso.sharepoint.com/sites/hub'; SiteDesignId = $sp.HubDesign } }
        function Get-PnPSiteDesign {
            Assert-Context admin
            [pscustomobject]@{ Id = [guid]$otherDesign; Title = 'Prosjektområde' }
            if ($sp.DesignTitle) { [pscustomobject]@{ Id = [guid]$testDesign; Title = $sp.DesignTitle } }
        }
        function Get-PnPSite { Assert-Context site; [pscustomobject]@{ Id = [guid]$testSite } }
        # Poll n (from 1) sees the run when n >= RunAt, and the task is queued until then
        function Get-PnPSiteDesignRun([string]$WebUrl) {
            Assert-Context admin
            $WebUrl | Should -Be $siteUrl
            $sp.Polls++
            if ($sp.Polls -in $sp.PollErrors) { throw 'The operation has timed out' }
            [pscustomobject]@{ Id = [guid]::NewGuid(); SiteDesignId = [guid]$otherDesign }
            if ($sp.RunAt -and $sp.Polls -ge $sp.RunAt) { [pscustomobject]@{ Id = [guid]::NewGuid(); SiteDesignId = [guid]$testDesign } }
        }
        function Get-PnPSiteDesignTask([string]$WebUrl) {
            Assert-Context admin
            $WebUrl | Should -Be $siteUrl
            $sp.Tasks
            if ($sp.QueuedUntil -gt $sp.Polls) { [pscustomobject]@{ Id = 'own'; SiteId = [guid]$testSite; SiteDesignId = [guid]$testDesign } }
        }
        function Remove-PnPSiteDesignTask([string]$Identity, [switch]$Force) {
            Assert-Context admin
            $Force | Should -BeTrue
            $sp.Log.Add("remove task $Identity")
            $sp.Tasks = @($sp.Tasks | Where-Object Id -ne $Identity)
        }
        # TenantSiteScriptActionStatus: OutcomeCode and ActionTitle
        function Get-PnPSiteDesignRunStatus($Run) {
            Assert-Context admin
            $sp.StatusReads++
            "$($Run.SiteDesignId)" | Should -Be $testDesign
            foreach ($a in $sp.Actions) { [pscustomobject]@{ ActionTitle = $a[0]; OutcomeCode = $a[1]; OutcomeText = $a[2] } }
        }
        # TenantSiteScriptActionResult: Outcome and Title
        function Invoke-PnPSiteDesign([string]$Identity, [string]$WebUrl) {
            Assert-Context admin
            $Identity | Should -Be $testDesign
            $WebUrl | Should -Be $siteUrl
            $sp.Direct++
            $sp.Log.Add('direct')
            if ($sp.Direct -le $sp.DirectFailures) { throw "Direct error $($sp.Direct)" }
            foreach ($a in $sp.Actions) { [pscustomobject]@{ Title = $a[0]; Outcome = $a[1]; OutcomeText = $a[2] } }
        }
        # Only Web and Site: -Scope All returns nothing in newer versions of PnP.PowerShell
        function Get-PnPCustomAction([string]$Scope) {
            Assert-Context site
            $Scope | Should -BeIn 'Web', 'Site'
            $sp.Log.Add("read wizard $Scope")
            if ($Scope -eq 'Web') { [pscustomobject]@{ Id = 'unrelated'; Sequence = 0; Scope = 'Web'; ClientSideComponentId = [guid]$otherDesign } }
            $sp.Wizards | Where-Object Scope -eq $Scope
        }
        function Add-PnPCustomAction($Title, $Name, $Location, $ClientSideComponentId, $ClientSideComponentProperties, $Scope) {
            Assert-Context site
            if ($sp.AddFails) { throw 'Access denied' }
            $sp.Added.Add(@{} + $PSBoundParameters)
            $sp.Wizards += New-Wizard 'added' 0 $Scope
        }
        function Remove-PnPCustomAction($Identity, [string]$Scope, [switch]$Force) {
            Assert-Context site
            $Force | Should -BeTrue
            $sp.Log.Add("remove wizard $Identity $Scope")
            $sp.Wizards = @($sp.Wizards | Where-Object { -not ($_.Id -eq $Identity -and $_.Scope -eq $Scope) })
        }

        # Runs the step as the runbook does, and returns its row in the step summary
        function Invoke-TestStep {
            $ErrorActionPreference = 'Stop'
            $sp.Output = @(Invoke-Step 'WaitForHubSiteDesign' 2>$null)
            return $script:stepResults[-1]
        }
    }

    BeforeEach {
        $siteUrl = 'https://contoso.sharepoint.com/sites/x'
        $joinHub = 'True'; $joinHubEnabled = $true
        $spaceTypeInternal = 'Project'
        $hubSiteId = $testHub
        $script:stepResults = @([pscustomobject]@{ Step = 'JoinOrRegisterHubSite'; Status = 'Succeeded'; Detail = $null })
        $script:errorMessages = @(); $script:hasErrors = $false; $script:currentStepSkipReason = $null
        $script:runsBeforeHubJoin = @(); $script:hubHasSetupWizard = $false
        # As default: the design ran from the queue before the first check, and all is well
        $sp = @{
            Context = ''; Connects = 0; Output = @()
            Sleeps = [System.Collections.Generic.List[int]]::new(); Log = [System.Collections.Generic.List[string]]::new()
            HubDesign = [guid]$testDesign; DesignTitle = 'Prosjektområde'
            Polls = 0; PollErrors = @(); RunAt = 1; QueuedUntil = 0; Tasks = @()
            Direct = 0; DirectFailures = 0; StatusReads = 0
            Actions = @(, @('Add the setup wizard', 'Success', ''))
            Wizards = @(New-Wizard 'w1' 0); Added = [System.Collections.Generic.List[object]]::new(); AddFails = $false
        }
    }

    It 'STAT-HSD-01: området kobles ikke til en hub: steget hoppes over uten å koble til' {
        $joinHubEnabled = $false
        (Invoke-TestStep).Status | Should -Be 'Skipped'
        $joinHubEnabled = $true; $spaceTypeInternal = 'Hub Site'
        (Invoke-TestStep).Status | Should -Be 'Skipped'
        $spaceTypeInternal = 'Project'; $hubSiteId = ''
        (Invoke-TestStep).Status | Should -Be 'Skipped'
        # The join itself failed: SharePoint has queued nothing, and that step has failed the request
        $hubSiteId = $testHub
        $script:stepResults[0].Status = 'Failed'
        (Invoke-TestStep).Status | Should -Be 'Skipped'
        $sp.Connects | Should -Be 0
        $sp.Sleeps.Count | Should -Be 0
    }

    It 'STAT-HSD-02: hub uten områdemal: steget hoppes over uten å vente' {
        foreach ($empty in $null, '', [guid]::Empty) {
            $sp.HubDesign = $empty
            (Invoke-TestStep).Status | Should -Be 'Skipped'
        }
        # The hub refers to a site design that is deleted: there is nothing to wait for or run
        $sp.HubDesign = [guid]$testDesign; $sp.DesignTitle = $null
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Skipped'
        $r.Detail | Should -Match $testDesign
        $sp.Polls | Should -Be 0
        $sp.Direct | Should -Be 0
        $sp.Sleeps.Count | Should -Be 0
    }

    It 'STAT-HSD-03: malen er kjørt fra køen før første sjekk: ingen venting' {
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        $sp.Sleeps.Count | Should -Be 0
        $sp.Direct | Should -Be 0
        $sp.Added.Count | Should -Be 0
        $sp.Wizards.Id | Should -Be 'w1'
    }

    It 'STAT-HSD-04: steget venter til en kjøring er registrert og køen er tom, og tåler forbigående feil' {
        # Poll 1: empty queue and no run. Poll 2: error. Poll 3: a run, but still queued. Poll 4: done
        $sp.PollErrors = @(2); $sp.RunAt = 3
        $ownTask = [pscustomobject]@{ Id = 'own'; SiteId = [guid]$testSite; SiteDesignId = [guid]$testDesign }
        function Get-PnPSiteDesignTask([string]$WebUrl) { Assert-Context admin; if ($sp.Polls -eq 3) { $ownTask } }
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        $sp.Polls | Should -Be 4
        # Only the finished run is read: an empty queue without a run is not taken as done
        $sp.StatusReads | Should -Be 1
        @($sp.Sleeps) | Should -Be @(15, 15, 15)
        $sp.Direct | Should -Be 0
    }

    It 'STAT-HSD-05: hengende kø: bare egen oppgave fjernes, og malen kjøres direkte' {
        $sp.RunAt = 0
        $sp.Tasks = @(
            [pscustomobject]@{ Id = 'other-site'; SiteId = [guid]$otherSite; SiteDesignId = [guid]$testDesign }
            [pscustomobject]@{ Id = 'other-design'; SiteId = [guid]$testSite; SiteDesignId = [guid]$otherDesign }
            [pscustomobject]@{ Id = 'own'; SiteId = [guid]$testSite; SiteDesignId = [guid]$testDesign }
        )
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        # Two minutes on the queue, then the direct run, then 30 seconds before the wizard is read
        @($sp.Sleeps) | Should -Be (@(15) * 8 + 30)
        @($sp.Tasks.Id) | Should -Be @('other-site', 'other-design')
        @($sp.Log | Where-Object { $_ -ne 'sleep 15' } | Select-Object -First 4) | Should -Be @('remove task own', 'direct', 'sleep 30', 'read wizard Web')
        $sp.Direct | Should -Be 1
    }

    It 'STAT-HSD-06: direkte kjøring prøves inntil tre ganger, og så feiler steget' {
        $sp.RunAt = 0; $sp.DirectFailures = 2
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        $sp.Direct | Should -Be 3

        $sp.Direct = 0; $sp.DirectFailures = 99; $sp.Wizards = @()
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Failed'
        $r.Detail | Should -Match 'Prosjektområde'
        $r.Detail | Should -Match 'Direct error 3'
        $sp.Direct | Should -Be 3
        $script:hasErrors | Should -BeTrue
        # The wizard is still put in place, so the site can be used
        $sp.Wizards.Count | Should -Be 1
    }

    It 'STAT-HSD-07: manglende oppsettsveiviser legges på, og feiler det, feiler steget' {
        $sp.Wizards = @()
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        $sp.Added.Count | Should -Be 1
        # The same wizard as New-PPSiteWithLanguageRetry.ps1 adds
        $expected = & ([scriptblock]::Create((Get-BpScriptText -Path $workaround -Variable 'setupWizard') + "`n`$setupWizard"))
        $sp.Added[0].Count | Should -Be $expected.Count
        foreach ($k in $expected.Keys) { $sp.Added[0][$k] | Should -BeExactly $expected[$k] }

        $sp.Wizards = @(); $sp.AddFails = $true
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Failed'
        $r.Detail | Should -Match 'setup wizard.*Access denied'
    }

    It 'STAT-HSD-08: ekstra oppsettsveivisere fjernes, og den med lavest Sequence beholdes' {
        $sp.Wizards = @((New-Wizard 'w1' 20), (New-Wizard 'w2' 10), (New-Wizard 'w3' 30 'Site'))
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        @($sp.Wizards.Id) | Should -Be @('w2')
        $sp.Added.Count | Should -Be 0

        # Extra instances that do not go away fail the step
        function Remove-PnPCustomAction { }
        $sp.Wizards = @((New-Wizard 'w1' 0), (New-Wizard 'w2' 0))
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Failed'
        $r.Detail | Should -Match '2 instances'
    }

    It 'STAT-HSD-09: feilede handlinger i malen feiler steget, både fra køen og ved direkte kjøring' {
        $sp.Actions = @(@('Add the setup wizard', 'Success', ''), @('Set theme', 'NoOp', ''), @('Create list', 'Failure', 'List exists'), @('Add field', 'SucceededWithException', 'Odd'))
        foreach ($runAt in 1, 0) {
            $sp.Polls = 0; $sp.RunAt = $runAt
            $r = Invoke-TestStep
            $r.Status | Should -Be 'Failed'
            $r.Detail | Should -Match 'Create list: List exists'
            $r.Detail | Should -Not -Match 'setup wizard|Set theme|Add field'
        }
        $sp.Direct | Should -Be 1
    }

    It 'STAT-HSD-10: en annen områdemal enn Prosjektområde: veiviseren røres ikke' {
        $sp.DesignTitle = 'Avdelingsområde'; $sp.RunAt = 0; $sp.Wizards = @()
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        $sp.Direct | Should -Be 1
        $sp.Sleeps | Should -Not -Contain 30
        $sp.Added.Count | Should -Be 0
        @($sp.Log | Where-Object { $_ -match 'wizard' }).Count | Should -Be 0
    }

    It 'STAT-HSD-12: en kjøring av samme mal fra før tilknytningen regnes ikke som hubens' {
        # The logic app has applied the same design to the site already, as the request's own
        $earlier = [pscustomobject]@{ Id = [guid]::NewGuid(); SiteDesignId = [guid]$testDesign }
        $sp.Joined = $false
        function Add-PnPHubSiteAssociation($Site, $HubSite) { Assert-Context admin; $sp.Joined = $true; $sp.Polls = 0 }
        function Get-PnPSiteDesignRun([string]$WebUrl) {
            Assert-Context admin
            $sp.Polls++
            $earlier
            if ($sp.Joined -and $sp.Polls -ge 3) { [pscustomobject]@{ Id = [guid]::NewGuid(); SiteDesignId = [guid]$testDesign } }
        }
        & { $ErrorActionPreference = 'Stop'; Invoke-Step 'JoinOrRegisterHubSite' } | Out-Null
        $script:stepResults[-1].Status | Should -Be 'Succeeded' -Because $script:stepResults[-1].Detail
        $sp.Joined | Should -BeTrue
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        @($sp.Sleeps) | Should -Be @(15, 15)
        $sp.Direct | Should -Be 0

        # Runs that cannot be read before the join do not stop the join
        $sp.Joined = $false
        $script:runsBeforeHubJoin = @() # as when the runbook starts
        function Get-PnPSiteDesignRun { throw 'The operation has timed out' }
        & { $ErrorActionPreference = 'Stop'; Invoke-Step 'JoinOrRegisterHubSite' } | Out-Null
        $script:stepResults[-1].Status | Should -Be 'Succeeded' -Because $script:stepResults[-1].Detail
        $sp.Joined | Should -BeTrue

        # But then the earlier run cannot be told from a new one: no run counts, and the design
        # is run directly
        function Get-PnPSiteDesignRun { Assert-Context admin; $earlier }
        $sp.Sleeps.Clear()
        $r = Invoke-TestStep
        $r.Status | Should -Be 'Succeeded' -Because $r.Detail
        $sp.Direct | Should -Be 1
    }

    It 'STAT-HSD-13: ApplySiteDesign etterpå gir ikke dobbel oppsettsveiviser' {
        $applyPnPTemplateEnabled = $true; $siteDesignId = $testDesign
        function Invoke-PnPSiteDesign($Identity, $WebUrl) { Assert-Context admin; $sp.Direct++; $sp.Wizards += New-Wizard 'again' 5 }
        (Invoke-TestStep).Status | Should -Be 'Succeeded'
        & { $ErrorActionPreference = 'Stop'; Invoke-Step 'ApplySiteDesign' } | Out-Null
        $script:stepResults[-1].Status | Should -Be 'Succeeded' -Because $script:stepResults[-1].Detail
        $sp.Direct | Should -Be 1
        @($sp.Wizards.Id) | Should -Be @('w1')

        # Another hub: ApplySiteDesign does not touch the wizard
        $sp.DesignTitle = 'Avdelingsområde'; $sp.Wizards = @()
        $script:hubHasSetupWizard = $false
        (Invoke-TestStep).Status | Should -Be 'Succeeded'
        function Invoke-PnPSiteDesign { $sp.Direct++ }
        & { $ErrorActionPreference = 'Stop'; Invoke-Step 'ApplySiteDesign' } | Out-Null
        $sp.Direct | Should -Be 2
        $sp.Added.Count | Should -Be 0
    }

    It 'STAT-HSD-11: steget står rett etter JoinOrRegisterHubSite' {
        $steps = & ([scriptblock]::Create((& {
                        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $runbook).Path, [ref]$null, [ref]$null)
                        $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$configurationSteps' }, $true).Right.Extent.Text
                    })))
        $steps[$steps.IndexOf('JoinOrRegisterHubSite') + 1] | Should -Be 'WaitForHubSiteDesign'
    }
}
