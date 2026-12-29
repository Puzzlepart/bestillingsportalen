<#
.SYNOPSIS
    Runs the integration tests for Bestillingsportalen. See README.md in this folder.

.DESCRIPTION
    Static runs without a tenant: it reads the source and runs the scripts against fakes.
    CI runs it on every pull request.

    Install, Provisioning and Guests run against a test tenant, from tests.local.psd1. Before
    anything is changed the script:
    - stops unless PnP and the Azure CLI are signed in to the tenant, site and subscription
      in the configuration
    - shows the cases, what they change and about how long they take, and starts only when
      you type the tenant name; TenantWide cases also need -AllowTenantWide and a typed 'ja'
    Every setting a test changes is saved first and put back when the run ends, also after
    a failure. Everything the run creates is named BPTEST-<run id> and written to the run's
    folder under reports/; at the end you get the list, and it is moved to a recycle bin only
    if you type 'ja'.

    Provisioning and Guests always run Install too: the snapshot before the run and the check after
    it are in Install.

.PARAMETER Config
    The configuration for the test tenant. Default: tests.local.psd1 in this folder.

.PARAMETER Tag
    Static, Install, Provisioning and/or Guests. Default: Static.

.PARAMETER ExcludeTag
    Tags to leave out, for example Disruptive.

.PARAMETER AllowTenantWide
    Also run the TenantWide cases, which change ClassificationList in Entra ID for the whole
    tenant for a few minutes.

.PARAMETER AllowAccountDeletion
    Also run the AccountDeletion cases in Guests, which ask Bestillingsportalen to delete the
    accounts of the test guests. You must also type 'ja'.

.PARAMETER Attended
    Also run the Attended cases in Guests, which stop and ask you to do something.

.PARAMETER RunId
    The run id (MMddHHmm). Default: now. With -Cleanup: the run to clean up.

.PARAMETER Cleanup
    Only clean up what the run -RunId created, after you approve the list.

.PARAMETER ReportRoot
    Where the runs' folders go. Default: reports/ in this folder, which git ignores.

.EXAMPLE
    ./Invoke-BpIntegrationTests.ps1

    Runs the Static tests.

.EXAMPLE
    ./Invoke-BpIntegrationTests.ps1 -Tag Static, Provisioning -ExcludeTag Disruptive

    Runs the Static tests, then Install and Provisioning against the test tenant, without
    the cases that change settings every order uses.

.EXAMPLE
    ./Invoke-BpIntegrationTests.ps1 -Cleanup -RunId 12121530

    Shows what run 12121530 created, and moves it to a recycle bin if you type 'ja'.
#>
[CmdletBinding()]
param(
    [string]$Config = (Join-Path $PSScriptRoot 'tests.local.psd1'),
    [ValidateSet('Static', 'Install', 'Provisioning', 'Guests')][string[]]$Tag = @('Static'),
    [string[]]$ExcludeTag = @(),
    [switch]$AllowTenantWide,
    [switch]$AllowAccountDeletion,
    [switch]$Attended,
    [ValidatePattern('^\d{8}$')][string]$RunId,
    [switch]$Cleanup,
    [string]$ReportRoot = (Join-Path $PSScriptRoot 'reports')
)

$ErrorActionPreference = 'Stop'
$kit = Join-Path $PSScriptRoot 'BP.TestKit.psm1'
Import-Module (Join-Path $PSScriptRoot 'BP.GuestKit.psm1') -Force

# Pester 5.5 or later 5.x: Pester 3, which comes with Windows, and Pester 6 run the tests differently
$pester = Get-Module Pester -ListAvailable | Where-Object { $_.Version -ge [version]'5.5' -and $_.Version.Major -eq 5 } | Sort-Object Version -Descending | Select-Object -First 1
if (-not $pester) { throw 'Testene trenger Pester 5.5 eller nyere 5.x. Installer med: Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser' }
Remove-Module Pester -ErrorAction SilentlyContinue
Import-Module $pester.Path

Import-Module $kit -Force
$catalog = Import-BpCatalog
if (-not $RunId) { $RunId = New-BpRunId }
$folder = Join-Path $ReportRoot $RunId
$null = New-Item -ItemType Directory -Path $folder -Force
$folder = (Resolve-Path -LiteralPath $folder).Path
$tenantTags = @($Tag | Where-Object { $_ -ne 'Static' })
$allTests = [System.Collections.Generic.List[object]]::new()
$notes = [System.Collections.Generic.List[string]]::new()
$failed = 0

function New-PesterRun([string[]]$Path, [string[]]$Include, [string[]]$Exclude, [string]$JUnit) {
    $c = New-PesterConfiguration
    $c.Run.Path = $Path
    $c.Run.PassThru = $true
    $c.Run.Exit = $false
    $c.Filter.Tag = $Include
    if ($Exclude) { $c.Filter.ExcludeTag = $Exclude }
    $c.Output.Verbosity = 'Detailed'
    $c.TestResult.Enabled = $true
    $c.TestResult.OutputFormat = 'JUnitXml'
    $c.TestResult.OutputPath = $JUnit
    return $c
}

# The test tenant: configuration, PnP, Azure CLI, and the check that it is the right one
function Connect-BpTestTenant {
    $config = Import-BpTestConfig -Path $Config
    if ($Tag -contains 'Guests') {
        $problems = @(Test-BpGuestConfig -Config $config)
        if ($problems) { throw "Oppsettet kan ikke brukes til Guests:`n- $($problems -join "`n- ")" }
    }
    if ($config.PnPModulePath) { Import-Module $config.PnPModulePath -DisableNameChecking }
    else { Import-Module PnP.PowerShell -MinimumVersion 3.2 -DisableNameChecking }
    if (-not (Get-Command az -ErrorAction SilentlyContinue)) { throw 'Azure CLI (az) mangler.' }
    $env:AZURE_CONFIG_DIR = $config.AzureConfigDir
    $null = New-Item -ItemType Directory -Path $config.AzureConfigDir -Force

    # A fresh module: the Static tests import it again with -Force
    Import-Module $kit -Force
    $run = Initialize-BpTestRun -Config $config -RunId $RunId -Folder $folder
    Write-Host "Logger inn i $($config.SiteUrl) ..." -ForegroundColor Cyan
    $conn = Connect-BpTestSite
    $az = Get-BpAzAccount
    Assert-BpTenantMatch -Config $config -PnPTenantId "$(Get-PnPTenantId -Connection $conn)" -WebUrl $run.WebUrl -AzTenantId "$($az.tenantId)" -AzSubscriptionId "$($az.id)"
    Write-Host "Testtenanten er bekreftet: $($config.TenantName), $($run.WebUrl), abonnement $($az.name). Innlogget som $($run.Me)." -ForegroundColor Green
    return $run
}

$savedAzureConfigDir = $env:AZURE_CONFIG_DIR
try {
    if ($Cleanup) {
        if (-not $PSBoundParameters.ContainsKey('RunId')) { throw '-Cleanup trenger -RunId: kjøringen som skal ryddes.' }
        $null = Connect-BpTestTenant
        $result = Invoke-BpTestCleanup
        if ($result.Failed.Count) { $result.Failed | ForEach-Object { Write-Warning $_ }; exit 1 }
        exit 0
    }

    if ($Tag -contains 'Static') {
        Write-Host "`n== Static ==" -ForegroundColor Cyan
        $static = Invoke-Pester -Configuration (New-PesterRun -Path (Join-Path $PSScriptRoot 'Static') -Include 'Static' -Exclude $ExcludeTag -JUnit (Join-Path $folder 'junit-static.xml'))
        $static.Tests | ForEach-Object { $allTests.Add($_) }
        $failed += $static.FailedCount
        # The Static tests import their own copy of the module: load it again for the report
        Import-Module $kit -Force
        # The Static tests fake PnP commands as functions. A fake left behind would hide the real
        # cmdlet from the tenant tests in this process, so remove any that are left
        foreach ($f in @(Get-ChildItem -Path Function:\ | Where-Object { $_.Name -match '-PnP|^New-BpFake' })) {
            Write-Warning "Fjerner den falske kommandoen $($f.Name) fra Static før tenant-testene"
            Remove-Item -LiteralPath "Function:\$($f.Name)"
        }
    }

    if ($tenantTags) {
        $include = @('Install') + @($tenantTags | Where-Object { $_ -ne 'Install' })
        $exclude = @($ExcludeTag)
        if (-not $AllowTenantWide) { $exclude += 'TenantWide' }
        if (-not $AllowAccountDeletion) { $exclude += 'AccountDeletion' }
        if (-not $Attended) { $exclude += 'Attended' }
        $run = Connect-BpTestTenant
        # Not $config: names in PowerShell ignore case, so $config is the [string]$Config parameter,
        # and the hashtable would turn into the text 'System.Collections.Hashtable'
        $cfg = $run.Config

        # What the run will do, before anything is changed
        $cases = @($catalog.Cases | Where-Object { -not $_.Planned -and $_.Level -in $include -and -not @($_.Tags | Where-Object { $_ -in $exclude }) })
        Write-Host "`nKjøring $RunId mot $($cfg.TenantName) - $($cases.Count) tilfeller, omtrent $(($cases | ForEach-Object { [int]$_.Minutes } | Measure-Object -Sum).Sum) minutter:" -ForegroundColor Yellow
        foreach ($c in $cases) {
            $flag = if ($c.Tags) { " [$(@($c.Tags) -join ', ')]" } else { '' }
            Write-Host ("  {0,-14} {1}{2}" -f $c.Id, $c.Title, $flag)
            if ($c.Changes -and $c.Level -ne 'Install') { Write-Host "                 Endrer: $($c.Changes)" -ForegroundColor DarkGray }
        }
        $disruptive = @($cases | Where-Object { 'Disruptive' -in @($_.Tags) })
        if ($disruptive) { Write-Host "`nDe $($disruptive.Count) Disruptive-tilfellene kjøres til slutt og endrer i noen minutter innstillinger alle bestillinger i installasjonen bruker. Utelat dem med -ExcludeTag Disruptive." -ForegroundColor Yellow }
        $answer = Read-Host "`nSkriv navnet på tenanten ($($cfg.TenantName)) for å starte"
        if ($answer.Trim() -cne $cfg.TenantName) { Write-Host 'Avbrutt. Ingenting er endret.' -ForegroundColor Yellow; exit 1 }
        if ($AllowTenantWide -and @($cases | Where-Object { 'TenantWide' -in @($_.Tags) })) {
            Write-Host "`nTenantWide-tilfellene endrer ClassificationList i Entra ID for HELE tenanten i ca. 5 minutter. Alle grupper som lages i tenanten i den tiden, kan få klassene." -ForegroundColor Red
            if ((Read-Host 'Skriv ja for å ta dem med').Trim() -cne 'ja') { Write-Host 'Avbrutt. Ingenting er endret.' -ForegroundColor Yellow; exit 1 }
        }

        if (@($cases | Where-Object { 'AccountDeletion' -in @($_.Tags) })) {
            Write-Host "`nAccountDeletion-tilfellene ber Bestillingsportalen slette kontoene til testgjestene. $(if ($cfg.ExistingGuestAddress) { "Gjesten som fantes fra før, $($cfg.ExistingGuestAddress), skal bestå, men kan bli slettet hvis løsningen har en feil. Den kan gjenopprettes i 30 dager." })" -ForegroundColor Red
            if ((Read-Host 'Skriv ja for å ta dem med').Trim() -cne 'ja') { Write-Host 'Avbrutt. Ingenting er endret.' -ForegroundColor Yellow; exit 1 }
        }

        $paths = @(Join-Path $PSScriptRoot 'Install' 'Install.Tests.ps1')
        if ('Provisioning' -in $include) { $paths += Join-Path $PSScriptRoot 'Provisioning' 'Provisioning.Tests.ps1' }
        if ('Guests' -in $include) { $paths += Join-Path $PSScriptRoot 'Guests' 'Guests.Tests.ps1' }
        $paths += Join-Path $PSScriptRoot 'Install' 'AfterRun.Tests.ps1'

        $tenant = $null
        try {
            $tenant = Invoke-Pester -Configuration (New-PesterRun -Path $paths -Include $include -Exclude $exclude -JUnit (Join-Path $folder 'junit-tenant.xml'))
        }
        catch {
            $failed++
            Write-Warning "Kjøringen stoppet: $($_.Exception.Message)"
            $notes.Add("**Kjøringen stoppet:** $($_.Exception.Message -replace "\r?\n", ' ')")
        }
        finally {
            try {
                $restored = Restore-BpChanges
                if ($restored.Count) { Write-Host "Satte tilbake $($restored.Count) endring(er)." -ForegroundColor Green }
            }
            catch {
                Write-Warning $_.Exception.Message
                $notes.Add("**Ikke satt tilbake:** se changes.json i $folder. $($_.Exception.Message -replace "\r?\n", ' ')")
            }
        }
        if ($tenant) {
            $tenant.Tests | ForEach-Object { $allTests.Add($_) }
            $failed += $tenant.FailedCount
            Get-BpSetupErrors -Result $tenant | ForEach-Object { $notes.Add($_) }
        }
        $notes.Add("Tenant: $($cfg.TenantName). Opprettet: created.jsonl. Endringer: changes.json.")

        $cleanupResult = Invoke-BpTestCleanup
        if (-not $cleanupResult.Approved) { $notes.Add("Ikke ryddet ennå: Invoke-BpIntegrationTests.ps1 -Cleanup -RunId $RunId") }
        elseif ($cleanupResult.Failed.Count) { $notes.Add("Opprydningen feilet for $($cleanupResult.Failed.Count) element(er): se cleanup.log.") }
    }
}
finally {
    $env:AZURE_CONFIG_DIR = $savedAzureConfigDir
}

$report = Export-BpTestReport -Tests $allTests.ToArray() -Catalog $catalog -Facts (Get-BpTestFacts) -Path (Join-Path $folder 'resultater.md') -RunId $RunId -Notes $notes.ToArray()
Write-Host "`nRapport: $report" -ForegroundColor Cyan
if ($env:GITHUB_STEP_SUMMARY) { Get-Content -LiteralPath $report -Raw -Encoding utf8 | Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Encoding utf8 }
exit $(if ($failed -gt 0) { 1 } else { 0 })
