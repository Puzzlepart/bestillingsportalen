<#
.SYNOPSIS
    Generates a ready-to-use parameters.json for deploy.ps1 by reading the environment
    you are signed in to with the Azure CLI.

.DESCRIPTION
    Connects with the Azure CLI (runs 'az login' if needed), lets you pick a subscription
    if you have several, and auto-fills everything that can be derived from the connected
    environment:

        tenantId          - from the Azure CLI context
        subscriptionId    - from the Azure CLI context (interactive picker when multiple)
        fullTenantName    - the tenant's initial *.onmicrosoft.com domain (via Microsoft Graph)
        spoTenantName     - derived from the initial domain prefix
        resourceGroupName - an existing installation's resource group, or the one named
        region              with -ResourceGroupName; region follows the resource group
        managedPath       - the tenant's "Create group sites under" setting, read with
                            Get-PnPTenant (opt-in: needs PnP.PowerShell and one sign-in
                            as SharePoint administrator - see the note below)

    Everything else gets a sensible default from parameters.template.json. The service
    account UPN is prompted for (or passed with -ServiceAccountUPN).

    The script only reads - it changes nothing in the environment.

    Everything except managedPath is read through the Azure CLI. The Azure CLI cannot
    obtain a SharePoint token without a separate SPO-scoped sign-in, so reading the
    managed path goes through PnP.PowerShell instead and is offered as a prompt rather
    than done unconditionally. Decline it (or run with -Force) and the template default
    is kept - the value is a suggestion, not a blocker.

.PARAMETER Tenant
    The target tenant to generate parameters for - initial domain
    (e.g. contoso.onmicrosoft.com) or tenant id. Prompted for when omitted.
    The script signs the Azure CLI in to THIS tenant and only offers
    subscriptions that belong to it, so anyone working across several
    tenants cannot generate parameters against the wrong environment.

.PARAMETER OutputPath
    Where to write the generated file. Default: .\parameters.json (next to deploy.ps1).
    Use one file per tenant (e.g. .\parameters-contoso.json - parameters-*.json is
    git-ignored) and pass it to deploy.ps1 with -ParametersPath.

.PARAMETER ServiceAccountUPN
    UPN of the service account used for the delegated API connections. Prompted for when omitted.

.PARAMETER Region
    Azure region for the resources. Default: norwayeast - but when an existing
    installation is found in the subscription, its region is used instead (a Logic App
    cannot be moved, so redeploying into another region fails). Likewise, when the
    resource group already exists, its region is used: the automation account is created
    in the resource group's region, and the runbooks must be in the same region. Pass
    this explicitly to keep your own value; the script then says so and leaves the
    mismatch to you.

.PARAMETER ResourceGroupName
    Name of a resource group created in advance - typically when the customer grants
    Owner on one resource group of their own rather than on the subscription. The
    script looks it up in the selected subscription:
      - it exists: it is used, and so is its region unless -Region is given
      - it does not exist: the name is kept, and deploy.ps1 creates the group, which
        takes Owner or Contributor on the subscription
    Default: the resource group of an existing installation in the subscription, else
    'rg-bestillingsportalen' from parameters.template.json. With the default and no
    rights to create resource groups, the script lists the resource groups where the
    account can install and lets you pick one (with -Force it only lists them).

.PARAMETER Force
    Overwrite an existing parameters.json without asking. Also skips the managed path
    lookup, since that needs an interactive sign-in and would hang an unattended run.

.EXAMPLE
    ./GenerateParameters.ps1

.EXAMPLE
    ./GenerateParameters.ps1 -Tenant contoso.onmicrosoft.com -ServiceAccountUPN svc-bp@contoso.com -Region westeurope -Force

.EXAMPLE
    ./GenerateParameters.ps1 -Tenant contoso.onmicrosoft.com -ResourceGroupName rg-contoso-bestilling

    Uses the resource group the customer has created, and its region.
#>
param
(
    [string]$Tenant,
    [string]$OutputPath = ".\parameters.json",
    [string]$ServiceAccountUPN,
    [string]$Region = "norwayeast",
    [string]$ResourceGroupName,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    Write-Host "Azure CLI is not installed. Install it from https://learn.microsoft.com/cli/azure/install-azure-cli and re-run." -ForegroundColor Red
    exit 1
}

$templatePath = Join-Path $PSScriptRoot "parameters.template.json"
if (-not (Test-Path $templatePath)) {
    Write-Host "parameters.template.json was not found next to this script ($templatePath)." -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------------------
# 1. Target tenant + Azure CLI sign-in
# Always anchored to an explicitly stated target tenant, so anyone who
# works across several tenants cannot generate parameters against the wrong
# environment by accident. Only subscriptions in the target tenant are offered.
# ---------------------------------------------------------------------------
while ([string]::IsNullOrWhiteSpace($Tenant)) {
    $Tenant = Read-Host "Which tenant are you generating parameters for? Enter the initial domain or tenant id (e.g. contoso.onmicrosoft.com)"
}

# A UPN pasted by mistake (user@tenant.onmicrosoft.com) - the domain part is the tenant
if ($Tenant -match '@') {
    $derivedTenant = ($Tenant -split '@')[-1]
    Write-Host "'$Tenant' looks like a user account (UPN), not a tenant - using the domain part '$derivedTenant' as the tenant." -ForegroundColor Yellow
    $Tenant = $derivedTenant
}

# Resolve the tenant to its id via the public OpenID discovery endpoint (no auth
# needed). This catches typos with a clear error BEFORE any sign-in, and gives an
# exact tenant id to verify the session against afterwards.
if ($Tenant -match '^[0-9a-fA-F\-]{36}$') {
    $targetTenantId = $Tenant
}
else {
    try {
        $oidc = Invoke-RestMethod -Uri "https://login.microsoftonline.com/$Tenant/v2.0/.well-known/openid-configuration" -ErrorAction Stop
        $targetTenantId = ($oidc.issuer -split '/')[3]
        Write-Host "Tenant '$Tenant' resolved to tenant id $targetTenantId" -ForegroundColor Green
    }
    catch {
        Write-Host "Could not resolve tenant '$Tenant' - check the spelling (expected an initial domain like contoso.onmicrosoft.com, or a tenant id). Aborting." -ForegroundColor Red
        exit 1
    }
}

# The Azure CLI caches sessions across runs (and tenants), so an existing session
# with access to the target tenant can be reused without a new MFA round trip -
# it is offered for reuse instead of forcing a fresh az login every time.
Write-Host "Checking for an existing Azure CLI session for tenant '$Tenant' ($targetTenantId)..." -ForegroundColor Yellow

$cachedSubsJson = az account list --output json 2>$null
$cachedSubs = if ($cachedSubsJson) { @($cachedSubsJson | ConvertFrom-Json) } else { @() }
$cachedForTarget = @($cachedSubs | Where-Object { $_.tenantId -eq $targetTenantId })

$account = $null
if ($cachedForTarget.Count -gt 0) {
    Write-Host "Found an existing Azure CLI session with access to tenant '$Tenant' as $($cachedForTarget[0].user.name)." -ForegroundColor Green
    $reuse = if ($Force) { 'y' } else { Read-Host "Reuse this session? ( y = reuse / n = sign in again )" }
    if ($reuse -eq 'y') {
        az account set --subscription $cachedForTarget[0].id
        $account = az account show | ConvertFrom-Json
    }
}

if ($null -eq $account) {
    Write-Host "Signing in to tenant '$Tenant' - a browser window will open; pick the account you will run the installation with..." -ForegroundColor Yellow
    # --allow-no-subscriptions: an account with no Azure access yet (SharePoint
    # administrator only) can still generate the file for deploy.ps1 -SharePointOnly
    az login --tenant $targetTenantId --allow-no-subscriptions --only-show-errors | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "az login against tenant '$Tenant' ($targetTenantId) failed - see the error above. Aborting." -ForegroundColor Red
        exit 1
    }
    $account = az account show | ConvertFrom-Json
}

# The generated parameters must come from the TARGET tenant - never silently
# continue on whatever tenant a leftover session happens to be in.
if ($null -eq $account -or $account.tenantId -ne $targetTenantId) {
    Write-Host "The active Azure CLI session is in tenant '$($account.tenantId)', not the target '$targetTenantId'. Aborting." -ForegroundColor Red
    exit 1
}

Write-Host "Signed in as $($account.user.name) in tenant $($account.tenantId)" -ForegroundColor Green

# Only offer subscriptions that belong to the target tenant. A tenant-level account
# (az login --allow-no-subscriptions) is listed with the tenant id as its id - it is
# not a subscription, so it is left out.
$subscriptions = @(az account list --query "[?state=='Enabled' && tenantId=='$($account.tenantId)' && id!=tenantId]" --output json | ConvertFrom-Json)
$noSubscription = $subscriptions.Count -eq 0
if ($noSubscription) {
    Write-Host "No enabled subscriptions found in tenant $($account.tenantId) for $($account.user.name)." -ForegroundColor Yellow
    Write-Host "Continuing without one: subscriptionId is left blank, which is enough for deploy.ps1 -SharePointOnly. Fill it in (or re-run this script) once you have Azure access, before the full deployment." -ForegroundColor Yellow
}
elseif ($subscriptions.Count -gt 1) {
    Write-Host ""
    Write-Host "Subscriptions available in this tenant (signed in as $($account.user.name)):" -ForegroundColor Yellow
    for ($i = 0; $i -lt $subscriptions.Count; $i++) {
        $tenantLabel = if ($subscriptions[$i].tenantDefaultDomain) { $subscriptions[$i].tenantDefaultDomain } else { $subscriptions[$i].tenantId }
        $marker = if ($subscriptions[$i].id -eq $account.id) { " (current)" } else { "" }
        Write-Host ("  [{0}] {1} - {2} (tenant {3}){4}" -f $i, $subscriptions[$i].name, $subscriptions[$i].id, $tenantLabel, $marker)
    }
    $choice = Read-Host "Select the subscription to deploy to (0-$($subscriptions.Count - 1), enter for current)"
    if (-not [string]::IsNullOrWhiteSpace($choice)) {
        $selected = $subscriptions[[int]$choice]
        az account set --subscription $selected.id
        $account = az account show | ConvertFrom-Json
    }
}
elseif ($subscriptions[0].id -ne $account.id) {
    az account set --subscription $subscriptions[0].id
    $account = az account show | ConvertFrom-Json
}

if (-not $noSubscription) {
    Write-Host "Using subscription '$($account.name)' ($($account.id)) in tenant $($account.tenantId) as $($account.user.name)" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# 2. Tenant names via Microsoft Graph (initial *.onmicrosoft.com domain)
# ---------------------------------------------------------------------------
Write-Host "Resolving tenant domain names via Microsoft Graph..." -ForegroundColor Yellow
$fullTenantName = $null
$spoTenantName = $null
try {
    $org = az rest --method get --url "https://graph.microsoft.com/v1.0/organization?`$select=displayName,verifiedDomains" 2>$null | ConvertFrom-Json
    $initialDomain = $org.value[0].verifiedDomains | Where-Object { $_.isInitial } | Select-Object -First 1
    if ($null -ne $initialDomain) {
        $fullTenantName = $initialDomain.name
        $spoTenantName = $fullTenantName -replace '\.onmicrosoft\.com$', ''
        Write-Host "Tenant: $($org.value[0].displayName) - initial domain $fullTenantName (SPO tenant name: $spoTenantName)" -ForegroundColor Green
    }
}
catch {}
if ([string]::IsNullOrEmpty($fullTenantName)) {
    Write-Host "Could not resolve the tenant's initial domain via Graph (insufficient permissions?)." -ForegroundColor Yellow
    $fullTenantName = Read-Host "Enter the full tenant name (e.g. contoso.onmicrosoft.com)"
    $spoTenantName = $fullTenantName -replace '\.onmicrosoft\.com$', ''
}
Write-Host "NOTE: verify that '$spoTenantName' matches your actual SharePoint URL (https://$spoTenantName.sharepoint.com) - tenants that have been renamed can differ from the initial domain." -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# 2b. The resource group and region
#
# resourceGroupName and region were template defaults only, so generating a parameter
# file for an environment that is ALREADY installed produced 'rg-bestillingsportalen' in
# 'norwayeast' no matter what the environment actually uses. Deploying with that does not
# fail - it builds a complete second installation next to the first one, in a new
# resource group, and orphans everything that was there.
#
# The marker is the ProcessProvisionRequest logic app: that name is identical in every
# version of this solution, including the pre-rebranding provisionassist-* generation,
# whereas the resource group name and region are free-text choices nothing can guess.
# Read-only, and quiet when there is nothing to find (a fresh install).
#
# The other common case is a new installation into a resource group the customer has
# created in advance - often in another region than norwayeast, with Owner on that group
# only. -ResourceGroupName names it. Left at the template default, the file sends
# deploy.ps1 off to create a new resource group on the subscription instead, which such
# an account is not allowed to do. So the resource group in the file is looked up either
# way: whether it exists decides its region, and what the summary says deploy.ps1 does.
# ---------------------------------------------------------------------------

# Wildcard matching of ARM actions, as in deploy.ps1: '*' and prefix wildcards.
function TestActionMatch([string[]]$Patterns, [string]$Action) {
    foreach ($pattern in $Patterns) {
        $regex = '^' + [regex]::Escape($pattern).Replace('\*', '.*') + '$'
        if ($Action -imatch $regex) { return $true }
    }
    return $false
}

# Whether the permission entries from GetAzurePermissions include $Action.
function TestActionAllowed([object[]]$Permissions, [string]$Action) {
    foreach ($entry in $Permissions) {
        if ((TestActionMatch @($entry.actions) $Action) -and -not (TestActionMatch @($entry.notActions) $Action)) {
            return $true
        }
    }
    return $false
}

# The signed-in account's EFFECTIVE permissions at $Scope: inherited roles, roles held
# through groups and custom roles included, so Owner, Contributor and any combination
# are answered alike. $null when the permissions endpoint cannot be read.
function GetAzurePermissions([string]$Scope) {
    try {
        $permsJson = az rest --method get --url "https://management.azure.com$Scope/providers/Microsoft.Authorization/permissions?api-version=2022-04-01" 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $permsJson) { return $null }
        return , @(($permsJson | ConvertFrom-Json).value)
    }
    catch {
        return $null
    }
}

# Looks a resource group up in the subscription. State is Exists, NotFound or Unreadable.
# Unreadable covers AuthorizationFailed, which ARM also answers for a group that does not
# exist when the account has no role on the subscription - the two cannot be told apart
# from here, and deploy.ps1's pre-flight treats them the same way.
function GetResourceGroupInfo([string]$Name, [string]$SubscriptionId) {
    $info = [pscustomobject]@{ State = 'Unreadable'; Name = $Name; Location = $null; Reason = $null }
    try {
        # Through 2>&1, stderr lines arrive as ErrorRecords - that keeps the result on
        # stdout apart from the error text.
        $lines = @(az group show --name $Name --subscription $SubscriptionId --query "{name:name, location:location}" --output json 2>&1)
        $exitCode = $LASTEXITCODE
        $stdout = (@($lines | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) -join "`n").Trim()
        $errorText = @($lines | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" }) -join "`n"
        if ($exitCode -eq 0 -and $stdout) {
            $group = $stdout | ConvertFrom-Json
            $info.State = 'Exists'
            # The name as Azure spells it is what goes into the file.
            if ($group.name) { $info.Name = $group.name }
            $info.Location = $group.location
        }
        elseif ($errorText -match 'ResourceGroupNotFound') {
            $info.State = 'NotFound'
        }
        else {
            $info.Reason = @($errorText -split "`r?`n" | Where-Object { $_ -match '\S' })[0]
        }
    }
    catch {
        $info.Reason = ($_.Exception.Message -split "`r?`n")[0]
    }
    return $info
}

# Whether the signed-in account can create resource groups in the subscription
# (resourceGroups/write: Owner or Contributor there). $null when it cannot be read.
function TestCanCreateResourceGroup([string]$SubscriptionId) {
    $perms = GetAzurePermissions "/subscriptions/$SubscriptionId"
    if ($null -eq $perms) { return $null }
    return (TestActionAllowed $perms 'Microsoft.Resources/subscriptions/resourceGroups/write')
}

# The resource groups in the subscription where the signed-in account can run the full
# installation: deploy, and create the role assignments in azureresources.bicep - that is
# Owner, or Contributor + User Access Administrator. One permissions call per group, at
# most $Max of them. An account with Owner on a few resource groups only sees those few.
function GetInstallableResourceGroups([string]$SubscriptionId, [int]$Max = 20) {
    $result = [pscustomobject]@{ Groups = @(); Total = 0; Checked = 0 }
    try {
        $groupsJson = az group list --subscription $SubscriptionId --query "[].{name:name, location:location}" --output json 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $groupsJson) { return $result }
        $groups = @($groupsJson | ConvertFrom-Json | Sort-Object name)
    }
    catch {
        return $result
    }
    $toCheck = @($groups | Select-Object -First $Max)
    $result.Total = $groups.Count
    $result.Checked = $toCheck.Count
    $result.Groups = @(foreach ($group in $toCheck) {
            $perms = GetAzurePermissions "/subscriptions/$SubscriptionId/resourceGroups/$($group.name)"
            if ($null -ne $perms -and
                (TestActionAllowed $perms 'Microsoft.Resources/deployments/write') -and
                (TestActionAllowed $perms 'Microsoft.Authorization/roleAssignments/write')) {
                $group
            }
        })
    return $result
}

# Read -ResourceGroupName BEFORE $resourceGroupName is assigned below: PowerShell variable
# names are case-insensitive, so the two are one and the same variable.
$requestedResourceGroup = "$ResourceGroupName".Trim()

$templateForRg = (Get-Content $templatePath -Raw | ConvertFrom-Json)
$resourceGroupName = $templateForRg.resourceGroupName.Value
$resourceGroupSource = 'Default'      # Default, Parameter, Installation or Picked
if ($requestedResourceGroup) {
    $resourceGroupName = $requestedResourceGroup
    $resourceGroupSource = 'Parameter'
}

# For the summary and next steps
$resourceGroupState = 'Unknown'       # Exists, NotFound, Unreadable - or Unknown: not checked
$resourceGroupLocation = $null
$resourceGroupHoldsInstall = $false
$canCreate = $null                    # whether the account can create resource groups; $null: not checked
$regionWarning = $null

# Where the region comes from when -Region is not given, and why a different one is a
# problem. Set below when there is something to adopt.
$regionSource = $null
$regionSourceLabel = $null
$regionWhy = $null
$logicAppWhy = "a Logic App cannot be moved, so a redeploy into a different region fails"
$resourceGroupWhy = "the automation account is created in the resource group's region, and the runbooks must be in the same region"

$signedInAs = $account.user.name

Write-Host ""
$existingInstalls = @()
if ($noSubscription) {
    Write-Host "No subscription - skipping the lookup for an existing installation and the resource group (resourceGroupName = '$resourceGroupName', region = '$Region')." -ForegroundColor Yellow
}
else {
    Write-Host "Looking for an existing Bestillingsportalen installation in the subscription..." -ForegroundColor Yellow
    try {
        $existingJson = az resource list --subscription $account.id --resource-type "Microsoft.Logic/workflows" --name "ProcessProvisionRequest" --query "[].{rg:resourceGroup, location:location}" --output json 2>$null
        if ($existingJson) { $existingInstalls = @($existingJson | ConvertFrom-Json) }
    }
    catch {}
}

if ($noSubscription) {
    # Nothing can be looked up - the values above stand.
}
elseif ($resourceGroupSource -eq 'Parameter') {
    # The caller named the resource group. It wins over an installation found elsewhere,
    # but that installation is pointed out below.
    $matchingInstall = @($existingInstalls | Where-Object { $_.rg -eq $resourceGroupName }) | Select-Object -First 1
    $otherInstalls = @($existingInstalls | Where-Object { $_.rg -ne $resourceGroupName })
    if ($existingInstalls.Count -eq 0) {
        Write-Host "None found - treating this as a new installation." -ForegroundColor Green
    }

    Write-Host "Looking up resource group '$resourceGroupName' (-ResourceGroupName) in subscription '$($account.name)'..." -ForegroundColor Yellow
    $rgInfo = GetResourceGroupInfo -Name $resourceGroupName -SubscriptionId $account.id
    $resourceGroupState = $rgInfo.State
    $resourceGroupLocation = $rgInfo.Location

    if ($null -ne $matchingInstall) {
        # It holds an installation: the region of its Logic Apps is the one that counts.
        $resourceGroupName = $matchingInstall.rg
        $resourceGroupState = 'Exists'
        $resourceGroupHoldsInstall = $true
        $regionSource = $matchingInstall.location
        $regionSourceLabel = "the existing installation"
        $regionWhy = $logicAppWhy
        Write-Host "Found: resource group '$resourceGroupName' holds the existing installation, in $($matchingInstall.location)." -ForegroundColor Green
    }
    elseif ($rgInfo.State -eq 'Exists') {
        $resourceGroupName = $rgInfo.Name
        $regionSource = $rgInfo.Location
        $regionSourceLabel = "resource group '$resourceGroupName'"
        $regionWhy = $resourceGroupWhy
        Write-Host "Found: resource group '$resourceGroupName' exists in $($rgInfo.Location)." -ForegroundColor Green
    }
    elseif ($rgInfo.State -eq 'NotFound') {
        Write-Host "Resource group '$resourceGroupName' does NOT exist in subscription '$($account.name)'. If the customer has created it, check the spelling and the subscription." -ForegroundColor Yellow
        Write-Host "Keeping the name. deploy.ps1 then creates the resource group in '$Region', which takes Owner or Contributor on the subscription." -ForegroundColor Yellow
        $canCreate = TestCanCreateResourceGroup $account.id
        if ($canCreate -eq $true) {
            Write-Host "$signedInAs can create resource groups in this subscription." -ForegroundColor Green
        }
        elseif ($canCreate -eq $false) {
            Write-Host "$signedInAs cannot create resource groups in this subscription - deploy.ps1 stops in pre-flight if it runs as this account." -ForegroundColor Yellow
        }
    }
    else {
        $reasonText = if ($rgInfo.Reason) { " ($($rgInfo.Reason))" } else { "" }
        Write-Host "Could not read resource group '$resourceGroupName' in subscription '$($account.name)'$reasonText." -ForegroundColor Yellow
        Write-Host "Either it does not exist, or $signedInAs has no role on it (a PIM role must be activated first). Keeping the name. deploy.ps1 needs Owner on the resource group - or Owner or Contributor on the subscription to create it." -ForegroundColor Yellow
    }

    if ($otherInstalls.Count -gt 0) {
        $otherNames = @($otherInstalls | ForEach-Object { "'$($_.rg)'" }) -join ', '
        Write-Host "NOTE: an existing installation was found in resource group $otherNames. This file targets '$resourceGroupName' instead, and deploying it builds a second installation next to the existing one. To update the existing installation, use its resource group." -ForegroundColor Yellow
    }
}
elseif ($existingInstalls.Count -eq 1) {
    $found = $existingInstalls[0]
    Write-Host "Found one: resource group '$($found.rg)' in $($found.location)." -ForegroundColor Green
    $resourceGroupName = $found.rg
    $resourceGroupSource = 'Installation'
    $resourceGroupState = 'Exists'
    $resourceGroupHoldsInstall = $true
    $regionSource = $found.location
    $regionSourceLabel = "the existing resources"
    $regionWhy = $logicAppWhy
}
elseif ($existingInstalls.Count -gt 1) {
    Write-Host "Found $($existingInstalls.Count) installations in this subscription - cannot tell which one to target:" -ForegroundColor Yellow
    foreach ($install in $existingInstalls) {
        Write-Host "  - resource group '$($install.rg)' in $($install.location)" -ForegroundColor Yellow
    }
    Write-Host "Keeping resourceGroupName = '$resourceGroupName' and region = '$Region'. Re-run with -ResourceGroupName <name> to target one of them, or set them yourself in $OutputPath before deploying." -ForegroundColor Yellow
    $rgInfo = GetResourceGroupInfo -Name $resourceGroupName -SubscriptionId $account.id
    $resourceGroupState = $rgInfo.State
    $resourceGroupLocation = $rgInfo.Location
}
else {
    Write-Host "None found - treating this as a new installation." -ForegroundColor Green
    $rgInfo = GetResourceGroupInfo -Name $resourceGroupName -SubscriptionId $account.id
    $resourceGroupState = $rgInfo.State
    $resourceGroupLocation = $rgInfo.Location

    if ($rgInfo.State -eq 'Exists') {
        $resourceGroupName = $rgInfo.Name
        $regionSource = $rgInfo.Location
        $regionSourceLabel = "resource group '$resourceGroupName'"
        $regionWhy = $resourceGroupWhy
        Write-Host "Resource group '$resourceGroupName' (the default name) already exists in $($rgInfo.Location) - deploy.ps1 deploys into it." -ForegroundColor Green
    }
    else {
        # The default name is only right if deploy.ps1 can create it. An account that may
        # not create resource groups has most likely been given one - list the candidates.
        $rgWhat = if ($rgInfo.State -eq 'NotFound') { "does not exist yet" } else { "does not exist, or $signedInAs cannot read it" }
        $canCreate = TestCanCreateResourceGroup $account.id
        if ($canCreate -eq $true) {
            Write-Host "Resource group '$resourceGroupName' (the default name) $rgWhat. deploy.ps1 creates it - $signedInAs can create resource groups in this subscription." -ForegroundColor Green
            Write-Host "If the customer has created a resource group for the installation, re-run with -ResourceGroupName <name>." -ForegroundColor Cyan
        }
        else {
            $whyNot = if ($canCreate -eq $false) { "$signedInAs cannot create resource groups in this subscription" } else { "it could not be checked whether $signedInAs can create resource groups in this subscription" }
            Write-Host "Resource group '$resourceGroupName' (the default name) $rgWhat, and $whyNot - the default name is probably not the right one." -ForegroundColor Yellow
            Write-Host "Looking for resource groups where $signedInAs can install (Owner, or Contributor + User Access Administrator)..." -ForegroundColor Yellow
            $installable = GetInstallableResourceGroups -SubscriptionId $account.id
            $checkedNote = if ($installable.Checked -lt $installable.Total) { " (checked the first $($installable.Checked) of $($installable.Total) resource groups)" } else { "" }

            if ($installable.Groups.Count -eq 0) {
                Write-Host "None found$checkedNote. Have the customer create a resource group and grant $signedInAs Owner on it - a PIM role must be activated first - then re-run with -ResourceGroupName <name>." -ForegroundColor Yellow
            }
            else {
                Write-Host "Resource groups where $signedInAs can install$($checkedNote):" -ForegroundColor Yellow
                for ($i = 0; $i -lt $installable.Groups.Count; $i++) {
                    Write-Host ("  [{0}] {1} ({2})" -f $i, $installable.Groups[$i].name, $installable.Groups[$i].location)
                }
                if ($Force) {
                    Write-Host "Keeping '$resourceGroupName' (-Force does not prompt). Re-run with -ResourceGroupName <name> to use one of them." -ForegroundColor Yellow
                }
                else {
                    $choice = Read-Host "Use one of these? (0-$($installable.Groups.Count - 1), enter to keep '$resourceGroupName')"
                    $choice = "$choice".Trim()
                    if ($choice -match '^\d{1,4}$' -and [int]$choice -lt $installable.Groups.Count) {
                        $picked = $installable.Groups[[int]$choice]
                        $resourceGroupName = $picked.name
                        $resourceGroupSource = 'Picked'
                        $resourceGroupState = 'Exists'
                        $resourceGroupLocation = $picked.location
                        $regionSource = $picked.location
                        $regionSourceLabel = "resource group '$resourceGroupName'"
                        $regionWhy = $resourceGroupWhy
                        Write-Host "Using resource group '$resourceGroupName' in $($picked.location)." -ForegroundColor Green
                    }
                    elseif (-not [string]::IsNullOrWhiteSpace($choice)) {
                        Write-Host "'$choice' is not one of the numbers above - keeping '$resourceGroupName'." -ForegroundColor Yellow
                    }
                }
            }
        }
    }
}

# An explicit -Region wins - the caller said what they wanted. Otherwise adopt the region
# the existing resources or the resource group are actually in.
if ($null -ne $regionSource) {
    if ($PSBoundParameters.ContainsKey('Region') -and ($Region -replace '\s', '') -ne ($regionSource -replace '\s', '')) {
        $regionWarning = "region is '$Region' as given with -Region, but $regionSourceLabel is in '$regionSource' - $regionWhy. Verify before deploying."
        Write-Host "Keeping region '$Region' as given on the command line, but $regionSourceLabel is in '$regionSource' - $regionWhy. Verify before deploying." -ForegroundColor Yellow
    }
    else {
        $Region = $regionSource
    }
}

if (-not $noSubscription) {
    $fromWhere = switch ($resourceGroupSource) {
        'Installation' { " from the existing installation" }
        'Parameter' { " (-ResourceGroupName)" }
        'Picked' { " (picked above)" }
        default { "" }
    }
    Write-Host "Using resourceGroupName = '$resourceGroupName' and region = '$Region'$fromWhere." -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# 3. Values that cannot be derived - prompt unless provided as parameters
# ---------------------------------------------------------------------------
if ([string]::IsNullOrEmpty($ServiceAccountUPN)) {
    $ServiceAccountUPN = Read-Host "Service account UPN (standard licensed user - used to authorise the delegated API connections; enter to leave it blank for deploy.ps1 -SharePointOnly)"
}
if ([string]::IsNullOrWhiteSpace($ServiceAccountUPN)) {
    Write-Host "No service account given - serviceAccountUPN is left blank. deploy.ps1 -SharePointOnly installs without it; set it before the full deployment." -ForegroundColor Yellow
}

# Validate that the service account exists - deploy.ps1 uses it as site owner and
# fails without it. Re-prompt interactively; warn only in unattended (-Force) runs.
while (-not [string]::IsNullOrWhiteSpace($ServiceAccountUPN)) {
    $saUserJson = az ad user show --id $ServiceAccountUPN 2>$null
    $saUser = if ($saUserJson) { $saUserJson | ConvertFrom-Json } else { $null }
    if ($null -ne $saUser) {
        Write-Host "Service account verified: $($saUser.displayName) ($ServiceAccountUPN)" -ForegroundColor Green
        break
    }
    Write-Host "Service account '$ServiceAccountUPN' was not found in the tenant." -ForegroundColor Yellow
    if ($Force) {
        Write-Host "Continuing anyway (-Force) - create the account before running deploy.ps1, which validates it again." -ForegroundColor Yellow
        break
    }
    $retry = Read-Host "Re-enter the UPN, or press enter to keep '$ServiceAccountUPN' anyway (the account must exist before deploy.ps1 runs)"
    if ([string]::IsNullOrWhiteSpace($retry)) { break }
    $ServiceAccountUPN = $retry
}
# ---------------------------------------------------------------------------
# 4. Build parameters.json from the template (keeps descriptions and any new
#    parameters in sync) and fill in the derived/prompted values
# ---------------------------------------------------------------------------
$parameters = Get-Content $templatePath -Raw | ConvertFrom-Json

$values = @{
    tenantId          = $account.tenantId
    subscriptionId    = $(if ($noSubscription) { '' } else { $account.id })
    fullTenantName    = $fullTenantName
    spoTenantName     = $spoTenantName
    region            = $Region
    resourceGroupName = $resourceGroupName
    serviceAccountUPN = $ServiceAccountUPN
}

foreach ($name in $values.Keys) {
    if ($parameters.PSObject.Properties.Name -contains $name) {
        $parameters.$name.Value = $values[$name]
    }
}

# ---------------------------------------------------------------------------
# 5. Check the PnP app registration in the target tenant, so the next-steps
#    output can say exactly what is - and is not - needed.
#
#    This is the only app registration the solution needs: everything at runtime
#    authenticates with managed identity. The Bestillingsportalen Entra ID app was
#    removed together with the sensitivity label ROPC flow.
# ---------------------------------------------------------------------------
Write-Host "Checking app registrations in the tenant..." -ForegroundColor Yellow

# PnP PowerShell app (installation identity) - the default pnpAppId is the
# Prosjektportalen PnP app, present in tenants where Prosjektportalen 365 is installed.
$pnpSpJson = az ad sp show --id $parameters.pnpAppId.Value 2>$null
$pnpSp = if ($pnpSpJson) { $pnpSpJson | ConvertFrom-Json } else { $null }
if ($null -ne $pnpSp) {
    Write-Host "PnP app found: '$($pnpSp.displayName)' ($($parameters.pnpAppId.Value)) - pnpAppId can be used as-is; deploy.ps1 signs in interactively." -ForegroundColor Green
}
else {
    Write-Host "The PnP app ($($parameters.pnpAppId.Value)) is NOT present in this tenant. Register one with Register-PnPEntraIDAppForInteractiveLogin (see 'PnP PowerShell App Registration' in the Deployment guide) and update pnpAppId in the generated file." -ForegroundColor Yellow
}

# ---------------------------------------------------------------------------
# 6. Default managed path for group sites, from the SharePoint admin settings
#
# "Create group sites under" (SharePoint admin center > Settings > Site creation)
# decides whether group-connected sites land under /sites/ or /teams/. deploy.ps1
# composes site URLs from managedPath AND writes it to the settings list, so a
# tenant configured for /teams/ silently gets wrong URLs if the template default
# is kept. The value is read from NewTeamSiteManagedPath on
# Get-PnPTenantInternalSetting - see the comment at the lookup below.
#
# This is the one value the Azure CLI cannot deliver: 'az account get-access-token
# --resource https://<tenant>-admin.sharepoint.com' fails with InteractionRequired
# unless you sign in again with an SPO scope. So it goes through PnP.PowerShell and
# costs one interactive sign-in as SharePoint administrator - offered as a prompt,
# and skipped without complaint whenever it cannot be done. Importing PnP here is
# safe: this script uses the az CLI, not the Az PowerShell module, so the assembly
# conflict deploy.ps1 works around does not apply.
# ---------------------------------------------------------------------------
$adminUrl = "https://$spoTenantName-admin.sharepoint.com"
$templateManagedPath = $parameters.managedPath.Value
$verifyHint = "Verify it against SharePoint admin center > Settings > Site creation > 'Create group sites under'."

Write-Host ""
if ($Force) {
    Write-Host "Skipping the managed path lookup (-Force cannot do an interactive sign-in) - keeping managedPath = '$templateManagedPath'. $verifyHint" -ForegroundColor Yellow
}
elseif ($null -eq $pnpSp) {
    Write-Host "Skipping the managed path lookup - the PnP app is not registered in this tenant, so there is nothing to sign in with. Keeping managedPath = '$templateManagedPath'. $verifyHint" -ForegroundColor Yellow
}
elseif ($null -eq (Get-Module -ListAvailable -Name PnP.PowerShell)) {
    Write-Host "Skipping the managed path lookup - PnP.PowerShell is not installed. Keeping managedPath = '$templateManagedPath'. $verifyHint" -ForegroundColor Yellow
}
else {
    $answer = Read-Host "Read the tenant's default managed path from $adminUrl? Opens a browser sign-in - use an account that is SharePoint administrator ( y = yes (default) / n = skip )"
    if ([string]::IsNullOrWhiteSpace($answer)) { $answer = 'y' }

    if ($answer -ne 'y') {
        Write-Host "Skipped - keeping managedPath = '$templateManagedPath'. $verifyHint" -ForegroundColor Yellow
    }
    else {
        $detected = $null
        try {
            Import-Module PnP.PowerShell -ErrorAction Stop
            Connect-PnPOnline -Url $adminUrl -ClientId $parameters.pnpAppId.Value -Interactive -ErrorAction Stop

            # Get-PnPTenantInternalSetting, not Get-PnPTenant: the managed-path settings
            # live on the internal settings object. Neither Set-SPOTenant nor
            # Set-PnPTenant documents them at all, which is why the source matters here.
            #
            # NewTeamSiteManagedPath is the one that applies: this solution's site is a
            # group-connected team site (New-PnPSite -Type TeamSite), and that property
            # is what the admin center's "Create group sites under" writes.
            # NewSiteManagedPath covers non-group sites and is only a fallback.
            $tenantSettings = Get-PnPTenantInternalSetting -ErrorAction Stop

            $candidates = @('NewTeamSiteManagedPath', 'NewSiteManagedPath')
            # Any other *ManagedPath* property, in case a future module renames these.
            $candidates += @($tenantSettings.PSObject.Properties.Name |
                Where-Object { $_ -like '*ManagedPath*' -and $_ -notin $candidates -and $_ -notlike '*Available*' })

            foreach ($name in $candidates) {
                try {
                    $value = "$($tenantSettings.$name)".Trim().Trim('/')
                    if (-not [string]::IsNullOrWhiteSpace($value)) {
                        $detected = $value
                        Write-Host "Read '$name' from the tenant: /$detected/" -ForegroundColor Green
                        break
                    }
                }
                catch {}
            }

            if ($null -eq $detected) {
                throw "none of the managed-path properties on the tenant settings held a value (tried: $($candidates -join ', '))"
            }

            # Sanity-check against the paths the tenant will actually accept, so a
            # renamed or unexpected property cannot hand us an unusable value.
            try {
                $available = @($tenantSettings.AvailableManagedPathsForSiteCreation | ForEach-Object { "$_".Trim().Trim('/') })
                if ($available.Count -gt 0) {
                    Write-Host "Managed paths available for site creation in this tenant: $(($available | ForEach-Object { "/$_/" }) -join ', ')" -ForegroundColor Cyan
                    if ($detected -notin $available) {
                        Write-Host "WARN: '/$detected/' is not among them - check the value before deploying." -ForegroundColor Yellow
                    }
                }
            }
            catch {}
        }
        catch {
            $reason = ($_.Exception.Message -split "`r?`n")[0]
            Write-Host "Could not read the managed path from the tenant ($reason)." -ForegroundColor Yellow
            Write-Host $verifyHint -ForegroundColor Yellow
            # Falling back to a question rather than to a silent default: a wrong
            # managedPath produces wrong site URLs, and the operator can read the
            # answer straight off the admin center page named above.
            $manual = Read-Host "Managed path for group sites ( enter to keep '$templateManagedPath' )"
            if (-not [string]::IsNullOrWhiteSpace($manual)) {
                $detected = $manual.Trim().Trim('/')
            }
        }
        finally {
            # Leave no connection behind for whatever runs next in this session.
            try { Disconnect-PnPOnline -ErrorAction SilentlyContinue } catch {}
        }

        if ([string]::IsNullOrWhiteSpace($detected) -or $detected -eq $templateManagedPath) {
            Write-Host "managedPath left as '$templateManagedPath'." -ForegroundColor Green
        }
        else {
            $parameters.managedPath.Value = $detected
            Write-Host "managedPath set to '$detected' (default was '$templateManagedPath')." -ForegroundColor Green
        }
    }
}

if ((Test-Path $OutputPath) -and -not $Force) {
    Write-Host ""
    Write-Host "$OutputPath already exists." -ForegroundColor Yellow
    $overwrite = Read-Host "Overwrite it? ( y / n )"
    if ($overwrite -ne "y") {
        Write-Host "Aborted - nothing written." -ForegroundColor Yellow
        exit 0
    }
}

$parameters | ConvertTo-Json -Depth 5 | Set-Content $OutputPath -Encoding utf8NoBOM

# ---------------------------------------------------------------------------
# 7. Summary and next steps
# ---------------------------------------------------------------------------
Write-Host ""
Write-Host "#################### GENERATED PARAMETERS ####################" -ForegroundColor Magenta
foreach ($property in $parameters.PSObject.Properties) {
    $value = $property.Value.Value
    $display = if ($null -eq $value -or "$value" -eq "") { "(blank)" } else { "$value" }
    Write-Host ("  {0,-22}{1}" -f "$($property.Name):", $display)
}
Write-Host "##############################################################" -ForegroundColor Magenta

# Whether the resource group exists or is to be created: deploy.ps1 needs different
# rights for the two, so the summary says which.
switch ($resourceGroupState) {
    'Exists' {
        $rgWhat = if ($resourceGroupHoldsInstall) { "exists and holds the existing installation" } elseif ($resourceGroupLocation) { "exists, in $resourceGroupLocation" } else { "exists" }
        Write-Host "  Resource group '$resourceGroupName' $rgWhat - deploy.ps1 deploys into it." -ForegroundColor Green
    }
    'NotFound' {
        Write-Host "  Resource group '$resourceGroupName' does not exist - deploy.ps1 creates it in $Region." -ForegroundColor Yellow
    }
    'Unreadable' {
        Write-Host "  Resource group '$resourceGroupName' could not be read - it does not exist, or $signedInAs has no role on it." -ForegroundColor Yellow
    }
    default {
        Write-Host "  Resource group '$resourceGroupName' was not checked (no subscription)." -ForegroundColor Yellow
    }
}
Write-Host ""
Write-Host "Written to $OutputPath" -ForegroundColor Green
Write-Host ""
$defaultedNames = if ($resourceGroupSource -eq 'Default') { "resourceGroupName, requestsSiteName" } else { "requestsSiteName" }
Write-Host "Review the file - especially the defaulted names ($defaultedNames)." -ForegroundColor Cyan
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan

if ($null -eq $pnpSp) {
    Write-Host "  - Register a PnP PowerShell app with Register-PnPEntraIDAppForInteractiveLogin (see 'PnP PowerShell" -ForegroundColor Cyan
    Write-Host "    App Registration' in the Deployment guide) and update pnpAppId in $OutputPath before running deploy.ps1." -ForegroundColor Cyan
}

# Repeated here: the warning further up has usually scrolled out of sight by now.
if ($null -ne $regionWarning) {
    Write-Host "  - Check region in ${OutputPath}: $regionWarning" -ForegroundColor Cyan
}
if ($resourceGroupState -eq 'Unreadable') {
    Write-Host "  - Check resourceGroupName and subscriptionId in ${OutputPath}: resource group '$resourceGroupName' could not be read. deploy.ps1 needs" -ForegroundColor Cyan
    Write-Host "    Owner on the resource group, or Owner or Contributor on the subscription to create it. A PIM role must be activated first." -ForegroundColor Cyan
}
if ($resourceGroupSource -eq 'Default' -and $resourceGroupState -in @('NotFound', 'Unreadable') -and $canCreate -ne $true) {
    Write-Host "  - If the customer has created a resource group for the installation, re-run this script with -ResourceGroupName <name>." -ForegroundColor Cyan
}

# Point at the generated file explicitly when it is not the default deploy.ps1 reads,
# so a per-environment file does not have to be copied over parameters.json first.
$deployCommand = if ((Split-Path -Leaf $OutputPath) -eq 'parameters.json') {
    "./deploy.ps1"
}
else {
    "./deploy.ps1 -ParametersPath $OutputPath"
}
if ($noSubscription) {
    Write-Host "  1. No Azure subscription yet: run $deployCommand -SharePointOnly to install the SharePoint part now." -ForegroundColor Cyan
    Write-Host "  2. Once you have Owner on the subscription - or on a resource group the customer has created - re-run this script (with -ResourceGroupName <name> for such a group)," -ForegroundColor Cyan
    Write-Host "     or fill in subscriptionId and check region/resourceGroupName in $OutputPath. Then run $deployCommand for the Azure part." -ForegroundColor Cyan
}
else {
    Write-Host "  1. Run $deployCommand - the pre-flight summary shows the target environment (and which parameter file it came from) before anything is created." -ForegroundColor Cyan
    switch ($resourceGroupState) {
        'Exists' {
            Write-Host "     It deploys into the existing resource group '$resourceGroupName'." -ForegroundColor Cyan
        }
        'NotFound' {
            $notYou = if ($canCreate -eq $false) { " $signedInAs does not have that." } else { "" }
            Write-Host "     It first creates resource group '$resourceGroupName' in $Region, which takes Owner or Contributor on the subscription.$notYou" -ForegroundColor Cyan
        }
    }
}
