# Guest removal: only owners of a site can remove guests from it, and the result never claims
# more than the runbook has read back. RemoveGuestFromSite.ps1 runs against the fake tenant in
# Fakes/RemoveGuestFromSite.Scenarios.ps1.

Describe 'Fjerning av gjester' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $runbooks = Join-Path $root '..' '..' 'Source' 'Runbooks'
        $RunbookPath = Join-Path $runbooks 'RemoveGuestFromSite.ps1'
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

    It 'STAT-GUEST-10: eierkontrollen er lik i AddGuestToSite og RemoveGuestFromSite' {
        $add = Get-FunctionText 'AddGuestToSite.ps1'
        $remove = Get-FunctionText 'RemoveGuestFromSite.ps1'
        foreach ($name in 'ConvertTo-Text', 'Get-EntraUserId', 'Get-AuthorObjectId', 'Test-AuthorInEntraGroup', 'Test-PrincipalIsAuthor', 'Get-SiteOwnerReason') {
            $add[$name] | Should -Not -BeNullOrEmpty -Because "AddGuestToSite.ps1 skal ha $name"
            $remove[$name] | Should -BeExactly $add[$name] -Because "$name skal være lik i begge runbookene"
        }
    }
}
