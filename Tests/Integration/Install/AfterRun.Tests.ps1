# The installation after the run: everything the tests changed must be back as it was.
# Runs last, after the Provisioning tests. Only reads, apart from putting back what is not
# back yet.

Describe 'Etter kjøringen' -Tag Install {
    BeforeAll {
        if (-not (Get-Module BP.TestKit)) { throw 'Kjør testene med Invoke-BpIntegrationTests.ps1.' }
        $run = Get-BpTestRun
    }

    It 'INST-SNAP-02: installasjonen er som før kjøringen' {
        $beforePath = Join-Path $run.Folder 'snapshot-before.json'
        if (-not (Test-Path -LiteralPath $beforePath)) { Set-ItResult -Skipped -Because 'INST-SNAP-01 tok ikke noe øyeblikksbilde før kjøringen'; return }

        $null = Restore-BpChanges
        # Both snapshots are read back from their files, so a value goes through the same steps
        $afterPath = Join-Path $run.Folder 'snapshot-after.json'
        Save-BpSnapshot -Snapshot (Get-BpSnapshot) -Path $afterPath

        # What the run made itself is in the ledger, and is left for cleanup
        $ledger = Get-BpLedger -Path $run.LedgerPath
        $ignoreRows = @($ledger | Where-Object Kind -eq 'ListItem' | ForEach-Object { "$($_.List)|$($_.Id)" })
        $ignorePages = @($ledger | Where-Object Kind -eq 'Page' | ForEach-Object { Split-Path -Leaf $_.Url })
        $diff = Compare-BpSnapshot -Before (Read-BpSnapshot -Path $beforePath) -After (Read-BpSnapshot -Path $afterPath) -IgnoreRows $ignoreRows -IgnorePages $ignorePages
        $diff | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $run.Folder 'snapshot-diff.json') -Encoding utf8

        $info = @($diff | Where-Object Severity -eq 'INFO')
        $errors = @($diff | Where-Object Severity -eq 'FEIL' | ForEach-Object { "$($_.What): $($_.Detail)" })
        Write-BpTestFact -CaseId 'INST-SNAP-02' -Text $(if ($diff.Count -eq 0) { 'Ingen forskjeller' } else { "$($errors.Count) FEIL, $($info.Count) INFO (se snapshot-diff.json)" })
        $errors | Should -BeNullOrEmpty
    }
}
