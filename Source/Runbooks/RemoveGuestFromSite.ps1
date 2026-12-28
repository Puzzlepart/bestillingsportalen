<#
.SYNOPSIS
    Removes a guest from a SharePoint group, from the site's Microsoft 365 group
    or from the whole site. Called by the ProcessGuestRemoval Logic App.
    Authenticates via system-assigned managed identity.

    Authorization: the managed identity can remove anyone from any site, and
    anyone who can add items to Guest Removals controls what an item says. So the
    runbook never takes an item at its word. Before anything is removed it checks
    that
      - EnableGuestRemoval is 'true' in Provisioning Request Settings, and for
        Account also EnableGuestAccountDeletion,
      - the item still says what the Logic App read (site, guest, scope, group),
      - the target is an ordinary site: not a OneDrive, the SharePoint admin
        center, an app catalog, the Bestillingsportalen site itself or a subsite,
      - the person who CREATED the item owns the target site. The creator is the
        item's Author, which SharePoint sets,
      - the user is a guest in Entra ID (userType 'Guest'),
      - the item's Title is an address of that guest. The Title is what the owner
        saw. Without this check a forged item could show one guest and make the
        owner remove another.
    A refused request throws, and nothing is removed.

    A guest who is gone from Entra ID cannot be checked, so nothing is removed. The
    answer is Removed when the site does not know the guest either.

    Scopes:
      SPGroup    out of one SharePoint group
      M365Group  out of the site's Microsoft 365 group, as member and as owner
      Site       out of the Microsoft 365 group, the sharing links and the site,
                 and out of the shared guest group (guestEntraGroup) when the guest
                 has no other known access
      Account    as Site, on every known site and in every group, and then the
                 account can be deleted. Every check is done before the first
                 removal. If one does not pass, this is the same as Site.
    The runbook never deletes the account. It answers deleteAccount, and the Logic
    App deletes. Every doubt keeps the shared guest group and the account.

    Removing something the guest does not have is a success, so a removal can run
    twice.

    Output: the last output line is '##RESULT##' followed by JSON:
      status         Removed when the access was read back and is gone,
                     otherwise PartiallyRemoved
      message        what happened, in Norwegian, for the site owner. It starts with
                     the address of the account that was handled. It ends with
                     'Kontakt administrator.' when only an administrator can do
                     the rest. The web part looks for that text
      remaining      what is left or could not be checked, in Norwegian
      guestId        the guest's object id in Entra ID, empty without an account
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
    # Guest Requests shows the guest's other sites, and who made the account.
    [Parameter(Mandatory = $false)][string] $guestRequestsListId = '',
    [Parameter(Mandatory = $true)][string] $requestItemId,
    # The Entra ID group all invited guests are in: object id or display name.
    [Parameter(Mandatory = $false)][string] $guestEntraGroup = '',
    # The Entra ID groups the guest is in, as base64 of
    # { complete: bool, groups: [{ id, displayName, groupTypes }] }, with groups the
    # guest is in through another group (transitiveMemberOf). Base64 because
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
if (@('SPGroup', 'M365Group', 'Site', 'Account') -notcontains $scope) {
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

# For names, logins and addresses. '-eq' follows the rules of a language and
# ignores invisible characters, so two different names can be equal.
function Test-SameText([string] $a, [string] $b) {
    return [string]::Equals($a, $b, [System.StringComparison]::OrdinalIgnoreCase)
}

# =====================================================================
# AUTHORIZATION
# =====================================================================

# --- The target must be an https SharePoint URL outside OneDrive and the
#     admin center. Checked on the URL before connecting; the web template is
#     checked again after connecting.
$blockedHostPattern = '-(my|admin)\.sharepoint\.'
$targetUri = $null
if (-not [System.Uri]::TryCreate($siteUrl, [System.UriKind]::Absolute, [ref]$targetUri) -or $targetUri.Scheme -ne 'https') {
    throw "siteUrl '$siteUrl' is not an https URL"
}
if ($targetUri.Host -match $blockedHostPattern) {
    throw "Guests cannot be removed from '$siteUrl': OneDrive and the SharePoint admin center are not allowed."
}

$requestsConnection = Connect-PnPOnline -Url $requestsSiteUrl -ManagedIdentity -ReturnConnection

# --- The organisation must have turned the feature on. A setting that is
#     missing, or there twice with different values, is off.
function Test-SettingEnabled([string] $name) {
    $rows = Read-SharePoint -Connection $requestsConnection -Url "/_api/web/lists/getbytitle('Provisioning Request Settings')/items?`$select=Title,Value&`$filter=Title eq '$name'"
    $values = @($rows.value | ForEach-Object { ConvertTo-Text $_.Value })
    return ($values.Count -gt 0 -and @($values | Where-Object { $_ -ne 'true' }).Count -eq 0)
}
if (-not (Test-SettingEnabled 'EnableGuestRemoval')) {
    throw "Guest removal is not turned on. Set EnableGuestRemoval to 'true' in Provisioning Request Settings."
}
if ($scope -eq 'Account' -and -not (Test-SettingEnabled 'EnableGuestAccountDeletion')) {
    throw "Guest account deletion is not turned on. Set EnableGuestAccountDeletion to 'true' in Provisioning Request Settings."
}

# --- Read the item itself. A value the Logic App passed is only used when the
#     item still says the same.
Write-Output "[AUTH] Reading item $requestItemId in Guest Removals..."
$request = Read-SharePoint -Connection $requestsConnection -Url "/_api/web/lists(guid'$parsedListId')/items($requestItemId)?`$select=Id,Title,SiteUrl,GuestUserId,RemovalScope,SPGroupName,Author/Name&`$expand=Author"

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

$requestsSite = Get-PnPSite -Includes Id, GroupId -Connection $requestsConnection
$requestsSiteId = $requestsSite.Id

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
$blockedTemplates = @('SPSPERS', 'TENANTADMIN', 'APPCATALOG')
if ($blockedTemplates -contains "$($web.WebTemplate)") {
    throw "Guests cannot be removed from '$siteUrl': OneDrive, the SharePoint admin center and app catalogs are not allowed."
}
# A subsite can have its own owners group, but users and groups belong to the
# whole site collection. The owner of a subsite must not remove guests from all
# of it.
if (-not (Test-SameText $targetUri.AbsoluteUri.TrimEnd('/') ([System.Uri]"$($site.Url)").AbsoluteUri.TrimEnd('/'))) {
    throw "'$siteUrl' is not the address of a site collection. Remove the guest from '$($site.Url)' instead."
}

# --- The creator must own the target site. The functions from here to
#     Get-SiteOwnerReason, ConvertTo-Text and Read-SharePoint are the same in AddGuestToSite.ps1:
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
    throw "Only owners of the site can remove guests from it. '$authorLogin', who created request item $requestItemId, is not an owner of '$siteUrl'."
}
Write-Output "[AUTH] The creator owns the site: $ownerReason"

# All rows of a SharePoint collection. A guest on a page nobody read would look
# like a guest without access. Without $connection it reads the active site.
function Get-AllRows([string] $url, $connection) {
    $on = if ($connection) { @{ Connection = $connection } } else { @{} }
    while ($url) {
        $page = Read-SharePoint -Url $url @on
        $page.value
        $url = $page.'odata.nextLink'
    }
}

function Get-SiteUsers {
    return @(Get-AllRows '/_api/web/siteusers?$select=Id,LoginName,Email,IsSiteAdmin&$top=5000')
}

# A guest user of a site: '#ext#' is a guest in Entra ID, 'urn:spo:guest' one who
# signs in with a code.
function Test-GuestSiteUser($siteUser) {
    return ("$($siteUser.LoginName)" -match '#ext#|urn(:|%3a)spo(:|%3a)guest')
}

# The address a guest's UPN was made from: 'name_domain#EXT#@tenant' is
# 'name@domain'. A domain has no '_', so the last one is where '@' was.
function Get-AddressFromUpn([string] $upn) {
    $end = $upn.IndexOf('#EXT#', [System.StringComparison]::OrdinalIgnoreCase)
    if ($end -lt 1) { return '' }
    $name = $upn.Substring(0, $end)
    $at = $name.LastIndexOf('_')
    if ($at -lt 1 -or $at -eq $name.Length - 1) { return '' }
    return "$($name.Substring(0, $at))@$($name.Substring($at + 1))"
}

function Test-InTexts([string] $text, $texts) {
    foreach ($candidate in $texts) { if (Test-SameText $text $candidate) { return $true } }
    return $false
}

# Must stay the last output line: the Logic App reads what follows the last
# '##RESULT##' in the job output. Group names come from users, so '#' is escaped
# and no name can start a new result. Non-ASCII is escaped so æøå survive the
# job output stream.
function Write-RemovalResult([string] $status, [string] $message, $remaining, [string] $guestId, [bool] $deleteAccount) {
    Write-Output "[DONE] RemoveGuestFromSite completed: $status"
    $result = [ordered]@{
        status        = $status
        message       = $message
        remaining     = @($remaining)
        guestId       = $guestId
        deleteAccount = $deleteAccount
    }
    Write-Output ('##RESULT##' + ($result | ConvertTo-Json -Depth 5 -Compress -EscapeHandling EscapeNonAscii).Replace('#', '\u0023'))
}

$itemTitle = (ConvertTo-Text $request.Title).Trim()

# Only Graph's own answer that the user does not exist. The error can repeat the id
# or the address of the call, which the requester wrote, so that is taken out first.
# An answer nobody recognises is an error, and then nothing is claimed.
function Test-UserNotFound([string] $errorText) {
    foreach ($written in $guestUserId, [System.Uri]::EscapeDataString($guestUserId)) { $errorText = $errorText.Replace($written, '') }
    return ($errorText -match 'Request_ResourceNotFound|does not exist or one of its queried reference-property objects|status code(?: does not indicate success)?:? \(?(404|NotFound)\b')
}

# Does an account have this address or UPN, or a guest UPN made from the address? The
# last one finds a guest who was invited with an alias.
function Test-AccountWithAddress([string] $address) {
    $text = $address.Replace("'", "''")
    $filter = "mail eq '$text' or userPrincipalName eq '$text'"
    if ($address -notmatch '#EXT#') { $filter += " or startswith(userPrincipalName,'$($text.Replace('@', '_'))#EXT#')" }
    return (@((Invoke-PnPGraphMethod -Url "v1.0/users?`$filter=$([System.Uri]::EscapeDataString($filter))&`$select=id").value).Count -gt 0)
}

# The guest has no account any more, for example because it was deleted the first
# time this request ran. Nobody can check who a user left on the site is, so nothing
# is removed.
function Write-AccountGoneResult {
    # GuestUserId can be an object id, which the site does not know
    $isUpn = $guestUserId.Contains('@')
    $addresses = @($itemTitle, $(if ($isUpn) { Get-AddressFromUpn $guestUserId })) | Where-Object { "$_".Contains('@') }
    $left = @(Get-SiteUsers | Where-Object {
            $upn = "$($_.LoginName)".Split('|')[-1]
            (Test-SameText $upn $guestUserId) -or (Test-SameText $upn $itemTitle) -or
            ((Test-GuestSiteUser $_) -and ((Test-InTexts (Get-AddressFromUpn $upn) $addresses) -or (Test-InTexts "$($_.Email)" $addresses)))
        })
    $message = 'Kontoen finnes ikke lenger i Entra ID.'
    # Anyone who can add an item can write an id nobody has and the address of another
    # guest. 'Removed' would then hide that guest's other sites from the owners.
    $living = @($addresses | Where-Object { Test-AccountWithAddress $_ })
    if ($living.Count -gt 0) {
        Write-RemovalResult 'PartiallyRemoved' "$message Kontakt administrator." @('En annen konto i Entra ID har samme adresse, og den er ikke fjernet.') '' $false
    }
    elseif ($left.Count -gt 0) {
        Write-RemovalResult 'PartiallyRemoved' "$message Kontakt administrator." @('Gjesten står fortsatt i brukerlisten på området.') '' $false
    }
    elseif (-not $isUpn -and -not $addresses) {
        Write-RemovalResult 'PartiallyRemoved' "$message Kontakt administrator." @('Brukerlisten på området kunne ikke kontrolleres, fordi adressen til gjesten mangler.') '' $false
    }
    else {
        Write-RemovalResult 'Removed' $message @() '' $false
    }
}

# --- Only guests are ever removed.
try {
    $guest = Invoke-PnPGraphMethod -Url "v1.0/users/$([System.Uri]::EscapeDataString($guestUserId))?`$select=id,userType,mail,otherMails,userPrincipalName,createdDateTime"
}
catch {
    if (-not (Test-UserNotFound "$_ $($_.Exception.Message)")) {
        throw "The user '$guestUserId' could not be looked up in Entra ID, so the runbook cannot check that it is a guest: $($_.Exception.Message)"
    }
    Write-Output "[CHECK] The user '$guestUserId' is gone from Entra ID. Nothing is removed."
    Write-AccountGoneResult
    return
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

# The addresses that identify the guest, and the one to show the owner.
$guestAddresses = @(@($guest.mail) + @($guest.otherMails) + @($guestUpn, (Get-AddressFromUpn $guestUpn)) | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
$guestAddress = @("$($guest.mail)".Trim(), (Get-AddressFromUpn $guestUpn), $guestUpn) | Where-Object { $_ } | Select-Object -First 1

# A claims login name ends with the UPN ('i:0#.f|membership|upn').
function Test-GuestLogin($siteUser) {
    return (Test-SameText "$($siteUser.LoginName)".Split('|')[-1] $guestUpn)
}

# Other guest users with the guest's e-mail address. It can be the same person
# under an older login name. An e-mail address is no proof of identity, so such a
# user is reported and never removed.
function Find-SameEmailGuestUsers($siteUsers) {
    $mail = "$($guest.mail)"
    if ([string]::IsNullOrWhiteSpace($mail)) { return }
    $siteUsers | Where-Object {
        (Test-SameText "$($_.Email)" $mail) -and (Test-GuestSiteUser $_) -and -not (Test-GuestLogin $_)
    }
}

# SharePoint or PnP says the user is not on the site. Another removal of the same guest
# can have been first. The code is the same in every language, the text is not.
function Test-SiteUserGone([string] $errorText) {
    return ($errorText -match '-2130575276|Unable to find user|User cannot be found')
}

function Get-GuestSpGroups($guestSiteUser) {
    if (-not $guestSiteUser) { return }
    try {
        Get-AllRows "/_api/web/getuserbyid($([int]$guestSiteUser.Id))/groups?`$select=Id,Title"
    }
    catch {
        # A user who is gone is in no groups
        if (-not (Test-SiteUserGone "$($_.Exception.Message)")) { throw }
    }
}

# The kinds of the roles a user has directly on the active site.
function Get-DirectRoleKinds($siteUser) {
    if (-not $siteUser) { return }
    Get-AllRows '/_api/web/roleassignments?$select=PrincipalId,RoleDefinitionBindings/RoleTypeKind&$expand=RoleDefinitionBindings&$top=5000' |
        Where-Object { [int]$_.PrincipalId -eq [int]$siteUser.Id } | ForEach-Object { $_.RoleDefinitionBindings } | ForEach-Object { [int]$_.RoleTypeKind }
}

# What to say when the active site is shared with everyone, guests included. SharePoint can
# list 'Everyone' as a user of a site it has no access to, so being listed is not enough.
# 'Everyone except external users' (spo-grid-all-users) is another claim.
function Get-EveryoneNote($siteUsers) {
    $everyone = $siteUsers | Where-Object { Test-SameText "$($_.LoginName)" 'c:0(.s|true' } | Select-Object -First 1
    if (-not $everyone) { return }
    try {
        $roleKinds = @(Get-DirectRoleKinds $everyone)
        $groups = @(Get-GuestSpGroups $everyone)
    }
    catch {
        Write-Warning "The access of everyone could not be read: $($_.Exception.Message)"
        return 'Det kunne ikke kontrolleres om området er delt med alle.'
    }
    if ($everyone.IsSiteAdmin -or @($roleKinds | Where-Object { $_ -notin 1, 9 }).Count -gt 0 -or @($groups | Where-Object { -not (Test-SystemGroup $_.Title) }).Count -gt 0) {
        return 'Området er delt med alle. Gjesten kan fortsatt ha tilgang.'
    }
    # Limited access: something below the site is shared
    if ($roleKinds.Count -gt 0 -or $groups.Count -gt 0) {
        return 'Filer eller mapper på området er delt med alle. Gjesten kan fortsatt ha tilgang til dem.'
    }
}

# What the guest has on the active site, Entra ID groups not included.
function Get-GuestSiteAccess {
    $siteUsers = Get-SiteUsers
    $user = $siteUsers | Where-Object { Test-GuestLogin $_ } | Select-Object -First 1
    $roleKinds = @(Get-DirectRoleKinds $user)
    # Guest (1) and RestrictedGuest (9) are limited access: SharePoint gives them on
    # the site when a file or folder below it is shared directly.
    return @{
        SiteUsers     = $siteUsers
        User          = $user
        SpGroups      = @(Get-GuestSpGroups $user)
        DirectAccess  = [bool]$user.IsSiteAdmin -or @($roleKinds | Where-Object { $_ -notin 1, 9 }).Count -gt 0
        LimitedAccess = @($roleKinds | Where-Object { $_ -in 1, 9 }).Count -gt 0
        SameEmail     = @(Find-SameEmailGuestUsers $siteUsers)
    }
}

# $role is 'members' or 'owners' of a Microsoft 365 group or, for 'members', of any
# Entra ID group.
function Test-GuestInEntraGroup([string] $groupId, [string] $role) {
    if ($role -eq 'owners') {
        # A group has at most 100 owners, so one page is enough.
        $owners = Invoke-PnPGraphMethod -Url "v1.0/groups/$groupId/owners?`$select=id&`$top=999"
        return (@($owners.value | ForEach-Object { "$($_.id)" }) -contains $guestId)
    }
    $result = Invoke-PnPGraphMethod -Url "v1.0/users/$guestId/checkMemberGroups" -Method Post -Content @{ groupIds = @($groupId) }
    return (@($result.value) -contains $groupId)
}

# The groups from the Logic App. Complete is false when the list is missing,
# unreadable or cut off. Then other access cannot be ruled out.
function Get-GuestEntraGroups {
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
    $result.Groups = $valid
    return $result
}

# The guest's groups except the site's own Microsoft 365 group and the shared
# guest group.
function Get-OtherGuestGroups {
    return @($entraGroups.Groups | Where-Object { "$($_.id)" -ne "$($site.GroupId)" -and "$($_.id)" -ne $sharedGroup.Id })
}

function Test-M365Group($group) {
    return (@($group.groupTypes) -contains 'Unified')
}

# Those of $groups that are among the users of a site, and so may have access.
function Select-GroupsOnSite($groups, $siteUsers) {
    # An empty list arrives here as $null, and an empty id is in every login name.
    $groups | Where-Object { $_ } | Where-Object {
        $id = "$($_.id)"
        @($siteUsers | Where-Object { "$($_.LoginName)".IndexOf($id, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count -gt 0
    }
}

function Get-GroupName($group) {
    if ($group.displayName) { return "$($group.displayName)" }
    return "$($group.id)"
}

# =====================================================================
# THE GUEST'S OTHER ACCESS
# Nothing is removed here. These functions write no log lines: they would become
# part of the return value.
# =====================================================================

# The shared guest group, looked up as in AddGuestToSite.ps1. An error does not stop
# the removal from the site, so it is returned.
function Get-SharedGuestGroup {
    $result = @{ Configured = -not [string]::IsNullOrWhiteSpace($guestEntraGroup); Id = ''; Error = ''; Text = 'den felles gjestegruppen' }
    if (-not $result.Configured) { return $result }
    if ($guestEntraGroup -match $guidPattern) {
        $result.Id = $guestEntraGroup
        $name = $entraGroups.Groups | Where-Object { "$($_.id)" -eq $guestEntraGroup } | ForEach-Object { $_.displayName } | Select-Object -First 1
        if ($name) { $result.Text = "gruppen «$name»" }
        return $result
    }
    $result.Text = "gruppen «$guestEntraGroup»"
    try {
        $encodedFilter = [System.Uri]::EscapeDataString("displayName eq '$($guestEntraGroup.Replace("'", "''"))'")
        $candidates = @((Invoke-PnPGraphMethod -Url "v1.0/groups?`$filter=$encodedFilter&`$select=id,displayName").value)
        # Display names are not unique in Entra ID.
        if ($candidates.Count -ne 1) { throw "$($candidates.Count) Entra ID groups have the name in guestEntraGroup. Exactly one must have it." }
        $result.Id = "$($candidates[0].id)"
    }
    catch {
        $result.Error = $_.Exception.Message
    }
    return $result
}

# Whether somebody else than the creator wrote a Guest Requests row last. On a genuine
# row the Logic App did. The requester can edit their own rows.
function Test-WrittenByOther($row) {
    return ($row.AuthorId -and $row.EditorId -and [int]$row.EditorId -ne [int]$row.AuthorId)
}

# The guest's rows in Guest Requests: Rows are those with status Invited. FailedRows got
# as far as the guest's id before they failed. The guest can have access from them, so
# their sites are checked, but they prove nothing about the account. PendingHere
# and PendingElsewhere say that an invitation is not finished, for this site or
# another one, so the guest can soon get access nobody can see now. Everything is read
# and sorted out here: a filter on a column without an index fails on a large list.
function Get-GuestRequestRows {
    $result = @{ Complete = $false; Rows = @(); FailedRows = @(); PendingHere = $false; PendingElsewhere = $false; Error = '' }
    try {
        $listId = [Guid]::Empty
        if (-not [Guid]::TryParse($guestRequestsListId, [ref]$listId)) { throw "guestRequestsListId '$guestRequestsListId' is not a list id (GUID)" }
        $all = @(Get-AllRows "/_api/web/lists(guid'$listId')/items?`$select=Id,Title,Status,SiteUrl,GuestId,InviteRedeemUrl,AuthorId,EditorId,Created&`$top=5000" $requestsConnection)
        $invited = @($all | Where-Object { "$($_.Status)" -eq 'Invited' })
        $result.Rows = @($invited | Where-Object { "$($_.GuestId)".Trim() -eq $guestId })

        $result.FailedRows = @($all | Where-Object { "$($_.Status)" -eq 'Failed' -and "$($_.GuestId)".Trim() -eq $guestId })

        # A row stays Pending until the Logic App is done with it, and it gets the
        # guest's id on the way. The names the guest was invited with before count too.
        $names = @($guestAddresses) + @($itemTitle) + @($result.Rows | ForEach-Object { "$($_.Title)".Trim() })
        foreach ($row in @($all | Where-Object { "$($_.Status)" -eq 'Pending' })) {
            if ("$($row.GuestId)".Trim() -ne $guestId -and -not (Test-InTexts "$($row.Title)".Trim() $names)) { continue }
            # An invitation takes minutes. After a day it has stopped, and must not keep
            # the account forever.
            if ($row.Created -and ([datetime]$row.Created).ToUniversalTime() -lt [datetime]::UtcNow.AddDays(-1)) { continue }
            if (Test-SameText "$($row.SiteUrl)".Trim().TrimEnd('/') $siteUrl.Trim().TrimEnd('/')) { $result.PendingHere = $true } else { $result.PendingElsewhere = $true }
        }

        $mail = "$($guest.mail)".Trim()
        # Old rows have no GuestId. Without an e-mail address nobody can tell whose
        # they are.
        $withoutId = @($invited | Where-Object { "$($_.GuestId)".Trim() -notmatch $guidPattern })
        if ($withoutId.Count -gt 0 -and -not $mail) { throw 'Some rows have no GuestId, and the guest has no e-mail address to compare with' }
        $result.Rows += @($withoutId | Where-Object { Test-InTexts "$($_.Title)".Trim() $guestAddresses })
        $result.Complete = $true
    }
    catch {
        $result.Error = $_.Exception.Message
    }
    return $result
}

# Does the Title of the item identify the guest account? The Title is what the owner
# saw and said yes to, and anyone who can add an item can write another guest's
# GuestUserId in it. A guest invited with an alias is known by the invitation, but only
# by one the Logic App wrote last.
function Test-TitleIsGuest($requests) {
    if (-not $itemTitle) { return $false }
    if (Test-InTexts $itemTitle $guestAddresses) { return $true }
    $aliases = $requests.Rows | Where-Object { "$($_.GuestId)".Trim() -eq $guestId -and (Test-WrittenByOther $_) } | ForEach-Object { "$($_.Title)".Trim() }
    return (Test-InTexts $itemTitle $aliases)
}

# Did Bestillingsportalen create the account? The redeem URL is empty when the
# guest existed before the request. The requester can edit their own rows, so a row
# counts only when somebody else wrote it last: on a genuine row the Logic App did.
# That alone is not enough. The Logic App now writes the redeem URL again with the
# status, but on older rows the requester could write it in between. An account that
# is older than the request was not made for it, and neither is one from more than a day
# after it. Nobody can edit those two times.
function Test-CreatedByInvitation($rows) {
    if (-not $guest.createdDateTime) { return $false }
    $accountCreated = ([datetime]$guest.createdDateTime).ToUniversalTime()
    foreach ($row in $rows) {
        if ("$($row.GuestId)".Trim() -ne $guestId -or [string]::IsNullOrWhiteSpace("$($row.InviteRedeemUrl)")) { continue }
        if (-not (Test-WrittenByOther $row)) { continue }
        if (-not $row.Created) { continue }
        $requested = ([datetime]$row.Created).ToUniversalTime()
        if ($requested -le $accountCreated -and $accountCreated -le $requested.AddDays(1)) { return $true }
    }
    return $false
}

# Makes a site the active connection. The id must be the one that was checked, so
# nothing is ever removed from another site.
function Connect-CheckedSite([string] $url, $siteId) {
    Connect-PnPOnline -Url $url -ManagedIdentity
    if ((Get-PnPSite -Includes Id).Id -ne $siteId) { throw "Connected to another site than '$url'" }
}

$protectedReason = 'gjesten er registrert på et område som ikke kan behandles her'
$pendingReason = 'en invitasjon til gjesten er under behandling'
$newInvitationReason = 'gjesten har fått en ny invitasjon mens fjerningen pågikk'
$sameEmailReason = 'en annen gjestebruker med samme e-postadresse må kontrolleres'

# The guest's other sites. Complete is false when one of them is unknown, cannot be
# read or is a site the runbook never touches, and when an invitation is not
# finished. HasAccess is what the guest has now, not what the row says. Owned is only
# looked up for scope Account. Reasons are Norwegian and name no site: the owner may
# not know about it.
function Get-OtherGuestSites($requests) {
    $isPending = $requests.PendingHere -or $requests.PendingElsewhere
    $result = @{ Complete = $requests.Complete -and -not $isPending; Sites = @(); Reasons = [System.Collections.Generic.List[string]]::new(); Errors = [System.Collections.Generic.List[string]]::new() }
    $unreadableReason = 'ikke alle andre områder kunne kontrolleres'
    if ($isPending) {
        $result.Reasons.Add($pendingReason)
        $result.Errors.Add('Guest Requests: an invitation of the guest is pending')
    }
    if (-not $requests.Complete) {
        $result.Reasons.Add($unreadableReason)
        $result.Errors.Add("Guest Requests: $($requests.Error)")
        return $result
    }
    $otherGroups = Get-OtherGuestGroups
    $ownGroup = @($entraGroups.Groups | Where-Object { "$($_.id)" -eq "$($site.GroupId)" -and "$($_.id)" -ne $sharedGroup.Id })
    $urls = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $siteIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    [void]$siteIds.Add("$($site.Id)")
    foreach ($row in @($requests.Rows) + @($requests.FailedRows)) { [void]$urls.Add("$($row.SiteUrl)".Trim().TrimEnd('/')) }
    foreach ($url in $urls) {
        if (Test-SameText $url $siteUrl.Trim().TrimEnd('/')) { continue }
        $reason = $unreadableReason
        try {
            $uri = $null
            if (-not [System.Uri]::TryCreate($url, [System.UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -ne 'https') { throw 'not an https URL' }
            if ($uri.Host -match $blockedHostPattern) { $reason = $protectedReason; throw 'OneDrive or the SharePoint admin center' }
            # The address was written by a requester. Do not connect to other hosts.
            if (-not (Test-SameText $uri.Host $targetUri.Host)) { throw 'another host' }

            Connect-PnPOnline -Url $uri.AbsoluteUri -ManagedIdentity
            $other = Get-PnPSite -Includes Id, GroupId, Url
            if ($other.Id -eq $requestsSiteId) { $reason = $protectedReason; throw 'the Bestillingsportalen site' }
            if (-not $siteIds.Add("$($other.Id)")) { continue }
            if ($blockedTemplates -contains "$((Get-PnPWeb -Includes WebTemplate).WebTemplate)") { $reason = $protectedReason; throw 'OneDrive, the SharePoint admin center or an app catalog' }
            if (-not (Test-SameText $uri.AbsoluteUri.TrimEnd('/') ([System.Uri]"$($other.Url)").AbsoluteUri.TrimEnd('/'))) { throw 'not the address of a site collection' }

            $access = Get-GuestSiteAccess
            if ($access.SameEmail.Count -gt 0) { $reason = $sameEmailReason; throw 'another guest user has the same e-mail address' }
            $groupId = "$($other.GroupId)"
            $hasGroup = $other.GroupId -ne [Guid]::Empty
            # Access through the shared guest group is not access of its own.
            $hasAccess = $access.SpGroups.Count -gt 0 -or $access.DirectAccess -or $access.LimitedAccess -or
            @(Select-GroupsOnSite $otherGroups $access.SiteUsers).Count -gt 0 -or
            ($hasGroup -and (Test-GuestInEntraGroup $groupId 'owners')) -or
            ($hasGroup -and $groupId -ne $sharedGroup.Id -and (Test-GuestInEntraGroup $groupId 'members'))
            $result.Sites += @{
                Url       = "$($other.Url)"
                Id        = $other.Id
                GroupId   = $other.GroupId
                Owned     = $scope -eq 'Account' -and [bool](Get-SiteOwnerReason $other.GroupId)
                HasAccess = $hasAccess
                # Access that ends when the guest leaves the group of the site the
                # request is for. Whoever deletes the account must still own this site.
                ViaGroup  = @(Select-GroupsOnSite $ownGroup $access.SiteUsers).Count -gt 0
                OnSite    = [bool]$access.User
            }
        }
        catch {
            $result.Complete = $false
            if (-not $result.Reasons.Contains($reason)) { $result.Reasons.Add($reason) }
            $result.Errors.Add("'$url': $($_.Exception.Message)")
        }
    }
    return $result
}

# Why the account cannot be deleted, in Norwegian, to follow 'fordi'. Nothing means
# that every check passed. No names: the owner may not know about the sites and
# groups that stop it.
function Get-AccountBlockers {
    if (-not $entraGroups.Complete) { 'gruppene til gjesten ikke kunne kontrolleres' }
    if ($sharedGroup.Error) { 'den felles gjestegruppen ikke kunne kontrolleres' }
    if ($before.SameEmail.Count -gt 0 -and -not $otherSites.Reasons.Contains($sameEmailReason)) { $sameEmailReason }
    $otherSites.Reasons
    if (@($otherSites.Sites | Where-Object { ($_.HasAccess -or $_.ViaGroup) -and -not $_.Owned }).Count -gt 0) { 'gjesten har tilgang til et annet område som du ikke eier' }

    $ownedSiteGroups = @($otherSites.Sites | Where-Object { $_.Owned } | ForEach-Object { "$($_.GroupId)" })
    $groups = @(Get-OtherGuestGroups)
    if (@($groups | Where-Object { -not (Test-M365Group $_) }).Count -gt 0) { 'gjesten er med i en annen sikkerhetsgruppe' }
    foreach ($group in @($groups | Where-Object { Test-M365Group $_ })) {
        if ("$($group.id)" -eq "$($requestsSite.GroupId)") { $protectedReason; continue }
        if ($ownedSiteGroups -contains "$($group.id)") { continue }
        try { $owned = Test-AuthorInEntraGroup "$($group.id)" $true } catch { $owned = $false }
        if (-not $owned) { 'gjesten er med i en Microsoft 365-gruppe som du ikke eier' }
    }
    if ($requests.Complete) {
        try { $created = Test-CreatedByInvitation $requests.Rows } catch { $created = $false }
        if (-not $created) { 'det ikke er bekreftet at Bestillingsportalen opprettet kontoen' }
    }
}

# =====================================================================
# REMOVAL
# =====================================================================

# What is left or could not be checked. Anything here makes the result
# PartiallyRemoved. When only an administrator can do something about all of it,
# the message says so.
$remaining = [System.Collections.Generic.List[string]]::new()
$script:retryCanHelp = $false
function Add-Remaining([string] $text, [bool] $administratorOnly = $false) {
    $remaining.Add($text)
    if (-not $administratorOnly) { $script:retryCanHelp = $true }
}

# Errors that come back every time: the managed identity has no access, the group is
# synced from on-premises, or guestEntraGroup is wrong.
function Test-PermanentError([string] $text) {
    return ($text -match 'Authorization_RequestDenied|Insufficient privileges|\b403\b|on-premises|have the name in guestEntraGroup')
}

# One step of the removal. The other steps go on when it fails.
function Invoke-RemovalStep([string] $failureText, [scriptblock] $step) {
    try {
        & $step
    }
    catch {
        Write-Output "[REMOVE] Failed: $($_.Exception.Message)"
        Add-Remaining "${failureText}: $($_.Exception.Message)" (Test-PermanentError $_.Exception.Message)
    }
}

$script:notDirectlyIn = ''   # the last group the guest was not a direct member or owner of
function Remove-GuestFromEntraGroup([string] $groupId, [string] $role) {
    # Try without asking first: Graph can leave out a new membership, or one in a
    # group with hidden members. Only Graph's "the reference does not exist" means
    # the guest is not there. After any other error the membership can still be
    # there, whatever a lookup says.
    try {
        # Keep /$ref: without it Graph deletes the user account, not the membership.
        Invoke-PnPGraphMethod -Url "v1.0/groups/$groupId/$role/$guestId/`$ref" -Method Delete | Out-Null
    }
    catch {
        if ("$_" -notmatch 'Request_ResourceNotFound|does not exist or one of its queried reference-property objects|\b404\b') { throw }
        $script:notDirectlyIn = $groupId
        Write-Output "[REMOVE] The guest is not among the $role of group ${groupId}: $($_.Exception.Message)"
        return
    }
    Write-Output "[REMOVE] Removed the guest from the $role of group $groupId"
}

# $of says whose group it is in the Norwegian texts.
function Remove-GuestFromM365Group([string] $groupId, [string] $of = 'Microsoft 365-gruppen') {
    Invoke-RemovalStep "Gjesten kunne ikke fjernes som medlem av $of" { Remove-GuestFromEntraGroup $groupId 'members' }
    Invoke-RemovalStep "Gjesten kunne ikke fjernes som eier av $of" { Remove-GuestFromEntraGroup $groupId 'owners' }
}

# Takes the guest off the active site: sharing links, SharePoint groups and direct
# permissions.
function Remove-GuestFromActiveSite($guestSiteUser) {
    if (-not $guestSiteUser) { return }
    # The sharing-link groups first: they are found through the site user.
    $linkGroups = @()
    try {
        $linkGroups = @(Get-GuestSpGroups $guestSiteUser | Where-Object { $_.Title -like 'SharingLinks.*' })
    }
    catch {
        Write-Output "[REMOVE] Failed: $($_.Exception.Message)"
        Add-Remaining "Delingslenkene til gjesten kunne ikke leses: $($_.Exception.Message)" (Test-PermanentError $_.Exception.Message)
    }
    foreach ($linkGroup in $linkGroups) {
        Invoke-RemovalStep 'Gjesten kunne ikke fjernes fra en delingslenke' {
            Remove-PnPGroupMember -LoginName $guestSiteUser.LoginName -Group ([int]$linkGroup.Id)
            Write-Output "[REMOVE] Removed the guest from '$($linkGroup.Title)'"
        }
    }
    # Takes the guest out of every SharePoint group and removes direct permissions.
    Invoke-RemovalStep 'Gjesten kunne ikke fjernes fra brukerlisten på området' {
        try {
            Remove-PnPUser -Identity $guestSiteUser.LoginName -Force
            Write-Output '[REMOVE] Removed the guest from the site'
        }
        catch {
            # Not a failure. The user list is read again afterwards, and decides.
            if (-not (Test-SiteUserGone "$($_.Exception.Message)")) { throw }
            Write-Output '[REMOVE] The guest is no longer on the site'
        }
    }
}

# Entra ID can show a removed membership for a short while, so ask a few times
# before calling it a remaining access.
function Test-GuestStillInEntraGroup([string] $groupId, [string] $role) {
    for ($attempt = 1; $attempt -le 4; $attempt++) {
        if (-not (Test-GuestInEntraGroup $groupId $role)) { return $false }
        if ($attempt -lt 4) { Start-Sleep -Seconds 5 }
    }
    return $true
}

function Confirm-GuestOutOfM365Group([string] $groupId, [string] $of) {
    if (Test-GuestStillInEntraGroup $groupId 'members') { Add-Remaining "Gjesten er fortsatt medlem av $of." }
    if (Test-GuestStillInEntraGroup $groupId 'owners') { Add-Remaining "Gjesten er fortsatt eier av $of." }
}

$requests = Get-GuestRequestRows
if (-not (Test-TitleIsGuest $requests)) {
    throw "The title of request item $requestItemId ('$itemTitle') does not match the guest account '$guestUserId'. Nothing was removed. Remove the guest from the web part, or contact an administrator."
}

$entraGroups = Get-GuestEntraGroups
$sharedGroup = Get-SharedGuestGroup
$wholeSite = @('Site', 'Account') -contains $scope
$before = Get-GuestSiteAccess
$guestUser = $before.User
$everyoneNote = if ($wholeSite) { Get-EveryoneNote $before.SiteUsers }
Write-Output "[CHECK] Guest '$guestId', on the site: $([bool]$guestUser)"

# --- Everything that decides about the shared guest group and the account is read
#     before the first removal.
$otherSites = $null
$accountApproved = $false
$accountBlockers = @()
if ($scope -eq 'Account' -or ($scope -eq 'Site' -and $sharedGroup.Configured)) {
    $otherSites = Get-OtherGuestSites $requests
    # Outside any try: without the right site the job must stop here.
    Connect-CheckedSite $siteUrl $site.Id
    foreach ($other in $otherSites.Sites) { Write-Output "[CHECK] Other site '$($other.Url)': hasAccess=$($other.HasAccess), owned=$($other.Owned)" }
    foreach ($text in $otherSites.Errors) { Write-Output "[CHECK] Not checked: $text" }
    if ($scope -eq 'Account') {
        $accountBlockers = @(Get-AccountBlockers | Select-Object -Unique)
        $accountApproved = $accountBlockers.Count -eq 0
        Write-Output "[CHECK] The account can be deleted after the removal: $accountApproved"
    }
}

if ($scope -eq 'SPGroup') {
    # A wrong name must not be logged as a removal.
    $targetGroup = Get-AllRows '/_api/web/sitegroups?$select=Id,Title&$top=5000' | Where-Object { Test-SameText $_.Title $spGroupName } | Select-Object -First 1
    if (-not $targetGroup) {
        throw "The site has no SharePoint group with the name in spGroupName: '$spGroupName'."
    }
    if (Test-SystemGroup $targetGroup.Title) { throw "spGroupName '$($targetGroup.Title)' is a group SharePoint manages itself. Remove the guest from the whole site instead." }
    if (@($before.SpGroups | ForEach-Object { [int]$_.Id }) -contains [int]$targetGroup.Id) {
        Remove-PnPGroupMember -LoginName $guestUser.LoginName -Group ([int]$targetGroup.Id)
        Write-Output "[REMOVE] Removed the guest from '$($targetGroup.Title)'"
        $message = "Gjesten er fjernet fra gruppen «$($targetGroup.Title)»."
    }
    else {
        Write-Output "[REMOVE] The guest is not in '$($targetGroup.Title)'"
        $message = "Gjesten er ikke i gruppen «$($targetGroup.Title)»."
    }
}

if ($isGroupConnected -and ($wholeSite -or $scope -eq 'M365Group')) {
    $message = 'Gjesten er ikke lenger i områdets Microsoft 365-gruppe.'
    Remove-GuestFromM365Group "$($site.GroupId)"
}

if ($wholeSite) {
    $message = if ($accountApproved) { 'Gjesten er fjernet fra alle kjente områder.' } else { 'Gjesten er fjernet fra området.' }
    Remove-GuestFromActiveSite $guestUser
}

# =====================================================================
# READ BACK
# =====================================================================

Write-Output '[CHECK] Reading the access back...'
$notes = [System.Collections.Generic.List[string]]::new()
if ($requests.PendingHere) { $notes.Add('En invitasjon til dette området er under behandling. Gjesten kan få tilgang igjen.') }
if (-not $requests.Complete) { $notes.Add('Invitasjoner til gjesten kunne ikke kontrolleres.') }
if ($everyoneNote) { $notes.Add($everyoneNote) }
try {
    $after = Get-GuestSiteAccess
    $groupsOnSite = @(Select-GroupsOnSite @($entraGroups.Groups | Where-Object { "$($_.id)" -ne "$($site.GroupId)" }) $after.SiteUsers)

    if ($isGroupConnected -and ($wholeSite -or $scope -eq 'M365Group')) {
        Confirm-GuestOutOfM365Group "$($site.GroupId)" 'områdets Microsoft 365-gruppe'
    }

    # For one group an older login matters when it is in that group, or when the
    # guest was not found on the site at all.
    $sameEmailLeft = $wholeSite -and $after.SameEmail.Count -gt 0
    if ($scope -eq 'SPGroup' -and $after.SameEmail.Count -gt 0) {
        $sameEmailLeft = -not $after.User -or @(Find-SameEmailGuestUsers @(Get-AllRows "/_api/web/sitegroups/getbyid($([int]$targetGroup.Id))/users?`$select=Id,LoginName,Email&`$top=5000")).Count -gt 0
    }
    if ($sameEmailLeft) {
        Add-Remaining 'En gjestebruker på området har samme e-postadresse, men et annet brukernavn. Den er ikke fjernet. En administrator må kontrollere den.' $true
    }

    if ($wholeSite) {
        if ($after.User) { Add-Remaining 'Gjesten står fortsatt i brukerlisten på området.' }
        # The shared guest group is decided at the end. With an approved account the
        # guest is taken out of all the other groups below.
        if (-not $accountApproved) {
            foreach ($group in @($groupsOnSite | Where-Object { "$($_.id)" -ne $sharedGroup.Id })) {
                try { $canManage = Test-AuthorInEntraGroup "$($group.id)" $true } catch { $canManage = $false }
                $who = if ($canManage) { 'Du eier gruppen og kan fjerne gjesten der.' } else { 'En administrator må rydde i den gruppen.' }
                Add-Remaining "Gjesten har fortsatt tilgang via gruppen «$(Get-GroupName $group)». $who" (-not $canManage)
            }
        }
    }
    else {
        if ($scope -eq 'SPGroup' -and @($after.SpGroups | ForEach-Object { [int]$_.Id }) -contains [int]$targetGroup.Id) {
            Add-Remaining "Gjesten er fortsatt i gruppen «$($targetGroup.Title)»."
        }
        # The guest keeps other access with these scopes. Say what it is.
        $stillIn = @($after.SpGroups | Where-Object { -not (Test-SystemGroup $_.Title) -and -not ($scope -eq 'SPGroup' -and [int]$_.Id -eq [int]$targetGroup.Id) } | ForEach-Object { "«$($_.Title)»" })
        if ($scope -eq 'SPGroup' -and $isGroupConnected -and ((Test-GuestInEntraGroup "$($site.GroupId)" 'members') -or (Test-GuestInEntraGroup "$($site.GroupId)" 'owners'))) {
            $stillIn += 'områdets Microsoft 365-gruppe'
        }
        $stillIn += @($groupsOnSite | ForEach-Object { "«$(Get-GroupName $_)»" })
        if ($stillIn.Count -gt 0) { $notes.Add("Gjesten har fortsatt tilgang via: $($stillIn -join ', ').") }
        if (@($after.SpGroups | Where-Object { $_.Title -like 'SharingLinks.*' }).Count -gt 0) { $notes.Add('Gjesten har fortsatt tilgang til filer eller mapper via delingslenker.') }
        if ($after.DirectAccess) { $notes.Add('Gjesten har fortsatt direkte tillatelser på området.') }
        elseif ($after.LimitedAccess) { $notes.Add('Gjesten kan fortsatt ha tilgang til filer eller mapper som er delt direkte.') }
    }
    if (-not $entraGroups.Complete) { $notes.Add('Tilgang via andre grupper kunne ikke kontrolleres.') }
}
catch {
    Write-Output "[CHECK] Failed: $($_.Exception.Message)"
    Add-Remaining "Tilgangen kunne ikke leses tilbake etter fjerningen: $($_.Exception.Message)" (Test-PermanentError $_.Exception.Message)
}

# =====================================================================
# OTHER SITES AND GROUPS, only when every check for the account has passed
# =====================================================================

if ($accountApproved) {
    # A site the guest has no access to is left alone when the creator does not own it.
    foreach ($other in @($otherSites.Sites | Where-Object { $_.Owned -and ($_.HasAccess -or $_.OnSite) })) {
        Write-Output "[REMOVE] Other site '$($other.Url)'"
        Invoke-RemovalStep "Fjerningen fra $($other.Url) ble ikke fullført" {
            Connect-CheckedSite $other.Url $other.Id
            $groupId = "$($other.GroupId)"
            # Membership in the shared guest group is kept until everything else is gone.
            $removeGroup = $other.GroupId -ne [Guid]::Empty -and $groupId -ne $sharedGroup.Id
            if ($removeGroup) { Remove-GuestFromM365Group $groupId "Microsoft 365-gruppen til $($other.Url)" }
            Remove-GuestFromActiveSite (Get-GuestSiteAccess).User
            if ($removeGroup) { Confirm-GuestOutOfM365Group $groupId "Microsoft 365-gruppen til $($other.Url)" }
            if ((Get-GuestSiteAccess).User) { Add-Remaining "Gjesten står fortsatt i brukerlisten på $($other.Url)." }
        }
    }
    $siteGroupIds = @($otherSites.Sites | Where-Object { $_.Owned -and ($_.HasAccess -or $_.OnSite) } | ForEach-Object { "$($_.GroupId)" })
    foreach ($group in @(Get-OtherGuestGroups | Where-Object { $siteGroupIds -notcontains "$($_.id)" })) {
        $name = "gruppen «$(Get-GroupName $group)»"
        Remove-GuestFromM365Group "$($group.id)" $name
        Invoke-RemovalStep "Medlemskapet i $name kunne ikke leses tilbake" { Confirm-GuestOutOfM365Group "$($group.id)" $name }
    }
}

# =====================================================================
# THE SHARED GUEST GROUP, last: it is kept as long as the guest may have access
# to something else
# =====================================================================

# The removal takes minutes. An invitation from that time was not among what was checked
# before it, so read the requests again. What is left is the short time until the Logic
# App deletes the account.
$newInvitation = ''
if ($otherSites -and $requests.Complete) {
    $latest = Get-GuestRequestRows
    $known = @(@($requests.Rows) + @($requests.FailedRows) | ForEach-Object { [int]$_.Id })
    if (-not $latest.Complete) { $newInvitation = 'invitasjonene til gjesten ikke kunne kontrolleres på nytt' }
    elseif ($latest.PendingHere -or $latest.PendingElsewhere) { $newInvitation = $pendingReason }
    elseif (@(@($latest.Rows) + @($latest.FailedRows) | Where-Object { $known -notcontains [int]$_.Id }).Count -gt 0) { $newInvitation = $newInvitationReason }
    if ($newInvitation) {
        Write-Output "[CHECK] Guest Requests has changed since the removal started: $newInvitation $($latest.Error)"
        if ($accountApproved) {
            $accountApproved = $false
            $accountBlockers = @($newInvitation)
        }
    }
}

$accessLeft = $remaining.Count -gt 0
if ($wholeSite -and $sharedGroup.Configured -and $sharedGroup.Id -ne "$($site.GroupId)") {
    $keepReason = ''
    if ($accessLeft) { $keepReason = 'ikke all annen tilgang er fjernet' }
    elseif (-not $accountApproved) {
        if (@($otherSites.Sites | Where-Object { $_.HasAccess }).Count -gt 0 -or @(Get-OtherGuestGroups | Where-Object { Test-M365Group $_ }).Count -gt 0) {
            $keepReason = 'gjesten har tilgang til andre områder'
        }
        elseif ($requests.PendingHere -or $requests.PendingElsewhere) { $keepReason = $pendingReason }
        elseif ($newInvitation) { $keepReason = $newInvitation }
        elseif (-not $otherSites.Complete -or -not $entraGroups.Complete) { $keepReason = 'annen tilgang ikke kunne kontrolleres' }
    }
    if ($keepReason) {
        Write-Output "[REMOVE] Keeping the guest in the shared guest group '$guestEntraGroup'"
        $isMember = @($entraGroups.Groups | ForEach-Object { "$($_.id)" }) -contains $sharedGroup.Id
        if ($isMember) { $notes.Add("Gjesten har fortsatt fellestilgang via $($sharedGroup.Text), fordi $keepReason.") }
        elseif (-not $entraGroups.Complete -or $sharedGroup.Error) { $notes.Add("Gjesten kan fortsatt ha fellestilgang via $($sharedGroup.Text), fordi $keepReason.") }
    }
    else {
        Invoke-RemovalStep "Gjesten kunne ikke fjernes fra $($sharedGroup.Text)" {
            if ($sharedGroup.Error) { throw $sharedGroup.Error }
            Remove-GuestFromEntraGroup $sharedGroup.Id 'members'
            if (Test-GuestStillInEntraGroup $sharedGroup.Id 'members') {
                # Not a direct member, and still in it: a retry would do the same again.
                if ($script:notDirectlyIn -eq $sharedGroup.Id) { Add-Remaining "Gjesten er fortsatt i $($sharedGroup.Text) via en annen gruppe. En administrator må rydde i den gruppen." $true }
                else { Add-Remaining "Gjesten er fortsatt i $($sharedGroup.Text)." }
            }
        }
    }
}

# =====================================================================
# RESULT
# =====================================================================

$deleteAccount = $accountApproved -and $remaining.Count -eq 0
if ($remaining.Count -gt 0) { $message = 'Ikke all tilgangen er fjernet.' }
if ($scope -eq 'Account' -and -not $deleteAccount) {
    # After a refused check only an administrator can delete the account. After a
    # failed removal, what failed decides whether a retry can help.
    Add-Remaining 'Kontoen er ikke slettet.' $true
    if ($accountBlockers.Count -gt 0) { $notes.Add("Kontoen er ikke slettet, fordi $($accountBlockers -join ', og fordi ').") }
}
$status = 'Removed'
if ($remaining.Count -gt 0) {
    $status = 'PartiallyRemoved'
    # The web part looks for this text at the end, and then offers no retry.
    if (-not $script:retryCanHelp) { $notes.Add('Kontakt administrator.') }
}
# The address first: the item can have shown the owner another name.
Write-RemovalResult $status ((@("${guestAddress}: $message") + $notes) -join ' ') $remaining $guestId $deleteAccount
