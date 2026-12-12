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
