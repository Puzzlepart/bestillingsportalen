<#
.SYNOPSIS
    Removes a guest from a SharePoint group, from the site's Microsoft 365 group
    or from the whole site. Called by the ProcessGuestRemoval Logic App.
    Authenticates via system-assigned managed identity.

    Authorization: the managed identity can remove anyone from any site, and
    anyone who can add items to Guest Removals controls what an item says. So the
    runbook never takes an item at its word. Before anything is removed it checks
    that
      - EnableGuestRemoval is 'true' in Provisioning Request Settings,
      - the item still says what the Logic App read (site, guest, scope, group),
      - the target is an ordinary site: not a OneDrive, the SharePoint admin
        center, an app catalog, the Bestillingsportalen site itself or a subsite,
      - the person who CREATED the item owns the target site. The creator is the
        item's Author, which SharePoint sets,
      - the user is a guest in Entra ID (userType 'Guest').
    A refused request throws, and nothing is removed.

    Scopes:
      SPGroup    out of one SharePoint group
      M365Group  out of the site's Microsoft 365 group, as member and as owner
      Site       out of the Microsoft 365 group, the sharing links and the site
    Removing something the guest does not have is a success, so a removal can run
    twice.

    Output: the last output line is '##RESULT##' followed by JSON:
      status         Removed when the access was read back and is gone,
                     otherwise PartiallyRemoved
      message        what happened, in Norwegian, for the site owner
      remaining      what is left or could not be checked, in Norwegian
      guestId        the guest's object id in Entra ID
      deleteAccount  true when the Logic App may delete the account
#>
[CmdletBinding()]
Param
(
    [Parameter(Mandatory = $true)][string] $siteUrl,
    # Object id or user principal name.
    [Parameter(Mandatory = $true)][string] $guestUserId,
    [Parameter(Mandatory = $true)][AllowEmptyString()][string] $scope,
    [Parameter(Mandatory = $false)][string] $spGroupName = '',
    # Where the request is. Set by the Logic App from its own deployment
    # parameters and the trigger, never by the requester.
    [Parameter(Mandatory = $true)][string] $requestsSiteUrl,
    [Parameter(Mandatory = $true)][string] $guestRemovalsListId,
    # Not used yet: the guest's other sites.
    [Parameter(Mandatory = $false)][string] $guestRequestsListId = '',
    [Parameter(Mandatory = $true)][string] $requestItemId,
    # Not used yet: the Entra ID group all invited guests are in.
    [Parameter(Mandatory = $false)][string] $guestEntraGroup = '',
    # The Entra ID groups the guest is in, as base64 of
    # { complete: bool, groups: [{ id, displayName, groupTypes }] }. Base64 because
    # Azure Automation turns JSON text into an object. Empty means unknown.
    [Parameter(Mandatory = $false)][string] $guestGroupsBase64 = ''
)

$ErrorActionPreference = 'Stop'

Write-Output "[INIT] RemoveGuestFromSite started: requestItemId='$requestItemId' guestUserId='$guestUserId' siteUrl='$siteUrl' scope='$scope' spGroupName='$spGroupName'"

$guidPattern = '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$'

if ([string]::IsNullOrWhiteSpace($siteUrl)) { throw 'siteUrl parameter is empty' }
if ([string]::IsNullOrWhiteSpace($guestUserId)) { throw 'guestUserId parameter is empty' }
$parsedListId = [Guid]::Empty
if (-not [Guid]::TryParse($guestRemovalsListId, [ref]$parsedListId)) {
    throw "guestRemovalsListId '$guestRemovalsListId' is not a list id (GUID)"
}
if ($requestItemId -notmatch '^\d+$') {
    throw "requestItemId '$requestItemId' is not a list item id"
}
if (@('SPGroup', 'M365Group', 'Site') -notcontains $scope) {
    throw "Unknown scope '$scope'"
}

# Groups SharePoint makes itself, for sharing links and limited access.
function Test-SystemGroup([string] $title) {
    return ($title -like 'SharingLinks.*' -or $title -like 'Limited Access System Group*')
}

if ($scope -eq 'SPGroup') {
    if ([string]::IsNullOrWhiteSpace($spGroupName)) { throw 'spGroupName is required when scope = SPGroup' }
    if (Test-SystemGroup $spGroupName) { throw "spGroupName '$spGroupName' is a group SharePoint manages itself. Remove the guest from the whole site instead." }
}

function ConvertTo-Text($value) {
    if ($null -eq $value) { return '' }
    return [string]$value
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
    throw "Guests cannot be removed from '$siteUrl': OneDrive and the SharePoint admin center are not allowed."
}

$requestsConnection = Connect-PnPOnline -Url $requestsSiteUrl -ManagedIdentity -ReturnConnection

# --- The organisation must have turned the feature on. A setting that is
#     missing, or there twice with different values, is off.
function Test-SettingEnabled([string] $name) {
    $rows = Invoke-PnPSPRestMethod -Connection $requestsConnection -Url "/_api/web/lists/getbytitle('Provisioning Request Settings')/items?`$select=Title,Value&`$filter=Title eq '$name'"
    $values = @($rows.value | ForEach-Object { ConvertTo-Text $_.Value })
    return ($values.Count -gt 0 -and @($values | Where-Object { $_ -ne 'true' }).Count -eq 0)
}
if (-not (Test-SettingEnabled 'EnableGuestRemoval')) {
    throw "Guest removal is not turned on. Set EnableGuestRemoval to 'true' in Provisioning Request Settings."
}

# --- Read the item itself. A value the Logic App passed is only used when the
#     item still says the same.
Write-Output "[AUTH] Reading item $requestItemId in Guest Removals..."
$request = Invoke-PnPSPRestMethod -Connection $requestsConnection -Url "/_api/web/lists(guid'$parsedListId')/items($requestItemId)?`$select=Id,SiteUrl,GuestUserId,RemovalScope,SPGroupName,Author/Name&`$expand=Author"

$fieldChecks = [ordered]@{
    'SiteUrl'      = @($request.SiteUrl, $siteUrl)
    'GuestUserId'  = @($request.GuestUserId, $guestUserId)
    'RemovalScope' = @($request.RemovalScope, $scope)
    'SPGroupName'  = @($request.SPGroupName, $spGroupName)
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
Write-Output "[AUTH] Request created by '$authorLogin'"

$requestsSiteId = (Get-PnPSite -Includes Id -Connection $requestsConnection).Id

# --- Connect to the target site.
Connect-PnPOnline -Url $siteUrl -ManagedIdentity
Write-Output '[INIT] Connected to SharePoint Online'

$site = Get-PnPSite -Includes Id, GroupId, Url
$web = Get-PnPWeb -Includes WebTemplate
$isGroupConnected = $site.GroupId -ne [Guid]::Empty
Write-Output "[INIT] Site context: isGroupConnected=$isGroupConnected, GroupId='$($site.GroupId)', WebTemplate='$($web.WebTemplate)'"

if ($site.Id -eq $requestsSiteId) {
    throw 'Guests cannot be removed from the Bestillingsportalen site itself.'
}
# SPSPERS = OneDrive, TENANTADMIN = the SharePoint admin center,
# APPCATALOG = the tenant app catalog or a site collection app catalog.
if (@('SPSPERS', 'TENANTADMIN', 'APPCATALOG') -contains "$($web.WebTemplate)") {
    throw "Guests cannot be removed from '$siteUrl': OneDrive, the SharePoint admin center and app catalogs are not allowed."
}
# A subsite can have its own owners group, but users and groups belong to the
# whole site collection. The owner of a subsite must not remove guests from all
# of it.
if (-not [string]::Equals($targetUri.AbsoluteUri.TrimEnd('/'), ([System.Uri]"$($site.Url)").AbsoluteUri.TrimEnd('/'), [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "'$siteUrl' is not the address of a site collection. Remove the guest from '$($site.Url)' instead."
}

# --- The creator must own the target site. The functions from here to
#     Get-SiteOwnerReason, and ConvertTo-Text, are the same in AddGuestToSite.ps1:
#     a runbook must be one file. The test STAT-GUEST-10 compares them.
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
    $admins = Invoke-PnPSPRestMethod -Url '/_api/web/siteusers?$filter=IsSiteAdmin eq true&$select=LoginName'
    foreach ($admin in @($admins.value)) {
        if (Test-PrincipalIsAuthor "$($admin.LoginName)") { return "site collection admin ('$($admin.LoginName)')" }
    }
    # A site without an owners group answers with an error. Then nobody is an
    # owner through it.
    try {
        $ownerGroup = Invoke-PnPSPRestMethod -Url '/_api/web/associatedownergroup?$select=Id'
    }
    catch {
        return $null
    }
    if (-not $ownerGroup.Id) { return $null }
    $ownerGroupUsers = Invoke-PnPSPRestMethod -Url '/_api/web/associatedownergroup/users?$select=LoginName'
    foreach ($principal in @($ownerGroupUsers.value)) {
        if (Test-PrincipalIsAuthor "$($principal.LoginName)") { return "in the owners group ('$($principal.LoginName)')" }
    }
    return $null
}

Write-Output '[AUTH] Checking that the creator owns the site...'
$ownerReason = Get-SiteOwnerReason $site.GroupId
if (-not $ownerReason) {
    throw "Only owners of the site can remove guests from it. '$authorLogin', who created request item $requestItemId, is not an owner of '$siteUrl'."
}
Write-Output "[AUTH] The creator owns the site: $ownerReason"

# --- Only guests are ever removed. A user that is gone from Entra ID cannot be
#     checked, so that is an error too.
try {
    $guest = Invoke-PnPGraphMethod -Url "v1.0/users/$([System.Uri]::EscapeDataString($guestUserId))?`$select=id,userType,mail,userPrincipalName"
}
catch {
    throw "The user '$guestUserId' was not found in Entra ID, so the runbook cannot check that it is a guest: $($_.Exception.Message)"
}
if ("$($guest.userType)" -ne 'Guest') {
    throw "'$guestUserId' is not a guest (userType '$($guest.userType)'). Only guests can be removed."
}
$guestId = "$($guest.id)"
$guestUpn = "$($guest.userPrincipalName)"
if ($guestId -notmatch $guidPattern -or [string]::IsNullOrWhiteSpace($guestUpn)) {
    throw "Entra ID gave no object id or user principal name for '$guestUserId'."
}

if ($scope -eq 'M365Group' -and -not $isGroupConnected) {
    throw "The site '$siteUrl' is not connected to a Microsoft 365 group."
}

# =====================================================================
# READING ACCESS
# =====================================================================

# All rows of a SharePoint collection. A guest on a page nobody read would look
# like a guest without access.
function Get-AllRows([string] $url) {
    while ($url) {
        $page = Invoke-PnPSPRestMethod -Url $url
        $page.value
        $url = $page.'odata.nextLink'
    }
}

function Get-SiteUsers {
    return @(Get-AllRows '/_api/web/siteusers?$select=Id,LoginName,Email&$top=5000')
}

# The guest's row among the site's users, or $null. A claims login name ends
# with the UPN ('i:0#.f|membership|upn').
function Find-GuestSiteUser($siteUsers) {
    return ($siteUsers | Where-Object { "$($_.LoginName)".Split('|')[-1] -eq $guestUpn } | Select-Object -First 1)
}

# Is there another guest user on the site with the guest's e-mail address? It can be
# the same person under an older login name. An e-mail address is no proof of
# identity, so such a user is reported and never removed.
function Test-SameEmailGuestUser($siteUsers) {
    $mail = "$($guest.mail)"
    if ([string]::IsNullOrWhiteSpace($mail)) { return $false }
    # '#ext#' is a guest in Entra ID, 'urn:spo:guest' one who signs in with a code.
    return (@($siteUsers | Where-Object { "$($_.Email)" -eq $mail -and "$($_.LoginName)" -match '#ext#|urn(:|%3a)spo(:|%3a)guest' }).Count -gt 0)
}

function Get-GuestSpGroups($guestSiteUser) {
    if (-not $guestSiteUser) { return }
    Get-AllRows "/_api/web/getuserbyid($([int]$guestSiteUser.Id))/groups?`$select=Id,Title"
}

# $role is 'members' or 'owners'.
function Test-GuestInM365Group([string] $role) {
    $groupId = "$($site.GroupId)"
    if ($role -eq 'owners') {
        # A group has at most 100 owners, so one page is enough.
        $owners = Invoke-PnPGraphMethod -Url "v1.0/groups/$groupId/owners?`$select=id&`$top=999"
        return (@($owners.value | ForEach-Object { "$($_.id)" }) -contains $guestId)
    }
    $result = Invoke-PnPGraphMethod -Url "v1.0/users/$guestId/checkMemberGroups" -Method Post -Content @{ groupIds = @($groupId) }
    return (@($result.value) -contains $groupId)
}

# The groups from the Logic App, without the site's own Microsoft 365 group.
# Complete is false when the list is missing, unreadable or cut off. Then other
# access cannot be ruled out.
function Get-OtherEntraGroups {
    $result = @{ Complete = $false; Groups = @() }
    if ([string]::IsNullOrWhiteSpace($guestGroupsBase64)) { return $result }
    try {
        $list = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($guestGroupsBase64)) | ConvertFrom-Json
    }
    catch {
        return $result
    }
    $groups = @($list.groups | Where-Object { $_ })
    # The id is searched for in login names, so anything but a GUID could match
    # the wrong group.
    $valid = @($groups | Where-Object { "$($_.id)" -match $guidPattern })
    $result.Complete = $list.complete -is [bool] -and $list.complete -and $null -ne $list.groups -and $valid.Count -eq $groups.Count
    $result.Groups = @($valid | Where-Object { "$($_.id)" -ne "$($site.GroupId)" })
    return $result
}

# =====================================================================
# REMOVAL
# =====================================================================

# What is left or could not be checked. Anything here makes the result
# PartiallyRemoved.
$remaining = [System.Collections.Generic.List[string]]::new()

# One step of the removal. The other steps go on when it fails.
function Invoke-RemovalStep([string] $failureText, [scriptblock] $step) {
    try {
        & $step
    }
    catch {
        Write-Output "[REMOVE] Failed: $($_.Exception.Message)"
        $remaining.Add("${failureText}: $($_.Exception.Message)")
    }
}

function Remove-GuestFromM365Group([string] $role) {
    # Try without asking first: Graph can leave out a new membership, or one in a
    # group with hidden members. Only Graph's "the reference does not exist" means
    # the guest is not there. After any other error the membership can still be
    # there, whatever a lookup says.
    try {
        # Keep /$ref: without it Graph deletes the user account, not the membership.
        Invoke-PnPGraphMethod -Url "v1.0/groups/$($site.GroupId)/$role/$guestId/`$ref" -Method Delete | Out-Null
    }
    catch {
        if ("$_" -notmatch 'Request_ResourceNotFound|does not exist or one of its queried reference-property objects|\b404\b') { throw }
        Write-Output "[REMOVE] The guest is not among the $role of Microsoft 365 group $($site.GroupId): $($_.Exception.Message)"
        return
    }
    Write-Output "[REMOVE] Removed the guest from the $role of Microsoft 365 group $($site.GroupId)"
}

$guestUser = Find-GuestSiteUser (Get-SiteUsers)
Write-Output "[REMOVE] Guest '$guestId', on the site: $([bool]$guestUser)"

if ($scope -eq 'SPGroup') {
    # A wrong name must not be logged as a removal.
    $targetGroup = Get-AllRows '/_api/web/sitegroups?$select=Id,Title&$top=5000' | Where-Object { $_.Title -eq $spGroupName } | Select-Object -First 1
    if (-not $targetGroup) {
        throw "The site has no SharePoint group with the name in spGroupName: '$spGroupName'."
    }
    if (@(Get-GuestSpGroups $guestUser | ForEach-Object { [int]$_.Id }) -contains [int]$targetGroup.Id) {
        Remove-PnPGroupMember -LoginName $guestUser.LoginName -Group ([int]$targetGroup.Id)
        Write-Output "[REMOVE] Removed the guest from '$($targetGroup.Title)'"
        $message = "Gjesten er fjernet fra gruppen «$($targetGroup.Title)»."
    }
    else {
        Write-Output "[REMOVE] The guest is not in '$($targetGroup.Title)'"
        $message = "Gjesten er ikke i gruppen «$($targetGroup.Title)»."
    }
}

if ($isGroupConnected -and @('M365Group', 'Site') -contains $scope) {
    $message = 'Gjesten er ikke lenger i områdets Microsoft 365-gruppe.'
    Invoke-RemovalStep 'Gjesten kunne ikke fjernes som medlem av Microsoft 365-gruppen' { Remove-GuestFromM365Group 'members' }
    Invoke-RemovalStep 'Gjesten kunne ikke fjernes som eier av Microsoft 365-gruppen' { Remove-GuestFromM365Group 'owners' }
}

if ($scope -eq 'Site') {
    $message = 'Gjesten er fjernet fra området.'
    if ($guestUser) {
        # The sharing-link groups first: they are found through the site user.
        $linkGroups = @()
        try {
            $linkGroups = @(Get-GuestSpGroups $guestUser | Where-Object { $_.Title -like 'SharingLinks.*' })
        }
        catch {
            Write-Output "[REMOVE] Failed: $($_.Exception.Message)"
            $remaining.Add("Delingslenkene til gjesten kunne ikke leses: $($_.Exception.Message)")
        }
        foreach ($linkGroup in $linkGroups) {
            Invoke-RemovalStep 'Gjesten kunne ikke fjernes fra en delingslenke' {
                Remove-PnPGroupMember -LoginName $guestUser.LoginName -Group ([int]$linkGroup.Id)
                Write-Output "[REMOVE] Removed the guest from '$($linkGroup.Title)'"
            }
        }
        # Takes the guest out of every SharePoint group and removes direct permissions.
        Invoke-RemovalStep 'Gjesten kunne ikke fjernes fra brukerlisten på området' {
            Remove-PnPUser -Identity $guestUser.LoginName -Force
            Write-Output '[REMOVE] Removed the guest from the site'
        }
    }
}

# =====================================================================
# READ BACK
# =====================================================================

# Entra ID can show a removed membership for a short while, so ask a few times
# before calling it a remaining access.
function Test-GuestStillInM365Group([string] $role) {
    for ($attempt = 1; $attempt -le 4; $attempt++) {
        if (-not (Test-GuestInM365Group $role)) { return $false }
        if ($attempt -lt 4) { Start-Sleep -Seconds 5 }
    }
    return $true
}

Write-Output '[CHECK] Reading the access back...'
$notes = [System.Collections.Generic.List[string]]::new()
try {
    $siteUsers = Get-SiteUsers
    $guestUser = Find-GuestSiteUser $siteUsers
    $spGroups = @(Get-GuestSpGroups $guestUser)
    $entraGroups = Get-OtherEntraGroups
    $entraGroupNames = @($entraGroups.Groups | Where-Object {
            $id = "$($_.id)"
            @($siteUsers | Where-Object { "$($_.LoginName)".IndexOf($id, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count -gt 0
        } | ForEach-Object { if ($_.displayName) { "$($_.displayName)" } else { "$($_.id)" } })

    if ($isGroupConnected -and @('M365Group', 'Site') -contains $scope) {
        if (Test-GuestStillInM365Group 'members') { $remaining.Add('Gjesten er fortsatt medlem av områdets Microsoft 365-gruppe.') }
        if (Test-GuestStillInM365Group 'owners') { $remaining.Add('Gjesten er fortsatt eier av områdets Microsoft 365-gruppe.') }
    }

    if ($scope -ne 'M365Group' -and -not $guestUser -and (Test-SameEmailGuestUser $siteUsers)) {
        $remaining.Add('En gjestebruker på området har samme e-postadresse, men et annet brukernavn. Den er ikke fjernet. En administrator må kontrollere den.')
    }

    if ($scope -eq 'Site') {
        if ($guestUser) { $remaining.Add('Gjesten står fortsatt i brukerlisten på området.') }
        foreach ($name in $entraGroupNames) {
            $remaining.Add("Gjesten har fortsatt tilgang via gruppen «$name». En administrator må rydde i den gruppen.")
        }
    }
    else {
        if ($scope -eq 'SPGroup' -and @($spGroups | ForEach-Object { [int]$_.Id }) -contains [int]$targetGroup.Id) {
            $remaining.Add("Gjesten er fortsatt i gruppen «$($targetGroup.Title)».")
        }
        # The guest keeps other access with these scopes. Say what it is.
        $stillIn = @($spGroups | Where-Object { -not (Test-SystemGroup $_.Title) -and -not ($scope -eq 'SPGroup' -and [int]$_.Id -eq [int]$targetGroup.Id) } | ForEach-Object { "«$($_.Title)»" })
        if ($scope -eq 'SPGroup' -and $isGroupConnected -and ((Test-GuestInM365Group 'members') -or (Test-GuestInM365Group 'owners'))) {
            $stillIn += 'områdets Microsoft 365-gruppe'
        }
        $stillIn += @($entraGroupNames | ForEach-Object { "«$_»" })
        if ($stillIn.Count -gt 0) { $notes.Add("Gjesten har fortsatt tilgang via: $($stillIn -join ', ').") }
        if (@($spGroups | Where-Object { $_.Title -like 'SharingLinks.*' }).Count -gt 0) { $notes.Add('Gjesten har fortsatt tilgang til filer eller mapper via delingslenker.') }
    }
    if (-not $entraGroups.Complete) { $notes.Add('Tilgang via andre grupper kunne ikke kontrolleres.') }
}
catch {
    Write-Output "[CHECK] Failed: $($_.Exception.Message)"
    $remaining.Add("Tilgangen kunne ikke leses tilbake etter fjerningen: $($_.Exception.Message)")
}

$status = 'Removed'
if ($remaining.Count -gt 0) {
    $status = 'PartiallyRemoved'
    $message = 'Ikke all tilgangen er fjernet.'
}
Write-Output "[DONE] RemoveGuestFromSite completed: $status"

# Must stay the last output line: the Logic App reads what follows the last
# '##RESULT##' in the job output. Group names come from users, so '#' is escaped
# and no name can start a new result. Non-ASCII is escaped so æøå survive the
# job output stream.
$result = [ordered]@{
    status        = $status
    message       = (@($message) + $notes) -join ' '
    remaining     = @($remaining)
    guestId       = $guestId
    deleteAccount = $false
}
Write-Output ('##RESULT##' + ($result | ConvertTo-Json -Depth 5 -Compress -EscapeHandling EscapeNonAscii).Replace('#', '\u0023'))
