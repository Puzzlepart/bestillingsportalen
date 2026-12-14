# The repository is public, and the test tenant is a real company tenant. Nothing from it -
# ids, addresses, names - may end up in Tests/Integration. The local configuration and the
# reports, where those details belong, stay out of git.

Describe 'Tenant-detaljer' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        $repo = (Resolve-Path (Join-Path $root '..' '..')).Path
        $git = Get-Command git -ErrorAction SilentlyContinue
        $isRepo = $git -and (& git -C $repo rev-parse --is-inside-work-tree 2>$null) -eq 'true'

        # The files of the test set as git sees them: tracked and new, not ignored. Without
        # git, every file except the local configuration and the reports.
        $files = if ($isRepo) {
            @(& git -C $repo ls-files --cached --others --exclude-standard -- 'Tests/Integration' | ForEach-Object { Join-Path $repo $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
        }
        else {
            @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Name -notlike 'tests.local*' -and $_.FullName -notmatch '[\\/]reports[\\/]' } | ForEach-Object FullName)
        }
        $texts = @{}
        foreach ($f in $files) { $texts[$f.Substring($repo.Length + 1)] = Get-Content -LiteralPath $f -Raw -Encoding utf8 }

        # The GUIDs the product itself has (web part ids, setting templates and the like) may
        # be used in the tests. Any other GUID could be from the tenant.
        $sourceFiles = if ($isRepo) {
            @(& git -C $repo ls-files -- 'Source' | Where-Object { $_ -match '\.(ps1|psd1|psm1|json|xml|ts|tsx|md|bicep)$' } | ForEach-Object { Join-Path $repo $_ })
        }
        else {
            @(Get-ChildItem -LiteralPath (Join-Path $repo 'Source') -Recurse -File -Include *.ps1, *.psd1, *.psm1, *.json, *.xml, *.ts, *.tsx, *.md, *.bicep | Where-Object FullName -notmatch 'node_modules|[\\/]logs[\\/]' | ForEach-Object FullName)
        }
        $guidPattern = '\b[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}\b'
        $sourceGuids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($f in $sourceFiles) {
            if (-not (Test-Path -LiteralPath $f -PathType Leaf) -or (Get-Item -LiteralPath $f -Force).Length -gt 5MB) { continue }
            foreach ($m in [regex]::Matches((Get-Content -LiteralPath $f -Raw), $guidPattern)) { $null = $sourceGuids.Add($m.Value) }
        }
        $company = 'puzzle' + 'part'
    }

    It 'STAT-SEC-01: ingen ID-er, adresser, navn eller brukerstier fra en tenant' {
        $texts.Count | Should -BeGreaterThan 5
        $problems = foreach ($path in $texts.Keys | Sort-Object) {
            $text = $texts[$path]
            foreach ($m in [regex]::Matches($text, $guidPattern)) {
                $plain = $m.Value -replace '-', ''
                if ($plain -match '^(.)\1+$' -or $sourceGuids.Contains($m.Value)) { continue }
                "${path}: GUID $($m.Value) står ikke i Source/"
            }
            foreach ($m in [regex]::Matches($text, '[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+)')) {
                $domain = $m.Groups[1].Value.ToLowerInvariant()
                if ($domain -in 'contoso.com', 'fabrikam.com', 'example.com', 'example.org' -or $domain -like 'odata.*') { continue }
                "${path}: e-postadresse $($m.Value)"
            }
            foreach ($m in [regex]::Matches($text, '\b([A-Za-z0-9-]+?)(?:-admin|-my)?\.(?:sharepoint|onmicrosoft)\.com', 'IgnoreCase')) {
                if ($m.Groups[1].Value -notin 'contoso', 'fabrikam') { "${path}: tenant-adresse $($m.Value)" }
            }
            foreach ($m in [regex]::Matches($text, "(?i)$company")) {
                $around = $text.Substring($m.Index, [Math]::Min($m.Length + 24, $text.Length - $m.Index))
                if ($around -notmatch "(?i)^$company/bestillingsportalen") { "${path}: firmanavnet til testtenanten" }
            }
            foreach ($m in [regex]::Matches($text, '(?i)\b[A-Z]:\\Users\\(?!<)[^\\''"\s]+|/home/(?!<)[a-z][^/''"\s]*/|/Users/(?!<)[A-Za-z][^/''"\s]*/')) {
                "${path}: brukersti $($m.Value)"
            }
        }
        @($problems | Select-Object -Unique) | Should -BeNullOrEmpty
    }

    It 'STAT-SEC-02: lokalt oppsett og rapporter holdes utenfor git' {
        if (-not $isRepo) { Set-ItResult -Skipped -Because 'git eller arbeidskopien mangler'; return }
        foreach ($path in 'Tests/Integration/tests.local.psd1', 'Tests/Integration/tests.local.puzzle.psd1', 'Tests/Integration/reports/12121530/resultater.md') {
            & git -C $repo check-ignore -q -- $path
            $LASTEXITCODE | Should -Be 0 -Because "$path skal ignoreres av git"
        }
        & git -C $repo check-ignore -q -- 'Tests/Integration/tests.example.psd1'
        $LASTEXITCODE | Should -Be 1 -Because 'eksempeloppsettet skal være med i repoet'

        # When there is a local configuration, none of its values may be in the test set
        $local = Join-Path $root 'tests.local.psd1'
        if (Test-Path -LiteralPath $local) {
            $values = Import-PowerShellDataFile -LiteralPath $local
            # A value that is also in the example, such as the resource group Bestillingsportalen, is
            # the solution's own default name and not a detail of the tenant
            $example = Get-Content -LiteralPath (Join-Path $root 'tests.example.psd1') -Raw -Encoding utf8
            $secrets = @('TenantId', 'TenantName', 'SiteUrl', 'PnPClientId', 'SubscriptionId', 'ResourceGroup', 'HubSiteId') |
                ForEach-Object { "$($values[$_])".Trim() } |
                Where-Object { $_.Length -ge 6 -and $example.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -lt 0 }
            $found = foreach ($path in $texts.Keys) { foreach ($s in $secrets) { if ($texts[$path].IndexOf($s, [StringComparison]::OrdinalIgnoreCase) -ge 0) { "${path}: en verdi fra tests.local.psd1" } } }
            @($found | Select-Object -Unique) | Should -BeNullOrEmpty
        }
    }
}

Describe 'Eksempeloppsettet' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
    }

    It 'STAT-CFG-01: har alle nøklene, og kan ikke brukes som det er' {
        $example = Import-PowerShellDataFile -LiteralPath (Join-Path $root 'tests.example.psd1')
        $keys = Get-BpConfigKeys
        @($keys.Required + $keys.Optional | Where-Object { -not $example.ContainsKey($_) }) | Should -BeNullOrEmpty
        @($example.Keys | Where-Object { $_ -notin @($keys.Required + $keys.Optional) }) | Should -BeNullOrEmpty
        $example.IsTestTenant | Should -BeFalse
        $problems = Test-BpTestConfig -Config $example
        $problems | Should -Contain 'IsTestTenant må være $true: testene kjøres bare i en testtenant'
        @($problems | Where-Object { $_ -match 'plassholder' }).Count | Should -BeGreaterOrEqual 3
    }
}
