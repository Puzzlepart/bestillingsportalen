# Helpers for the integration tests in Tests/Integration - see README.md there.
#
# All access to the test tenant goes through this module, so the guards live in one place:
# - The tenant, site and subscription come from the test configuration, and are checked
#   against the PnP connection and the Azure CLI account before anything is changed
#   (Assert-BpTenantMatch).
# - Every change to an existing list item or Entra ID setting is saved in the run folder
#   before it is made, and Restore-BpChanges puts it back - also after a crash, from the file.
# - Everything a test creates is written to the run's ledger (created.jsonl). Cleanup only
#   moves things to a recycle bin, and only after the user has approved the list.
#
# Functions that return a list return it as one array (return , $list), so an empty list or a
# list of one stays a list. Call them without @(...) and do not pipe them on: @(Get-BpGroupsByAlias)
# is a list holding the list, and its Count is always 1. STAT-KIT-10 checks this.
#
# PowerShell 7. PnP.PowerShell and the Azure CLI are only needed for the levels that run
# against a tenant; the functions the Static level uses need neither.

$ErrorActionPreference = 'Stop'

$script:Run = $null
$script:Facts = [ordered]@{}
$script:ArmToken = $null
$script:ArmTokenExpires = [datetime]::MinValue
$script:GraphToken = $null
$script:GraphTokenExpires = [datetime]::MinValue

$script:SettingsList = 'Provisioning Request Settings'
$script:RequestsList = 'Provisioning Requests'
$script:TypesList = 'Provisioning Types'
$script:FinalStates = @('Space Created', 'Space Creation Failed', 'Space Already Exists', 'Rejected', 'Not Submitted')
# The Group.Unified directory setting template in Entra ID, which holds ClassificationList
$script:GroupUnifiedTemplateId = '62375ab9-6b52-47ed-826b-58e47e0e304b'
# The lists whose rows the snapshot keeps, and the lists the installation must have
$script:SnapshotRowLists = @('Provisioning Types', 'Site Templates', 'Teams Templates')
$script:SnapshotColumnLists = @('Provisioning Requests', 'Provisioning Types', 'Teams Templates', 'Provisioning Request Settings', 'Site Templates', 'Hub Sites')
$script:ExpectedLists = @('Provisioning Requests', 'Provisioning Request Settings', 'Provisioning Types', 'Site Templates', 'Hub Sites', 'Teams Templates', 'Time Zones', 'Locales', 'Guest Removals')

$script:GuidPattern = '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$'

# ---------------------------------------------------------------------------
# Configuration (tests.local.psd1, see tests.example.psd1)
# ---------------------------------------------------------------------------
$script:RequiredConfigKeys = @(
    'TenantId', 'TenantName', 'SiteUrl', 'PnPClientId', 'SubscriptionId', 'ResourceGroup',
    'ParametersPath', 'AzureConfigDir', 'IsTestTenant'
)
$script:ConfigDefaults = [ordered]@{
    AutomationAccount         = 'bestillingsportalen-auto'
    PnPModulePath             = ''
    PnPPersistLogin           = $false
    HubSiteId                 = ''
    AdminCenterTemplateId     = 'com.microsoft.teams.template.ManageAnEvent'
    Classifications           = @('Åpen', 'Intern', 'Fortrolig')
    TestInstallationArguments = @()
    OrderTimeoutMinutes       = 40
    Owner1                    = ''
    Owner2                    = ''
    GuestAddressPattern       = ''
    ExistingGuestAddress      = ''
}

function Resolve-BpConfigPath {
    param([Parameter(Mandatory)][string]$Path)
    $p = [Environment]::ExpandEnvironmentVariables($Path.Trim())
    if ($p -eq '~' -or $p -match '^~[\\/]') { $p = Join-Path $HOME $p.Substring([Math]::Min(2, $p.Length)) }
    return [IO.Path]::GetFullPath($p)
}

function Get-BpExpectedLists { return $script:ExpectedLists }

function Get-BpConfigKeys {
    [pscustomobject]@{ Required = $script:RequiredConfigKeys; Optional = @($script:ConfigDefaults.Keys) }
}

# The problems with a configuration, as text. An empty list means it can be used.
function Test-BpTestConfig {
    [OutputType([string[]])]
    param([Parameter(Mandatory)][hashtable]$Config)
    $problems = [System.Collections.Generic.List[string]]::new()
    $has = { param($k) $Config.ContainsKey($k) -and $null -ne $Config[$k] -and "$($Config[$k])".Trim() -ne '' }

    foreach ($k in $script:RequiredConfigKeys) {
        if (-not (& $has $k)) { $problems.Add("$k mangler") }
    }
    foreach ($k in $Config.Keys) {
        if ($k -notin $script:RequiredConfigKeys -and -not $script:ConfigDefaults.Contains($k)) { $problems.Add("$k er ikke en kjent innstilling") }
    }
    if ($Config.ContainsKey('IsTestTenant') -and -not ($Config.IsTestTenant -is [bool] -and $Config.IsTestTenant)) {
        $problems.Add('IsTestTenant må være $true: testene kjøres bare i en testtenant')
    }
    foreach ($k in 'TenantId', 'PnPClientId', 'SubscriptionId') {
        if (-not (& $has $k)) { continue }
        $v = "$($Config[$k])".Trim()
        if ($v -notmatch $script:GuidPattern) { $problems.Add("$k er ikke en GUID ('$v')") }
        elseif ($v -match '^[0-]+$') { $problems.Add("$k er en plassholder") }
    }
    if (& $has 'TenantName') {
        $name = "$($Config.TenantName)".Trim()
        if ($name -notmatch '^[a-z0-9][a-z0-9-]{0,62}$') {
            $problems.Add("TenantName skal være navnet foran .sharepoint.com, med små bokstaver ('$name')")
        }
        elseif ((& $has 'SiteUrl') -and "$($Config.SiteUrl)".Trim() -notmatch "^https://$([regex]::Escape($name))\.sharepoint\.com/(sites|teams)/[^/]+/?$") {
            $problems.Add("SiteUrl må være et område i https://$($name).sharepoint.com ('$($Config.SiteUrl)')")
        }
    }
    if ((& $has 'HubSiteId') -and "$($Config.HubSiteId)".Trim() -notmatch $script:GuidPattern) {
        $problems.Add("HubSiteId er ikke en GUID ('$($Config.HubSiteId)')")
    }
    if (& $has 'AzureConfigDir') {
        $dir = Resolve-BpConfigPath "$($Config.AzureConfigDir)"
        $default = [IO.Path]::GetFullPath((Join-Path $HOME '.azure'))
        if ($dir.TrimEnd('\', '/') -eq $default.TrimEnd('\', '/')) {
            $problems.Add("AzureConfigDir kan ikke være standardmappen til Azure CLI ($default). Bruk en egen mappe, så standardoppsettet ditt ikke endres.")
        }
    }
    if ($Config.ContainsKey('OrderTimeoutMinutes') -and -not ("$($Config.OrderTimeoutMinutes)" -match '^\d+$' -and [int]$Config.OrderTimeoutMinutes -ge 5 -and [int]$Config.OrderTimeoutMinutes -le 240)) {
        $problems.Add('OrderTimeoutMinutes må være et tall fra 5 til 240')
    }
    if ($Config.ContainsKey('Classifications') -and @($Config.Classifications | Where-Object { "$_".Trim() }).Count -eq 0) {
        $problems.Add('Classifications må ha minst én klasse')
    }
    return , $problems.ToArray()
}

# Reads tests.local.psd1, fills in the defaults and refuses a configuration with problems.
function Import-BpTestConfig {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Fant ikke oppsettfilen $Path. Kopier tests.example.psd1 til tests.local.psd1 i samme mappe, og fyll den ut."
    }
    $raw = Import-PowerShellDataFile -LiteralPath $Path
    $config = @{}
    foreach ($k in $script:ConfigDefaults.Keys) { $config[$k] = $script:ConfigDefaults[$k] }
    foreach ($k in $raw.Keys) { $config[$k] = $raw[$k] }
    $problems = [System.Collections.Generic.List[string]]::new()
    foreach ($p in (Test-BpTestConfig -Config $config)) { $problems.Add($p) }
    if ("$($config.ParametersPath)".Trim()) {
        $parametersPath = "$($config.ParametersPath)"
        if (-not [IO.Path]::IsPathRooted($parametersPath)) { $parametersPath = Join-Path (Split-Path -Parent (Resolve-Path -LiteralPath $Path).Path) $parametersPath }
        if (-not (Test-Path -LiteralPath $parametersPath)) { $problems.Add("ParametersPath finnes ikke: $parametersPath") }
        $config.ParametersPath = $parametersPath
    }
    if ($problems.Count -gt 0) { throw "Oppsettfilen $Path kan ikke brukes:`n- $($problems -join "`n- ")" }
    $config.SiteUrl = "$($config.SiteUrl)".Trim().TrimEnd('/')
    $config.AzureConfigDir = Resolve-BpConfigPath "$($config.AzureConfigDir)"
    return $config
}

# Stops before anything is changed when the signed-in connections are not the test tenant,
# site and subscription from the configuration. Every value must be there and match.
function Assert-BpTenantMatch {
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [AllowEmptyString()][string]$PnPTenantId,
        [AllowEmptyString()][string]$WebUrl,
        [AllowEmptyString()][string]$AzTenantId,
        [AllowEmptyString()][string]$AzSubscriptionId
    )
    $same = { param($a, $b) -not [string]::IsNullOrWhiteSpace($a) -and [string]::Equals("$a".Trim(), "$b".Trim(), [StringComparison]::OrdinalIgnoreCase) }
    $problems = @()
    if (-not (& $same $PnPTenantId $Config.TenantId)) { $problems += "PnP er koblet til tenant '$PnPTenantId', ikke testtenanten $($Config.TenantId)" }
    if (-not (& $same "$WebUrl".TrimEnd('/') "$($Config.SiteUrl)".TrimEnd('/'))) { $problems += "PnP er koblet til '$WebUrl', ikke $($Config.SiteUrl)" }
    if (-not (& $same $AzTenantId $Config.TenantId)) { $problems += "Azure CLI er logget inn i tenant '$AzTenantId', ikke testtenanten $($Config.TenantId)" }
    if (-not (& $same $AzSubscriptionId $Config.SubscriptionId)) { $problems += "Azure CLI bruker abonnementet '$AzSubscriptionId', ikke $($Config.SubscriptionId)" }
    if ($problems) { throw "Stopper før noe endres:`n- $($problems -join "`n- ")" }
}

# ---------------------------------------------------------------------------
# The run: id, folder, names
# ---------------------------------------------------------------------------
function New-BpRunId {
    param([datetime]$Now = (Get-Date))
    return $Now.ToString('MMddHHmm')
}

function Initialize-BpTestRun {
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][ValidatePattern('^\d{8}$')][string]$RunId,
        [Parameter(Mandatory)][string]$Folder
    )
    $null = New-Item -ItemType Directory -Path $Folder -Force
    $full = (Resolve-Path -LiteralPath $Folder).Path
    $script:Run = [pscustomobject]@{
        RunId       = $RunId
        Config      = $Config
        Folder      = $full
        LedgerPath  = Join-Path $full 'created.jsonl'
        ChangesPath = Join-Path $full 'changes.json'
        Connection  = $null
        Me          = $null
        WebUrl      = $null
    }
    $script:Facts = [ordered]@{}
    return $script:Run
}

function Get-BpTestRun {
    if ($null -eq $script:Run) { throw 'Ingen testkjøring er startet. Kjør testene med Invoke-BpIntegrationTests.ps1.' }
    return $script:Run
}

# Title and alias for what a test creates: 'BPTEST-<RunId> <CaseId>' and
# 'bptest<RunId><caseid>' - lower case letters and digits only, as an alias must be.
function Get-BpTestName {
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Z]+(-[A-Z0-9]+)+$')][string]$CaseId,
        [ValidatePattern('^\d{8}$')][string]$RunId
    )
    if (-not $RunId) { $RunId = (Get-BpTestRun).RunId }
    $alias = 'bptest' + $RunId + ($CaseId.ToLowerInvariant() -replace '[^a-z0-9]', '')
    if ($alias.Length -gt 58) { throw "Aliaset $alias er lengre enn 58 tegn" }
    return [pscustomobject]@{ Title = "BPTEST-$RunId $CaseId"; Alias = $alias }
}

# ---------------------------------------------------------------------------
# Facts: what a test saw, for the report's 'Faktisk' column
# ---------------------------------------------------------------------------
function Write-BpTestFact {
    param([Parameter(Mandatory)][string]$CaseId, [Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    if ($script:Facts.Contains($CaseId) -and $script:Facts[$CaseId]) { $script:Facts[$CaseId] = "$($script:Facts[$CaseId]); $Text" }
    else { $script:Facts[$CaseId] = $Text }
}

function Get-BpTestFacts { return $script:Facts }

# ---------------------------------------------------------------------------
# Saved changes: the original value of everything the tests change, and putting it back
# ---------------------------------------------------------------------------
function Read-BpChanges {
    param([Parameter(Mandatory)][string]$Path)
    # The saved changes, one object each. Call it as @(Read-BpChanges ...).
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $text = Get-Content -LiteralPath $Path -Raw -Encoding utf8
    if (-not $text.Trim()) { return }
    $text | ConvertFrom-Json | ForEach-Object { $_ }
}

function Write-BpChanges {
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Changes, [Parameter(Mandatory)][string]$Path)
    ConvertTo-Json -InputObject @($Changes) -Depth 6 | Set-Content -LiteralPath $Path -Encoding utf8
}

# Records the original value under its key the first time it is changed. A later change
# keeps the first original, so a restore always goes back to what was there before the run.
function Save-BpOriginal {
    param([Parameter(Mandatory)][hashtable]$Entry)
    $path = (Get-BpTestRun).ChangesPath
    $changes = [System.Collections.Generic.List[object]]::new()
    foreach ($c in @(Read-BpChanges -Path $path)) { $changes.Add($c) }
    $existing = $changes | Where-Object { $_.Key -eq $Entry.Key } | Select-Object -First 1
    if ($existing) {
        $existing.Restored = $false
    }
    else {
        $record = [ordered]@{ Key = $Entry.Key; Kind = $Entry.Kind; List = $Entry.List; ItemId = $Entry.ItemId; Field = $Entry.Field; SettingId = $Entry.SettingId; Name = $Entry.Name; Original = $Entry.Original; Restored = $false; SavedAt = (Get-Date -Format s) }
        $changes.Add([pscustomobject]$record)
    }
    Write-BpChanges -Changes $changes.ToArray() -Path $path
}

function ConvertTo-BpPlainValue {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [string] -or $Value -is [ValueType]) { return $Value }
    if ($Value.PSObject.Properties['Url']) { return "$($Value.Url), $($Value.Description)" }
    return "$Value"
}

# Sets fields on an existing list item, after saving their original values.
function Set-BpListValue {
    param(
        [Parameter(Mandatory)][string]$List,
        [Parameter(Mandatory)][int]$ItemId,
        [Parameter(Mandatory)][hashtable]$Values,
        $Item
    )
    $conn = Get-BpConnection
    if ($null -eq $Item) { $Item = Get-PnPListItem -List $List -Id $ItemId -Connection $conn }
    foreach ($field in $Values.Keys) {
        Save-BpOriginal -Entry @{ Key = "$List|$ItemId|$field"; Kind = 'ListItem'; List = $List; ItemId = $ItemId; Field = $field; Original = (ConvertTo-BpPlainValue $Item.FieldValues[$field]) }
    }
    Set-PnPListItem -List $List -Identity $ItemId -Values $Values -Connection $conn | Out-Null
}

function Get-BpSettingItem {
    param([Parameter(Mandatory)][string]$Title)
    $escaped = [Security.SecurityElement]::Escape($Title)
    $query = "<View><Query><Where><Eq><FieldRef Name='Title'/><Value Type='Text'>$escaped</Value></Eq></Where></Query><RowLimit>1</RowLimit></View>"
    $items = @(Get-PnPListItem -List $script:SettingsList -Query $query -Connection (Get-BpConnection) | Where-Object { $null -ne $_ })
    if ($items.Count -eq 0) { return $null }
    return $items[0]
}

# The value of a row in 'Provisioning Request Settings', or $null if the row is not there.
function Get-BpSetting {
    param([Parameter(Mandatory)][string]$Title)
    $item = Get-BpSettingItem -Title $Title
    if ($null -eq $item) { return $null }
    return "$($item.FieldValues['Value'])"
}

# Changes a setting after saving its original value. A setting that is not there is never
# added - the test cannot know what the installation would do with it.
function Set-BpSetting {
    param([Parameter(Mandatory)][string]$Title, [Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    $item = Get-BpSettingItem -Title $Title
    if ($null -eq $item) { throw "Innstillingen '$Title' finnes ikke i $script:SettingsList. Testene legger ikke til innstillinger." }
    Set-BpListValue -List $script:SettingsList -ItemId $item.Id -Values @{ Value = $Value } -Item $item
    Write-Host "  Innstilling $Title = '$Value'" -ForegroundColor DarkGray
}

# Runs $ScriptBlock with the settings in $Values, and sets them back to what they were just
# before, also when the script block fails. Use it for a change that affects every order.
function Use-BpSettings {
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Values, [Parameter(Mandatory)][scriptblock]$ScriptBlock)
    $before = [ordered]@{}
    foreach ($k in $Values.Keys) { $before[$k] = Get-BpSetting -Title $k }
    try {
        foreach ($k in $Values.Keys) { Set-BpSetting -Title $k -Value $Values[$k] }
        & $ScriptBlock
    }
    finally {
        foreach ($k in $before.Keys) { if ($null -ne $before[$k]) { Set-BpSetting -Title $k -Value $before[$k] } }
    }
}

# Puts back every saved original that is not back yet. Goes on past a failure, and throws
# at the end with everything that could not be put back.
function Restore-BpChanges {
    param([string]$Path)
    if (-not $Path) { $Path = (Get-BpTestRun).ChangesPath }
    $changes = @(Read-BpChanges -Path $Path)
    $restored = [System.Collections.Generic.List[object]]::new()
    $errors = @()
    foreach ($c in $changes) {
        if ($c.Restored) { continue }
        try {
            switch ($c.Kind) {
                'ListItem' { Set-PnPListItem -List $c.List -Identity $c.ItemId -Values @{ ($c.Field) = $c.Original } -Connection (Get-BpConnection) | Out-Null }
                'GroupSetting' { Set-BpGroupSettingValue -SettingId $c.SettingId -Name $c.Name -Value "$($c.Original)" }
                'Workflow' { Restore-BpWorkflow -Name $c.Name -Path $c.Original }
                default { throw "ukjent type '$($c.Kind)'" }
            }
            $c.Restored = $true
            $restored.Add($c)
            Write-BpChanges -Changes $changes -Path $Path
        }
        catch { $errors += "$($c.Key): $($_.Exception.Message)" }
    }
    if ($errors) { throw "Kunne ikke sette tilbake (se $Path):`n- $($errors -join "`n- ")" }
    return , $restored.ToArray()
}

# ---------------------------------------------------------------------------
# Ledger: everything the tests create
# ---------------------------------------------------------------------------
function Add-BpLedgerEntry {
    param(
        [Parameter(Mandatory)][ValidateSet('Request', 'Group', 'Site', 'ListItem', 'Page', 'User')][string]$Kind,
        [string]$CaseId = '',
        [string]$Id = '',
        [string]$Url = '',
        [string]$List = '',
        [string]$Title = ''
    )
    $run = Get-BpTestRun
    [pscustomobject]@{ RunId = $run.RunId; Kind = $Kind; CaseId = $CaseId; Id = $Id; Url = $Url; List = $List; Title = $Title; At = (Get-Date -Format s) } |
        ConvertTo-Json -Compress | Add-Content -LiteralPath $run.LedgerPath -Encoding utf8
}

function Get-BpLedger {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return , @() }
    return , @(Get-Content -LiteralPath $Path -Encoding utf8 | Where-Object { "$_".Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
}

# What cleanup removes: groups (their sites go with them), sites without a group, list items
# and pages. Requests stay in 'Provisioning Requests' as a record, as for Test-Installation.
function Get-BpCleanupPlan {
    param([object[]]$Ledger = @(), [object[]]$Found = @())
    $all = @(@($Ledger) + @($Found) | Where-Object { $_ })
    $groups = @($all | Where-Object { $_.Kind -eq 'Group' -and $_.Id } | Group-Object { "$($_.Id)".ToLowerInvariant() } | ForEach-Object { $_.Group[0] })
    $groupSites = @($groups | ForEach-Object { "$($_.Url)".TrimEnd('/').ToLowerInvariant() } | Where-Object { $_ })
    $sites = @($all | Where-Object { $_.Kind -eq 'Site' -and $_.Url -and "$($_.Url)".TrimEnd('/').ToLowerInvariant() -notin $groupSites } |
            Group-Object { "$($_.Url)".TrimEnd('/').ToLowerInvariant() } | ForEach-Object { $_.Group[0] })
    $items = @($all | Where-Object { $_.Kind -eq 'ListItem' -and $_.List -and $_.Id } | Group-Object { "$($_.List)|$($_.Id)" } | ForEach-Object { $_.Group[0] })
    $pages = @($all | Where-Object { $_.Kind -eq 'Page' -and $_.Url } | Group-Object { "$($_.Url)".ToLowerInvariant() } | ForEach-Object { $_.Group[0] })
    $users = @($all | Where-Object { $_.Kind -eq 'User' -and $_.Id } | Group-Object { "$($_.Id)".ToLowerInvariant() } | ForEach-Object { $_.Group[0] })
    return [pscustomobject]@{ Groups = $groups; Sites = $sites; ListItems = $items; Pages = $pages; Users = $users }
}

function Format-BpCleanupPlan {
    param([Parameter(Mandatory)]$Plan)
    $lines = @()
    foreach ($g in $Plan.Groups) { $lines += "  Gruppe     $($g.Id)  $($g.Title)  $($g.Url)" }
    foreach ($s in $Plan.Sites) { $lines += "  Område     $($s.Url)  $($s.Title)" }
    foreach ($i in $Plan.ListItems) { $lines += "  Listerad   $($i.List) #$($i.Id)  $($i.Title)" }
    foreach ($p in $Plan.Pages) { $lines += "  Side       $($p.Url)" }
    foreach ($u in $Plan.Users) { $lines += "  Gjest      $($u.Title)  $($u.Id)" }
    return $lines
}

# Groups and sites from the run that are not in the ledger - for example after a crash
# between the order and the facts. Found by the run's alias prefix.
function Find-BpTestLeftovers {
    param([Parameter(Mandatory)][ValidatePattern('^\d{8}$')][string]$RunId)
    $prefix = "bptest$RunId"
    $found = @()
    $groups = Invoke-BpGraph -Path "v1.0/groups?`$filter=startswith(mailNickname,'$prefix')&`$select=id,displayName,mailNickname"
    foreach ($g in @($groups.value)) { $found += [pscustomobject]@{ Kind = 'Group'; Id = $g.id; Url = ''; Title = $g.displayName } }
    foreach ($s in @(Get-PnPTenantSite -Filter "Url -like '$prefix'" -Connection (Get-BpConnection))) {
        if ("$($s.GroupId)" -in @('', '00000000-0000-0000-0000-000000000000')) { $found += [pscustomobject]@{ Kind = 'Site'; Id = ''; Url = $s.Url; Title = $s.Title } }
    }
    return , $found
}

# Shows what the run created, asks for 'ja', and only then moves it to a recycle bin:
# a group and a guest are deleted softly (Entra ID keeps them for 30 days, and the group's site goes with it), a
# site without a group goes to the SharePoint recycle bin, list items and pages to the
# site's recycle bin. Nothing is deleted permanently.
function Invoke-BpTestCleanup {
    param(
        [string]$LedgerPath,
        [scriptblock]$ReadAnswer = { Read-Host 'Skriv ja for å legge alt over i papirkurven' },
        [switch]$SkipDiscovery
    )
    $run = Get-BpTestRun
    if (-not $LedgerPath) { $LedgerPath = $run.LedgerPath }
    $found = if ($SkipDiscovery) { @() } else { Find-BpTestLeftovers -RunId $run.RunId }
    $plan = Get-BpCleanupPlan -Ledger (Get-BpLedger -Path $LedgerPath) -Found $found
    $lines = @(Format-BpCleanupPlan -Plan $plan)
    $result = [pscustomobject]@{ Approved = $false; Removed = [System.Collections.Generic.List[string]]::new(); Failed = [System.Collections.Generic.List[string]]::new() }
    if ($lines.Count -eq 0) { Write-Host 'Kjøringen har ikke laget noe som skal ryddes.' -ForegroundColor Green; return $result }

    Write-Host "Kjøring $($run.RunId) laget dette:" -ForegroundColor Yellow
    $lines | ForEach-Object { Write-Host $_ }
    $answer = "$(& $ReadAnswer)".Trim()
    if ($answer -cne 'ja') {
        Write-Host "Ingenting er slettet. Rydd senere med: Invoke-BpIntegrationTests.ps1 -Cleanup -RunId $($run.RunId)" -ForegroundColor Yellow
        return $result
    }
    $result.Approved = $true
    $conn = Get-BpConnection
    $try = {
        param([string]$What, [scriptblock]$Action)
        try { & $Action; $result.Removed.Add($What) }
        catch {
            if ("$($_.Exception.Message)" -match 'NotFound|\b404\b|does not exist|finnes ikke|Cannot find') { $result.Removed.Add("$What (fantes ikke lenger)") }
            else { $result.Failed.Add("${What}: $($_.Exception.Message)") }
        }
    }
    foreach ($g in $plan.Groups) { & $try "Gruppe $($g.Id)" { Invoke-PnPGraphMethod -Url "v1.0/groups/$($g.Id)" -Method Delete -Connection $conn | Out-Null } }
    foreach ($s in $plan.Sites) { & $try "Område $($s.Url)" { Remove-PnPTenantSite -Url $s.Url -Force -Connection $conn | Out-Null } }
    foreach ($i in $plan.ListItems) { & $try "Listerad $($i.List) #$($i.Id)" { Remove-PnPListItem -List $i.List -Identity ([int]$i.Id) -Recycle -Force -Connection $conn | Out-Null } }
    foreach ($p in $plan.Pages) { & $try "Side $($p.Url)" { Remove-PnPPage -Identity $p.Url -Recycle -Force -Connection $conn | Out-Null } }
    foreach ($u in $plan.Users) {
        & $try "Gjest $($u.Title)" {
            # Only a guest with this run's id in the address, whatever the ledger says
            $user = Invoke-BpEntraGraph -Path "users/$($u.Id)?`$select=mail,userType"
            if ("$($user.userType)" -ne 'Guest' -or "$($user.mail)" -notmatch "bp$($run.RunId)") { throw 'er ikke en gjest fra denne kjøringen' }
            Invoke-BpEntraGraph -Path "users/$($u.Id)" -Method Delete | Out-Null
        }
    }
    @($result.Removed | ForEach-Object { "OK    $_" }) + @($result.Failed | ForEach-Object { "FEIL  $_" }) |
        Set-Content -LiteralPath (Join-Path $run.Folder 'cleanup.log') -Encoding utf8
    return $result
}

# ---------------------------------------------------------------------------
# Test catalog and report
# ---------------------------------------------------------------------------
function Import-BpCatalog {
    param([string]$Path = (Join-Path $PSScriptRoot 'Catalog.psd1'))
    return Import-PowerShellDataFile -LiteralPath $Path
}

# The case id at the start of a test name: 'PROV-TEAM-01: ...' gives 'PROV-TEAM-01'.
function Get-BpCaseId {
    param([AllowEmptyString()][string]$Name)
    if ($Name -match '^([A-Z]+(?:-[A-Z0-9]+)+):') { return $Matches[1] }
    return $null
}

function ConvertTo-BpMarkdownCell {
    param([AllowNull()]$Text)
    return ("$Text" -replace '\|', '\|' -replace "\r?\n", ' ').Trim()
}

# The errors outside the tests in a Pester result, as notes for the report: a BeforeAll or a
# file that failed. The tests in it only say that they did not run.
function Get-BpSetupErrors {
    param([Parameter(Mandatory)]$Result)
    foreach ($b in @($Result.FailedBlocks)) { foreach ($e in @($b.ErrorRecord)) { if ($e) { "**Oppsettet feilet i «$($b.ExpandedPath)»:** $($e.Exception.Message -replace '\r?\n', ' ')" } } }
    foreach ($c in @($Result.FailedContainers)) { foreach ($e in @($c.ErrorRecord)) { if ($e) { "**Testfilen feilet:** $($e.Exception.Message -replace '\r?\n', ' ')" } } }
}

# The results as markdown, in the form of the test notes from earlier releases: one row per
# test with time, case, findings and pull requests, expected, actual and status. Cases that
# are planned but not automated yet (Manual, Upgrade) get their own table.
function Export-BpTestReport {
    param(
        [object[]]$Tests = @(),
        [Parameter(Mandatory)][hashtable]$Catalog,
        [System.Collections.IDictionary]$Facts = @{},
        [Parameter(Mandatory)][string]$Path,
        [string]$RunId = '',
        [string[]]$Notes = @()
    )
    $cases = @{}
    foreach ($c in $Catalog.Cases) { $cases[$c.Id] = $c }
    $statusOf = @{ Passed = 'OK'; Failed = 'FEIL'; Skipped = 'IKKE TESTET'; Inconclusive = 'AVVIK' }
    $rows = @()
    $counts = [ordered]@{ OK = 0; FEIL = 0; 'IKKE TESTET' = 0; AVVIK = 0 }
    foreach ($t in @($Tests | Where-Object { $_ -and $_.Result -ne 'NotRun' })) {
        $name = if ($t.PSObject.Properties['ExpandedName'] -and $t.ExpandedName) { "$($t.ExpandedName)" } else { "$($t.Name)" }
        $id = Get-BpCaseId $name
        $case = if ($id) { $cases[$id] } else { $null }
        $status = if ($statusOf.ContainsKey("$($t.Result)")) { $statusOf["$($t.Result)"] } else { 'AVVIK' }
        $counts[$status]++
        $when = if ($t.PSObject.Properties['ExecutedAt'] -and $t.ExecutedAt) { [datetime]$t.ExecutedAt } else { Get-Date }
        $actual = if ($id -and $Facts.Contains($id)) { "$($Facts[$id])" } elseif ($status -eq 'OK') { 'Som forventet' } else { '' }
        if ($status -eq 'FEIL' -and $t.PSObject.Properties['ErrorRecord'] -and @($t.ErrorRecord).Count -gt 0) {
            $message = ("$(@($t.ErrorRecord)[0].Exception.Message)" -split "\r?\n")[0]
            $actual = if ($actual) { "$actual. Feil: $message" } else { "Feil: $message" }
        }
        $sak = if ($id) { $id } else { $name }
        $title = if ($case) { " $($case.Title)" } else { '' }
        $guards = if ($case) { @($case.Guards) -join ' ' } else { '' }
        $expected = if ($case) { $case.Expected } else { '' }
        $rows += "| $($when.ToString('dd.MM HH:mm')) | $(ConvertTo-BpMarkdownCell "$sak$title") | $(ConvertTo-BpMarkdownCell $guards) | $(ConvertTo-BpMarkdownCell $expected) | $(ConvertTo-BpMarkdownCell $actual) | $status |"
    }
    $planned = @($Catalog.Cases | Where-Object { $_.Planned })
    $out = [System.Collections.Generic.List[string]]::new()
    $out.Add("# Resultater: integrasjonstester$(if ($RunId) { " $RunId" })")
    $out.Add('')
    $out.Add("$($counts.OK) OK, $($counts.FEIL) FEIL, $($counts.'IKKE TESTET') IKKE TESTET$(if ($counts.AVVIK) { ", $($counts.AVVIK) AVVIK" }).")
    foreach ($n in $Notes) { $out.Add(''); $out.Add($n) }
    $out.Add('')
    $out.Add('## Testresultater')
    $out.Add('')
    $out.Add('| Tid | Sak | PR | Forventet | Faktisk | Status |')
    $out.Add('|---|---|---|---|---|---|')
    foreach ($r in $rows) { $out.Add($r) }
    if ($planned.Count) {
        $out.Add('')
        $out.Add('## Ikke automatisert ennå')
        $out.Add('')
        $out.Add('| Sak | Nivå | PR | Forventet |')
        $out.Add('|---|---|---|---|')
        foreach ($c in $planned) { $out.Add("| $(ConvertTo-BpMarkdownCell "$($c.Id) $($c.Title)") | $($c.Level) | $(ConvertTo-BpMarkdownCell (@($c.Guards) -join ' ')) | $(ConvertTo-BpMarkdownCell $c.Expected) |") }
    }
    $out.ToArray() | Set-Content -LiteralPath $Path -Encoding utf8
    return $Path
}

# ---------------------------------------------------------------------------
# Snapshot of the installation: settings, lists, columns and the configuration rows
# ---------------------------------------------------------------------------
$script:SystemFieldPattern = '^(ContentType|_|File|Folder|Author|Editor|Created|Modified|GUID|Unique|Order|Workflow|Smtp|Item|FSObj|Parent|Restricted|Original|Sync|Compliance|Access|Has|Check|Scope|Instance|Level|ServerRedirected|Copy|ProgId|NoExecute|ContentVersion|owshiddenversion|AppAuthor|AppEditor|MetaInfo|SMTotal|SMLast|ID$|Attachments|EncodedAbsUrl|BaseName|PermMask|Last_x0020_Modified|Created_x0020_Date|FileLeafRef|FileDirRef|FileRef|File_x0020_Type|HTML_x0020_File_x0020_Type|SortBehavior|FileSystemObjectType)'

function ConvertTo-BpSnapshotValue {
    param($Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [string] -or $Value -is [ValueType]) { return "$Value" }
    if ($Value -is [System.Collections.IEnumerable]) { return (@($Value | ForEach-Object { ConvertTo-BpSnapshotValue $_ }) -join '; ') }
    foreach ($p in 'Url', 'LookupValue', 'Email', 'Label') { if ($Value.PSObject.Properties[$p]) { return "$($Value.$p)" } }
    return "$Value"
}

function Get-BpSnapshot {
    $conn = Get-BpConnection
    $snapshot = [ordered]@{ Time = (Get-Date -Format s); Settings = [ordered]@{}; Lists = [ordered]@{}; Columns = [ordered]@{}; Rows = [ordered]@{}; Pages = @() }
    foreach ($l in @(Get-PnPList -Connection $conn | Where-Object { -not $_.Hidden } | Sort-Object Title)) { $snapshot.Lists[$l.Title] = $l.ItemCount }
    foreach ($i in @(Get-PnPListItem -List $script:SettingsList -PageSize 500 -Connection $conn | Sort-Object { "$($_.FieldValues['Title'])" })) {
        $snapshot.Settings["$($i.FieldValues['Title'])"] = "$($i.FieldValues['Value'])"
    }
    foreach ($l in $script:SnapshotColumnLists) {
        if (-not $snapshot.Lists.Contains($l)) { continue }
        $snapshot.Columns[$l] = @(Get-PnPField -List $l -Connection $conn |
                Where-Object { -not $_.Hidden -and -not $_.FromBaseType -and $_.InternalName -notmatch '^(_|ContentType|Attachments|Edit|LinkTitle|DocIcon|ItemChildCount|FolderChildCount|AppAuthor|AppEditor|ComplianceAssetId)' } |
                ForEach-Object { "$($_.InternalName)" } | Sort-Object)
    }
    foreach ($l in $script:SnapshotRowLists) {
        if (-not $snapshot.Lists.Contains($l)) { continue }
        $rows = [ordered]@{}
        foreach ($i in @(Get-PnPListItem -List $l -PageSize 500 -Connection $conn)) {
            $fields = [ordered]@{}
            foreach ($kv in $i.FieldValues.GetEnumerator() | Sort-Object Key) {
                if ($kv.Key -match $script:SystemFieldPattern) { continue }
                $v = ConvertTo-BpSnapshotValue $kv.Value
                if ($v -ne '') { $fields[$kv.Key] = $v }
            }
            $rows["$($i.Id)"] = $fields
        }
        $snapshot.Rows[$l] = $rows
    }
    $snapshot.Pages = @(Get-PnPListItem -List 'SitePages' -PageSize 500 -Connection $conn | ForEach-Object { "$($_.FieldValues['FileLeafRef'])" } | Sort-Object)
    return $snapshot
}

function Save-BpSnapshot {
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Snapshot, [Parameter(Mandatory)][string]$Path)
    $Snapshot | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding utf8
}

function Read-BpSnapshot {
    param([Parameter(Mandatory)][string]$Path)
    # Dates stay text, as Get-BpSnapshot read them. Without -DateKind String (PowerShell 7.5),
    # ConvertFrom-Json turns '2026-12-12T20:54:44+01:00' into a DateTime, and "$value" is then
    # '12/12/2026 20:54:44'. Compare a snapshot read from a file with one read from a file.
    $json = Get-Content -LiteralPath $Path -Raw -Encoding utf8
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { return $json | ConvertFrom-Json -AsHashtable -DateKind String }
    return $json | ConvertFrom-Json -AsHashtable
}

# What differs between two snapshots, as FEIL (the run left something changed) or INFO
# (changed by the installation's own synchronisation, which is allowed). Rows and pages the
# run created itself are passed in $IgnoreRows ('<list>|<id>') and $IgnorePages.
function Compare-BpSnapshot {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Before,
        [Parameter(Mandatory)][System.Collections.IDictionary]$After,
        [string[]]$IgnoreRows = @(),
        [string[]]$IgnorePages = @()
    )
    $out = [System.Collections.Generic.List[object]]::new()
    $add = { param($Severity, $What, $Detail) $out.Add([pscustomobject]@{ Severity = $Severity; What = $What; Detail = $Detail }) }
    $keys = { param($a, $b) @(@($a.Keys) + @($b.Keys) | Sort-Object -Unique) }

    $bs = $Before.Settings; $as = $After.Settings
    foreach ($k in (& $keys $bs $as)) {
        if (-not $bs.Contains($k)) { & $add 'FEIL' "Innstilling $k" "ny, med verdien '$($as[$k])'" }
        elseif (-not $as.Contains($k)) { & $add 'FEIL' "Innstilling $k" "borte (var '$($bs[$k])')" }
        elseif ("$($bs[$k])" -cne "$($as[$k])") { & $add 'FEIL' "Innstilling $k" "'$($bs[$k])' -> '$($as[$k])'" }
    }
    foreach ($l in (& $keys $Before.Lists $After.Lists)) {
        if (-not $Before.Lists.Contains($l)) { & $add 'FEIL' "Liste $l" 'ny' }
        elseif (-not $After.Lists.Contains($l)) { & $add 'FEIL' "Liste $l" 'borte' }
    }
    foreach ($l in @($Before.Columns.Keys)) {
        if (-not $After.Columns.Contains($l)) { continue }
        $b = @($Before.Columns[$l]); $a = @($After.Columns[$l])
        foreach ($c in @($a | Where-Object { $_ -notin $b })) { & $add 'FEIL' "Kolonne $l/$c" 'ny' }
        foreach ($c in @($b | Where-Object { $_ -notin $a })) { & $add 'FEIL' "Kolonne $l/$c" 'borte' }
    }
    foreach ($l in @($Before.Rows.Keys)) {
        if (-not $After.Rows.Contains($l)) { continue }
        $b = $Before.Rows[$l]; $a = $After.Rows[$l]
        foreach ($id in (& $keys $b $a)) {
            if ("$l|$id" -in $IgnoreRows) { continue }
            $row = if ($b.Contains($id)) { $b[$id] } else { $a[$id] }
            $title = "$($row['Title'])"
            # Rows GetTeamsTemplates owns: it adds and removes them as the templates in Teams change
            $syncOwned = $l -eq 'Teams Templates' -and "$($row['AdminCenterTemplate'])" -eq 'True'
            if (-not $a.Contains($id)) { & $add $(if ($syncOwned) { 'INFO' } else { 'FEIL' }) "$l #$id $title" 'borte' }
            elseif (-not $b.Contains($id)) { & $add $(if ($syncOwned) { 'INFO' } else { 'FEIL' }) "$l #$id $title" 'ny' }
            else {
                foreach ($f in (& $keys $b[$id] $a[$id])) {
                    $old = "$($b[$id][$f])"; $new = "$($a[$id][$f])"
                    if ($old -ceq $new) { continue }
                    $severity = if ($syncOwned -and $f -notin @('PrefixText', 'SuffixText')) { 'INFO' } else { 'FEIL' }
                    & $add $severity "$l #$id $title" "$f '$old' -> '$new'"
                }
            }
        }
    }
    $bp = @($Before.Pages); $ap = @($After.Pages)
    foreach ($p in @($ap | Where-Object { $_ -notin $bp -and $_ -notin $IgnorePages })) { & $add 'FEIL' "Side $p" 'ny' }
    foreach ($p in @($bp | Where-Object { $_ -notin $ap })) { & $add 'FEIL' "Side $p" 'borte' }
    return , $out.ToArray()
}

# ---------------------------------------------------------------------------
# Code under test: functions taken out of a script, without running the script
# ---------------------------------------------------------------------------
# The text of the named top-level functions and variable assignments in a script, for a
# test to dot-source: . ([scriptblock]::Create((Get-BpScriptText ...))). Throws when one
# of them is not there, so a renamed function fails the test instead of skipping it.
function Get-BpScriptText {
    param([Parameter(Mandatory)][string]$Path, [string[]]$Function = @(), [string[]]$Variable = @())
    $tokens = $null; $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath $Path).Path, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors) { throw "$Path har syntaksfeil: $($parseErrors[0].Message)" }
    $parts = [System.Collections.Generic.List[string]]::new()
    foreach ($name in $Variable) {
        $targets = @("`$$name", "`$script:$name")
        $found = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -in $targets }.GetNewClosure(), $false)
        if (-not $found) { throw "Fant ikke `$$name i $Path" }
        $parts.Add($found.Extent.Text)
    }
    foreach ($name in $Function) {
        $found = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }.GetNewClosure(), $false)
        if (-not $found) { throw "Fant ikke funksjonen $name i $Path" }
        $parts.Add($found.Extent.Text)
    }
    return $parts -join "`n`n"
}

# The actions of a Logic App definition in an ARM template, flattened: path, name and the
# action itself, for every action at any depth (scopes, conditions, loops, switch cases).
function Get-BpLogicAppActions {
    param([Parameter(Mandatory)][string]$Path)
    $template = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
    $workflow = @($template.resources | Where-Object { $_.type -eq 'Microsoft.Logic/workflows' })[0]
    if (-not $workflow) { throw "$Path har ingen Logic App" }
    $result = [System.Collections.Generic.List[object]]::new()
    $walk = $null
    $walk = {
        param($Actions, [string]$Prefix)
        if (-not $Actions) { return }
        foreach ($name in $Actions.Keys) {
            $a = $Actions[$name]
            $result.Add([pscustomobject]@{ Path = "$Prefix$name"; Name = $name; Action = $a })
            if ($a.actions) { & $walk $a.actions "$Prefix$name/" }
            if ($a.else -and $a.else.actions) { & $walk $a.else.actions "$Prefix$name/else/" }
            if ($a.default -and $a.default.actions) { & $walk $a.default.actions "$Prefix$name/default/" }
            if ($a.cases) { foreach ($c in $a.cases.Keys) { & $walk $a.cases[$c].actions "$Prefix$name/$c/" } }
        }
    }
    & $walk $workflow.properties.definition.actions ''
    return , $result.ToArray()
}

# Evaluates a Logic App expression ("@if(...)") without a tenant, so a test can check what it
# gives and not only how it is written. Knows only the functions below: an unknown one throws.
# $Trigger is what triggerBody() returns, $Variables what variables() reads.
function Invoke-BpLogicAppExpression {
    param([Parameter(Mandatory)][string]$Expression, [hashtable]$Trigger = @{}, [hashtable]$Variables = @{})
    $tokens = @([regex]::Matches($Expression.TrimStart('@'), "'(?:[^']|'')*'|\?\[|[\[\](),]|-?\d+|\w+|\S") | ForEach-Object Value)
    $state = @{ Pos = 0 }
    $parse = $null
    $parse = {
        $token = $tokens[$state.Pos++]
        if ($token[0] -eq "'") { $node = @{ Value = $token.Substring(1, $token.Length - 2).Replace("''", "'") } }
        elseif ($token -match '^-?\d+$') { $node = @{ Value = [int]$token } }
        elseif ($token -in 'true', 'false') { $node = @{ Value = ($token -eq 'true') } }
        elseif ($token -eq 'null') { $node = @{ Value = $null } }
        elseif ($tokens[$state.Pos] -eq '(') {
            $state.Pos++
            $list = [System.Collections.Generic.List[object]]::new()
            while ($tokens[$state.Pos] -ne ')') {
                $list.Add((& $parse))
                if ($tokens[$state.Pos] -eq ',') { $state.Pos++ }
                elseif ($tokens[$state.Pos] -ne ')') { throw "Uventet '$($tokens[$state.Pos])' i uttrykket" }
            }
            $state.Pos++
            $node = @{ Call = $token.ToLowerInvariant(); Args = $list }
        }
        else { throw "Uventet '$token' i uttrykket" }
        while ($state.Pos -lt $tokens.Count -and $tokens[$state.Pos] -in '?[', '[') {
            $state.Pos++
            $key = & $parse
            if ($tokens[$state.Pos++] -ne ']') { throw 'Mangler ] i uttrykket' }
            $node = @{ Call = 'item'; Args = @($node, $key) }
        }
        return $node
    }
    $eval = $null
    $eval = {
        param($Node)
        if (-not $Node.ContainsKey('Call')) { return $Node.Value }
        # if() evaluates only the branch it returns
        if ($Node.Call -eq 'if') {
            if (& $eval $Node.Args[0]) { return (& $eval $Node.Args[1]) } else { return (& $eval $Node.Args[2]) }
        }
        $v = [object[]]::new($Node.Args.Count)
        for ($i = 0; $i -lt $v.Count; $i++) { $v[$i] = & $eval $Node.Args[$i] }
        switch ($Node.Call) {
            'triggerbody' { return $Trigger }
            'variables' { return $Variables[$v[0]] }
            'item' { if ($null -eq $v[0]) { return $null } else { return $v[0][$v[1]] } }
            'coalesce' { foreach ($x in $v) { if ($null -ne $x) { return $x } }; return $null }
            'string' { return [string]$v[0] }
            'empty' { return [string]::IsNullOrEmpty([string]$v[0]) }
            'trim' { return ([string]$v[0]).Trim() }
            'length' { return ([string]$v[0]).Length }
            'greater' { return $v[0] -gt $v[1] }
            'equals' { return $v[0] -ceq $v[1] }
            'and' { return $v -notcontains $false }
            'concat' { return $v -join '' }
            'replace' { return ([string]$v[0]).Replace([string]$v[1], [string]$v[2]) }
            'substring' { return ([string]$v[0]).Substring($v[1], $v[2]) }
            'decodeuricomponent' { return [uri]::UnescapeDataString($v[0]) }
            default { throw "Invoke-BpLogicAppExpression kjenner ikke funksjonen $($Node.Call)()" }
        }
    }
    $tree = & $parse
    if ($state.Pos -ne $tokens.Count) { throw "Uventet '$($tokens[$state.Pos])' etter uttrykket" }
    return (& $eval $tree)
}

# ---------------------------------------------------------------------------
# Test-Installation.ps1
# ---------------------------------------------------------------------------
# The items and the summary line of Test-Installation's checklist.
function ConvertFrom-BpChecklist {
    param([AllowEmptyCollection()][string[]]$Lines = @())
    $items = @()
    $summary = $null
    foreach ($line in $Lines) {
        if ($line -match '^\s*\[(OK|MISSING|WARNING|SKIPPED|UNKNOWN)\s*\]\s+(.+)$') {
            $rest = $Matches[2]
            $status = $Matches[1]
            $name, $detail = $rest -split ' - ', 2
            $items += [pscustomobject]@{ Status = $status; Name = $name.Trim(); Detail = "$detail".Trim() }
        }
        elseif ($line -match '(\d+) missing, (\d+) warning\(s\), (\d+) ok, (\d+) skipped') {
            $summary = [pscustomobject]@{ Missing = [int]$Matches[1]; Warnings = [int]$Matches[2]; Ok = [int]$Matches[3]; Skipped = [int]$Matches[4] }
        }
    }
    return [pscustomobject]@{ Items = $items; Summary = $summary }
}

function ConvertTo-BpQuoted { param([string]$Text) "'" + ($Text -replace "'", "''") + "'" }

# Runs Source/Scripts/Test-Installation.ps1 in its own pwsh process - it ends with exit,
# which would end the test run - with the configuration's parameter file, PnP module and
# Azure CLI folder. The output goes to the console and to test-installation-<Label>.log.
function Invoke-BpTestInstallation {
    param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+$')][string]$Label, [string[]]$Arguments = @())
    $run = Get-BpTestRun
    $config = $run.Config
    if ($env:AZURE_CONFIG_DIR -ne $config.AzureConfigDir) { throw "AZURE_CONFIG_DIR er ikke satt til $($config.AzureConfigDir)" }
    $scripts = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' 'Source' 'Scripts')).Path
    $log = Join-Path $run.Folder "test-installation-$Label.log"
    $import = if ($config.PnPModulePath) { "Import-Module $(ConvertTo-BpQuoted $config.PnPModulePath) -DisableNameChecking" } else { 'Import-Module PnP.PowerShell' }
    $extra = @($Arguments | ForEach-Object { if ("$_" -match '^-\w+$') { "$_" } else { ConvertTo-BpQuoted "$_" } }) -join ' '
    $command = "$import; Set-Location $(ConvertTo-BpQuoted $scripts); & ./Test-Installation.ps1 -ParametersPath $(ConvertTo-BpQuoted $config.ParametersPath) $extra; exit `$LASTEXITCODE"
    $pwsh = (Get-Process -Id $PID).Path
    & $pwsh -NoProfile -Command $command *>&1 | Tee-Object -FilePath $log | Out-Host
    $exitCode = $LASTEXITCODE
    $parsed = ConvertFrom-BpChecklist -Lines @(Get-Content -LiteralPath $log -Encoding utf8)
    return [pscustomobject]@{ ExitCode = $exitCode; Items = $parsed.Items; Summary = $parsed.Summary; LogPath = $log }
}

# ---------------------------------------------------------------------------
# The tenant: PnP, Microsoft Graph, Azure Resource Manager
# ---------------------------------------------------------------------------
function Connect-BpTestSite {
    $run = Get-BpTestRun
    $c = $run.Config
    $p = @{ Url = $c.SiteUrl; ClientId = $c.PnPClientId; Tenant = $c.TenantId; Interactive = $true; ReturnConnection = $true }
    if ($c.PnPPersistLogin) { $p.PersistLogin = $true }
    $conn = Connect-PnPOnline @p
    $web = Get-PnPWeb -Includes CurrentUser -Connection $conn
    $run.Connection = $conn
    $run.Me = "$($web.CurrentUser.Email)"
    $run.WebUrl = "$($web.Url)".TrimEnd('/')
    return $conn
}

function Get-BpConnection {
    $run = Get-BpTestRun
    if ($null -eq $run.Connection) { throw 'Ikke koblet til testområdet. Kjør Connect-BpTestSite først.' }
    return $run.Connection
}

# A connection to one of the test spaces, with the same app and tenant.
function Connect-BpSpace {
    param([Parameter(Mandatory)][string]$Url)
    $c = (Get-BpTestRun).Config
    $p = @{ Url = $Url; ClientId = $c.PnPClientId; Tenant = $c.TenantId; Interactive = $true; ReturnConnection = $true }
    if ($c.PnPPersistLogin) { $p.PersistLogin = $true }
    return Connect-PnPOnline @p
}

function Invoke-BpGraph {
    param([Parameter(Mandatory)][string]$Path, [string]$Method = 'Get', $Body)
    $p = @{ Url = $Path; Method = $Method; Connection = (Get-BpConnection) }
    if ($null -ne $Body) { $p.Content = $Body }
    return Invoke-PnPGraphMethod @p
}

# az, always with the test configuration's own Azure CLI folder.
function Invoke-BpAzCli {
    $config = (Get-BpTestRun).Config
    if ($env:AZURE_CONFIG_DIR -ne $config.AzureConfigDir) { throw "AZURE_CONFIG_DIR er ikke satt til $($config.AzureConfigDir)" }
    $output = & az @args --only-show-errors 2>&1
    if ($LASTEXITCODE -ne 0) { throw "az $($args[0]) $($args[1]) feilet: $(($output | Out-String).Trim())" }
    return ($output | Out-String)
}

function Get-BpAzAccount {
    $config = (Get-BpTestRun).Config
    return (Invoke-BpAzCli account show --subscription $config.SubscriptionId --output json | ConvertFrom-Json)
}

function Get-BpAzToken {
    param([Parameter(Mandatory)][ValidateSet('Arm', 'Graph')][string]$For)
    $config = (Get-BpTestRun).Config
    if ($For -eq 'Arm' -and $script:ArmToken -and $script:ArmTokenExpires -gt (Get-Date).AddMinutes(5)) { return $script:ArmToken }
    if ($For -eq 'Graph' -and $script:GraphToken -and $script:GraphTokenExpires -gt (Get-Date).AddMinutes(5)) { return $script:GraphToken }
    $token = if ($For -eq 'Arm') {
        Invoke-BpAzCli account get-access-token --subscription $config.SubscriptionId --resource https://management.azure.com --output json | ConvertFrom-Json
    }
    else {
        Invoke-BpAzCli account get-access-token --tenant $config.TenantId --resource-type ms-graph --output json | ConvertFrom-Json
    }
    if (-not [string]::Equals("$($token.tenant)", "$($config.TenantId)", [StringComparison]::OrdinalIgnoreCase)) { throw "Tokenet er for tenant $($token.tenant), ikke testtenanten" }
    if ($For -eq 'Arm') { $script:ArmToken = $token.accessToken; $script:ArmTokenExpires = [datetime]$token.expiresOn }
    else { $script:GraphToken = $token.accessToken; $script:GraphTokenExpires = [datetime]$token.expiresOn }
    return $token.accessToken
}

# A call to Azure Resource Manager in the configuration's resource group - nowhere else.
# $Path is relative to the resource group: 'providers/Microsoft.Logic/workflows/X/runs?...'.
function Invoke-BpArm {
    param([Parameter(Mandatory)][string]$Path, [string]$Method = 'Get', $Body, [switch]$Raw)
    $config = (Get-BpTestRun).Config
    $base = "https://management.azure.com/subscriptions/$($config.SubscriptionId)/resourceGroups/$($config.ResourceGroup)"
    $uri = if ($Path -match '^https://') {
        if (-not $Path.StartsWith("$base/", [StringComparison]::OrdinalIgnoreCase)) { throw "Bare ressursgruppen i oppsettet: $Path" }
        $Path
    }
    else { "$base/$($Path.TrimStart('/'))" }
    $p = @{ Uri = $uri; Method = $Method; Headers = @{ Authorization = "Bearer $(Get-BpAzToken -For Arm)" } }
    if ($null -ne $Body) {
        $json = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 10 }
        $p.Body = [Text.Encoding]::UTF8.GetBytes($json); $p.ContentType = 'application/json; charset=utf-8'
    }
    if ($Raw) { return (Invoke-WebRequest @p).Content }
    return Invoke-RestMethod @p
}

# Graph with the Azure CLI's token, for what the PnP app has no rights to: the directory
# setting with ClassificationList.
function Invoke-BpEntraGraph {
    param([Parameter(Mandatory)][string]$Path, [string]$Method = 'Get', $Body)
    $p = @{ Uri = "https://graph.microsoft.com/v1.0/$Path"; Method = $Method; Headers = @{ Authorization = "Bearer $(Get-BpAzToken -For Graph)" } }
    # A Post without content goes as a form, and Graph answers 415: send an empty object
    if ($null -eq $Body -and $Method -eq 'Post') { $Body = @{} }
    if ($null -ne $Body) { $p.Body = [Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 10 -Compress)); $p.ContentType = 'application/json; charset=utf-8' }
    return Invoke-RestMethod @p
}

function Get-BpGroupUnifiedSetting {
    return @((Invoke-BpEntraGraph -Path 'groupSettings').value | Where-Object { $_.templateId -eq $script:GroupUnifiedTemplateId })[0]
}

# ClassificationList in Entra ID, or $null when the tenant has no Group.Unified setting.
function Get-BpClassificationList {
    $setting = Get-BpGroupUnifiedSetting
    if (-not $setting) { return $null }
    return "$(@($setting.values | Where-Object { $_.name -eq 'ClassificationList' })[0].value)"
}

function Set-BpGroupSettingValue {
    param([Parameter(Mandatory)][string]$SettingId, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    $setting = Invoke-BpEntraGraph -Path "groupSettings/$SettingId"
    $values = @($setting.values | ForEach-Object { if ($_.name -eq $Name) { @{ name = $_.name; value = $Value } } else { @{ name = $_.name; value = $_.value } } })
    Invoke-BpEntraGraph -Path "groupSettings/$SettingId" -Method Patch -Body @{ values = $values } | Out-Null
    $now = "$(@((Invoke-BpEntraGraph -Path "groupSettings/$SettingId").values | Where-Object { $_.name -eq $Name })[0].value)"
    if ($now -cne $Value) { throw "$Name ble '$now', ikke '$Value'" }
}

# Changes ClassificationList for the whole tenant, after saving the original. Only for the
# TenantWide tests, which the user approves for each run.
function Set-BpClassificationList {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Value)
    $setting = Get-BpGroupUnifiedSetting
    if (-not $setting) { throw 'Tenanten har ingen Group.Unified-innstilling i Entra ID, så ClassificationList kan ikke settes her.' }
    $original = "$(@($setting.values | Where-Object { $_.name -eq 'ClassificationList' })[0].value)"
    Save-BpOriginal -Entry @{ Key = "Entra|$($setting.id)|ClassificationList"; Kind = 'GroupSetting'; SettingId = $setting.id; Name = 'ClassificationList'; Original = $original }
    Set-BpGroupSettingValue -SettingId $setting.id -Name 'ClassificationList' -Value $Value
    Write-Host "  ClassificationList i Entra ID = '$Value'" -ForegroundColor DarkGray
}

# ---------------------------------------------------------------------------
# Logic Apps and runbooks
# ---------------------------------------------------------------------------
function Get-BpWorkflowPath { param([Parameter(Mandatory)][string]$Name) "providers/Microsoft.Logic/workflows/$Name" }

# Points one action in a Logic App somewhere else, so it fails. The whole Logic App is saved in
# the run folder first, and Restore-BpChanges puts it back.
function Set-BpWorkflowInput {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Action, [Parameter(Mandatory)][ValidateSet('uri', 'path')][string]$Property, [Parameter(Mandatory)][string]$Value)
    $json = Invoke-BpArm -Path "$(Get-BpWorkflowPath $Name)?api-version=2019-05-01" -Raw
    $file = Join-Path (Get-BpTestRun).Folder "logicapp-$Name.json"
    # A second change in the same run must not replace the original
    if (-not (Test-Path -LiteralPath $file)) { Set-Content -LiteralPath $file -Value $json -Encoding utf8 }
    $workflow = $json | ConvertFrom-Json -AsHashtable
    $find = {
        param($actions)
        foreach ($k in @($actions.Keys)) {
            if ($k -eq $Action) { return $actions[$k] }
            foreach ($inner in $actions[$k]['actions'], $actions[$k]['else']?['actions']) { if ($inner) { $r = & $find $inner; if ($r) { return $r } } }
        }
    }
    $target = & $find $workflow.properties.definition.actions
    if (-not $target) { throw "$Name har ingen handling med navnet $Action" }
    if (-not $target.inputs.Contains($Property)) { throw "$Action har ingen '$Property'" }
    Save-BpOriginal -Entry @{ Key = "Workflow|$Name"; Kind = 'Workflow'; Name = $Name; Original = $file }
    $target.inputs[$Property] = $Value
    Write-BpWorkflow -Name $Name -Workflow $workflow
}

function Restore-BpWorkflow {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Path)
    Write-BpWorkflow -Name $Name -Workflow (Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable)
}

function Write-BpWorkflow {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][hashtable]$Workflow)
    # Only what a Logic App is made from: the rest of what Azure returns is read-only
    $body = @{ location = $Workflow.location; properties = @{ definition = $Workflow.properties.definition; parameters = $Workflow.properties.parameters; state = $Workflow.properties.state } }
    if ($Workflow.tags) { $body.tags = $Workflow.tags }
    if ($Workflow.identity) {
        $body.identity = @{ type = $Workflow.identity.type }
        if ($Workflow.identity['userAssignedIdentities']) {
            $body.identity.userAssignedIdentities = @{}
            foreach ($id in $Workflow.identity.userAssignedIdentities.Keys) { $body.identity.userAssignedIdentities[$id] = @{} }
        }
    }
    $null = Invoke-BpArm -Path "$(Get-BpWorkflowPath $Name)?api-version=2019-05-01" -Method Put -Body (ConvertTo-Json -InputObject $body -Depth 100 -Compress)
}

# Runs a Logic App's trigger now and waits for the run it started.
function Start-BpLogicAppRun {
    param([Parameter(Mandatory)][string]$Name, [string]$Trigger = 'Recurrence', [int]$TimeoutMinutes = 15)
    $workflow = Get-BpWorkflowPath $Name
    $start = (Get-Date).ToUniversalTime().AddSeconds(-5)
    Invoke-BpArm -Path "$workflow/triggers/$Trigger/run?api-version=2019-05-01" -Method Post | Out-Null
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 15
        $run = @((Invoke-BpArm -Path "$workflow/runs?api-version=2019-05-01&`$top=10").value |
                Where-Object { ([datetime]$_.properties.startTime).ToUniversalTime() -ge $start } |
                Sort-Object { [datetime]$_.properties.startTime } | Select-Object -First 1)
        if ($run -and $run[0].properties.status -notin @('Running', 'Waiting')) {
            return [pscustomobject]@{ Name = $run[0].name; Status = "$($run[0].properties.status)"; StartTime = $run[0].properties.startTime }
        }
    }
    throw "$Name kjørte ikke ferdig innen $TimeoutMinutes minutter"
}

# Status, code and outputs of one action in one run.
function Get-BpLogicAppAction {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$RunName, [Parameter(Mandatory)][string]$Action)
    $a = Invoke-BpArm -Path "$(Get-BpWorkflowPath $Name)/runs/$RunName/actions/$Action`?api-version=2019-05-01"
    $outputs = $null
    if ($a.properties.outputsLink.uri) { $outputs = Invoke-RestMethod -Uri $a.properties.outputsLink.uri }
    return [pscustomobject]@{ Status = "$($a.properties.status)"; Code = "$($a.properties.code)"; Outputs = $outputs }
}

# The runs a Logic App's list trigger started for one list item since a time, oldest first.
# The trigger outputs of each run say which item it was started for.
function Get-BpLogicAppRunsForItem {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][int]$ItemId, [Parameter(Mandatory)][datetime]$Since)
    $workflow = Get-BpWorkflowPath $Name
    $from = $Since.ToUniversalTime().AddSeconds(-30).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $runs = @((Invoke-BpArm -Path "$workflow/runs?api-version=2019-05-01&`$filter=startTime ge $from").value)
    $mine = foreach ($r in $runs) {
        $uri = "$($r.properties.trigger.outputsLink.uri)"
        if (-not $uri) { continue }
        $out = Invoke-RestMethod -Uri $uri
        if ("$($out.body.ID)" -ne "$ItemId") { continue }
        [pscustomobject]@{ Name = $r.name; Status = "$($r.properties.status)"; StartTime = [datetime]$r.properties.startTime }
    }
    return , @($mine | Sort-Object StartTime)
}

# Waits until the trigger has started a run for the item and every run for it has finished.
function Wait-BpLogicAppRunsForItem {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][int]$ItemId, [Parameter(Mandatory)][datetime]$Since, [int]$TimeoutMinutes = 10)
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 20
        $runs = Get-BpLogicAppRunsForItem -Name $Name -ItemId $ItemId -Since $Since
        if ($runs.Count -gt 0 -and -not @($runs | Where-Object Status -in 'Running', 'Waiting')) { return , $runs }
    }
    throw "$Name startet ingen kjøring for element $ItemId som ble ferdig innen $TimeoutMinutes minutter"
}

# The log lines of a runbook's jobs since a time, matching a pattern.
function Get-BpRunbookJobLines {
    param([Parameter(Mandatory)][string]$Runbook, [Parameter(Mandatory)][datetime]$Since, [string]$Pattern = '.')
    $config = (Get-BpTestRun).Config
    $account = "providers/Microsoft.Automation/automationAccounts/$($config.AutomationAccount)"
    $from = $Since.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $jobs = @((Invoke-BpArm -Path "$account/jobs?api-version=2023-11-01&`$filter=properties/startTime ge $from").value | Where-Object { $_.properties.runbook.name -eq $Runbook })
    foreach ($j in $jobs) {
        $lines = @((Invoke-BpArm -Path "$account/jobs/$($j.name)/streams?api-version=2023-11-01").value | ForEach-Object { "$($_.properties.summary)" } | Where-Object { $_ -match $Pattern })
        [pscustomobject]@{ Job = $j.name; Status = "$($j.properties.status)"; Lines = $lines }
    }
}

# ---------------------------------------------------------------------------
# Orders
# ---------------------------------------------------------------------------
function Get-BpProvisioningType {
    param([Parameter(Mandatory)][string]$InternalTitle)
    $types = @(Get-PnPListItem -List $script:TypesList -PageSize 500 -Connection (Get-BpConnection))
    $type = $types | Where-Object { "$($_.FieldValues['InternalTitle'])" -eq $InternalTitle } | Select-Object -First 1
    if ($null -eq $type) { throw "Fant ingen type med InternalTitle '$InternalTitle' i $script:TypesList" }
    return [pscustomobject]@{
        Title         = "$($type.FieldValues['Title'])"
        InternalTitle = $InternalTitle
        Teamify       = ($InternalTitle -eq 'Microsoft Teams Team' -or "$($type.FieldValues['Teamify'])" -eq 'True')
    }
}

# DefaultLCID and DefaultTimeZone, or 1044 and 4 - as the web part reads them.
function Get-BpRegionalDefaults {
    $lcid = "$(Get-BpSetting -Title 'DefaultLCID')".Trim()
    $timeZone = "$(Get-BpSetting -Title 'DefaultTimeZone')".Trim()
    return [pscustomobject]@{
        Lcid       = $(if ($lcid -match '^[1-9][0-9]{0,8}$') { [int]$lcid } else { 1044 })
        TimeZoneId = $(if ($timeZone -match '^[1-9][0-9]{0,8}$') { [int]$timeZone } else { 4 })
    }
}

# Puts an order in 'Provisioning Requests' with the fields the ordering web part writes
# (useProvisionDrawer.ts, as TestProvisioning in Test-Installation.ps1). It is Approved
# from the start, as the web part writes it when auto approval is on - so the run never
# turns EnableAutoApproval on for everyone else's orders. $Fields overrides or adds fields.
function New-BpTestOrder {
    param(
        [Parameter(Mandatory)][string]$CaseId,
        [Parameter(Mandatory)][ValidateSet('Office 365 Group', 'Microsoft Teams Team', 'Team Site', 'Communication Site')][string]$SpaceTypeInternal,
        [hashtable]$Fields = @{},
        [ValidateSet('Approved', 'Submitted', 'Not Submitted')][string]$Status = 'Approved',
        [string]$TitleSuffix = '',
        # Leaves an Approved order unapproved in the list, as when the requester sets Status
        # to Approved without an approver (GHSA-hqv3-3828-74v5). Only for the tests of that.
        [switch]$NotApprovedInList
    )
    $run = Get-BpTestRun
    $conn = Get-BpConnection
    $type = Get-BpProvisioningType -InternalTitle $SpaceTypeInternal
    $name = Get-BpTestName -CaseId $CaseId
    $title = if ($TitleSuffix) { "$($name.Title) $TitleSuffix" } else { $name.Title }
    $managedPath = "$(Get-BpSetting -Title 'SPOManagedPath')".Trim().Trim('/')
    if (-not $managedPath) { $managedPath = 'sites' }
    $regional = Get-BpRegionalDefaults
    $siteUrl = "https://$($run.Config.TenantName).sharepoint.com/$managedPath/$($name.Alias)"
    $values = [ordered]@{
        Title                   = $title
        SpaceDisplayName        = $title
        Description             = "Testbestilling $CaseId fra integrasjonstestene (kjøring $($run.RunId)). Ryddes etter kjøringen."
        BusinessJustification   = ''
        AdditionalInfo          = ''
        SpaceType               = $type.Title
        SpaceTypeInternal       = $SpaceTypeInternal
        Teamify                 = $type.Teamify
        TeamsTemplate           = $(if ($type.Teamify) { 'standard' } else { '' })
        Owners                  = @($run.Me)
        RequestedBy             = @($run.Me)
        ConfidentialData        = $false
        Visibility              = 'Private'
        ExternalSharingRequired = $false
        Guests                  = ''
        ApplyPnPTemplate        = $false
        ReadOnlyGroup           = $false
        InternalChannel         = $false
        RequestedSource         = 'BP.TestKit'
        SiteURL                 = "$siteUrl, $siteUrl"
        SiteAlias               = $name.Alias
        MailboxAlias            = $name.Alias
        TimeZoneId              = $regional.TimeZoneId
        LCID                    = $regional.Lcid
        JoinHub                 = $false
        HubSiteTitle            = ''
        HubSite                 = ''
        ParentSite              = ''
        Status                  = $Status
        Stage                   = $Status
        RequestKey              = [guid]::NewGuid().ToString()
    }
    # A field set to $null in $Fields is left out, as the web part leaves out what it has no value for
    foreach ($k in $Fields.Keys) { if ($null -eq $Fields[$k]) { $values.Remove($k) } else { $values[$k] = $Fields[$k] } }
    $item = Add-PnPListItem -List $script:RequestsList -Values ([hashtable]$values) -Connection $conn
    $order = [pscustomobject]@{ Id = [int]$item.Id; CaseId = $CaseId; Title = "$($values.Title)"; Alias = $name.Alias; SiteUrl = $siteUrl; Status = $Status; SpaceTypeInternal = $SpaceTypeInternal; Created = (Get-Date); ApprovedInList = $false }
    Add-BpLedgerEntry -Kind Request -CaseId $CaseId -Id "$($order.Id)" -Url $siteUrl -List $script:RequestsList -Title $order.Title
    # With content approval on the list, ProcessProvisionRequest provisions only what an
    # approver has approved in the list. The run approves its own Approved orders, as
    # ProcessApprovalRequest does after an approval - the last write to the order.
    if ($Status -eq 'Approved' -and -not $NotApprovedInList -and (Test-BpContentApproval)) {
        Approve-BpListItem -Id $order.Id
        $order.ApprovedInList = $true
    }
    Write-Host "  Bestilling $($order.Id) ($CaseId): $SpaceTypeInternal -> $siteUrl, $Status$(if ($order.ApprovedInList) { ', godkjent i listen' })" -ForegroundColor Cyan
    return $order
}

# Content approval on 'Provisioning Requests' (GHSA-hqv3-3828-74v5): an approver sets the
# approval status, and every other change sets it back to Pending. _ModerationStatus is a
# number in every site language: 0 Approved, 1 Rejected, 2 Pending, 3 Draft, 4 Scheduled.
function Test-BpContentApproval {
    param([string]$List = $script:RequestsList)
    $conn = Get-BpConnection
    $l = Get-PnPList -Identity $List -Connection $conn
    return [bool](Get-PnPProperty -ClientObject $l -Property EnableModeration -Connection $conn)
}

function Get-BpModerationStatus {
    param([Parameter(Mandatory)][int]$Id, [string]$List = $script:RequestsList)
    $f = (Get-PnPListItem -List $List -Id $Id -Fields '_ModerationStatus' -Connection (Get-BpConnection)).FieldValues
    if ($null -eq $f['_ModerationStatus']) { return $null }
    return [int]$f['_ModerationStatus']
}

# Approves an item in the list as an approver does, with the same call as
# ProcessApprovalRequest: ValidateUpdateListItem with _ModerationStatus 0.
function Approve-BpListItem {
    param([Parameter(Mandatory)][int]$Id, [string]$List = $script:RequestsList)
    $conn = Get-BpConnection
    $l = Get-PnPList -Identity $List -Connection $conn
    $body = @{ formValues = @(@{ FieldName = '_ModerationStatus'; FieldValue = '0' }); bNewDocumentUpdate = $false }
    $r = Invoke-PnPSPRestMethod -Method Post -Url "/_api/web/lists(guid'$($l.Id)')/items($Id)/ValidateUpdateListItem" -Content $body -ContentType 'application/json;odata=nometadata' -Connection $conn
    $values = @(if ($r.value) { $r.value } elseif ($r.d) { $r.d.ValidateUpdateListItem.results })
    $errors = @($values | Where-Object { $_.HasException } | ForEach-Object { "$($_.FieldName): $($_.ErrorMessage)" })
    if ($errors) { throw "Kunne ikke godkjenne element $Id i ${List}: $($errors -join '; ')" }
    $status = Get-BpModerationStatus -Id $Id -List $List
    if ($status -ne 0) { throw "Element $Id i $List har godkjenningsstatus $status etter godkjenningen, ikke 0 (Godkjent)" }
}

function Get-BpTestOrder {
    param([Parameter(Mandatory)][int]$Id)
    $f = (Get-PnPListItem -List $script:RequestsList -Id $Id -Connection (Get-BpConnection)).FieldValues
    return [pscustomobject]@{
        Id = $Id; Status = "$($f['Status'])"; StatusReason = "$($f['StatusReason'])"; Comments = "$($f['Comments'])"
        GroupId = "$($f['GroupId'])"; SiteUrl = "$(if ($f['SiteURL']) { $f['SiteURL'].Url })"; Classification = "$($f['Classification'])"; Modified = $f['Modified']
    }
}

# Waits until every order has reached one of $Until (by default a final status), and
# returns them, with SeenAt: when the wait saw the status. An order still going at the
# timeout is returned as it is, without SeenAt.
function Wait-BpTestOrder {
    param([Parameter(Mandatory)][int[]]$Id, [int]$TimeoutMinutes = 40, [string[]]$Until = $script:FinalStates)
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    $done = @{}
    $last = @{}
    while ($true) {
        foreach ($i in $Id) {
            if ($done.ContainsKey($i)) { continue }
            $o = Get-BpTestOrder -Id $i
            if ($last[$i] -ne $o.Status) { Write-Host "  $(Get-Date -Format HH:mm:ss)  bestilling $i  $($o.Status)" -ForegroundColor DarkGray; $last[$i] = $o.Status }
            if ($o.Status -in $Until) { $done[$i] = $o | Add-Member -NotePropertyName SeenAt -NotePropertyValue (Get-Date) -PassThru }
        }
        if ($done.Count -eq $Id.Count -or (Get-Date) -ge $deadline) { break }
        Start-Sleep -Seconds 20
    }
    return , @(foreach ($i in $Id) { if ($done.ContainsKey($i)) { $done[$i] } else { Get-BpTestOrder -Id $i } })
}

# Live Microsoft 365 groups with an alias.
function Get-BpGroupsByAlias {
    param([Parameter(Mandatory)][string]$Alias)
    return , @((Invoke-BpGraph -Path "v1.0/groups?`$filter=mailNickname eq '$Alias'&`$select=id,displayName").value)
}

# What an order became: the site (template, language, time zone, classification, hub), the
# group (name, alias, classification, visibility) and the team (settings, channels). Writes
# the group or site to the ledger, so cleanup finds it.
function Get-BpSpaceFacts {
    param([Parameter(Mandatory)][int]$Id, [string]$CaseId = '')
    $order = Get-BpTestOrder -Id $Id
    $facts = [ordered]@{ Id = $Id; Status = $order.Status; StatusReason = $order.StatusReason; SiteUrl = $order.SiteUrl; RequestClassification = $order.Classification; GroupId = $order.GroupId }
    if ($order.GroupId) { Add-BpLedgerEntry -Kind Group -CaseId $CaseId -Id $order.GroupId -Url $order.SiteUrl }
    if ($order.SiteUrl) {
        try {
            $site = Get-PnPTenantSite -Identity $order.SiteUrl -Connection (Get-BpConnection)
            if (-not $order.GroupId) { Add-BpLedgerEntry -Kind Site -CaseId $CaseId -Url $order.SiteUrl -Title $site.Title }
            $facts.Title = $site.Title; $facts.Template = "$($site.Template)"; $facts.HubSiteId = "$($site.HubSiteId)"; $facts.Lcid = [int]$site.Lcid
            $spaceConnection = Connect-BpSpace -Url $order.SiteUrl
            $web = Get-PnPWeb -Includes RegionalSettings.TimeZone, Language -Connection $spaceConnection
            $facts.WebLanguage = [int]$web.Language
            $facts.TimeZoneId = [int]$web.RegionalSettings.TimeZone.Id
            # Get-PnPTenantSite does not fill in Classification - it is on the Site object
            $facts.SiteClassification = "$((Get-PnPSite -Includes Classification -Connection $spaceConnection).Classification)"
        }
        catch { $facts.SiteError = $_.Exception.Message }
    }
    if ($order.GroupId) {
        try {
            $g = Invoke-BpGraph -Path "v1.0/groups/$($order.GroupId)?`$select=displayName,mailNickname,classification,visibility,resourceProvisioningOptions"
            $facts.GroupName = "$($g.displayName)"; $facts.GroupAlias = "$($g.mailNickname)"; $facts.GroupClassification = "$($g.classification)"
            $facts.GroupVisibility = "$($g.visibility)"; $facts.IsTeam = (@($g.resourceProvisioningOptions) -contains 'Team')
            if ($facts.IsTeam) {
                $team = Invoke-BpGraph -Path "v1.0/teams/$($order.GroupId)?`$select=memberSettings,funSettings,guestSettings,messagingSettings"
                $facts.TeamMemberSettings = $team.memberSettings; $facts.TeamFunSettings = $team.funSettings
                $facts.Channels = @((Invoke-BpGraph -Path "v1.0/teams/$($order.GroupId)/channels?`$select=displayName").value | ForEach-Object { "$($_.displayName)" })
            }
        }
        catch { $facts.GroupError = $_.Exception.Message }
    }
    return [pscustomobject]$facts
}

Export-ModuleMember -Function @(
    'Get-BpExpectedLists', 'Get-BpConfigKeys', 'Test-BpTestConfig', 'Import-BpTestConfig', 'Assert-BpTenantMatch',
    'New-BpRunId', 'Initialize-BpTestRun', 'Get-BpTestRun', 'Get-BpTestName',
    'Write-BpTestFact', 'Get-BpTestFacts',
    'Read-BpChanges', 'Set-BpListValue', 'Get-BpSetting', 'Set-BpSetting', 'Use-BpSettings', 'Restore-BpChanges',
    'Add-BpLedgerEntry', 'Get-BpLedger', 'Get-BpCleanupPlan', 'Format-BpCleanupPlan', 'Find-BpTestLeftovers', 'Invoke-BpTestCleanup',
    'Import-BpCatalog', 'Get-BpCaseId', 'Get-BpSetupErrors', 'Export-BpTestReport',
    'Get-BpSnapshot', 'Save-BpSnapshot', 'Read-BpSnapshot', 'Compare-BpSnapshot',
    'Get-BpScriptText', 'Get-BpLogicAppActions', 'Invoke-BpLogicAppExpression',
    'ConvertFrom-BpChecklist', 'Invoke-BpTestInstallation',
    'Connect-BpTestSite', 'Get-BpConnection', 'Connect-BpSpace', 'Invoke-BpGraph', 'Invoke-BpEntraGraph', 'Invoke-BpAzCli', 'Get-BpAzAccount', 'Get-BpAzToken', 'Invoke-BpArm',
    'Get-BpClassificationList', 'Set-BpClassificationList', 'Set-BpGroupSettingValue',
    'Set-BpWorkflowInput', 'Start-BpLogicAppRun', 'Get-BpLogicAppAction', 'Get-BpLogicAppRunsForItem', 'Wait-BpLogicAppRunsForItem', 'Get-BpRunbookJobLines',
    'Get-BpProvisioningType', 'Get-BpRegionalDefaults', 'New-BpTestOrder', 'Test-BpContentApproval', 'Get-BpModerationStatus', 'Approve-BpListItem', 'Get-BpTestOrder', 'Wait-BpTestOrder', 'Get-BpGroupsByAlias', 'Get-BpSpaceFacts'
)
