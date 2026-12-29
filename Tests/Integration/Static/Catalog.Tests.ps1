# The test catalog (Catalog.psd1) and the tests must agree: every case that is not planned
# has exactly one It, in the folder for its level, under a Describe with its tags.

Describe 'Testkatalogen' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        $catalog = Import-PowerShellDataFile -LiteralPath (Join-Path $root 'Catalog.psd1')
        $levels = @{ Static = 'STAT'; Install = 'INST'; Provisioning = 'PROV'; Guests = 'GUEST'; Upgrade = 'UPG'; Manual = 'MAN' }
        $folders = @{ Static = 'Static'; Install = 'Install'; Provisioning = 'Provisioning'; Guests = 'Guests' }

        # Every It in the test files: its name, the file's level folder, and the tags of the
        # Describe and Context blocks around it.
        $its = foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -Filter '*.Tests.ps1') {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($cmd in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'It' }, $true)) {
                $first = $cmd.CommandElements[1]
                $name = if ($first -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $first.Value } else { $first.Extent.Text.Trim('"', "'") }
                $tags = @()
                for ($p = $cmd.Parent; $p; $p = $p.Parent) {
                    if ($p -isnot [System.Management.Automation.Language.CommandAst] -or $p.GetCommandName() -notin 'Describe', 'Context') { continue }
                    $elements = $p.CommandElements
                    for ($i = 0; $i -lt $elements.Count - 1; $i++) {
                        if ($elements[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and $elements[$i].ParameterName -eq 'Tag') {
                            $tags += @($elements[$i + 1].FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) | ForEach-Object Value)
                        }
                    }
                }
                [pscustomobject]@{ Name = $name; Id = ($name -split ':')[0]; Folder = $file.Directory.Name; File = $file.Name; Tags = $tags }
            }
        }
    }

    It 'STAT-CAT-01: hver rad er komplett og har en unik ID med riktig prefiks' {
        $catalog.Cases.Count | Should -BeGreaterThan 0
        $problems = foreach ($c in $catalog.Cases) {
            foreach ($k in 'Id', 'Level', 'Title', 'Changes', 'Expected', 'Cleanup') {
                if (-not "$($c[$k])".Trim()) { "$($c.Id): $k mangler" }
            }
            if (@($c.Guards | Where-Object { "$_".Trim() }).Count -eq 0) { "$($c.Id): Guards mangler" }
            if ($c.Level -notin $levels.Keys) { "$($c.Id): ukjent nivå '$($c.Level)'" }
            elseif ($c.Id -notmatch "^$($levels[$c.Level])-[A-Z0-9]+-\d{2}$") { "$($c.Id): ID-en passer ikke til nivået $($c.Level)" }
            foreach ($t in @($c.Tags)) { if ($t -and $t -notin 'Disruptive', 'TenantWide', 'AccountDeletion', 'Attended') { "$($c.Id): ukjent tagg '$t'" } }
            foreach ($g in @($c.Guards)) { if ("$g" -notmatch '^(F\d+|#\d+|GHSA(-[0-9a-z]{4}){3}|testsettet)$') { "$($c.Id): ukjent funn eller PR '$g'" } }
            if ($c.Level -in 'Upgrade', 'Manual' -and -not $c.Planned) { "$($c.Id): $($c.Level) er ikke automatisert ennå, så raden må ha Planned = `$true" }
        }
        $duplicates = @($catalog.Cases | Group-Object { $_.Id } | Where-Object Count -gt 1 | ForEach-Object Name)
        @($problems) + @($duplicates | ForEach-Object { "$_ står flere ganger" }) | Should -BeNullOrEmpty
    }

    It 'STAT-CAT-02: hver rad har nøyaktig én test, og hver test har en rad' {
        $problems = @()
        $ids = @($catalog.Cases | ForEach-Object { $_.Id })
        foreach ($c in @($catalog.Cases | Where-Object { -not $_.Planned })) {
            $found = @($its | Where-Object Id -eq $c.Id)
            if ($found.Count -ne 1) { $problems += "$($c.Id): $($found.Count) It-blokker"; continue }
            if ($found[0].Folder -ne $folders[$c.Level]) { $problems += "$($c.Id): ligger i $($found[0].Folder), ikke $($folders[$c.Level])" }
            foreach ($t in @($c.Level) + @($c.Tags | Where-Object { $_ })) {
                if ($t -notin $found[0].Tags) { $problems += "$($c.Id): blokken rundt mangler taggen $t" }
            }
            foreach ($t in @($found[0].Tags | Where-Object { $_ -in 'Disruptive', 'TenantWide', 'AccountDeletion', 'Attended' })) {
                if ($t -notin @($c.Tags)) { $problems += "$($c.Id): har taggen $t, men katalogen har den ikke" }
            }
        }
        foreach ($it in $its) {
            if ($it.Name -notmatch '^[A-Z]+(-[A-Z0-9]+)+: ') { $problems += "$($it.File): '$($it.Name)' begynner ikke med en ID og kolon" }
            elseif ($it.Id -notin $ids) { $problems += "$($it.File): $($it.Id) står ikke i katalogen" }
            elseif (($catalog.Cases | Where-Object Id -eq $it.Id).Planned) { $problems += "$($it.Id) er planlagt i katalogen, men har en test" }
        }
        $problems | Should -BeNullOrEmpty
    }

    It 'STAT-CAT-03: hvert rettet funn står på minst én rad' {
        $catalog.FixedFindings.Count | Should -BeGreaterThan 0
        $guarded = @($catalog.Cases | ForEach-Object { @($_.Guards) })
        @($catalog.FixedFindings | Where-Object { $_ -notin $guarded }) | Should -BeNullOrEmpty
    }
}
