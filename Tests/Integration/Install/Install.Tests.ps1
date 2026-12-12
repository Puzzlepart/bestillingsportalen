# The installation before the run: Test-Installation.ps1 and a snapshot to compare with
# when the run is over (AfterRun.Tests.ps1). Only reads.
#
# Run through Invoke-BpIntegrationTests.ps1, which connects to the test tenant and checks
# it before these tests start.

Describe 'Installasjonen' -Tag Install {
    BeforeAll {
        if (-not (Get-Module BP.TestKit)) { throw 'Kjør testene med Invoke-BpIntegrationTests.ps1.' }
        $run = Get-BpTestRun
    }

    It 'INST-TI-01: Test-Installation melder ingen MISSING' {
        $ti = Invoke-BpTestInstallation -Label 'start' -Arguments @($run.Config.TestInstallationArguments)
        $ti.Summary | Should -Not -BeNullOrEmpty -Because "Test-Installation.ps1 skal skrive sjekklisten (se $($ti.LogPath))"
        $missing = @($ti.Items | Where-Object Status -eq 'MISSING' | ForEach-Object { $_.Name })
        $warnings = @($ti.Items | Where-Object Status -in 'WARNING', 'UNKNOWN' | ForEach-Object { $_.Name })
        Write-BpTestFact -CaseId 'INST-TI-01' -Text ("{0} missing, {1} warning(s), {2} ok, {3} skipped{4}{5}" -f $ti.Summary.Missing, $ti.Summary.Warnings, $ti.Summary.Ok, $ti.Summary.Skipped,
            $(if ($missing) { ". MISSING: $($missing -join ', ')" }), $(if ($warnings) { ". WARNING: $($warnings -join ', ')" }))
        $missing | Should -BeNullOrEmpty
        $ti.Summary.Missing | Should -Be 0
        $ti.ExitCode | Should -Be 0
    }

    It 'INST-SNAP-01: øyeblikksbilde av innstillinger, lister og konfigurasjonsrader' {
        $snapshot = Get-BpSnapshot
        Save-BpSnapshot -Snapshot $snapshot -Path (Join-Path $run.Folder 'snapshot-before.json')
        @(Get-BpExpectedLists | Where-Object { -not $snapshot.Lists.Contains($_) }) | Should -BeNullOrEmpty
        $snapshot.Settings.Count | Should -BeGreaterThan 0
        Write-BpTestFact -CaseId 'INST-SNAP-01' -Text "$($snapshot.Settings.Count) innstillinger, $($snapshot.Lists.Count) lister, $(@($snapshot.Rows.Keys | ForEach-Object { $snapshot.Rows[$_].Count }) -join '/') rader i $($snapshot.Rows.Keys -join '/')"
    }
}
