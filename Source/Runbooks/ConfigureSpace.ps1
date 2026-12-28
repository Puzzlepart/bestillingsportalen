#Runbook to configure collaboration spaces post provisioning - for use with the Bestillingsportalen solution
[CmdletBinding()] 
Param
(
    [Parameter (Mandatory = $false)]
    [string] $groupId,
    [string] $siteUrl,
    [string] $spaceType,
    [string] $spaceTypeInternal,
    [string] $externalSharing,
    [string] $owners,
    [string] $members,
    [string] $visitors,
    [string] $visibility,
    [string] $classification,
    [string] $joinHub,
    [string] $hubSiteId,
    [string] $timeZoneId,
    [string] $lcid,
    [bool] $enableAllowAccessRequests,
    [string] $defaultExternalSharingSetting,
    [int] $storageQuota,
    [int] $storageQuotaWarning,
    [bool] $syncHubPermissions,
    [bool] $disableDocSync,
    [string] $retentionLabel,
    [string] $sensitivityLabel,
    [string] $sensitivityLabelLibrary,
    [string] $featuresToActivate,
    [string] $applyPnPTemplate,
    [string] $pnpTemplateUrl,
    [string] $themeName,
    [string] $siteTemplateTitle,
    [string] $siteCollectionAdmins,
    [string] $siteDesignId,
    [string] $spaceImage,
    [bool] $internalChannel,
    [bool] $readOnlyGroup,
    [string] $defaultReadOnlyGroup,
    $metadata,
    [string] $parentSiteUrl,
    # Mirrors the EnableSensitivityLabels item in the 'Provisioning Request Settings'
    # list and is the admin kill-switch for the feature. Passed as a string because the
    # logic app interpolates its boolean variable.
    [string] $enableSensitivityLabels
)

# Fail fast inside each step. Without this, non-terminating PnP errors slip past every
# catch block below and the run reports success while individual steps did nothing.
# Invoke-Step turns each step's failure back into "record it and carry on", so the
# accumulate-and-continue behaviour of this runbook is preserved.
$ErrorActionPreference = 'Stop'

# The SharePoint host name, not just the tenant prefix: parsing on the first '.' broke
# on anything that is not exactly https://tenant.sharepoint.com/...
$siteUri = [System.Uri]$siteUrl
$tenantName = $siteUri.Host.Split('.')[0]
$adminUrl = "https://$tenantName-admin.sharepoint.com"

# Several parameters arrive as strings from the logic app because it interpolates its
# own boolean variables ("True"/"False"). `if ($someString)` is true for any non-empty
# string, so "false" used to switch features ON.
function ConvertTo-Bool {
    param([string] $Value)
    return $Value -iin @('true', '1')
}

$externalSharingEnabled = ConvertTo-Bool $externalSharing
$joinHubEnabled = ConvertTo-Bool $joinHub
$applyPnPTemplateEnabled = ConvertTo-Bool $applyPnPTemplate

# Global variables for error tracking
$script:hasErrors = $false
$script:errorMessages = @()
$script:stepResults = @()
$script:currentStepSkipReason = $null

# Handed from JoinOrRegisterHubSite to WaitForHubSiteDesign, and from there to ApplySiteDesign
$script:runsBeforeHubJoin = @()
$script:hubHasSetupWizard = $false

# Connect helpers. Each step connects to the context it needs rather than relying on
# whatever the previous step happened to leave behind - tenant-admin cmdlets such as
# Set-PnPTenantSite used to be called while the connection pointed at the site itself.
#
# Connections are warmed up with retry: PnP acquires the token LAZILY on the first
# request after Connect-PnPOnline, and the Automation sandbox's identity endpoint has
# been seen returning an empty/unparsable response under quick successive token
# requests (every step reconnects) - PnP then fails the STEP with '[Managed Identity]
# The error response was either empty or could not be parsed'. Forcing the token
# acquisition here, inside a retry loop, keeps that transient out of the step results.
function Connect-WithRetry {
    param([Parameter(Mandatory = $true)][string] $Url)

    $maxAttempts = 4
    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        try {
            Connect-PnPOnline -Url $Url -ManagedIdentity
            $null = Get-PnPWeb # forces the token acquisition now, inside the retry
            return
        }
        catch {
            if ($attempt -eq $maxAttempts) { throw }
            Write-Output "Connection warm-up for $Url failed (attempt $attempt/$maxAttempts): $($_.Exception.Message) - retrying in $(10 * $attempt)s"
            Start-Sleep -Seconds (10 * $attempt)
        }
    }
}

function Connect-Admin {
    Connect-WithRetry -Url $adminUrl
}

function Connect-Site {
    Connect-WithRetry -Url $siteUrl
}

# Function to handle errors and update the provisioning request status
function Set-SpaceCreationFailed {
    param(
        [string]$FunctionName,
        [string]$ErrorMessage
    )

    $script:hasErrors = $true
    $script:errorMessages += "$FunctionName failed: $ErrorMessage"

    # -ErrorAction Continue because $ErrorActionPreference is Stop for the script - we
    # want this on the error stream for the job log, not as a terminating error.
    Write-Error "[$FunctionName] $ErrorMessage" -ErrorAction Continue
}

# Called by a step that is not applicable to this request, right before it returns.
# Without this the step summary reports 'Succeeded' for steps that did nothing, which is
# technically true and useless when you are trying to work out why a theme was never
# applied. Most requests exercise fewer than half the steps, so "did the work" and
# "did not apply" have to be distinguishable.
function Skip-Step {
    param([Parameter(Mandatory = $true)][string] $Reason)

    $script:currentStepSkipReason = $Reason
    Write-Output "Skipped: $Reason"
}

# Runs one configuration step. A failing step is recorded and the run continues, so a
# bad theme name does not stop the retention label from being applied. The collected
# results are also what the caller reads back as the run's outcome.
function Invoke-Step {
    param([Parameter(Mandatory = $true)][string] $Name)

    # No blank line before the header: Azure Automation prefixes every line with a
    # timestamp and stream name, so an empty Write-Output is not whitespace - it is
    # another "22:36:01 - Output:" line with nothing after it, once per step.
    Write-Output "--- $Name ---"
    $script:currentStepSkipReason = $null

    try {
        & $Name

        if ($null -ne $script:currentStepSkipReason) {
            $script:stepResults += [pscustomobject]@{ Step = $Name; Status = 'Skipped'; Detail = $script:currentStepSkipReason }
        }
        else {
            $script:stepResults += [pscustomobject]@{ Step = $Name; Status = 'Succeeded'; Detail = $null }
        }
    }
    catch {
        Set-SpaceCreationFailed -FunctionName $Name -ErrorMessage $_.Exception.Message
        $script:stepResults += [pscustomobject]@{ Step = $Name; Status = 'Failed'; Detail = $_.Exception.Message }
    }
}

# The name of the default document library varies with the site's language - the old
# hardcoded "Dokumenter" failed on every non-Norwegian site.
#
# Three strategies, most to least precise. IsDefaultDocumentLibrary is a CSOM property
# that Get-PnPList does not necessarily retrieve, and reading an unretrieved CSOM
# property throws PropertyOrFieldNotInitializedException - which under
# $ErrorActionPreference = 'Stop' would kill the step before any fallback ran. Hence the
# try/catch around the first attempt rather than a plain filter.
function Get-DefaultDocumentLibrary {
    $documentLibraries = @(Get-PnPList | Where-Object { $_.BaseTemplate -eq 101 -and -not $_.Hidden })

    # 1. The property, if this PnP version populated it.
    try {
        $library = $documentLibraries | Where-Object { $_.IsDefaultDocumentLibrary } | Select-Object -First 1
        if ($null -ne $library) {
            Write-Output "Default document library: '$($library.Title)' (IsDefaultDocumentLibrary)"
            return $library
        }
    }
    catch {
        Write-Output "IsDefaultDocumentLibrary was not available on this connection - falling back to name matching."
    }

    # 2. The well-known default titles, per site language.
    foreach ($candidate in @('Dokumenter', 'Shared Documents', 'Documents')) {
        $library = $documentLibraries | Where-Object { $_.Title -eq $candidate } | Select-Object -First 1
        if ($null -ne $library) {
            Write-Output "Default document library: '$($library.Title)' (matched a known default title)"
            return $library
        }
    }

    # 3. A single document library on the site can only be the default one.
    if ($documentLibraries.Count -eq 1) {
        Write-Output "Default document library: '$($documentLibraries[0].Title)' (only document library on the site)"
        return $documentLibraries[0]
    }

    throw ("Could not identify the default document library on $siteUrl. Found $($documentLibraries.Count) document libraries: " +
        (($documentLibraries | ForEach-Object { "'$($_.Title)'" }) -join ', ') +
        ". Add the site's default library title to Get-DefaultDocumentLibrary in ConfigureSpace.ps1.")
}

# Update-ProvisioningRequestStatus used to live here. It never updated anything - it
# only logged, because the actual list update belongs to the logic app. Write-StepSummary
# plus the thrown exception message now serve that purpose without the misleading name.

function SetSiteLogo {
    if ($spaceImage -eq "") {
        Skip-Step "No space image on the request"
        return
    }

    Connect-Site

    Write-Output "Adding site logo (convert base64 to image)"
    $logoFileName = "$groupId.png"
    $logoPath = Join-Path $env:TEMP $logoFileName

    $bytes = [System.Convert]::FromBase64String($spaceImage)
    [System.IO.File]::WriteAllBytes($logoPath, $bytes)

    Write-Output "Setting group logo"
    Set-PnPMicrosoft365Group -Identity $groupId -GroupLogoPath $logoPath

    Write-Output "Adding logo to site assets library"

    $web = Get-PnPWeb
    # Probing for existence, so a miss here is expected and stays silent.
    $siteAssets = Get-PnPList -Identity "SiteAssets" -ErrorAction SilentlyContinue
    if ($null -eq $siteAssets) {
        $web.Lists.EnsureSiteAssetsLibrary()
        Invoke-PnPQuery
    }

    Add-PnPFile -Path $logoPath -Folder "SiteAssets" | Out-Null
    $siteAssetsLogoPath = "$($web.ServerRelativeUrl)/SiteAssets/$($logoFileName)"
    Set-PnPWebHeader -SiteLogoUrl $siteAssetsLogoPath -SiteThumbnailUrl $siteAssetsLogoPath | Out-Null
    Write-Output "Finished setting site logo"
}

function AddOwners {
    # Group-backed space types get their owners from the M365 group, not the SP group.
    if ($spaceTypeInternal -in "Office 365 Group", "Project") {
        Skip-Step "Space type '$spaceTypeInternal' takes owners from the M365 group, not the SP owners group"
        return
    }
    if ($owners -eq "") {
        Skip-Step "No owners on the request"
        return
    }

    Connect-Site
    Write-Output "Updating SP owners group"
    $group = Get-PnPGroup -AssociatedOwnerGroup
    ForEach ($owner in $owners -split ",") {
        Write-Output("Adding '$owner' to Owners")
        Add-PnPGroupMember -LoginName $owner -Identity $group
    }
}

function AddMembers {
    if ($spaceTypeInternal -in "Office 365 Group", "Project") {
        Skip-Step "Space type '$spaceTypeInternal' takes members from the M365 group, not the SP members group"
        return
    }
    if ($members -eq "") {
        Skip-Step "No members on the request"
        return
    }

    Connect-Site
    Write-Output "Updating SP members group"
    # Fetched once - this used to be re-read on every iteration.
    $group = Get-PnPGroup -AssociatedMemberGroup
    ForEach ($member in $members -split ",") {
        Write-Output("Adding '$member' to Members")
        Add-PnPGroupMember -LoginName $member -Identity $group
    }

    Write-Output "Finished updating SP members group"
}

function AddVisitors {
    if ($visitors -eq "") {
        Skip-Step "No visitors on the request"
        return
    }

    Connect-Site
    Write-Output "Updating SP visitors group"
    $group = Get-PnPGroup -AssociatedVisitorGroup
    ForEach ($visitor in $visitors -split ",") {
        Write-Output("Adding '$visitor' to Visitors")
        # Add-PnPUserToGroup is a PnP.PowerShell 1.x name that does not exist in 3.x -
        # this line threw "not recognized" every time a request had visitors.
        Add-PnPGroupMember -LoginName $visitor -Group $group
    }

    Write-Output "Finished updating SP visitors group"
}

function AddReadOnlyGroup {
    if (-not $readOnlyGroup) {
        Skip-Step "Read-only group not requested"
        return
    }
    if ($defaultReadOnlyGroup -eq "") {
        Skip-Step "Read-only group requested, but DefaultReadOnlyGroup is not set in the settings list"
        return
    }

    Connect-Site
    Write-Output "Updating SP visitors group with read-only group '$defaultReadOnlyGroup'"
    $group = Get-PnPGroup -AssociatedVisitorGroup
    Add-PnPGroupMember -Group $group -LoginName $defaultReadOnlyGroup
    Write-Output "Finished updating SP visitors group"
}

function AddSiteCollectionAdmins {
    # The logic app never sends this parameter, so it is normally empty. Guard it
    # explicitly - "" -split "," yields one empty element, which used to be passed
    # straight to Add-PnPSiteCollectionAdmin.
    if ($spaceTypeInternal -in "Office 365 Group", "Project") {
        Skip-Step "Space type '$spaceTypeInternal' takes its administrators from the M365 group owners"
        return
    }
    if ([string]::IsNullOrWhiteSpace($siteCollectionAdmins)) {
        Skip-Step "No site collection administrators supplied (the logic app does not currently send this parameter)"
        return
    }

    Connect-Site
    Write-Output "Adding Site Collection Administrators"
    ForEach ($sca in $siteCollectionAdmins -split ",") {
        if ([string]::IsNullOrWhiteSpace($sca)) { continue }
        Add-PnPSiteCollectionAdmin -Owners $sca.Trim()
    }
    Write-Output "Finished adding Site Collection Administrators"
}

function SetExternalSharing {
    if (-not $externalSharingEnabled) {
        Skip-Step "External sharing not requested (ExternalSharingRequired = '$externalSharing')"
        return
    }

    # Set-PnPTenantSite is a tenant-admin cmdlet.
    Connect-Admin

    Write-Output "External sharing is required - configuring sharing settings"

    Switch ($defaultExternalSharingSetting) {
        "NewExistingGuests" {
            Set-PnPTenantSite -Url $siteUrl -SharingCapability ExternalUserSharingOnly
        }
        "Anyone" {
            Set-PnPTenantSite -Url $siteUrl -SharingCapability ExternalUserAndGuestSharing
        }
        "ExistingGuests" {
            Set-PnPTenantSite -Url $siteUrl -SharingCapability ExistingExternalUserSharingOnly
        }
        default {
            Write-Output "Unknown DefaultExternalSharingSetting '$defaultExternalSharingSetting' - leaving the site's sharing capability unchanged"
        }
    }

    Write-Output "Finished configuring sharing settings"
}

function SetAccessRequestSettings {
    #Disable access requests if visibility set to private
    if (-not ($visibility -eq "Private" -and $enableAllowAccessRequests -eq $false)) {
        Skip-Step "Access requests are only disabled for private spaces with EnableAllowAccessRequests = false (visibility '$visibility')"
        return
    }

    Connect-Site
    Write-Output "Disabling access requests"
    $ctx = Get-PnPContext
    $ctx.Web.RequestAccessEmail = ""
    $ctx.ExecuteQuery()
    Write-Output "Finished disabling access requests"
}

function SetSiteClassification {
    # The same group-backed types as the logic app's Check_space_type: their
    # classification is set on the M365 group when it is created
    if ($spaceTypeInternal -in "Office 365 Group", "Project", "Microsoft Teams Team") {
        Skip-Step "Space type '$spaceTypeInternal' carries its classification on the M365 group"
        return
    }
    # ProcessProvisionRequest only passes a classification when the setting
    # ApplyClassificationToSpace is true. Otherwise it stays on the request.
    if ($classification -eq "") {
        Skip-Step "No classification to set (none on the request, or ApplyClassificationToSpace is false)"
        return
    }

    Connect-Site
    Write-Output "Setting classification '$classification'"
    Set-PnPSite -Classification $classification
    Write-Output "Finished setting classification"
}

function JoinOrRegisterHubSite {
    # JoinHub comes from the provisioning type. The web part takes the hub site id from
    # the type's Default Hub, or else from the hub of the site the web part is on. A type
    # with Join Hub = true but no Default Hub, ordered from a site outside any hub, has
    # been seen producing requests with an EMPTY hub id in practice. That is a
    # configuration gap, not a provisioning failure - skip loudly instead of failing
    # the whole request with "Hub site with id '' was not found".
    if ($joinHubEnabled -and $spaceTypeInternal -ne "Hub Site" -and [string]::IsNullOrWhiteSpace($hubSiteId)) {
        Skip-Step "JoinHub is enabled for this provisioning type, but the request carries no hub site id. Set a Default Hub on the provisioning type (Provisioning Types list, see Provisioning-types.md), or put the web part on a site that belongs to the hub."
        return
    }

    # Both branches are tenant-admin operations.
    Connect-Admin

    if ($joinHubEnabled -and $spaceTypeInternal -ne "Hub Site") {
        Write-Output "Joining hub site $hubSiteId"

        $hubSite = Get-PnPHubSite | Where-Object SiteId -eq $hubSiteId | Select-Object -Property SiteUrl
        if ($null -eq $hubSite) {
            throw "Hub site with id '$hubSiteId' was not found in the tenant."
        }

        # The logic app may already have applied the same design as the hub's, from the
        # request. WaitForHubSiteDesign must not take that run for the one the join starts.
        # Not worth failing the join for: without the list ($null) no run can be told apart as
        # new, so WaitForHubSiteDesign counts none of them and runs the design directly.
        try {
            $script:runsBeforeHubJoin = @(Get-PnPSiteDesignRun -WebUrl $siteUrl | ForEach-Object { "$($_.Id)" })
        }
        catch {
            $script:runsBeforeHubJoin = $null
            Write-Output "Could not read the site design runs before joining the hub: $($_.Exception.Message)"
        }

        Add-PnPHubSiteAssociation -Site $siteUrl -HubSite $hubSite.SiteUrl
        Write-Output "Finished joining hub site"
        return
    }

    if ($spaceTypeInternal -eq "Hub Site") {
        Write-Output "Registering site as a hub"
        Register-PnPHubSite -Site $siteUrl
        Write-Output "Finished registering site as a hub"

        if ($syncHubPermissions) {
            Write-Output "Enabling hub permissions sync"
            Set-PnPHubSite -Identity $siteUrl -EnablePermissionsSync
            Write-Output "Finished enabling hub permissions sync"
        }
        return
    }

    Skip-Step "Not joining a hub (JoinHub = '$joinHub') and this is not a hub site itself"
}

# The site design Prosjektportalen puts on its hub ("Prosjektomrade" with a Norwegian a-ring,
# written as a character code because this file is plain ASCII), and the setup wizard
# (application customizer) that the design adds to the site. The same values as in
# Source/Scripts/provisioning-workaround/New-PPSiteWithLanguageRetry.ps1.
$projectSiteDesignTitle = "Prosjektomr$([char]0x00E5)de"
$setupWizard = @{
    Title                         = 'Oppsettveiviser'
    Name                          = 'Oppsettveiviser'
    Location                      = 'ClientSideExtension.ApplicationCustomizer'
    ClientSideComponentId         = 'ce34553d-ab47-4107-8dd1-e980d953996d'
    ClientSideComponentProperties = '{"termSetIds":{"GtProjectPhase":"abcfc9d9-a263-4abb-8234-be973c46258a","GtResourceRole":"54da9f47-c64e-4a26-80f3-4d3c3fa1b7b2"}}'
    Scope                         = 'Web'
}

# The failed actions of a site design, as "title: text". The two cmdlets name the same
# things differently: Get-PnPSiteDesignRunStatus has OutcomeCode and ActionTitle, and
# Invoke-PnPSiteDesign has Outcome and Title. Outcomes: Success 0, Failure 1, NoOp 2,
# SucceededWithException 3 - only Failure means that the action was not done.
# Returns ONLY the failed actions, so nothing may be written with Write-Output here.
function Get-FailedSiteDesignAction {
    param([object[]] $Result)

    foreach ($action in $Result) {
        $outcome = if ($null -ne $action.OutcomeCode) { $action.OutcomeCode } else { $action.Outcome }
        if ("$outcome" -notin 'Failure', '1') { continue }
        $title = if ($action.ActionTitle) { $action.ActionTitle } else { $action.Title }
        "${title}: $($action.OutcomeText)"
    }
}

# The setup wizard instances on the site, lowest Sequence first. Needs the site connection.
# Reads Web and Site separately, because Get-PnPCustomAction -Scope All returns nothing in
# newer versions of PnP.PowerShell.
# Returns ONLY the instances, so nothing may be written with Write-Output here.
function Get-SetupWizardAction {
    $found = foreach ($scope in 'Web', 'Site') {
        Get-PnPCustomAction -Scope $scope |
            Where-Object { "$($_.ClientSideComponentId)" -eq $setupWizard.ClientSideComponentId } |
            ForEach-Object { [pscustomobject]@{ Id = $_.Id; Sequence = $_.Sequence; Scope = $scope } }
    }
    $found | Sort-Object Sequence
}

# Makes sure the setup wizard is on the site exactly once.
function Set-SingleSetupWizard {
    Connect-Site

    $existing = @(Get-SetupWizardAction)
    if ($existing.Count -eq 0) {
        Add-PnPCustomAction @setupWizard | Out-Null
        Write-Output "The setup wizard was missing and has been added"
    }
    elseif ($existing.Count -gt 1) {
        foreach ($extra in ($existing | Select-Object -Skip 1)) {
            Remove-PnPCustomAction -Identity $extra.Id -Scope $extra.Scope -Force
        }
        Write-Output "The setup wizard was on the site $($existing.Count) times - removed $($existing.Count - 1)"
    }
    else {
        Write-Output "The setup wizard is in place"
        return
    }

    $count = @(Get-SetupWizardAction).Count
    if ($count -ne 1) {
        throw "Expected one setup wizard on the site, but found $count instances"
    }
}

# Joining a hub makes SharePoint put the hub's site design in an asynchronous queue. The
# logic app reports 'Space Created' as soon as this runbook is done, so without this step
# the requester could open the site before the design had run and meet SharePoint's own
# template picker instead of the setup wizard of Prosjektportalen.
#
# The queue is given two minutes. It has been seen hanging for more than ten, while the
# same design run directly takes seconds - so after that the queued task is removed and
# the design is run directly.
#
# Not the same as ApplySiteDesign, which re-applies the design on the REQUEST.
function WaitForHubSiteDesign {
    if (-not $joinHubEnabled -or $spaceTypeInternal -eq "Hub Site" -or [string]::IsNullOrWhiteSpace($hubSiteId)) {
        Skip-Step "The site is not joined to a hub"
        return
    }
    if ($script:stepResults | Where-Object { $_.Step -eq 'JoinOrRegisterHubSite' -and $_.Status -eq 'Failed' }) {
        Skip-Step "JoinOrRegisterHubSite failed, so there is no hub site design to wait for"
        return
    }

    Connect-Admin

    $hubSite = Get-PnPHubSite | Where-Object SiteId -eq $hubSiteId | Select-Object -First 1
    $hubDesignId = "$($hubSite.SiteDesignId)"
    if ($hubDesignId -in '', "$([guid]::Empty)") {
        Skip-Step "The hub has no site design"
        return
    }
    $design = Get-PnPSiteDesign | Where-Object { "$($_.Id)" -eq $hubDesignId } | Select-Object -First 1
    if ($null -eq $design) {
        Skip-Step "The hub refers to site design $hubDesignId, which does not exist in the tenant. Choose another one in the hub site settings."
        return
    }

    $problems = @()
    $actions = $null
    $ranDirectly = $false

    # Done means that a run is registered since the site was joined to the hub AND nothing is queued. An empty queue on its own
    # can also be a task that has not been queued yet.
    Write-Output "Waiting for SharePoint to run the hub's site design '$($design.Title)'"
    $delaySeconds = 15
    $maxChecks = 9 # the first one at once, then every 15 seconds for two minutes
    for ($check = 1; $check -le $maxChecks; $check++) {
        if ($check -gt 1) { Start-Sleep -Seconds $delaySeconds }
        try {
            $run = Get-PnPSiteDesignRun -WebUrl $siteUrl | Where-Object { $null -ne $script:runsBeforeHubJoin -and "$($_.SiteDesignId)" -eq $hubDesignId -and "$($_.Id)" -notin $script:runsBeforeHubJoin } | Select-Object -First 1
            $queued = @(Get-PnPSiteDesignTask -WebUrl $siteUrl | Where-Object { "$($_.SiteDesignId)" -eq $hubDesignId })
            if ($null -ne $run -and $queued.Count -eq 0) {
                $actions = @(Get-PnPSiteDesignRunStatus -Run $run)
                Write-Output "The site design has run from the queue (check $check)"
                break
            }
        }
        catch {
            Write-Output "Could not read the site design queue (check $check/$maxChecks): $($_.Exception.Message)"
        }
    }

    if ($null -eq $actions) {
        Write-Output "The site design has not run from the queue after $(($maxChecks - 1) * $delaySeconds) seconds - running it directly"
        $ranDirectly = $true
        $maxAttempts = 3
        for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
            try {
                Connect-Site
                $siteId = "$((Get-PnPSite -Includes Id).Id)"

                # Remove the queued task first, or the design can run once more later. Only
                # the task for this site and this design - the queue is shared.
                Connect-Admin
                Get-PnPSiteDesignTask -WebUrl $siteUrl |
                    Where-Object { "$($_.SiteId)" -eq $siteId -and "$($_.SiteDesignId)" -eq $hubDesignId } |
                    ForEach-Object { Remove-PnPSiteDesignTask -Identity $_.Id -Force }

                $actions = @(Invoke-PnPSiteDesign -Identity $hubDesignId -WebUrl $siteUrl)
                Write-Output "The site design has run directly (attempt $attempt)"
                break
            }
            catch {
                if ($attempt -eq $maxAttempts) {
                    $problems += "The hub's site design '$($design.Title)' could not be run after $maxAttempts attempts: $($_.Exception.Message)"
                    break
                }
                $waitTime = 15 * $attempt
                Write-Output "Error running the site design (attempt $attempt/$maxAttempts): $($_.Exception.Message) - retrying in $waitTime seconds"
                Start-Sleep -Seconds $waitTime
            }
        }
    }

    $failedActions = @(Get-FailedSiteDesignAction -Result $actions)
    if ($failedActions.Count -gt 0) {
        $problems += "The hub's site design '$($design.Title)' ran, but $($failedActions.Count) action(s) failed: $($failedActions -join ', ')"
    }

    # Checked also when the design failed, so the site is as usable as it can be.
    if ($design.Title -eq $projectSiteDesignTitle) {
        $script:hubHasSetupWizard = $true
        if ($ranDirectly) {
            # The queued task may already have been running when it was removed. The design
            # then runs twice and leaves two wizards, so let such a run finish first. A fixed
            # pause, because SharePoint does not show whether a removed task is still running.
            Write-Output "Waiting 30 seconds in case the site design was also running from the queue"
            Start-Sleep -Seconds 30
        }
        try {
            Set-SingleSetupWizard
        }
        catch {
            $problems += "The setup wizard could not be put in place: $($_.Exception.Message)"
        }
    }

    if ($problems.Count -gt 0) {
        throw ($problems -join ' ')
    }
    Write-Output "Finished waiting for the hub's site design"
}

function SetRegionalSettings {
    Connect-Site

    #Set regional settings for the site
    Write-Output "Setting regional settings (lcid $lcid, time zone $timeZoneId)"
    $web = Get-PnPWeb -Includes RegionalSettings, RegionalSettings.TimeZones
    $timeZone = $web.RegionalSettings.TimeZones | Where-Object { $_.Id -eq $timeZoneId }
    if ($null -eq $timeZone) {
        throw "Time zone id '$timeZoneId' was not found among the web's available time zones."
    }
    $web.RegionalSettings.LocaleId = $lcid
    $web.RegionalSettings.TimeZone = $timeZone
    $web.Update()
    Invoke-PnPQuery
    Write-Output "Finished setting regional settings"
}

function SetStorageQuota {
    if ($storageQuota -eq 0 -or $storageQuotaWarning -eq 0) {
        Skip-Step "No storage quota configured (StorageQuota=$storageQuota, StorageQuotaWarning=$storageQuotaWarning)"
        return
    }

    Connect-Admin
    Write-Output "Setting site storage quota"
    Set-PnPTenantSite -Url $siteUrl -StorageMaximumLevel $storageQuota -StorageWarningLevel $storageQuotaWarning
    Write-Output "Finished setting storage quota"
}

function DisableDocumentSync {
    if (-not $disableDocSync) {
        Skip-Step "DisableDocumentSync not requested"
        return
    }

    Connect-Site
    $list = Get-DefaultDocumentLibrary
    Write-Output "Disabling sync option in '$($list.Title)' library"

    #Exclude List or Library from Sync
    $list.ExcludeFromOfflineClient = $true
    $list.Update()
    Invoke-PnPQuery

    Write-Output "Finished disabling sync option"
}

function SetRetentionLabel {
    if ($retentionLabel -eq "") {
        Skip-Step "No retention label on the request"
        return
    }

    Connect-Site
    $list = Get-DefaultDocumentLibrary
    Write-Output "Setting retention label $retentionLabel on '$($list.Title)' library"

    # Set-PnPLabel is a PnP.PowerShell 1.x name that does not exist in 3.x. Same
    # parameters on the current cmdlet, so this is a rename and nothing else.
    Set-PnPRetentionLabel -List $list -Label $retentionLabel

    Write-Output "Finished setting retention label"
}

# Reads the sensitivity labels currently assigned to a Microsoft 365 group.
# Invoke-PnPGraphMethod reuses the managed identity token from the PnP connection.
function Get-GroupAssignedLabelId {
    param([Parameter(Mandatory = $true)][string] $GroupId)

    $response = Invoke-PnPGraphMethod -Url ('v1.0/groups/' + $GroupId + '?$select=assignedLabels') -Method Get
    return @($response.assignedLabels | ForEach-Object { $_.labelId })
}

# Polls until the label shows up on the group, or the timeout expires. Applying a
# container label is asynchronous, so a single read straight after the write is not
# conclusive either way.
function Test-GroupLabelApplied {
    param(
        [Parameter(Mandatory = $true)][string] $GroupId,
        [Parameter(Mandatory = $true)][string] $LabelId,
        [int] $TimeoutSeconds = 60
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ($true) {
        try {
            if ((Get-GroupAssignedLabelId -GroupId $GroupId) -contains $LabelId) {
                return $true
            }
        }
        catch {
            Write-Output "Could not read assignedLabels on group $GroupId : $($_.Exception.Message)"
        }

        if ((Get-Date) -ge $deadline) { return $false }
        Start-Sleep -Seconds 15
    }
}

# Applies the Purview container label. Runs before the settings the label governs
# (privacy, external sharing, unmanaged devices), because the label overrides them.
#
# Requires the tenant admin connection - Set-PnPTenantSite is a tenant-admin cmdlet.
function SetSensitivityLabel {
    if ($sensitivityLabel -eq "") {
        Skip-Step "No sensitivity label on the request"
        return
    }

    # Respect the admin kill-switch even if a request carries a label id anyway
    # (hand-edited list item, stale front-end).
    if ($enableSensitivityLabels -ne "" -and $enableSensitivityLabels -inotin @("true", "1")) {
        Skip-Step "Request carries label $sensitivityLabel, but EnableSensitivityLabels is '$enableSensitivityLabels' in the settings list"
        return
    }

    Connect-Admin

    Write-Output "Setting sensitivity label $sensitivityLabel"
    Set-PnPTenantSite -Identity $siteUrl -SensitivityLabel $sensitivityLabel

    if ([string]::IsNullOrWhiteSpace($groupId)) {
        # No group behind the site, so the label lives on the site alone - nothing to
        # verify against a group.
        Write-Output "Site is not group-connected - finished setting sensitivity label"
        return
    }

    # Set-PnPTenantSite has been observed to report success without the label being
    # applied (pnp/powershell#4917), so no exception is not proof. Read it back off the
    # group - that is where the label actually governs privacy and guest sharing.
    if (-not (Test-GroupLabelApplied -GroupId $groupId -LabelId $sensitivityLabel)) {
        throw ("Sensitivity label $sensitivityLabel was set on the site but never appeared on group $groupId. " +
            "Check that the label is published to groups and sites in Purview (a label scoped only to files/email cannot be applied here), " +
            "that it is not still within the 24 hours after publishing, and that the label id matches an entry in the 'IP Labels' list. See Sensitivity-labels.md.")
    }

    Write-Output "Label confirmed on group $groupId - finished setting sensitivity label"
}

function SetSensitivityLabelLibrary {
    if ($sensitivityLabelLibrary -eq "") {
        Skip-Step "No library sensitivity label on the request"
        return
    }

    Connect-Site
    $list = Get-DefaultDocumentLibrary
    Write-Output "Setting sensitivity label $sensitivityLabelLibrary on '$($list.Title)' library"

    Set-PnPList -Identity $list -DefaultSensitivityLabelForLibrary $sensitivityLabelLibrary

    Write-Output "Finished setting sensitivity label on the library"
}

function ActivateFeatures {
    if ($featuresToActivate -eq "") {
        Skip-Step "No features to activate configured for this provisioning type"
        return
    }

    Connect-Site
    Write-Output "Activating features"

    $ctx = Get-PnPContext
    $site = $ctx.Site
    $ctx.Load($site)
    $ctx.ExecuteQuery()

    $web = $ctx.Web
    $ctx.Load($web)
    $ctx.ExecuteQuery()

    $force = $true

    # Check if we are activating a web feature - need to activate the push notifications feature first to prevent an error
    if ($featuresToActivate.ToLower().Contains('web')) {

        $pushNotificationsFeatureId = "41e1d4bf-b1a2-47f7-ab80-d5d6cbba3092"

        try {
            Write-Output "Pre-activating push notifications feature"
            $web.Features.Add($pushNotificationsFeatureId, $force, [Microsoft.SharePoint.Client.FeatureDefinitionScope]::None)
            $ctx.ExecuteQuery()
            Write-Output "Push notifications feature activated successfully"
        }
        catch {
            Write-Output "Warning: Could not activate push notifications feature: $($_.Exception.Message)"
            # Continue anyway - this is not critical
        }
    }

    ForEach ($feature in $featuresToActivate -split ",") {
        $featureId = $feature.Substring($feature.IndexOf(':') + 1)

        If ($feature.ToLower().StartsWith("web")) {
            Write-Output "Activating web feature $featureId"

            $web.Features.Add($featureId, $force, [Microsoft.SharePoint.Client.FeatureDefinitionScope]::None)
            $ctx.ExecuteQuery()

            Write-Output "Activated web feature $featureId"
        }

        If ($feature.ToLower().StartsWith("site")) {
            Write-Output "Activating site feature $featureId"

            $site.Features.Add($featureId, $force, [Microsoft.SharePoint.Client.FeatureDefinitionScope]::Farm)
            $ctx.ExecuteQuery()

            Write-Output "Activated site feature $featureId"
        }
    }

    Write-Output "Finished activating features"
}

function ApplyPnPTemplate {
    if (-not $applyPnPTemplateEnabled) {
        Skip-Step "ApplyPnPTemplate not requested (value '$applyPnPTemplate')"
        return
    }

    Connect-Site
    Write-Output "Applying PnP template from $pnpTemplateUrl"

    $maxRetries = 3

    for ($attempt = 1; $attempt -le $maxRetries; $attempt++) {
        try {
            Write-Output "Attempt $attempt of $maxRetries to apply PnP template"
            Invoke-PnPSiteTemplate -Path $pnpTemplateUrl -ClearNavigation
            Write-Output "Finished applying PnP template"
            return
        }
        catch {
            if ($attempt -eq $maxRetries) {
                throw "Failed to apply PnP template after $maxRetries attempts: $($_.Exception.Message)"
            }

            $waitTime = 10 * $attempt
            Write-Output "Error applying PnP template (attempt $attempt): $($_.Exception.Message). Retrying in $waitTime seconds."
            Start-Sleep -Seconds $waitTime
        }
    }
}

function ApplyTheme {
    if ($themeName -eq "") {
        Skip-Step "No theme configured for this provisioning type"
        return
    }

    Connect-Site
    Write-Output "Applying $themeName theme"
    Set-PnPWebTheme -Theme $themeName
    Write-Output "Finished applying theme"
}

function ApplySiteDesign {
    # Reapply site design if we have applied a PnP template
    if (-not $applyPnPTemplateEnabled) {
        Skip-Step "Site design is only re-applied after a PnP template, which was not requested"
        return
    }
    if ([string]::IsNullOrWhiteSpace($siteDesignId)) {
        Skip-Step "No site design id on the request"
        return
    }

    Connect-Admin
    Write-Output "Applying site design $siteDesignId"
    Invoke-PnPSiteDesign -Identity $siteDesignId -WebUrl $siteUrl
    Write-Output "Finished applying site design"

    # If this is the hub's design too, it has just added the setup wizard once more.
    if ($script:hubHasSetupWizard) {
        Set-SingleSetupWizard
    }
}

function SetMetadata {
    if ($null -eq $metadata -or $metadata -eq "") {
        Skip-Step "No metadata on the request"
        return
    }

    Connect-Site

    # Convert metadata to string if it's not already
    if ($metadata -is [string]) {
        $metadataString = $metadata
    }
    else {
        $metadataString = $metadata | ConvertTo-Json -Compress -Depth 10
    }

    $metadataObject = $metadataString | ConvertFrom-Json
    Write-Output "Successfully parsed metadata JSON"

    # Handle propertyBagProps - the only metadata this runbook consumes
    if ($null -eq $metadataObject.propertyBagProps) {
        Skip-Step "Metadata was supplied but contained no propertyBagProps"
        return
    }

    Write-Output "Processing propertyBagProps"

    # NoScript is already disabled for the whole configuration run (see DisableNoScript/EnableNoScript)
    foreach ($prop in $metadataObject.propertyBagProps) {
        $propName = $prop.name
        $propValue = $prop.value
        if ($null -eq $propName -or $null -eq $propValue) { continue }

        Write-Output "Adding property bag value for '$propName'"

        if ($prop.indexed -eq $true) {
            Write-Output "Setting property '$propName' as indexed"
            Set-PnPPropertyBagValue -Key $propName -Value $propValue -Indexed
        }
        else {
            Set-PnPPropertyBagValue -Key $propName -Value $propValue
        }
    }

    Write-Output "Finished processing metadata"
}

function UpdateParentSite {
    if ([string]::IsNullOrWhiteSpace($parentSiteUrl)) {
        Skip-Step "No parent site on the request"
        return
    }

    Write-Output "Parent site specified: $parentSiteUrl"

    Connect-Site
    $currentSite = Get-PnPSite -Includes Id, Url
    $currentWeb = Get-PnPWeb
    $currentSiteId = $currentSite.Id.ToString()
    $currentSiteTitle = $currentWeb.Title
    $currentSiteUrl = $currentSite.Url

    $hubSiteUrl = ""
    $hubSiteTitle = ""

    if (-not [string]::IsNullOrWhiteSpace($hubSiteId)) {
        Connect-Admin
        # Probing - a missing hub site is not fatal here, we just skip the hub update.
        $hubSiteInfo = Get-PnPHubSite -Identity $hubSiteId -ErrorAction SilentlyContinue

        if ($null -ne $hubSiteInfo) {
            $hubSiteUrl = $hubSiteInfo.SiteUrl
            $hubSiteTitle = $hubSiteInfo.Title
            Write-Output "Hub site information retrieved: $hubSiteTitle ($hubSiteUrl)"
        }
    }

    $childProjectObject = @{
        key          = $currentSiteId
        SiteId       = $currentSiteId
        Title        = $currentSiteTitle
        Path         = $currentSiteUrl
        HubSiteId    = $hubSiteId
        HubSiteUrl   = $hubSiteUrl
        HubSiteTitle = $hubSiteTitle
    }

    Write-Output "Child project data: $(ConvertTo-Json @($childProjectObject) -Compress)"

    # Merges $childProjectObject into an existing GtChildProjects JSON string,
    # replacing any entry for the same SiteId.
    # Returns ONLY the JSON string. Anything else written to the pipeline here
    # (e.g. Write-Output) becomes part of the return value and ends up stored
    # in the GtChildProjects field, which breaks JSON parsing in PP365.
    function Merge-ChildProjects {
        param([string] $ExistingJson)

        $projects = @()
        if (-not [string]::IsNullOrWhiteSpace($ExistingJson)) {
            try {
                $projects = @($ExistingJson | ConvertFrom-Json)
                Write-Verbose "Existing child projects found: $($projects.Count)"
            }
            catch {
                Write-Warning "Could not parse existing GtChildProjects, starting with new array"
                $projects = @()
            }
        }

        $projects = @($projects | Where-Object { $_.SiteId -ne $currentSiteId })
        $projects = $projects + $childProjectObject
        return ConvertTo-Json @($projects) -Compress
    }

    Write-Output "Connecting to parent site: $parentSiteUrl"
    Connect-PnPOnline -Url $parentSiteUrl -ManagedIdentity

    $parentSite = Get-PnPSite -Includes Id
    $parentSiteId = $parentSite.Id.ToString()

    Write-Output "Getting first item from 'Prosjektegenskaper' list on parent site"
    $listItem = Get-PnPListItem -List "Prosjektegenskaper" -PageSize 1

    if ($null -ne $listItem -and $listItem.Count -gt 0) {
        $updatedChildProjectsJson = Merge-ChildProjects -ExistingJson $listItem["GtChildProjects"]
        Write-Output "Updating parent site 'Prosjektegenskaper' with: $updatedChildProjectsJson"

        $null = Set-PnPListItem -List "Prosjektegenskaper" -Identity $listItem.Id -Values @{
            "GtChildProjects" = $updatedChildProjectsJson
        }

        Write-Output "Successfully updated parent site 'Prosjektegenskaper' list"
    }
    else {
        Write-Warning "No items found in 'Prosjektegenskaper' list on parent site"
    }

    if ([string]::IsNullOrWhiteSpace($hubSiteUrl)) {
        Write-Output "Hub site information not available, skipping hub site update"
        return
    }

    Write-Output "Connecting to hub site: $hubSiteUrl"
    Connect-PnPOnline -Url $hubSiteUrl -ManagedIdentity

    Write-Output "Searching for project in 'Prosjekter' list where GtSiteId equals parent site ID: $parentSiteId"

    $parentProjectItem = Get-PnPListItem -List "Prosjekter" -PageSize 5000 | Where-Object {
        $_.FieldValues["GtSiteId"] -eq $parentSiteId
    }

    if ($null -eq $parentProjectItem) {
        Write-Warning "Could not find parent project (GtSiteId: $parentSiteId) in hub site 'Prosjekter' list"
        return
    }

    Write-Output "Found parent project item in hub site 'Prosjekter' list (ID: $($parentProjectItem.Id))"

    $updatedHubChildProjectsJson = Merge-ChildProjects -ExistingJson $parentProjectItem["GtChildProjects"]
    Write-Output "Updating hub site 'Prosjekter' with: $updatedHubChildProjectsJson"

    $null = Set-PnPListItem -List "Prosjekter" -Identity $parentProjectItem.Id -Values @{
        "GtChildProjects" = $updatedHubChildProjectsJson
    }

    Write-Output "Successfully updated hub site 'Prosjekter' list"
}

# A site that was created seconds ago answers on its own URL before the SharePoint admin
# centre knows it. Every tenant-admin cmdlet then fails: Set-PnPTenantSite with "Cannot get
# site <url>", Add-PnPHubSiteAssociation with a message that names the hub. The steps that
# connect to the site itself work in the meantime, so the request used to end as "Space
# Creation Failed" with a usable site that was never joined to its hub.
#
# This step runs first and waits until the admin centre returns the site. It gives up
# after five minutes: the step is then recorded as failed and the run continues, so the
# site-level steps are still applied and the summary shows what is missing.
function WaitForTenantSite {
    Connect-Admin

    $maxAttempts = 11
    $delaySeconds = 30
    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        try {
            $null = Get-PnPTenantSite -Identity $siteUrl
            if ($attempt -gt 1) {
                Write-Output "The SharePoint admin centre returned the site on attempt $attempt"
            }
            return
        }
        catch {
            if ($attempt -eq $maxAttempts) {
                throw "The SharePoint admin centre did not return $siteUrl after $(($maxAttempts - 1) * $delaySeconds) seconds: $($_.Exception.Message)"
            }
            Write-Output "The SharePoint admin centre does not know the site yet (attempt $attempt/$maxAttempts): $($_.Exception.Message) - retrying in $delaySeconds seconds"
            Start-Sleep -Seconds $delaySeconds
        }
    }
}

function DisableNoScript {
    # Tenant-admin cmdlet.
    Connect-Admin
    Write-Output "Disabling NoScript mode so all site customizations can be applied"
    Set-PnPTenantSite -Url $siteUrl -NoScriptSite:$false
    Write-Output "NoScript mode disabled"
}

function EnableNoScript {
    # Tenant-admin cmdlet, and earlier steps may have left the connection on a site.
    Connect-Admin
    Write-Output "Re-enabling NoScript mode after site configuration"
    Set-PnPTenantSite -Url $siteUrl -NoScriptSite:$true
    Write-Output "NoScript mode re-enabled"
}

# Per-step outcome table at the end of the job log. This is what you read first when a
# request comes back as "Space Creation Failed" - it shows which steps did work, which
# ones did not apply and why, and which one broke.
#
# The Skipped/Succeeded distinction matters: a typical request exercises fewer than half
# the steps, so a table of nothing but "Succeeded" cannot answer "why was my theme never
# applied?".
function Write-StepSummary {
    $done = @($script:stepResults | Where-Object { $_.Status -eq 'Succeeded' }).Count
    $skipped = @($script:stepResults | Where-Object { $_.Status -eq 'Skipped' }).Count
    $failed = @($script:stepResults | Where-Object { $_.Status -eq 'Failed' }).Count

    Write-Output "===================== Step summary ====================="
    foreach ($result in $script:stepResults) {
        if ([string]::IsNullOrEmpty($result.Detail)) {
            Write-Output ("  {0,-9} {1}" -f $result.Status, $result.Step)
        }
        else {
            Write-Output ("  {0,-9} {1,-28} {2}" -f $result.Status, $result.Step, $result.Detail)
        }
    }
    Write-Output "--------------------------------------------------------"
    Write-Output ("  $done applied, $skipped not applicable, $failed failed")
    Write-Output "========================================================"
}

try {
    #Connect to spo
    Connect-Admin

    #Check connection
    if (-not (Get-PnPContext)) {
        throw "Issue connecting to SharePoint Online"
    }
    Write-Output "Connected to SharePoint Online"

    if ($spaceTypeInternal -eq "Viva Engage Community") {
        Write-Output "Site configuration not required"
    }
    else {
        # Tenant-admin steps fail on a site the admin centre has not registered yet, so
        # wait for it before the first of them.
        Invoke-Step 'WaitForTenantSite'

        # Container-level settings first. A sensitivity label overrides the site's
        # privacy, external sharing and unmanaged-device policy, so it has to be
        # applied before the settings it governs.
        Invoke-Step 'SetSensitivityLabel'
        Invoke-Step 'SetExternalSharing'

        # Disable NoScript so all site customizations (PnP template/custom packages,
        # features, property bag, etc.) can be applied. Restored in the finally block.
        Invoke-Step 'DisableNoScript'

        try {
            $configurationSteps = @(
                'AddOwners'
                'AddMembers'
                'AddVisitors'
                'AddReadOnlyGroup'
                'AddSiteCollectionAdmins'
                'SetAccessRequestSettings'
                'SetSiteLogo'
                'SetRegionalSettings'
                'ActivateFeatures'
                'ApplyPnPTemplate'
                'ApplyTheme'
                'DisableDocumentSync'
                'SetRetentionLabel'
                'SetSensitivityLabelLibrary'
                'SetSiteClassification'
                'SetMetadata'
                'JoinOrRegisterHubSite'
                'WaitForHubSiteDesign'
                'SetStorageQuota'
                'ApplySiteDesign'
                'UpdateParentSite'
            )

            foreach ($step in $configurationSteps) {
                Invoke-Step $step
            }
        }
        finally {
            # Always restore NoScript, even if a configuration step failed
            Invoke-Step 'EnableNoScript'
        }

        Write-StepSummary

        # Check if any errors occurred during configuration
        if ($script:hasErrors) {
            # This message becomes the Automation job's exception, which the logic app
            # reads back into StatusReason - so it has to name the failing steps.
            throw ("One or more configuration steps failed: " + ($script:errorMessages -join "; "))
        }

        Write-Output "Site configuration successful"
    }
}
catch {
    #Script error
    $errorMsg = "An error occured: $($PSItem.ToString())"

    # The step table has not been written yet if we failed outside the step loop.
    if ($script:stepResults.Count -gt 0 -and -not $script:hasErrors) {
        Write-StepSummary
    }

    Write-Error $errorMsg -ErrorAction Continue

    # Re-throw so the Automation job fails and the logic app can pick up the reason
    throw $errorMsg
}
