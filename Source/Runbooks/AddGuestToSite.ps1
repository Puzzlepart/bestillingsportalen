<#
.SYNOPSIS
    Adds an invited guest to a SharePoint site after the tenant invitation has succeeded.
    Called by the ProcessGuestRequest Logic App. Authenticates via system-assigned
    managed identity.

    Authorization: the managed identity holds Sites.FullControl.All and
    Group.ReadWrite.All, and anyone who can add items to Guest Requests controls
    what an item says. So the runbook never takes an item at its word. Before
    anything is granted it reads the item itself and checks that
      - the item still says what the Logic App read (guest, site, role, group),
      - the person who CREATED the item owns the target site: site collection
        admin, in the site's owners group, or owner of its Microsoft 365 group.
        The creator is the item's Author, which SharePoint sets. RequestedBy is
        written by the requester and is only accepted when it is the same person,
      - the target is an ordinary site: not a OneDrive, the SharePoint admin
        center, an app catalog or the Bestillingsportalen site itself,
      - the guest gets no administrative rights: never Full Control, and never a
        SharePoint group that holds Full Control or the right to manage
        permissions, the web or subsites, on the site or on any list.
    The Logic App runs the runbook twice. First with authorizeOnly = 'true',
    BEFORE the guest is invited, so a refused request creates no guest account.
    Then for real, and that run repeats every check.

    Output: the last output line is '##RESULT##' followed by JSON describing what
    this request lets the guest open, so the Logic App can send an e-mail that
    matches the access actually granted:
      siteAccess  true when the guest can open the site itself (its home page)
      links       libraries/lists the guest can open when siteAccess is false,
                  as { title, url } — empty when nothing was shared
    An authorizeOnly run writes no result line.
#>
[CmdletBinding()]
Param
(
    [Parameter(Mandatory = $true)][string] $siteUrl,
    [Parameter(Mandatory = $true)][string] $guestEmail,
    [Parameter(Mandatory = $false)][string] $m365GroupRole = 'None',
    [Parameter(Mandatory = $false)][string] $spGroupAction = 'None',
    [Parameter(Mandatory = $false)][string] $spGroupName = '',
    [Parameter(Mandatory = $false)][string] $spPermissionLevel = '',
    [Parameter(Mandatory = $false)][string] $guestEntraGroup = '',
    # The Guest Requests item the values above came from. Set by the Logic App
    # from its own deployment parameters and the trigger, never by the requester.
    # Not mandatory in the signature so an outdated Logic App gets a clear error
    # instead of a job that cannot start.
    [Parameter(Mandatory = $false)][string] $requestsSiteUrl = '',
    [Parameter(Mandatory = $false)][string] $guestRequestsListId = '',
    [Parameter(Mandatory = $false)][string] $requestItemId = '',
    # 'true': run the authorization only, grant nothing. The guest does not have
    # to exist yet.
    [Parameter(Mandatory = $false)][string] $authorizeOnly = 'false'
)

$ErrorActionPreference = 'Stop'

$isAuthorizeOnly = $authorizeOnly -eq 'true'
$mode = if ($isAuthorizeOnly) { 'authorize only' } else { 'grant' }

Write-Output "[INIT] AddGuestToSite started: mode='$mode' requestItemId='$requestItemId' guestEmail='$guestEmail' siteUrl='$siteUrl' m365GroupRole='$m365GroupRole' spGroupAction='$spGroupAction' spGroupName='$spGroupName' spPermissionLevel='$spPermissionLevel' guestEntraGroup='$guestEntraGroup'"

if ([string]::IsNullOrWhiteSpace($siteUrl)) { throw 'siteUrl parameter is empty' }
if ([string]::IsNullOrWhiteSpace($guestEmail)) { throw 'guestEmail parameter is empty' }
if ([string]::IsNullOrWhiteSpace($requestsSiteUrl) -or [string]::IsNullOrWhiteSpace($guestRequestsListId) -or [string]::IsNullOrWhiteSpace($requestItemId)) {
    throw 'requestsSiteUrl, guestRequestsListId and requestItemId are required so the runbook can check the request itself. The ProcessGuestRequest Logic App is older than this runbook: run deploy.ps1 -Upgrade.'
}
$parsedListId = [Guid]::Empty
if (-not [Guid]::TryParse($guestRequestsListId, [ref]$parsedListId)) {
    throw "guestRequestsListId '$guestRequestsListId' is not a list id (GUID)"
}
if ($requestItemId -notmatch '^\d+$') {
    throw "requestItemId '$requestItemId' is not a list item id"
}

function ConvertTo-Text($value) {
    if ($null -eq $value) { return '' }
    return [string]$value
}

# Every read from SharePoint goes through here. A call can hang until it is canceled, and
# reading again is safe. Other errors are thrown at once. Writes no log lines to the output:
# they would become part of the return value.
function Read-SharePoint([string] $Url, $Connection) {
    $on = if ($Connection) { @{ Connection = $Connection } } else { @{} }
    for ($attempt = 1; $true; $attempt++) {
        try {
            return (Invoke-PnPSPRestMethod -Url $Url @on)
        }
        catch {
            $noAnswer = "$($_.Exception.Message)" -match 'task was canceled|operation was canceled|timed out|status code.*\b(429|502|503|504)\b'
            if (-not $noAnswer -or $attempt -ge 3) { throw }
            Write-Warning "SharePoint did not answer (attempt $attempt of 3): $($_.Exception.Message)"
            Start-Sleep -Seconds (5 * $attempt)
        }
    }
}

# =====================================================================
# AUTHORIZATION
# =====================================================================

# --- The target must be an https SharePoint URL outside OneDrive and the
#     admin center. Checked on the URL before connecting; the web template is
#     checked again after connecting.
$targetUri = $null
if (-not [System.Uri]::TryCreate($siteUrl, [System.UriKind]::Absolute, [ref]$targetUri) -or $targetUri.Scheme -ne 'https') {
    throw "siteUrl '$siteUrl' is not an https URL"
}
if ($targetUri.Host -match '-(my|admin)\.sharepoint\.') {
    throw "Guests cannot be added to '$siteUrl': OneDrive and the SharePoint admin center are not allowed."
}

# --- Read the request item itself. A value the Logic App passed is only used
#     when the item still says the same, so the item cannot be changed between
#     the check and the grant.
Write-Output "[AUTH] Reading request item $requestItemId in Guest Requests..."
$requestsConnection = Connect-PnPOnline -Url $requestsSiteUrl -ManagedIdentity -ReturnConnection
$itemQuery = "/_api/web/lists(guid'$parsedListId')/items($requestItemId)?`$select=Id,Title,SiteUrl,M365GroupRole,SPGroupAction,SPGroupName,SPPermissionLevel,AuthorId,RequestedById,Author/Name&`$expand=Author"
$request = Read-SharePoint -Connection $requestsConnection -Url $itemQuery

$fieldChecks = [ordered]@{
    'Title (guest e-mail)' = @($request.Title, $guestEmail)
    'SiteUrl'              = @($request.SiteUrl, $siteUrl)
    'M365GroupRole'        = @($request.M365GroupRole, $m365GroupRole)
    'SPGroupAction'        = @($request.SPGroupAction, $spGroupAction)
    'SPGroupName'          = @($request.SPGroupName, $spGroupName)
    'SPPermissionLevel'    = @($request.SPPermissionLevel, $spPermissionLevel)
}
foreach ($fieldName in $fieldChecks.Keys) {
    $itemValue = ConvertTo-Text $fieldChecks[$fieldName][0]
    $passedValue = ConvertTo-Text $fieldChecks[$fieldName][1]
    if (-not [string]::Equals($itemValue, $passedValue, [System.StringComparison]::Ordinal)) {
        throw "Request item $requestItemId was changed after it was submitted ($fieldName). Submit a new request."
    }
}

$authorLogin = ConvertTo-Text $request.Author.Name
if ([string]::IsNullOrWhiteSpace($authorLogin)) {
    throw "Request item $requestItemId has no creator (Author)."
}
# RequestedBy becomes the guest's sponsor and is shown as the requester. The web
# part always sets it to the creator, so anything else was written by hand.
if ($null -ne $request.RequestedById -and [int]$request.RequestedById -ne [int]$request.AuthorId) {
    throw "Request item $requestItemId names someone else than its creator in Requested By. Submit the request again from the Invite guests web part."
}
Write-Output "[AUTH] Request created by '$authorLogin'"

$requestsSiteId = (Get-PnPSite -Includes Id -Connection $requestsConnection).Id

# --- Connect to the target site.
Connect-PnPOnline -Url $siteUrl -ManagedIdentity
Write-Output '[INIT] Connected to SharePoint Online'

$site = Get-PnPSite -Includes Id, GroupId
$web = Get-PnPWeb -Includes WebTemplate
$isGroupConnected = $site.GroupId -ne [Guid]::Empty
Write-Output "[INIT] Site context: isGroupConnected=$isGroupConnected, GroupId='$($site.GroupId)', WebTemplate='$($web.WebTemplate)'"

if ($site.Id -eq $requestsSiteId) {
    throw 'Guests cannot be added to the Bestillingsportalen site itself.'
}
# SPSPERS = OneDrive, TENANTADMIN = the SharePoint admin center,
# APPCATALOG = the tenant app catalog or a site collection app catalog.
if (@('SPSPERS', 'TENANTADMIN', 'APPCATALOG') -contains "$($web.WebTemplate)") {
    throw "Guests cannot be added to '$siteUrl': OneDrive, the SharePoint admin center and app catalogs are not allowed."
}

# --- The creator must own the target site.
# Graph addresses users by object id or UPN. A claims login name ends with the
# UPN ('i:0#.f|membership|upn'), and for a guest that UPN is
# 'name_domain#EXT#@tenant', never the e-mail address.
function Get-EntraUserId([string] $loginName) {
    $upn = $loginName.Split('|')[-1]
    $user = Invoke-PnPGraphMethod -Url "v1.0/users/$([System.Uri]::EscapeDataString($upn))?`$select=id"
    return $user.id
}

$script:authorObjectId = $null
function Get-AuthorObjectId {
    if (-not $script:authorObjectId) {
        try {
            $script:authorObjectId = Get-EntraUserId $authorLogin
        }
        catch {
            throw "The creator of request item $requestItemId ('$authorLogin') was not found in Entra ID: $($_.Exception.Message)"
        }
    }
    return $script:authorObjectId
}

# Owners of a Microsoft 365 group, or transitive members of any Entra group.
function Test-AuthorInEntraGroup([string] $groupId, [bool] $asOwner) {
    $authorId = Get-AuthorObjectId
    if ($asOwner) {
        # A group has at most 100 owners, so one page is enough.
        $owners = Invoke-PnPGraphMethod -Url "v1.0/groups/$groupId/owners?`$select=id&`$top=999"
        return (@($owners.value | ForEach-Object { "$($_.id)" }) -contains $authorId)
    }
    $result = Invoke-PnPGraphMethod -Url "v1.0/users/$authorId/checkMemberGroups" -Method Post -Content @{ groupIds = @($groupId) }
    return (@($result.value) -contains $groupId)
}

# A principal in the site collection admins or the owners group counts when it
# is the creator, or an Entra group the creator is in. 'c:0o.c|...|<id>_o' is
# the owners of Microsoft 365 group <id>, '...|<id>' without '_o' its members,
# and 'c:0t.c|tenant|<id>' a security group. Other claims, such as Everyone,
# do not count.
function Test-PrincipalIsAuthor([string] $principalLogin) {
    if ([string]::Equals($principalLogin, $authorLogin, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    if ($principalLogin -match '^c:0o\.c\|federateddirectoryclaimprovider\|([0-9a-fA-F-]{36})(_o)?$') {
        $groupId = $Matches[1]
        $asOwner = [bool]$Matches[2]
        return (Test-AuthorInEntraGroup $groupId $asOwner)
    }
    if ($principalLogin -match '^c:0t\.c\|tenant\|([0-9a-fA-F-]{36})$') {
        $groupId = $Matches[1]
        return (Test-AuthorInEntraGroup $groupId $false)
    }
    return $false
}

# Why the creator counts as an owner of the site the active connection points to,
# or $null when they do not. $groupId is the site's Microsoft 365 group, or an
# empty GUID. Writes no log lines: they would become part of the return value.
function Get-SiteOwnerReason([guid] $groupId) {
    if ($groupId -ne [Guid]::Empty -and (Test-AuthorInEntraGroup "$groupId" $true)) {
        return 'owner of the Microsoft 365 group'
    }
    $admins = Read-SharePoint -Url '/_api/web/siteusers?$filter=IsSiteAdmin eq true&$select=LoginName'
    foreach ($admin in @($admins.value)) {
        if (Test-PrincipalIsAuthor "$($admin.LoginName)") { return "site collection admin ('$($admin.LoginName)')" }
    }
    # A site without an owners group answers with an error. Then nobody is an
    # owner through it.
    try {
        $ownerGroup = Read-SharePoint -Url '/_api/web/associatedownergroup?$select=Id'
    }
    catch {
        return $null
    }
    if (-not $ownerGroup.Id) { return $null }
    $ownerGroupUsers = Read-SharePoint -Url '/_api/web/associatedownergroup/users?$select=LoginName'
    foreach ($principal in @($ownerGroupUsers.value)) {
        if (Test-PrincipalIsAuthor "$($principal.LoginName)") { return "in the owners group ('$($principal.LoginName)')" }
    }
    return $null
}

Write-Output '[AUTH] Checking that the creator owns the site...'
$ownerReason = Get-SiteOwnerReason $site.GroupId
if (-not $ownerReason) {
    throw "Only owners of the site can invite guests to it. '$authorLogin', who created request item $requestItemId, is not an owner of '$siteUrl'."
}
Write-Output "[AUTH] The creator owns the site: $ownerReason"

# The owners group is off limits for guests, see below.
$ownerGroupId = $null
try {
    $ownerGroupId = [int](Read-SharePoint -Url '/_api/web/associatedownergroup?$select=Id').Id
}
catch {
    Write-Output '[AUTH] The site has no owners group'
}

# --- The guest gets no administrative rights.
# A role with any of these permissions lets the holder administer the site or
# its permissions. Bit = SP.PermissionKind - 1, all in the low 32 bits:
# ManageSubwebs (24), CreateGroups (25), ManagePermissions (26), ManageWeb (31).
# RoleTypeKind 5 = Administrator (Full Control). RoleTypeKind is used, not the
# role name, because role names are localized per site language.
$administrativeMaskLow = [uint64](0x00800000 -bor 0x01000000 -bor 0x02000000 -bor 0x40000000)
function Test-AdministrativeRole($role) {
    if ([int]$role.RoleTypeKind -eq 5) { return $true }
    $low = [uint64]::Parse((ConvertTo-Text $role.BasePermissions.Low))
    return (($low -band $administrativeMaskLow) -ne 0)
}

# Principals with an administrative role on the web or on any list with its
# own permissions. Folders and items with their own permissions are not read.
function Get-AdministrativePrincipalIds {
    $ids = [System.Collections.Generic.HashSet[int]]::new()
    $assignmentQuery = 'roleassignments?$select=PrincipalId,RoleDefinitionBindings/RoleTypeKind,RoleDefinitionBindings/BasePermissions&$expand=RoleDefinitionBindings&$top=5000'
    $scopes = [System.Collections.Generic.List[string]]::new()
    $scopes.Add('/_api/web')
    $lists = Read-SharePoint -Url '/_api/web/lists?$select=Id,HasUniqueRoleAssignments&$top=5000'
    foreach ($list in @($lists.value)) {
        if ($list.HasUniqueRoleAssignments) { $scopes.Add("/_api/web/lists(guid'$($list.Id)')") }
    }
    foreach ($scope in $scopes) {
        $assignments = Read-SharePoint -Url "$scope/$assignmentQuery"
        foreach ($assignment in @($assignments.value)) {
            foreach ($role in @($assignment.RoleDefinitionBindings)) {
                if (Test-AdministrativeRole $role) { [void]$ids.Add([int]$assignment.PrincipalId); break }
            }
        }
    }
    return , $ids
}

# Empty values mean "nothing" for both actions.
if ([string]::IsNullOrWhiteSpace($m365GroupRole)) { $m365GroupRole = 'None' }
if ([string]::IsNullOrWhiteSpace($spGroupAction)) { $spGroupAction = 'None' }

# Guests get access through the standard Microsoft 365 guest model: membership
# in the M365 group ('Member', shown as "Gjest" in the web part), which grants
# the team, site and group resources (Teams/Planner/OneNote). Guests can never
# OWN a group, so 'Owner' is rejected as defense in depth even if a list item
# says otherwise. 'Visitor' is honored for items created before the role lock
# (read access via the associated Visitors group).
switch ($m365GroupRole) {
    'None' { }
    'Member' { }
    'Visitor' { }
    'Owner' {
        throw "m365GroupRole 'Owner' is not allowed — external guests cannot own a Microsoft 365 group. Use 'Member' (guest membership) or a SharePoint group (spGroupAction) instead."
    }
    default {
        throw "Unknown m365GroupRole '$m365GroupRole'"
    }
}
if (@('None', 'AddToExisting', 'CreateNew') -notcontains $spGroupAction) {
    throw "Unknown spGroupAction '$spGroupAction'"
}

# Resolve every SharePoint group the guest will be put in now, so the groups
# that are checked are the groups that are used.
$roleGroup = $null        # step 1: members/visitors group, when the role goes through one
$requestedGroup = $null   # step 2: an existing group
$newGroupRole = $null     # step 2: role of a group that does not exist yet

if ($m365GroupRole -eq 'Member' -and -not $isGroupConnected) {
    $roleGroup = Get-PnPGroup -AssociatedMemberGroup
    if (-not $roleGroup) { throw 'The site has no members group' }
}
elseif ($m365GroupRole -eq 'Visitor') {
    $roleGroup = Get-PnPGroup -AssociatedVisitorGroup
    if (-not $roleGroup) { throw 'The site has no visitors group' }
}

if ($spGroupAction -ne 'None' -and [string]::IsNullOrWhiteSpace($spGroupName)) {
    throw "spGroupName is required when spGroupAction = $spGroupAction"
}
if ($spGroupAction -eq 'AddToExisting') {
    $requestedGroup = Get-PnPGroup -Identity $spGroupName
}
elseif ($spGroupAction -eq 'CreateNew') {
    if ([string]::IsNullOrWhiteSpace($spPermissionLevel)) {
        throw 'spPermissionLevel is required when spGroupAction = CreateNew'
    }
    # A group with the name may exist already. Then the guest is added to it
    # and the permission level is not applied, as before - and the group is
    # checked like any existing group.
    $requestedGroup = Get-PnPGroup -Identity $spGroupName -ErrorAction SilentlyContinue
    if (-not $requestedGroup) {
        if ($spPermissionLevel -eq 'Full Control') {
            throw "Guests cannot get Full Control. Choose Read, Contribute or Edit."
        }
        # The web part stores English level names ('Edit' etc.), but role
        # definition NAMES are localized per site language (a Norwegian site has
        # 'Redigering', and 'Edit' does not exist). Resolve via the language-
        # independent RoleTypeKind: Reader = 2, Contributor = 3, Editor = 6.
        $roleTypeByLevel = @{
            'Read'       = 2
            'Contribute' = 3
            'Edit'       = 6
        }
        $roleDefinitions = @((Read-SharePoint -Url '/_api/web/roledefinitions?$select=Id,Name,RoleTypeKind,BasePermissions').value)
        if ($roleTypeByLevel.ContainsKey($spPermissionLevel)) {
            $newGroupRole = $roleDefinitions | Where-Object { [int]$_.RoleTypeKind -eq $roleTypeByLevel[$spPermissionLevel] } | Select-Object -First 1
        }
        if (-not $newGroupRole) {
            # Custom levels have no RoleTypeKind — fall back to a literal name match.
            $newGroupRole = $roleDefinitions | Where-Object { $_.Name -eq $spPermissionLevel } | Select-Object -First 1
        }
        if (-not $newGroupRole) {
            throw "No role definition found for permission level '$spPermissionLevel' on this site"
        }
        if (Test-AdministrativeRole $newGroupRole) {
            throw "Guests cannot get the permission level '$($newGroupRole.Name)': it gives Full Control or the right to manage permissions. Choose Read, Contribute or Edit."
        }
    }
}

$existingGroups = @(@($roleGroup, $requestedGroup) | Where-Object { $_ })
if ($existingGroups.Count -gt 0) {
    $administrativePrincipalIds = Get-AdministrativePrincipalIds
    foreach ($group in $existingGroups) {
        if (($ownerGroupId -and [int]$group.Id -eq $ownerGroupId) -or $administrativePrincipalIds.Contains([int]$group.Id)) {
            throw "Guests cannot be added to the group '$($group.Title)': it is the owners group or has Full Control or the right to manage permissions on the site or a list."
        }
    }
}

if ($isAuthorizeOnly) {
    Write-Output '[DONE] Request authorized (authorizeOnly) — nothing granted'
    return
}
Write-Output '[AUTH] Request authorized'

# =====================================================================
# GRANT
# =====================================================================

# CSOM EnsureUser — no PnP cmdlet wraps it. Materializes the guest on this site.
$pnpContext = Get-PnPContext
$ensuredUser = $pnpContext.Web.EnsureUser($guestEmail)
$pnpContext.Load($ensuredUser)
Invoke-PnPQuery
$guestLoginName = $ensuredUser.LoginName
Write-Output "[INIT] Ensured guest on site. LoginName='$guestLoginName'"

# Cached — both the M365 group step and the Entra guest group step need it.
$script:guestObjectId = $null
function Resolve-GuestObjectId {
    if (-not $script:guestObjectId) {
        $script:guestObjectId = Get-EntraUserId $guestLoginName
    }
    return $script:guestObjectId
}

# What this request lets the guest open — reported to the Logic App at the end
# (see STEP 4). Membership in the M365 group always includes the site itself;
# a SharePoint group only does when the group holds a role on the web, so the
# groups the guest is put in are collected here and inspected afterwards.
$siteAccess = $false
$grantedSpGroupIds = [System.Collections.Generic.List[int]]::new()

Write-Output "[STEP 1/4] Applying site role '$m365GroupRole'..."
if ($m365GroupRole -eq 'None') {
    Write-Output '[STEP 1/4] Skipped — no site role requested'
}
elseif ($m365GroupRole -eq 'Member' -and $isGroupConnected) {
    $guestId = Resolve-GuestObjectId
    try {
        Add-PnPMicrosoft365GroupMember -Identity $site.GroupId -Users $guestId
        Write-Output "[STEP 1/4] Added guest '$guestId' as member of M365 group $($site.GroupId)"
    }
    catch {
        # Re-inviting an existing member returns Graph 400
        # 'One or more added object references already exist' — that is
        # the desired end state, not a failure.
        if ("$_" -match 'already exist') {
            Write-Output "[STEP 1/4] Guest '$guestId' is already a member of M365 group $($site.GroupId) — skipped"
        }
        else {
            throw
        }
    }
    $siteAccess = $true
}
else {
    Add-PnPGroupMember -LoginName $guestLoginName -Identity $roleGroup
    $grantedSpGroupIds.Add($roleGroup.Id)
    Write-Output "[STEP 1/4] Added '$guestLoginName' as $m365GroupRole to '$($roleGroup.Title)'"
}

Write-Output "[STEP 2/4] Applying SP group action '$spGroupAction'..."
if ($spGroupAction -eq 'None') {
    Write-Output '[STEP 2/4] Skipped — no SP group action requested'
}
else {
    $group = $requestedGroup
    if (-not $group) {
        $group = New-PnPGroup -Title $spGroupName
        Set-PnPGroupPermissions -Identity $group.Title -AddRole $newGroupRole.Name
        Write-Output "[STEP 2/4] Created group '$($group.Title)' with permission '$($newGroupRole.Name)' (requested '$spPermissionLevel')"
    }
    Add-PnPGroupMember -LoginName $guestLoginName -Identity $group
    $grantedSpGroupIds.Add($group.Id)
    Write-Output "[STEP 2/4] Added '$guestLoginName' to '$($group.Title)'"
}

# Optional, tenant-wide: every invited guest is also added to a designated Entra ID
# group (deploy parameter 'guestEntraGroup' — object id or display name). Lets the
# organisation grant all guests shared baseline access in one place, e.g. read
# access to the hub site and the app catalog. Works for security groups and M365
# groups (Group.ReadWrite.All); role-assignable and on-premises-synced groups are
# not writable through Graph and will fail here.
Write-Output "[STEP 3/4] Applying Entra guest group membership..."
if ([string]::IsNullOrWhiteSpace($guestEntraGroup)) {
    Write-Output '[STEP 3/4] Skipped — no Entra guest group configured'
}
else {
    if ($guestEntraGroup -match '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$') {
        $entraGroupId = $guestEntraGroup
    }
    else {
        # Display names are not unique in Entra ID, so a name must resolve to
        # exactly one group — anything else is a configuration error we surface
        # rather than guessing.
        $escapedName = $guestEntraGroup.Replace("'", "''")
        $encodedFilter = [System.Uri]::EscapeDataString("displayName eq '$escapedName'")
        $groupResult = Invoke-PnPGraphMethod -Url "v1.0/groups?`$filter=$encodedFilter&`$select=id,displayName"
        $candidates = @($groupResult.value)
        if ($candidates.Count -eq 0) {
            throw "No Entra ID group found with display name '$guestEntraGroup' (guestEntraGroup). Create the group, or configure the parameter with the group's object id."
        }
        if ($candidates.Count -gt 1) {
            throw "Multiple Entra ID groups ($($candidates.Count)) share the display name '$guestEntraGroup' (guestEntraGroup). Configure the parameter with the intended group's object id instead."
        }
        $entraGroupId = $candidates[0].id
    }
    $guestId = Resolve-GuestObjectId
    try {
        Invoke-PnPGraphMethod -Url "v1.0/groups/$entraGroupId/members/`$ref" -Method Post -Content @{ '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$guestId" }
        Write-Output "[STEP 3/4] Added guest '$guestId' to Entra group '$guestEntraGroup' ($entraGroupId)"
    }
    catch {
        # Same idempotency contract as step 1: an existing member is the desired
        # end state, not a failure.
        if ("$_" -match 'already exist') {
            Write-Output "[STEP 3/4] Guest '$guestId' is already a member of Entra group '$guestEntraGroup' ($entraGroupId) — skipped"
        }
        else {
            throw
        }
    }
}

# The e-mail to the guest must match what the guest can actually open. A
# SharePoint group does not necessarily hold a role on the site itself: it may
# only be granted on individual libraries, and then a link to the site's home
# page ends in "access denied". So work out where the groups the guest was just
# put in hold a real role, and report that to the Logic App:
#   - on the web        -> siteAccess (the e-mail links to the site)
#   - only on libraries -> links      (the e-mail links to those libraries)
#   - nowhere           -> neither    (no e-mail: there is nothing to open)
# 'Limited Access' (RoleTypeKind Guest = 1) and 'Web-Only Limited Access'
# (RestrictedGuest = 9) are the implicit grants SharePoint adds on parents of
# shared content. They open nothing by themselves, so they do not count.
# RoleTypeKind is used because role NAMES are localized per site language.
# Content shared below library level (a single folder or file) is not listed.
Write-Output '[STEP 4/4] Resolving what the guest can open...'
$implicitRoleKinds = @(1, 9)
function Test-GrantsAccess {
    param($RoleAssignments)
    foreach ($assignment in @($RoleAssignments)) {
        if ($grantedSpGroupIds -notcontains [int]$assignment.PrincipalId) { continue }
        foreach ($role in @($assignment.RoleDefinitionBindings)) {
            if ($implicitRoleKinds -notcontains [int]$role.RoleTypeKind) { return $true }
        }
    }
    return $false
}
$roleAssignmentQuery = 'roleassignments?$select=PrincipalId,RoleDefinitionBindings/RoleTypeKind&$expand=RoleDefinitionBindings&$top=5000'

$links = @()
if ($siteAccess) {
    Write-Output '[STEP 4/4] Guest is a member of the M365 group — site access'
}
elseif ($grantedSpGroupIds.Count -eq 0) {
    Write-Output '[STEP 4/4] No site role and no SharePoint group — nothing to open on this site'
}
else {
    $webAssignments = Read-SharePoint -Url "/_api/web/$roleAssignmentQuery"
    $siteAccess = Test-GrantsAccess -RoleAssignments $webAssignments.value
    if ($siteAccess) {
        Write-Output '[STEP 4/4] The SharePoint group holds a role on the site — site access'
    }
    else {
        # Only lists with their own permissions can grant more than the web does.
        $listQuery = 'lists?$select=Id,Title,Hidden,HasUniqueRoleAssignments,RootFolder/ServerRelativeUrl&$expand=RootFolder&$top=5000'
        $lists = Read-SharePoint -Url "/_api/web/$listQuery"
        $origin = ([System.Uri]$siteUrl).GetLeftPart([System.UriPartial]::Authority)
        $found = [System.Collections.Generic.List[object]]::new()
        foreach ($list in @($lists.value)) {
            if ($list.Hidden -or -not $list.HasUniqueRoleAssignments) { continue }
            $listPath = "$($list.RootFolder.ServerRelativeUrl)"
            if ($listPath -match '/_catalogs/') { continue }
            $listAssignments = Read-SharePoint -Url "/_api/web/lists(guid'$($list.Id)')/$roleAssignmentQuery"
            if (-not (Test-GrantsAccess -RoleAssignments $listAssignments.value)) { continue }
            $encodedPath = ($listPath.Split('/') | ForEach-Object { [System.Uri]::EscapeDataString($_) }) -join '/'
            $found.Add([pscustomobject]@{ title = "$($list.Title)"; url = "$origin$encodedPath" })
        }
        $links = @($found | Sort-Object -Property title)
        if ($links.Count -gt 0) {
            Write-Output "[STEP 4/4] No role on the site itself. Libraries the guest can open: $(($links | ForEach-Object { $_.title }) -join ', ')"
        }
        else {
            Write-Output '[STEP 4/4] The SharePoint group holds no role on the site or on any library — nothing to open'
        }
    }
}

Write-Output '[DONE] AddGuestToSite completed successfully'

# Must stay the last output line — the Logic App reads it from the job output.
# Non-ASCII is escaped so library titles (æøå) survive the job output stream.
$result = [ordered]@{
    siteAccess = $siteAccess
    links      = @($links)
}
Write-Output ('##RESULT##' + ($result | ConvertTo-Json -Depth 5 -Compress -EscapeHandling EscapeNonAscii))
