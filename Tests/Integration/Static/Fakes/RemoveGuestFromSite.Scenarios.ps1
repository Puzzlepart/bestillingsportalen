# Scenarios for Source/Runbooks/RemoveGuestFromSite.ps1, dot-sourced by GuestRemovals.Tests.ps1
# with $RunbookPath set. Every PnP command the runbook calls is replaced with a global function
# over an in-memory fake tenant ($global:S), as in AddGuestToSite.Scenarios.ps1. Each scenario
# runs the runbook and checks what it refuses, what it removes and what it reports. The results
# are in $results, one per scenario, with the catalog ID of the test that checks it in Group.
# GuestRemovals.Tests.ps1 removes the fake functions again in AfterAll.

$M365GroupId = '11111111-1111-1111-1111-111111111111'
$SecGroupId = '22222222-2222-2222-2222-222222222222'
$GuestId = '33333333-3333-3333-3333-333333333333'
$MemberId = '44444444-4444-4444-4444-444444444444'
$OtherM365Id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
$SharedGroupId = 'dddddddd-dddd-dddd-dddd-dddddddddddd'
$RemovalsListId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
$RequestsListId = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
$TargetUrl = 'https://contoso.sharepoint.com/sites/B'
$OtherUrl = 'https://contoso.sharepoint.com/sites/C'
$RequestsUrl = 'https://contoso.sharepoint.com/sites/bestillingsportalen'
$OwnerLogin = 'i:0#.f|membership|owner@contoso.com'
$StrangerLogin = 'i:0#.f|membership|stranger@contoso.com'
$GuestUpn = 'guest_fabrikam.com#EXT#@contoso.onmicrosoft.com'
# SharePoint keeps the login name in lower case, Entra ID does not
$GuestLogin = "i:0#.f|membership|$($GuestUpn.ToLowerInvariant())"
$LinkGroup = 'SharingLinks.55555555-5555-5555-5555-555555555555.Flexible.66666666-6666-6666-6666-666666666666'

# A site with an owners group, two ordinary groups and one sharing-link group. The guest (user 30)
# is in none of them. Members holds user ids.
function New-FakeSite([string] $Url, [string] $Id) {
    @{
        Url             = $Url
        SiteId          = [guid]$Id
        GroupId         = [guid]::Empty
        WebTemplate     = 'STS'
        SiteAdmins      = @('i:0#.f|membership|admin@contoso.com')
        OwnerGroupUsers = @($OwnerLogin)
        HasOwnerGroup   = $true
        Users           = [ordered]@{ 10 = $OwnerLogin; 30 = $GuestLogin }
        Emails          = @{ 10 = 'owner@contoso.com'; 30 = 'Guest@fabrikam.com' }
        DirectRoles     = @{}      # user id -> RoleTypeKind of the direct permissions on the site
        AdminIds        = @()      # site users that are site collection admins
        Unreadable      = $false   # every call to the site fails, also after connecting
        Groups          = [ordered]@{
            'B Members'                    = @{ Id = 5; Members = @() }
            'Readers X'                    = @{ Id = 20; Members = @() }
            $LinkGroup                     = @{ Id = 21; Members = @() }
            'Limited Access System Group'  = @{ Id = 22; Members = @() }
        }
    }
}

function New-State {
    $global:S = @{
        Item          = [pscustomobject]@{
            Id = 7; Title = 'guest@fabrikam.com'; GuestName = 'Guest'; Status = 'Pending'
            SiteUrl = $TargetUrl; GuestUserId = $GuestId; RemovalScope = 'Site'; SPGroupName = $null
            AuthorId = 10; Author = [pscustomobject]@{ Name = $OwnerLogin }
        }
        Settings      = @{ EnableGuestRemoval = 'true' }
        FailRequests  = $false   # Guest Requests cannot be read
        SharedGroup   = ''       # the runbook parameter guestEntraGroup
        EntraGroups   = @()      # what a lookup of a group by name finds
        GuestCreated  = '2026-05-01T10:01:00Z'
        GuestRequests = @()
        NewRequests   = @()      # rows that are there only after the first removal
        Sites         = @{
            $RequestsUrl = (New-FakeSite $RequestsUrl '99999999-9999-9999-9999-999999999999')
            $TargetUrl   = (New-FakeSite $TargetUrl '88888888-8888-8888-8888-888888888888')
            $OtherUrl    = (New-FakeSite $OtherUrl '77777777-7777-7777-7777-777777777777')
        }
        Current       = $null
        # user key (UPN in lower case) -> Entra ID user
        Users         = @{
            'owner@contoso.com'           = @{ Id = 'id-owner'; Upn = 'owner@contoso.com'; UserType = 'Member' }
            'stranger@contoso.com'        = @{ Id = 'id-stranger'; Upn = 'stranger@contoso.com'; UserType = 'Member' }
            'member@contoso.com'          = @{ Id = $MemberId; Upn = 'member@contoso.com'; UserType = 'Member' }
            $GuestUpn.ToLowerInvariant()  = @{ Id = $GuestId; Upn = $GuestUpn; UserType = 'Guest' }
        }
        MemberOf      = @{}   # object id -> group ids
        OwnerOf       = @{}   # object id -> group ids
        GuestGroups   = @{ complete = $true; groups = @() }
        # A removal in Failing throws. One in Ignored reports success and changes nothing.
        Failing       = @()
        Ignored       = @()
        FailureText   = 'Simulated failure'
        LookupError   = ''       # what Graph answers instead of the guest
        GuestMail     = 'guest@fabrikam.com'
        OtherMails    = @()
        UserPageSize  = 5000
        HideMembers   = $false   # Graph does not show the members of the groups
        NestedIn      = @()      # groups the guest is in through another group
        FailReadBack  = $false
        Timeouts      = 0        # so many calls to SharePoint get no answer before the rest do
        FailSiteUsers = $false
        GoneAtRead    = 0        # another removal takes the guest off site B just before this read of the groups
        GoneAtRemoval = $false   # ... or just before the guest is taken off the user list
        Removed       = [System.Collections.Generic.List[string]]::new()
        Connected     = [System.Collections.Generic.List[string]]::new()
    }
    $global:S.Site = $global:S.Sites[$TargetUrl]
}

# Records a removal. Returns $true when the fake tenant should change.
function global:Register-FakeRemoval([string] $Key) {
    if ($global:S.Failing -contains $Key) { throw "$($global:S.FailureText) for $Key" }
    $global:S.Removed.Add($Key)
    return ($global:S.Ignored -notcontains $Key)
}
function global:Find-FakeUser([string] $Key) {
    $s = $global:S
    $user = $s.Users[$Key.ToLowerInvariant()]
    if (-not $user) { $user = $s.Users.Values | Where-Object { $_.Id -eq $Key } | Select-Object -First 1 }
    if (-not $user) { throw "Request_ResourceNotFound: Resource '$Key' does not exist" }
    return $user
}
# As in SharePoint and Graph, a property that is not selected is not there
function global:Select-FakeFields($Item, [string] $Url) {
    if ($Url -notmatch '\$select=([^&]+)') { return $Item }
    return ($Item | Select-Object @($Matches[1] -split ',' | ForEach-Object { ($_ -split '/')[0] } | Select-Object -Unique))
}
# Waiting for Entra ID to catch up takes no time in the tests
function global:Start-Sleep { }

function global:Connect-PnPOnline { param($Url, [switch]$ManagedIdentity, [switch]$ReturnConnection)
    $site = $global:S.Sites[$Url.TrimEnd('/')]
    $global:S.Connected.Add($Url)
    if (-not $site) { throw "Cannot connect to $Url" }
    if ($ReturnConnection) { return [pscustomobject]@{ Site = $site } }
    $global:S.Current = $site }
function global:Get-PnPSite { param($Includes, $Connection)
    $site = if ($Connection) { $Connection.Site } else { $global:S.Current }
    if ($site.Unreadable) { throw '404 FILE NOT FOUND' }
    return [pscustomobject]@{ Id = $site.SiteId; GroupId = $site.GroupId; Url = $site.Url } }
function global:Get-PnPWeb { param($Includes, $Connection)
    $site = if ($Connection) { $Connection.Site } else { $global:S.Current }
    return [pscustomobject]@{ WebTemplate = $site.WebTemplate } }
function global:Invoke-PnPSPRestMethod { param($Url, $Connection)
    $s = $global:S
    if ($s.Timeouts -gt 0) { $s.Timeouts--; throw 'One or more errors occurred. (A task was canceled.)' }
    $site = if ($Connection) { $Connection.Site } else { $s.Current }
    $isRequestsSite = $site.Url -eq 'https://contoso.sharepoint.com/sites/bestillingsportalen'
    if ($s.FailReadBack -and $s.Removed.Count -gt 0) { throw 'Simulated read failure' }
    if ($site.Unreadable) { throw '404 FILE NOT FOUND' }
    switch -Regex ($Url) {
        "lists\(guid'aaaaaaaa-[^']+'\)/items\(7\)" { if ($isRequestsSite) { return (Select-FakeFields $s.Item $Url) }; throw '404 list' }
        "lists\(guid'bbbbbbbb-[^']+'\)/items\?" {
            if (-not $isRequestsSite -or $s.FailRequests) { throw '404 list' }
            # One row per page, so a row on a later page is only found by following the link
            $skip = if ($Url -match 'skip=(\d+)') { [int]$Matches[1] } else { 0 }
            $rows = @($s.GuestRequests) + @(if ($s.Removed.Count -gt 0) { $s.NewRequests })
            $page = [ordered]@{ value = @($rows | Select-Object -Skip $skip -First 1) }
            if ($skip + 1 -lt $rows.Count) { $page['odata.nextLink'] = "$($site.Url)/_api/web/lists(guid'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb')/items?skip=$($skip + 1)" }
            return [pscustomobject]$page }
        "lists/getbytitle\('Provisioning Request Settings'\)/items\?.*Title eq '([^']+)'" {
            if (-not $isRequestsSite) { throw '404 list' }
            $name = $Matches[1]
            if (-not $s.Settings.ContainsKey($name)) { return [pscustomobject]@{ value = @() } }
            return [pscustomobject]@{ value = @([pscustomobject]@{ Title = $name; Value = $s.Settings[$name] }) } }
        'siteusers\?\$filter=IsSiteAdmin' { return [pscustomobject]@{ value = @($site.SiteAdmins | ForEach-Object { [pscustomobject]@{ LoginName = $_ } }) } }
        'associatedownergroup/users' { return [pscustomobject]@{ value = @($site.OwnerGroupUsers | ForEach-Object { [pscustomobject]@{ LoginName = $_ } }) } }
        'associatedownergroup\?' { if ($site.HasOwnerGroup) { return [pscustomobject]@{ Id = 3 } }; throw '404' }
        '/_api/web/siteusers\?' {
            if ($s.FailSiteUsers) { throw 'Simulated siteusers failure' }
            $skip = if ($Url -match 'skip=(\d+)') { [int]$Matches[1] } else { 0 }
            $all = @($site.Users.Keys | ForEach-Object { [pscustomobject]@{ Id = $_; LoginName = $site.Users[[object]$_]; Email = $site.Emails[$_]; IsSiteAdmin = $site.AdminIds -contains $_ } })
            # As in SharePoint, a property that is not selected is not there
            if ($Url -match 'select=([^&]+)') { $all = @($all | Select-Object ($Matches[1] -split ',')) }
            $page = [ordered]@{ value = @($all | Select-Object -Skip $skip -First $s.UserPageSize) }
            if ($skip + $s.UserPageSize -lt $all.Count) { $page['odata.nextLink'] = "$($site.Url)/_api/web/siteusers?skip=$($skip + $s.UserPageSize)" }
            return [pscustomobject]$page }
        'getuserbyid\((\d+)\)/groups' {
            $id = [int]$Matches[1]
            if ($s.FailEveryone -and $id -eq 50) { throw 'Simulated failure for everyone' }
            if ($id -eq 30 -and $site.Url -eq $s.Site.Url -and $s.GoneAtRead -gt 0 -and --$s.GoneAtRead -eq 0) { $site.Users.Remove([object]30) }
            if (-not $site.Users.Contains([object]$id)) { throw '{"odata.error":{"code":"-2130575276, Microsoft.SharePoint.SPException","message":{"lang":"nb-NO","value":"Finner ikke bruker."}}}' }
            return [pscustomobject]@{ value = @($site.Groups.Keys | Where-Object { $site.Groups[$_].Members -contains $id } | ForEach-Object { [pscustomobject]@{ Id = $site.Groups[$_].Id; Title = $_ } }) } }
        'sitegroups/getbyid\((\d+)\)/users' {
            $groupId = [int]$Matches[1]
            $group = $site.Groups.Values | Where-Object { $_.Id -eq $groupId }
            return [pscustomobject]@{ value = @($group.Members | ForEach-Object { [pscustomobject]@{ Id = $_; LoginName = $site.Users[[object]$_]; Email = $site.Emails[$_] } }) } }
        '/_api/web/roleassignments\?' {
            return [pscustomobject]@{ value = @($site.DirectRoles.Keys | ForEach-Object { [pscustomobject]@{ PrincipalId = $_; RoleDefinitionBindings = @($site.DirectRoles[$_] | ForEach-Object { [pscustomobject]@{ RoleTypeKind = $_ } }) } }) } }
        '/_api/web/sitegroups\?' { return [pscustomobject]@{ value = @($site.Groups.Keys | ForEach-Object { [pscustomobject]@{ Id = $site.Groups[$_].Id; Title = $_ } }) } }
        default { throw "Unexpected REST call: $Url" }
    } }
function global:Invoke-PnPGraphMethod { param($Url, $Method = 'Get', $Content)
    $s = $global:S
    switch -Regex ("$Method $Url") {
        '^Get v1\.0/users/([^/?]+)\?\$select=id' {
            $user = Find-FakeUser ([uri]::UnescapeDataString($Matches[1]))
            if ($s.LookupError -and $user.UserType -eq 'Guest') { throw $s.LookupError }
            return (Select-FakeFields ([pscustomobject]@{ id = $user.Id; userType = $user.UserType; mail = $s.GuestMail; otherMails = $s.OtherMails; userPrincipalName = $user.Upn; createdDateTime = $s.GuestCreated }) $Url) }
        # Which accounts have an address. LookupError stands for a guest who is gone.
        '^Get v1\.0/users\?\$filter=([^&]+)&\$select=id$' {
            $filter = [uri]::UnescapeDataString($Matches[1])
            if ($filter -notmatch "^mail eq '([^']+)' or userPrincipalName eq '([^']+)'(?: or startswith\(userPrincipalName,'([^']+)'\))?$") { throw "Unexpected filter: $Url" }
            $mail = $Matches[1]; $upn = $Matches[2]; $prefix = $Matches[3]
            return [pscustomobject]@{ value = @($s.Users.Values | Where-Object {
                        $isGuest = $_.UserType -eq 'Guest'
                        -not ($s.LookupError -and $isGuest) -and
                        (($isGuest -and $s.GuestMail -eq $mail) -or $_.Upn -eq $upn -or ($prefix -and $_.Upn.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)))
                    } | ForEach-Object { [pscustomobject]@{ id = $_.Id } }) } }
        '^Get v1\.0/groups\?\$filter=([^&]+)' {
            if ([uri]::UnescapeDataString($Matches[1]) -notmatch "^displayName eq '(.+)'$") { throw "Unexpected filter: $Url" }
            $name = $Matches[1]
            return [pscustomobject]@{ value = @($s.EntraGroups | Where-Object { $_.displayName -eq $name }) } }
        '^Get v1\.0/groups/([^/]+)/owners' {
            $groupId = $Matches[1]
            return [pscustomobject]@{ value = @($s.OwnerOf.Keys | Where-Object { $s.OwnerOf[$_] -contains $groupId } | ForEach-Object { [pscustomobject]@{ id = $_ } }) } }
        '^Post v1\.0/users/([^/]+)/checkMemberGroups$' {
            $nested = if ($Matches[1] -eq '33333333-3333-3333-3333-333333333333') { $s.NestedIn } else { @() }
            $ids = @(@($s.MemberOf[$Matches[1]]) + $nested | Where-Object { -not $s.HideMembers -and $Content.groupIds -contains $_ })
            return [pscustomobject]@{ value = $ids } }
        # Without /$ref the same call deletes the user account, so only the exact URL is accepted
        '^Delete v1\.0/groups/([^/]+)/(members|owners)/([^/]+)/\$ref$' {
            $groupId = $Matches[1]; $role = $Matches[2]; $userId = $Matches[3]
            $table = if ($role -eq 'owners') { $s.OwnerOf } else { $s.MemberOf }
            if (@($table[$userId]) -notcontains $groupId) { throw "Resource '$userId' does not exist or one of its queried reference-property objects are not present." }
            $key = if ($role -eq 'owners') { "m365owner:$groupId" } else { "m365:$groupId" }
            if (Register-FakeRemoval $key) { $table[$userId] = @($table[$userId] | Where-Object { $_ -ne $groupId }) }
            return }
        default { throw "Unexpected Graph call: $Method $Url" }
    } }
function global:Remove-PnPGroupMember { param($LoginName, $Group)
    $site = $global:S.Current
    $name = $site.Groups.Keys | Where-Object { $site.Groups[$_].Id -eq $Group }
    $id = $site.Users.Keys | Where-Object { $site.Users[[object]$_] -eq $LoginName }
    if (-not $name -or $site.Groups[$name].Members -notcontains $id) { throw "The user is not in group '$Group'" }
    if (Register-FakeRemoval "sp:$name") { $site.Groups[$name].Members = @($site.Groups[$name].Members | Where-Object { $_ -ne $id }) } }
function global:Remove-PnPUser { param($Identity, [switch]$Force)
    if (-not $Force) { throw 'Remove-PnPUser would ask for confirmation' }
    $site = $global:S.Current
    if ($global:S.GoneAtRemoval) { $site.Users.Remove([object]30) }
    $id = $site.Users.Keys | Where-Object { $site.Users[[object]$_] -eq $Identity }
    if (-not $id) { throw "Unable to find user (Parameter 'Identity')" }
    if (Register-FakeRemoval "user:$(($site.Url -split '/')[-1])") {
        $site.Users.Remove([object]$id)
        foreach ($group in $site.Groups.Values) { $group.Members = @($group.Members | Where-Object { $_ -ne $id }) }
    } }

function Invoke-Runbook([hashtable] $Overrides = @{}) {
    $i = $global:S.Item
    $groups = $global:S.GuestGroups
    $p = @{
        siteUrl = $i.SiteUrl; guestUserId = $i.GuestUserId; scope = $i.RemovalScope; spGroupName = "$($i.SPGroupName)"
        requestsSiteUrl = $RequestsUrl; guestRemovalsListId = $RemovalsListId; guestRequestsListId = $RequestsListId
        requestItemId = '7'; guestEntraGroup = "$($global:S.SharedGroup)"
        guestGroupsBase64 = $(if ($null -eq $groups) { '' } else { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($groups | ConvertTo-Json -Depth 5))) })
    }
    foreach ($k in $Overrides.Keys) { $p[$k] = $Overrides[$k] }
    & $RunbookPath @p
}

$results = [System.Collections.Generic.List[object]]::new()
# ExpectError: refused, and nothing is removed. Otherwise the removals, in order, and the result
# line: DeleteAccount when deleteAccount should be true, Administrator when the message should end
# with 'Kontakt administrator.', AccountGone when the guest has no account any more. Each Message and Remaining text must be in the message or in one of the remaining lines.
function Test-Scenario([string] $Name, [scriptblock] $Arrange, [string] $ExpectError, [string[]] $ExpectRemoved, [string] $ExpectStatus = 'Removed', [string[]] $Message, [string[]] $NotMessage, [string[]] $Remaining, [hashtable] $Overrides = @{}, [switch] $DeleteAccount, [switch] $Administrator, [switch] $AccountGone) {
    New-State
    . $Arrange
    $err = $null; $out = $null; $result = $null
    try { $out = @(Invoke-Runbook $Overrides) } catch { $err = $_.Exception.Message }
    $removed = @($global:S.Removed)
    $why = @()
    # Addresses in Guest Requests are written by requesters
    $elsewhere = @($global:S.Connected | Where-Object { $_ -notlike 'https://contoso.sharepoint.com/*' })
    if ($elsewhere.Count -gt 0) { $why += "connected to $($elsewhere -join ', ')" }
    if ($ExpectError) {
        if (-not $err -or $err -notlike "*$ExpectError*") { $why += "expected error '*$ExpectError*', got '$err'" }
        if ($removed.Count -gt 0) { $why += "refused but removed: $($removed -join ', ')" }
    }
    elseif ($err) { $why += "unexpected error: $err" }
    else {
        if ((@($ExpectRemoved) -join '|') -ne ($removed -join '|')) { $why += "removed '$($removed -join ', ')', expected '$(@($ExpectRemoved) -join ', ')'" }
        $last = "$($out[-1])"
        # The Logic App splits the whole output on the marker and reads what follows the last one
        $json = ("$($out -join "`n")" -split '##RESULT##')[-1]
        try { $result = $json | ConvertFrom-Json -NoEnumerate } catch { $why += "the result is not JSON: $json" }
        if ($last -notlike '##RESULT##*') { $why += "last line is '$last'" }
        elseif ($result) {
            if ($result.status -cne $ExpectStatus) { $why += "status '$($result.status)', expected '$ExpectStatus'" }
            # Without an account there is no id anyone could delete
            if ("$($result.guestId)" -ne $(if ($AccountGone) { '' } else { $GuestId })) { $why += "guestId '$($result.guestId)'" }
            # The owner may have been shown another name, so the account is always named
            if (-not $AccountGone -and -not "$($result.message)".Contains($(if ($global:S.GuestMail) { $global:S.GuestMail } else { 'guest@fabrikam.com' }))) { $why += "message '$($result.message)' does not name the account" }
            if ($result.deleteAccount -isnot [bool] -or $result.deleteAccount -ne [bool]$DeleteAccount) { $why += "deleteAccount '$($result.deleteAccount)'" }
            # The web part hides 'try again' when the message ends like this
            if ("$($result.message)".EndsWith('Kontakt administrator.') -ne [bool]$Administrator) { $why += "message '$($result.message)' should$(if (-not $Administrator) { ' not' }) end with 'Kontakt administrator.'" }
            if ($result.remaining -isnot [array]) { $why += 'remaining is not a list' }
            if ($ExpectStatus -eq 'Removed' -and @($result.remaining).Count -gt 0) { $why += "remaining: $($result.remaining -join ' / ')" }
            foreach ($text in $Message) { if (-not "$($result.message)".Contains($text)) { $why += "message '$($result.message)' lacks '$text'" } }
            foreach ($text in $NotMessage) { if ("$($result.message)".Contains($text)) { $why += "message '$($result.message)' has '$text'" } }
            foreach ($text in $Remaining) { if (-not "$($result.remaining -join "`n")".Contains($text)) { $why += "remaining '$($result.remaining -join ' / ')' lacks '$text'" } }
        }
    }
    $results.Add([pscustomobject]@{ Group = $GuestGroup; Result = $(if ($why) { 'FAIL' } else { 'PASS' }); Scenario = $Name; Detail = $($why -join '; ') })
}

# Puts the guest in SharePoint groups on the target site
function Add-GuestTo([string[]] $Names) { foreach ($n in $Names) { $S.Site.Groups[$n].Members = @(30) } }
# The target site gets a Microsoft 365 group with the guest as member
function Set-GuestInM365Group { $S.Site.GroupId = [guid]$M365GroupId; $S.MemberOf[$GuestId] = @($M365GroupId) }
# A row the Logic App has written last (EditorId). The guest's account was made for the first one.
function Add-Request([string] $Url = $TargetUrl, [hashtable] $Values = @{}) {
    $row = @{ Id = @($S.GuestRequests).Count + 1; Title = 'Guest@fabrikam.com'; Status = 'Invited'; SiteUrl = $Url; GuestId = $GuestId; InviteRedeemUrl = $null; AuthorId = 10; EditorId = 99; Created = '2026-05-01T10:00:00Z' }
    foreach ($k in $Values.Keys) { $row[$k] = $Values[$k] }
    $S.GuestRequests = @($S.GuestRequests) + [pscustomobject]$row
}
$unknownAccess = 'Tilgang via andre grupper kunne ikke kontrolleres'

# --- Refused, and nothing is removed.
$GuestGroup = 'STAT-GUEST-08'
Test-Scenario 'EnableGuestRemoval is false' { $S.Settings.EnableGuestRemoval = 'false' } -ExpectError 'not turned on'
Test-Scenario 'EnableGuestRemoval is empty' { $S.Settings.EnableGuestRemoval = $null } -ExpectError 'not turned on'
Test-Scenario 'EnableGuestRemoval is missing' { $S.Settings = @{} } -ExpectError 'not turned on'
Test-Scenario 'EnableGuestRemoval is something else' { $S.Settings.EnableGuestRemoval = 'yes' } -ExpectError 'not turned on'

Test-Scenario 'The creator does not own the site' { $S.Item.Author.Name = $StrangerLogin } -ExpectError 'Only owners of the site'
Test-Scenario 'The creator is only a member of the Microsoft 365 group' {
    Set-GuestInM365Group; $S.Item.Author.Name = $StrangerLogin; $S.MemberOf['id-stranger'] = @($M365GroupId)
} -ExpectError 'Only owners of the site'
Test-Scenario 'The creator owns another site' {
    $S.Item.Author.Name = $StrangerLogin; $S.Sites[$OtherUrl].OwnerGroupUsers = @($StrangerLogin)
} -ExpectError 'Only owners of the site'
Test-Scenario 'A subsite is refused, its owners do not own the whole site' {
    $S.Item.SiteUrl = "$TargetUrl/sub"; $S.Sites["$TargetUrl/sub"] = $S.Site
} -ExpectError 'is not the address of a site collection'
Test-Scenario 'The item has no creator' { $S.Item.Author = $null } -ExpectError 'has no creator'

$changed = 'was changed after it was submitted'
Test-Scenario 'Item changed: site' { } -ExpectError "$changed (SiteUrl)" -Overrides @{ siteUrl = $OtherUrl }
Test-Scenario 'Item changed: guest' { } -ExpectError "$changed (GuestUserId)" -Overrides @{ guestUserId = $MemberId }
Test-Scenario 'Item changed: scope' { $S.Site.GroupId = [guid]$M365GroupId } -ExpectError "$changed (RemovalScope)" -Overrides @{ scope = 'M365Group' }
Test-Scenario 'Item changed: group' { $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = 'Readers X' } -ExpectError "$changed (SPGroupName)" -Overrides @{ spGroupName = 'B Members' }

Test-Scenario 'An internal user' { $S.Item.GuestUserId = $MemberId } -ExpectError 'is not a guest'
Test-Scenario 'userType is empty' { $S.Users[$GuestUpn.ToLowerInvariant()].UserType = $null } -ExpectError 'is not a guest'
foreach ($graphError in 'Too many requests (429)', 'Authorization_RequestDenied: Insufficient privileges to complete the operation.', 'Response status code does not indicate success: 503 (Service Unavailable).', "Call to Microsoft Graph URL v1.0/users/404 failed with status code 503") {
    Test-Scenario "The guest cannot be looked up ($graphError)" { $S.LookupError = $graphError; $S.Site.Users.Remove([object]30) } -ExpectError 'could not be looked up in Entra ID'
}
Test-Scenario 'The guest cannot be looked up, and the error repeats an id that looks like a 404' {
    $S.Item.GuestUserId = '(404)_x.no#EXT#@contoso.onmicrosoft.com'; $S.Users[$S.Item.GuestUserId.ToLowerInvariant()] = @{ Id = $GuestId; Upn = 'x'; UserType = 'Guest' }
    $S.LookupError = "Too many requests for '$($S.Item.GuestUserId)'"
} -ExpectError 'could not be looked up in Entra ID'
Test-Scenario 'The guest is gone from Entra ID, but the creator does not own the site' { $S.Users.Remove($GuestUpn.ToLowerInvariant()); $S.Item.Author.Name = $StrangerLogin } -ExpectError 'Only owners of the site'

# The title is what the owner saw. It must be the guest that is removed.
$mismatch = 'does not match the guest account'
foreach ($title in 'Kari Nilsen', 'kari@fabrikam.com', '', ' ', $null, 'guest@fabrikam.com, kari@fabrikam.com', "guest`u{200b}@fabrikam.com") {
    foreach ($scopeOfItem in 'Site', 'Account', 'SPGroup') {
        Test-Scenario "The title is '$title' (scope $scopeOfItem)" {
            $S.Item.Title = $title; $S.Item.RemovalScope = $scopeOfItem; $S.Settings.EnableGuestAccountDeletion = 'true'
            if ($scopeOfItem -eq 'SPGroup') { $S.Item.SPGroupName = 'Readers X'; $S.Site.Groups['Readers X'].Members = @(30) }
        } -ExpectError $mismatch
    }
}
Test-Scenario 'The title is empty, and so is the e-mail of the guest' { $S.Item.Title = ''; $S.GuestMail = $null } -ExpectError $mismatch
Test-Scenario 'The title has the @ in another place than the address in the UPN' {
    $S.GuestMail = $null; $S.Users[$GuestUpn.ToLowerInvariant()].Upn = 'ola_guest_fabrikam.com#EXT#@contoso.onmicrosoft.com'; $S.Item.Title = 'ola@guest_fabrikam.com'
} -ExpectError $mismatch
# An alias counts only when the Logic App wrote the invitation last, for this guest account
$alias = { $S.Item.Title = 'alias@fabrikam.com' }
Test-Scenario 'Alias: the creator of the invitation wrote it last' { . $alias; Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com'; EditorId = 10 } } -ExpectError $mismatch
Test-Scenario 'Alias: the invitation has no editor' { . $alias; Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com'; EditorId = $null } } -ExpectError $mismatch
Test-Scenario 'Alias: the invitation is for another account' { . $alias; Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com'; GuestId = $MemberId } } -ExpectError $mismatch
Test-Scenario 'Alias: the invitation has no guest id' { . $alias; Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com'; GuestId = $null } } -ExpectError $mismatch
foreach ($requestStatus in 'Pending', 'Failed') {
    Test-Scenario "Alias: the invitation is $requestStatus" { . $alias; Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com'; Status = $requestStatus } } -ExpectError $mismatch
}
Test-Scenario 'Alias: Guest Requests cannot be read' { . $alias; Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com' }; $S.FailRequests = $true } -ExpectError $mismatch

Test-Scenario 'OneDrive URL' { $S.Item.SiteUrl = 'https://contoso-my.sharepoint.com/personal/x' } -ExpectError "cannot be removed from 'https://contoso-my.sharepoint.com/personal/x': OneDrive"
Test-Scenario 'Admin center URL' { $S.Item.SiteUrl = 'https://contoso-admin.sharepoint.com' } -ExpectError "cannot be removed from 'https://contoso-admin.sharepoint.com': OneDrive and the SharePoint admin center"
Test-Scenario 'http URL' { $S.Item.SiteUrl = 'http://contoso.sharepoint.com/sites/B' } -ExpectError 'not an https URL'
Test-Scenario 'The Bestillingsportalen site' { $S.Item.SiteUrl = $RequestsUrl } -ExpectError 'cannot be removed from the Bestillingsportalen site itself'
Test-Scenario 'App catalog' { $S.Site.WebTemplate = 'APPCATALOG' } -ExpectError "cannot be removed from '$TargetUrl': OneDrive, the SharePoint admin center and app catalogs"
Test-Scenario 'OneDrive by template' { $S.Site.WebTemplate = 'SPSPERS' } -ExpectError "cannot be removed from '$TargetUrl': OneDrive"

Test-Scenario 'Unknown scope' { $S.Item.RemovalScope = 'Tenant' } -ExpectError 'Unknown scope'
Test-Scenario 'Empty scope' { $S.Item.RemovalScope = '' } -ExpectError 'Unknown scope'
Test-Scenario 'SPGroup: a name with an invisible character is another name' { Add-GuestTo 'Readers X'; $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = "Readers`u{200b} X" } -ExpectError 'spGroupName'
Test-Scenario 'SPGroup: a sharing-link group behind an invisible character' { Add-GuestTo $LinkGroup; $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = "Sharing`u{200b}$($LinkGroup.Substring(7))" } -ExpectError 'spGroupName'

Test-Scenario 'SPGroup without a name' { $S.Item.RemovalScope = 'SPGroup' } -ExpectError 'spGroupName'
Test-Scenario 'SPGroup: sharing-link group' { Add-GuestTo $LinkGroup; $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = $LinkGroup } -ExpectError 'spGroupName'
Test-Scenario 'SPGroup: Limited Access System Group' { Add-GuestTo 'Limited Access System Group'; $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = 'Limited Access System Group' } -ExpectError 'spGroupName'
Test-Scenario 'SPGroup: the group does not exist' { Add-GuestTo 'Readers X'; $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = 'Reader X' } -ExpectError 'spGroupName'
Test-Scenario 'SPGroup: a group id is not a name' { Add-GuestTo 'Readers X'; $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = '20' } -ExpectError 'spGroupName'
Test-Scenario 'M365Group on a site without a group' { $S.Item.RemovalScope = 'M365Group' } -ExpectError 'not connected to a Microsoft 365 group'
Test-Scenario 'Item id is not a number' { } -ExpectError 'not a list item id' -Overrides @{ requestItemId = '7) or (1' }

# --- Removed.
$GuestGroup = 'STAT-GUEST-09'
$readersX = { $S.Item.RemovalScope = 'SPGroup'; $S.Item.SPGroupName = 'Readers X' }
Test-Scenario 'SPGroup: also in another group' { . $readersX; Add-GuestTo 'Readers X', 'B Members' } -ExpectRemoved 'sp:Readers X' -Message 'B Members' -NotMessage $unknownAccess
Test-Scenario 'SPGroup: also in the Microsoft 365 group' { . $readersX; Add-GuestTo 'Readers X'; Set-GuestInM365Group } -ExpectRemoved 'sp:Readers X' -Message 'Microsoft 365-gruppe'
Test-Scenario 'SPGroup: not in the group' { . $readersX } -ExpectRemoved @()
Test-Scenario 'SPGroup: not on the site' { . $readersX; $S.Site.Users.Remove([object]30) } -ExpectRemoved @()
Test-Scenario 'SPGroup: still in the group afterwards' { . $readersX; Add-GuestTo 'Readers X'; $S.Ignored = @('sp:Readers X') } -ExpectRemoved 'sp:Readers X' -ExpectStatus 'PartiallyRemoved' -Remaining 'Readers X'
Test-Scenario 'SPGroup: unknown group list' { . $readersX; Add-GuestTo 'Readers X'; $S.GuestGroups = $null } -ExpectRemoved 'sp:Readers X' -Message $unknownAccess

Test-Scenario 'M365Group: member' { $S.Item.RemovalScope = 'M365Group'; Set-GuestInM365Group } -ExpectRemoved "m365:$M365GroupId"
Test-Scenario 'M365Group: a membership Graph does not show' { $S.Item.RemovalScope = 'M365Group'; Set-GuestInM365Group; $S.HideMembers = $true } -ExpectRemoved "m365:$M365GroupId"
foreach ($graphError in 'Insufficient privileges to complete the operation.', 'Too many requests (429)', 'Service unavailable (503)') {
    Test-Scenario "M365Group: the removal fails and Graph does not show the membership ($graphError)" {
        $S.Item.RemovalScope = 'M365Group'; Set-GuestInM365Group; $S.HideMembers = $true
        $S.Failing = @("m365:$M365GroupId"); $S.FailureText = $graphError
    } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining $graphError -Administrator:($graphError -like 'Insufficient*')
}
Test-Scenario 'M365Group: member and owner' { $S.Item.RemovalScope = 'M365Group'; Set-GuestInM365Group; $S.OwnerOf[$GuestId] = @($M365GroupId) } -ExpectRemoved "m365:$M365GroupId", "m365owner:$M365GroupId"
Test-Scenario 'M365Group: not in the group' { $S.Item.RemovalScope = 'M365Group'; $S.Site.GroupId = [guid]$M365GroupId } -ExpectRemoved @()
Test-Scenario 'M365Group: the last owner cannot be removed' {
    $S.Item.RemovalScope = 'M365Group'; Set-GuestInM365Group; $S.OwnerOf[$GuestId] = @($M365GroupId); $S.Failing = @("m365owner:$M365GroupId")
} -ExpectRemoved "m365:$M365GroupId" -ExpectStatus 'PartiallyRemoved' -Remaining 'eier'

$wholeSite = { Set-GuestInM365Group; Add-GuestTo 'B Members', 'Readers X', $LinkGroup }
$allRemoved = @("m365:$M365GroupId", "sp:$LinkGroup", 'user:B')
Test-Scenario 'Site: Microsoft 365 group, two groups and a sharing link' { . $wholeSite } -ExpectRemoved $allRemoved -NotMessage $unknownAccess
Test-Scenario 'Site: the guest is given as UPN' { . $wholeSite; $S.Item.GuestUserId = $GuestUpn } -ExpectRemoved $allRemoved
Test-Scenario 'Site: the address has other case and a trailing slash' { . $wholeSite; $S.Item.SiteUrl = 'https://contoso.sharepoint.com/Sites/b/' } -ExpectRemoved $allRemoved
Test-Scenario 'Site: the guest is on a later page of users' { . $wholeSite; $S.UserPageSize = 1 } -ExpectRemoved $allRemoved
Test-Scenario 'Site: the guest is already gone' { $S.Site.Users.Remove([object]30) } -ExpectRemoved @()
Test-Scenario 'Site: the guest is still there afterwards' { $S.Ignored = @('user:B') } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'brukerlisten'
Test-Scenario 'Site: the access cannot be read back' { $S.FailReadBack = $true } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'leses'
$otherLogin = { $S.Site.Users[[object]30] = 'i:0#.f|membership|old_fabrikam.com#ext#@contoso.onmicrosoft.com' }
Test-Scenario 'Site: only the e-mail matches, so the user is left and reported' { . $otherLogin; Add-GuestTo 'Readers X' } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse' -Administrator
Test-Scenario 'Site: e-mail match on a one-time code login' { $S.Site.Users[[object]30] = 'i:0#.f|membership|urn%3aspo%3aguest#guest@fabrikam.com' } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse' -Administrator
Test-Scenario 'Site: a second guest user with the same e-mail is reported' {
    $S.Site.Users[[object]31] = 'i:0#.f|membership|old_fabrikam.com#ext#@contoso.onmicrosoft.com'; $S.Site.Emails[31] = 'guest@fabrikam.com'
} -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse' -Administrator
Test-Scenario 'Site: another guest with another e-mail is not reported' { . $otherLogin; $S.Site.Emails[30] = 'other@fabrikam.com' } -ExpectRemoved @()
Test-Scenario 'Site: an internal user with the same e-mail is not reported' { $S.Site.Users[[object]30] = $StrangerLogin } -ExpectRemoved @()
Test-Scenario 'Site: users without an e-mail do not match a guest without one' { . $otherLogin; $S.Site.Emails[30] = ''; $S.GuestMail = $null } -ExpectRemoved @()
Test-Scenario 'SPGroup: only the e-mail matches, so the user is left and reported' { . $readersX; . $otherLogin; Add-GuestTo 'Readers X' } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse' -Administrator
Test-Scenario 'Site: one step fails, the rest goes on' { . $wholeSite; $S.Failing = @("m365:$M365GroupId") } -ExpectRemoved "sp:$LinkGroup", 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining "Simulated failure for m365:$M365GroupId"
Test-Scenario 'Site: a failed sharing link is reported even when the user is gone' { . $wholeSite; $S.Failing = @("sp:$LinkGroup") } -ExpectRemoved "m365:$M365GroupId", 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Simulated failure for sp:'

$partners = @{ id = $SecGroupId; displayName = 'Partnere Øst ##RESULT##'; groupTypes = @() }
Test-Scenario 'Site: another Entra group has access' {
    $S.Site.Users[[object]40] = "c:0t.c|tenant|$SecGroupId"; $S.GuestGroups.groups = @($partners)
} -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Partnere Øst' -Administrator
Test-Scenario 'Site: another Entra group without access' { $S.GuestGroups.groups = @($partners) } -ExpectRemoved 'user:B' -NotMessage $unknownAccess
Test-Scenario "Site: the site's own Microsoft 365 group is not another group" {
    Set-GuestInM365Group; $S.Site.Users[[object]40] = "c:0o.c|federateddirectoryclaimprovider|$M365GroupId"
    $S.GuestGroups.groups = @(@{ id = $M365GroupId; displayName = 'B'; groupTypes = @('Unified') })
} -ExpectRemoved "m365:$M365GroupId", 'user:B'
Test-Scenario 'Site: the group list is unknown' { $S.GuestGroups = $null } -ExpectRemoved 'user:B' -Message $unknownAccess
Test-Scenario 'Site: the group list is not readable' { } -ExpectRemoved 'user:B' -Message $unknownAccess -Overrides @{ guestGroupsBase64 = 'not base64!' }
Test-Scenario 'Site: the group list is incomplete' { $S.GuestGroups.complete = $false } -ExpectRemoved 'user:B' -Message $unknownAccess
Test-Scenario 'Site: complete, but without a list' { $S.GuestGroups = @{ complete = $true } } -ExpectRemoved 'user:B' -Message $unknownAccess
Test-Scenario 'Site: complete as text is not trusted' { $S.GuestGroups.complete = 'false' } -ExpectRemoved 'user:B' -Message $unknownAccess
Test-Scenario 'Site: an incomplete list still names the groups it has' {
    $S.Site.Users[[object]40] = "c:0t.c|tenant|$SecGroupId"; $S.GuestGroups = @{ complete = $false; groups = @($partners) }
} -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Partnere Øst' -Administrator -Message $unknownAccess
Test-Scenario 'Site: a group without an id' { $S.GuestGroups.groups = @(@{ id = ''; displayName = 'X'; groupTypes = @() }) } -ExpectRemoved 'user:B' -Message $unknownAccess

# --- Titles that do identify the guest
foreach ($title in 'GUEST@Fabrikam.com', ' guest@fabrikam.com ', $GuestUpn, $GuestUpn.ToLowerInvariant()) {
    Test-Scenario "Site: the title is '$title'" { $S.Item.Title = $title } -ExpectRemoved 'user:B'
}
Test-Scenario 'Site: the title is another address of the guest' { $S.Item.Title = 'g.private@example.com'; $S.OtherMails = @('x@example.com', 'G.Private@example.com') } -ExpectRemoved 'user:B'
Test-Scenario 'Site: the title is the address in the UPN, and the e-mail is another' { $S.GuestMail = 'new@fabrikam.com' } -ExpectRemoved 'user:B'
Test-Scenario 'Site: the title is the address in the UPN, and there is no e-mail' { $S.GuestMail = $null } -ExpectRemoved 'user:B'
Test-Scenario 'Site: the guest was invited with an alias' { $S.Item.Title = 'Alias@fabrikam.com'; Add-Request $OtherUrl @{ Title = 'alias@fabrikam.com' } } -ExpectRemoved 'user:B' -NotMessage 'lias@'
Test-Scenario 'Site: invited with an alias, and an old row has no guest id' { $S.Item.Title = 'alias@fabrikam.com'; $S.GuestMail = $null; Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com' }; Add-Request $TargetUrl @{ GuestId = $null } } -ExpectRemoved 'user:B'

# --- The account is gone from Entra ID. Nothing is removed, and the result says what is left.
$noAccount = { $S.Users.Remove($GuestUpn.ToLowerInvariant()) }
$offSite = { $S.Site.Users.Remove([object]30) }
$goneText = 'Kontoen finnes ikke lenger i Entra ID.'
$goneLeft = @{ ExpectRemoved = @(); ExpectStatus = 'PartiallyRemoved'; AccountGone = $true; Administrator = $true; Message = $goneText }
foreach ($id in $GuestId, $GuestUpn) {
    Test-Scenario "Account gone, not on the site ($id)" { . $noAccount; . $offSite; $S.Item.GuestUserId = $id } -ExpectRemoved @() -AccountGone -Message $goneText
    Test-Scenario "Account gone, the login is on the site ($id)" { . $noAccount; $S.Item.GuestUserId = $id; $S.Site.Emails[30] = '' } @goneLeft -Remaining 'brukerlisten'
    Test-Scenario "Account gone, the address is on the site ($id)" { . $noAccount; $S.Item.GuestUserId = $id; $S.Site.Users[[object]30] = 'i:0#.f|membership|old_fabrikam.com#ext#@contoso.onmicrosoft.com' } @goneLeft -Remaining 'brukerlisten'
    Test-Scenario "Account gone, and the site cannot be read ($id)" { . $noAccount; $S.Item.GuestUserId = $id; $S.FailSiteUsers = $true } -ExpectError 'Simulated siteusers failure'
}
Test-Scenario 'Account gone, the title is a UPN and the id an object id' { . $noAccount; $S.Item.Title = $GuestUpn; $S.Site.Emails[30] = '' } @goneLeft -Remaining 'brukerlisten'
Test-Scenario 'Account gone, object id and a title that finds nobody' { . $noAccount; . $offSite; $S.Item.Title = 'Kari Nilsen' } @goneLeft -Remaining 'kunne ikke kontrolleres'
Test-Scenario 'Account gone, only an internal user has the address' { . $noAccount; $S.Site.Users[[object]30] = $StrangerLogin } -ExpectRemoved @() -AccountGone -Message $goneText
# An id nobody has, with the address of a guest who is still there
foreach ($forgedId in 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 'nobody_x.com#EXT#@contoso.onmicrosoft.com') {
    foreach ($title in 'guest@fabrikam.com', $GuestUpn) {
        Test-Scenario "Account gone, but another account has the address ($forgedId, $title)" { . $offSite; $S.Item.GuestUserId = $forgedId; $S.Item.Title = $title } @goneLeft -Remaining 'samme adresse'
    }
    Test-Scenario "Account gone, but another account was invited with the address ($forgedId)" { . $offSite; $S.Item.GuestUserId = $forgedId; $S.GuestMail = 'new.name@fabrikam.com' } @goneLeft -Remaining 'samme adresse'
}
foreach ($graphError in 'Call to Microsoft Graph URL v1.0/users/x failed with status code NotFound', 'Response status code does not indicate success: 404 (Not Found).', "Resource 'x' does not exist or one of its queried reference-property objects are not present.") {
    Test-Scenario "Account gone, as Graph can say it ($graphError)" { $S.LookupError = $graphError; . $offSite } -ExpectRemoved @() -AccountGone -Message $goneText
}

# --- An invitation that is not finished can give the access back.
$pendingHere = 'En invitasjon til dette området er under behandling. Gjesten kan få tilgang igjen.'
$recent = [datetime]::UtcNow.AddHours(-2).ToString('yyyy-MM-ddTHH:mm:ssZ')
$old = [datetime]::UtcNow.AddHours(-25).ToString('yyyy-MM-ddTHH:mm:ssZ')
function Add-Pending([string] $Url, [hashtable] $Values = @{}) {
    Add-Request $Url @{ Status = 'Pending'; GuestId = $null; EditorId = 10; Created = $recent }
    foreach ($k in $Values.Keys) { $S.GuestRequests[-1].$k = $Values[$k] }
}
Test-Scenario 'Site: an invitation to this site is pending' { Add-Pending "$($TargetUrl.ToUpperInvariant())/" } -ExpectRemoved 'user:B' -Message $pendingHere
Test-Scenario 'SPGroup: an invitation to this site is pending' { . $readersX; Add-GuestTo 'Readers X'; Add-Pending $TargetUrl } -ExpectRemoved 'sp:Readers X' -Message $pendingHere
Test-Scenario 'Site: a pending invitation from more than a day ago' { Add-Request $TargetUrl @{ Status = 'Pending'; Created = $old } } -ExpectRemoved 'user:B' -NotMessage 'under behandling'
Test-Scenario 'Site: a pending invitation for another guest' { Add-Pending $TargetUrl @{ Title = 'other@fabrikam.com' } } -ExpectRemoved 'user:B' -NotMessage 'under behandling'
Test-Scenario 'Site: Guest Requests cannot be read' { $S.FailRequests = $true } -ExpectRemoved 'user:B' -Message 'Invitasjoner til gjesten kunne ikke kontrolleres'

# --- A site that is shared with everyone.
$everyoneText = 'Området er delt med alle. Gjesten kan fortsatt ha tilgang.'
$everyoneListed = { $S.Site.Users[[object]50] = 'c:0(.s|true' }
$everyone = { . $everyoneListed; $S.Site.DirectRoles[50] = 2 }
Test-Scenario 'Site: shared with everyone' { . $everyone } -ExpectRemoved 'user:B' -Message $everyoneText
Test-Scenario 'Site: shared with everyone, and an administrator is needed' { . $everyone; . $otherLogin } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Administrator -Message $everyoneText -Remaining 'samme e-postadresse'
Test-Scenario 'Site: shared with everyone, and the access cannot be read back' { . $everyone; $S.FailReadBack = $true } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Message $everyoneText -Remaining 'leses'
Test-Scenario 'Site: everyone except external users does not include guests' { $S.Site.Users[[object]50] = 'c:0-.f|rolemanager|spo-grid-all-users/00000000-0000-0000-0000-000000000000' } -ExpectRemoved 'user:B' -NotMessage 'delt med alle'
# SharePoint can list 'Everyone' as a user of a site it has no access to
Test-Scenario 'Site: everyone is listed, but has no access' { . $everyoneListed } -ExpectRemoved 'user:B' -NotMessage 'delt med alle'
Test-Scenario 'Site: shared with everyone through a group' { . $everyoneListed; $S.Site.Groups['Readers X'].Members = @(50) } -ExpectRemoved 'user:B' -Message $everyoneText
Test-Scenario 'Site: everyone is a site administrator' { . $everyoneListed; $S.Site.AdminIds = @(50) } -ExpectRemoved 'user:B' -Message $everyoneText
Test-Scenario 'Site: only a file is shared with everyone' { . $everyoneListed; $S.Site.DirectRoles[50] = 1; $S.Site.Groups['Limited Access System Group'].Members = @(50) } -ExpectRemoved 'user:B' -Message 'Filer eller mapper på området er delt med alle' -NotMessage 'Området er delt med alle'
Test-Scenario 'Site: the access of everyone cannot be read' { . $everyoneListed; $S.FailEveryone = $true } -ExpectRemoved 'user:B' -Message 'Det kunne ikke kontrolleres om området er delt med alle'
Test-Scenario 'SPGroup: shared with everyone is not mentioned' { . $everyone; . $readersX; Add-GuestTo 'Readers X' } -ExpectRemoved 'sp:Readers X' -NotMessage 'delt med alle'

# --- Direct permissions and older logins, which the message must not leave out.
Test-Scenario 'SPGroup: direct permissions on the site' { . $readersX; Add-GuestTo 'Readers X'; $S.Site.DirectRoles[30] = 2 } -ExpectRemoved 'sp:Readers X' -Message 'direkte tillatelser på området'
Test-Scenario 'SPGroup: site collection admin' { . $readersX; Add-GuestTo 'Readers X'; $S.Site.AdminIds = @(30) } -ExpectRemoved 'sp:Readers X' -Message 'direkte tillatelser på området'
Test-Scenario 'SPGroup: limited access means a shared file or folder' { . $readersX; Add-GuestTo 'Readers X'; $S.Site.DirectRoles[30] = 1 } -ExpectRemoved 'sp:Readers X' -Message 'delt direkte' -NotMessage 'direkte tillatelser'
Test-Scenario "SPGroup: another user's direct permissions" { . $readersX; Add-GuestTo 'Readers X'; $S.Site.DirectRoles[10] = 5 } -ExpectRemoved 'sp:Readers X' -NotMessage 'direkte'
Test-Scenario 'M365Group: direct permissions on the site' { $S.Item.RemovalScope = 'M365Group'; Set-GuestInM365Group; $S.Site.DirectRoles[30] = 3 } -ExpectRemoved "m365:$M365GroupId" -Message 'direkte tillatelser på området'
$secondLogin = { $S.Site.Users[[object]31] = 'i:0#.f|membership|old_fabrikam.com#ext#@contoso.onmicrosoft.com'; $S.Site.Emails[31] = 'guest@fabrikam.com' }
Test-Scenario 'SPGroup: an older login is also in the group' {
    . $readersX; . $secondLogin; $S.Site.Groups['Readers X'].Members = @(30, 31)
} -ExpectRemoved 'sp:Readers X' -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse' -Administrator
Test-Scenario 'SPGroup: an older login is on the site, but not in the group' { . $readersX; . $secondLogin; Add-GuestTo 'Readers X' } -ExpectRemoved 'sp:Readers X'
Test-Scenario 'Site: access through a group the creator owns is no job for an administrator' {
    $S.Site.Users[[object]40] = "c:0t.c|tenant|$SecGroupId"; $S.GuestGroups.groups = @($partners); $S.OwnerOf['id-owner'] = @($SecGroupId)
} -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Partnere Øst'
Test-Scenario 'Site: a retry can help with one of two things' {
    . $wholeSite; $S.Site.Users[[object]40] = "c:0t.c|tenant|$SecGroupId"; $S.GuestGroups.groups = @($partners); $S.Failing = @("sp:$LinkGroup")
} -ExpectRemoved "m365:$M365GroupId", 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Partnere Øst'

# --- The shared guest group, scope Site.
$sharedGroup = @{ id = $SharedGroupId; displayName = 'Alle gjester'; groupTypes = @() }
$otherM365 = @{ id = $OtherM365Id; displayName = 'Hemmelig prosjekt'; groupTypes = @('Unified') }
$shared = {
    $S.SharedGroup = 'Alle gjester'; $S.EntraGroups = @([pscustomobject]$sharedGroup)
    $S.MemberOf[$GuestId] = @($SharedGroupId); $S.GuestGroups.groups = @($sharedGroup)
    $S.Sites[$OtherUrl].Users.Remove([object]30)
    Add-Request
}
# The guest is in an ordinary group on site C
$onSiteC = { $S.Sites[$OtherUrl].Users[[object]30] = $GuestLogin; $S.Sites[$OtherUrl].Groups['Readers X'].Members = @(30); Add-Request $OtherUrl }
$gone = @('user:B', "m365:$SharedGroupId")
$kept = 'fellestilgang via gruppen «Alle gjester»'
$GuestGroup = 'STAT-GUEST-11'
Test-Scenario 'No other sites' { . $shared } -ExpectRemoved $gone -NotMessage 'fellestilgang'
Test-Scenario 'The group is given by id' { . $shared; $S.SharedGroup = $SharedGroupId } -ExpectRemoved $gone
Test-Scenario 'Access to site C' { . $shared; . $onSiteC } -ExpectRemoved 'user:B' -Message $kept -NotMessage 'sites/C'
Test-Scenario 'Access to site C, group given by id' { . $shared; . $onSiteC; $S.SharedGroup = $SharedGroupId } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Site C: only a sharing link' { . $shared; . $onSiteC; $S.Sites[$OtherUrl].Groups['Readers X'].Members = @(); $S.Sites[$OtherUrl].Groups[$LinkGroup].Members = @(30) } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Site C: only direct permissions' { . $shared; . $onSiteC; $S.Sites[$OtherUrl].Groups['Readers X'].Members = @(); $S.Sites[$OtherUrl].DirectRoles[30] = 1 } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Site C: only its Microsoft 365 group' { . $shared; Add-Request $OtherUrl; $S.Sites[$OtherUrl].GroupId = [guid]$OtherM365Id; $S.MemberOf[$GuestId] += $OtherM365Id } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Site C: only through another security group' {
    . $shared; Add-Request $OtherUrl; $S.GuestGroups.groups += $partners; $S.Sites[$OtherUrl].Users[[object]40] = "c:0t.c|tenant|$SecGroupId"
} -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Site C: only an older login' { . $shared; . $onSiteC; $S.Sites[$OtherUrl].Users[[object]30] = 'i:0#.f|membership|old_fabrikam.com#ext#@contoso.onmicrosoft.com' } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Site C: only through the shared group itself' { . $shared; Add-Request $OtherUrl; $S.Sites[$OtherUrl].Users[[object]40] = "c:0t.c|tenant|$SharedGroupId" } -ExpectRemoved $gone
Test-Scenario 'The shared group is the Microsoft 365 group of site C' { . $shared; Add-Request $OtherUrl; $S.Sites[$OtherUrl].GroupId = [guid]$SharedGroupId } -ExpectRemoved $gone
Test-Scenario 'A row for another host is never connected to' { . $shared; Add-Request 'https://example.com/sites/C'; $S.Sites['https://example.com/sites/C'] = New-FakeSite 'https://example.com/sites/C' '66666666-6666-6666-6666-666666666666' } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'A row for site C, but no access there any more' { . $shared; Add-Request $OtherUrl } -ExpectRemoved $gone
Test-Scenario 'Site C: the guest is still a user, without access' { . $shared; . $onSiteC; $S.Sites[$OtherUrl].Groups['Readers X'].Members = @() } -ExpectRemoved $gone
Test-Scenario 'An old row without a guest id' { . $shared; . $onSiteC; $S.GuestRequests[-1].GuestId = $null } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario "Another guest's row" { . $shared; . $onSiteC; $S.GuestRequests[-1].GuestId = $MemberId; $S.GuestRequests[-1].Title = 'other@fabrikam.com' } -ExpectRemoved $gone
Test-Scenario 'An old row without a guest id, and the guest has no e-mail' { . $shared; Add-Request $OtherUrl @{ GuestId = $null }; $S.GuestMail = $null } -ExpectRemoved 'user:B' -Message $kept
# Access can have been given before the request failed, for example when only the e-mail did
Test-Scenario 'A failed request for site C, where the guest has access' { . $shared; . $onSiteC; $S.GuestRequests[-1].Status = 'Failed' } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'A failed request for site C, where the guest has no access' { . $shared; Add-Request $OtherUrl @{ Status = 'Failed' } } -ExpectRemoved $gone
Test-Scenario 'A failed request that never got a guest id' { . $shared; Add-Request 'https://contoso.sharepoint.com/sites/unknown' @{ Status = 'Failed'; GuestId = $null } } -ExpectRemoved $gone
# Invitations that came while the runbook worked
function Add-NewRequest([hashtable] $Values = @{}) { Add-Request $OtherUrl (@{ Id = 900 } + $Values); $S.NewRequests = @($S.GuestRequests[-1]); $S.GuestRequests = @($S.GuestRequests | Select-Object -SkipLast 1) }
Test-Scenario 'An invitation arrives during the removal' { . $shared; Add-NewRequest @{ Status = 'Pending'; GuestId = $null; Created = $recent } } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'An invitation arrives and is done during the removal' { . $shared; Add-NewRequest } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'An invitation for another guest arrives during the removal' { . $shared; Add-NewRequest @{ Status = 'Pending'; GuestId = $null; Title = 'other@fabrikam.com'; Created = $recent } } -ExpectRemoved $gone
Test-Scenario 'The same site with other case and a trailing slash' { . $shared; Add-Request 'https://contoso.sharepoint.com/Sites/b/' } -ExpectRemoved $gone
Test-Scenario 'In another Microsoft 365 group' { . $shared; $S.GuestGroups.groups += $otherM365 } -ExpectRemoved 'user:B' -Message $kept -NotMessage 'Hemmelig'
Test-Scenario 'In another security group only' { . $shared; $S.GuestGroups.groups += $partners } -ExpectRemoved $gone
Test-Scenario 'The shared group is a Microsoft 365 group' { . $shared; $S.GuestGroups.groups = @(@{ id = $SharedGroupId; displayName = 'Alle gjester'; groupTypes = @('Unified') }) } -ExpectRemoved $gone
Test-Scenario 'Site C is deleted' { . $shared; Add-Request $OtherUrl; $S.Sites.Remove($OtherUrl) } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Site C cannot be read' { . $shared; Add-Request $OtherUrl; $S.Sites[$OtherUrl].Unreadable = $true } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'A row for a subsite' { . $shared; Add-Request "$OtherUrl/sub"; $S.Sites["$OtherUrl/sub"] = $S.Sites[$OtherUrl] } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'A row without an address' { . $shared; Add-Request '' } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Guest Requests cannot be read' { . $shared; $S.FailRequests = $true } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'Guest Requests is not given' { . $shared } -ExpectRemoved 'user:B' -Message $kept -Overrides @{ guestRequestsListId = '' }
Test-Scenario 'The group list is empty' { . $shared; $S.GuestGroups = $null } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'The group list is incomplete' { . $shared; $S.GuestGroups.complete = $false } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'The guest still has access to the site' { . $shared; $S.Ignored = @('user:B') } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'brukerlisten' -Message $kept
Test-Scenario 'The shared group has access to the site and is kept' { . $shared; . $onSiteC; $S.Site.Users[[object]40] = "c:0t.c|tenant|$SharedGroupId" } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'The guest is not in the shared group' { . $shared; . $onSiteC; $S.MemberOf[$GuestId] = @(); $S.GuestGroups.groups = @() } -ExpectRemoved 'user:B' -NotMessage 'fellestilgang'
Test-Scenario 'Removal from the shared group fails' { . $shared; $S.Failing = @("m365:$SharedGroupId") } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Alle gjester'
Test-Scenario 'Removal from the shared group is refused' { . $shared; $S.Failing = @("m365:$SharedGroupId"); $S.FailureText = 'Insufficient privileges to complete the operation.' } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Alle gjester' -Administrator
Test-Scenario 'Still in the shared group afterwards' { . $shared; $S.Ignored = @("m365:$SharedGroupId") } -ExpectRemoved $gone -ExpectStatus 'PartiallyRemoved' -Remaining 'Alle gjester'
$viaOther = 'via en annen gruppe'
Test-Scenario 'In the shared group only through another group' { . $shared; $S.MemberOf[$GuestId] = @(); $S.NestedIn = @($SharedGroupId) } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining $viaOther -Administrator
Test-Scenario 'In the shared group both directly and through another group' { . $shared; $S.NestedIn = @($SharedGroupId) } -ExpectRemoved $gone -ExpectStatus 'PartiallyRemoved' -Remaining 'Alle gjester'
$underWay = 'under behandling'
Test-Scenario 'An invitation to site C is pending' { . $shared; Add-Pending $OtherUrl } -ExpectRemoved 'user:B' -Message $kept, $underWay -NotMessage 'sites/C', 'dette området'
Test-Scenario 'An invitation to site C is pending, found by the guest id' { . $shared; Add-Pending $OtherUrl @{ Title = 'x@example.com'; GuestId = $GuestId.ToUpperInvariant() } } -ExpectRemoved 'user:B' -Message $kept
foreach ($title in 'second@fabrikam.com', 'GUEST@fabrikam.com ', $GuestUpn, 'alias@fabrikam.com') {
    Test-Scenario "An invitation to site C is pending, for '$title'" {
        . $shared; $S.GuestMail = 'new@fabrikam.com'; $S.OtherMails = @('second@fabrikam.com'); Add-Request $TargetUrl @{ Title = 'alias@fabrikam.com' }; Add-Pending $OtherUrl @{ Title = $title }
    } -ExpectRemoved 'user:B' -Message $kept
}
Test-Scenario 'An invitation to this site is pending' { . $shared; Add-Pending $TargetUrl } -ExpectRemoved 'user:B' -Message $kept, $pendingHere
Test-Scenario 'A pending invitation without a date' { . $shared; Add-Pending $OtherUrl @{ Created = $null } } -ExpectRemoved 'user:B' -Message $kept
Test-Scenario 'An invitation to site C has been pending for more than a day' { . $shared; Add-Pending $OtherUrl @{ Created = $old } } -ExpectRemoved $gone
Test-Scenario 'An invitation for another guest is pending' { . $shared; Add-Pending $OtherUrl @{ Title = 'other@fabrikam.com' } } -ExpectRemoved $gone
Test-Scenario 'No group has the name' { . $shared; $S.EntraGroups = @() } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Alle gjester' -Administrator
Test-Scenario 'Two groups have the name' { . $shared; $S.EntraGroups += [pscustomobject]$sharedGroup } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Alle gjester' -Administrator
Test-Scenario 'Scope SPGroup' { . $shared; . $readersX; Add-GuestTo 'Readers X' } -ExpectRemoved 'sp:Readers X'
Test-Scenario 'Scope M365Group' { . $shared; $S.Item.RemovalScope = 'M365Group'; $S.Site.GroupId = [guid]$M365GroupId; $S.MemberOf[$GuestId] += $M365GroupId } -ExpectRemoved "m365:$M365GroupId"
Test-Scenario 'guestEntraGroup is not set' { . $shared; . $onSiteC; $S.SharedGroup = '' } -ExpectRemoved 'user:B' -NotMessage 'fellestilgang'

# --- Scope Account.
$GuestGroup = 'STAT-GUEST-12'
$account = {
    . $shared
    $S.Item.RemovalScope = 'Account'; $S.Settings.EnableGuestAccountDeletion = 'true'
    $S.GuestRequests[0].InviteRedeemUrl = 'https://login.microsoftonline.com/redeem?rd=x'
}
# Only the site the request is for. The shared group follows the rules above.
$refused = @{ ExpectStatus = 'PartiallyRemoved'; Administrator = $true; Remaining = 'Kontoen er ikke slettet' }
Test-Scenario 'No other sites, and Bestillingsportalen made the account' { . $account } -ExpectRemoved $gone -DeleteAccount
Test-Scenario 'No shared guest group' { . $account; $S.SharedGroup = ''; $S.GuestGroups.groups = @() } -ExpectRemoved 'user:B' -DeleteAccount
Test-Scenario 'The creator owns site C and the other groups' {
    . $account; . $onSiteC; $S.GuestGroups.groups += $otherM365; $S.MemberOf[$GuestId] += $OtherM365Id; $S.OwnerOf['id-owner'] = @($OtherM365Id)
} -ExpectRemoved 'user:B', 'user:C', "m365:$OtherM365Id", "m365:$SharedGroupId" -DeleteAccount
Test-Scenario 'The creator owns site C, but not as owner of its group' {
    . $account; . $onSiteC; $S.Sites[$OtherUrl].GroupId = [guid]$OtherM365Id; $S.GuestGroups.groups += $otherM365; $S.MemberOf[$GuestId] += $OtherM365Id
} -ExpectRemoved 'user:B', "m365:$OtherM365Id", 'user:C', "m365:$SharedGroupId" -DeleteAccount
Test-Scenario 'The group of an owned site C has access to site B' {
    . $account; . $onSiteC; $S.Sites[$OtherUrl].GroupId = [guid]$OtherM365Id; $S.GuestGroups.groups += $otherM365; $S.MemberOf[$GuestId] += $OtherM365Id
    $S.Site.Users[[object]40] = "c:0o.c|federateddirectoryclaimprovider|$OtherM365Id"
} -ExpectRemoved 'user:B', "m365:$OtherM365Id", 'user:C', "m365:$SharedGroupId" -DeleteAccount
Test-Scenario 'The shared group is the Microsoft 365 group of site C, and is left last' { . $account; . $onSiteC; $S.Sites[$OtherUrl].GroupId = [guid]$SharedGroupId } -ExpectRemoved 'user:B', 'user:C', "m365:$SharedGroupId" -DeleteAccount
Test-Scenario 'The creator does not own site C, but the guest has no access there' { . $account; Add-Request $OtherUrl; $S.Sites[$OtherUrl].OwnerGroupUsers = @() } -ExpectRemoved $gone -DeleteAccount

Test-Scenario 'EnableGuestAccountDeletion is false' { . $account; $S.Settings.EnableGuestAccountDeletion = 'false' } -ExpectError 'not turned on'
Test-Scenario 'EnableGuestAccountDeletion is missing' { . $account; $S.Settings.Remove('EnableGuestAccountDeletion') } -ExpectError 'not turned on'
Test-Scenario 'EnableGuestRemoval is false' { . $account; $S.Settings.EnableGuestRemoval = 'false' } -ExpectError 'not turned on'
Test-Scenario 'The creator does not own the site itself' { . $account; $S.Item.Author.Name = $StrangerLogin } -ExpectError 'Only owners of the site'

Test-Scenario 'The creator does not own site C' { . $account; . $onSiteC; $S.Sites[$OtherUrl].OwnerGroupUsers = @() } -ExpectRemoved 'user:B' @refused -Message 'som du ikke eier', $kept -NotMessage 'sites/C'
# The guest is on site C only as a member of the Microsoft 365 group of site B
$groupOfB = {
    $S.Site.GroupId = [guid]$M365GroupId; $S.MemberOf[$GuestId] += $M365GroupId
    $S.GuestGroups.groups += @{ id = $M365GroupId; displayName = 'B'; groupTypes = @('Unified') }
    Add-Request $OtherUrl; $S.Sites[$OtherUrl].Users[[object]40] = "c:0o.c|federateddirectoryclaimprovider|$M365GroupId"
}
Test-Scenario 'The creator does not own site C, where the group of site B has access' { . $account; . $groupOfB; $S.Sites[$OtherUrl].OwnerGroupUsers = @() } -ExpectRemoved "m365:$M365GroupId", 'user:B', "m365:$SharedGroupId" @refused -Message 'som du ikke eier' -NotMessage 'sites/C'
Test-Scenario 'The creator owns site C, where the group of site B has access' { . $account; . $groupOfB } -ExpectRemoved "m365:$M365GroupId", 'user:B', "m365:$SharedGroupId" -DeleteAccount
Test-Scenario 'Site C is deleted' { . $account; Add-Request $OtherUrl; $S.Sites.Remove($OtherUrl) } -ExpectRemoved 'user:B' @refused -Message 'kunne kontrolleres' -NotMessage 'sites/C'
Test-Scenario 'Site C cannot be read' { . $account; Add-Request $OtherUrl; $S.Sites[$OtherUrl].Unreadable = $true } -ExpectRemoved 'user:B' @refused -Message 'kunne kontrolleres' -NotMessage 'sites/C'
Test-Scenario 'Guest Requests cannot be read' { . $account; $S.FailRequests = $true } -ExpectRemoved 'user:B' @refused -Message 'kunne kontrolleres'
Test-Scenario 'The creator does not own another Microsoft 365 group' { . $account; $S.GuestGroups.groups += $otherM365 } -ExpectRemoved 'user:B' @refused -Message 'som du ikke eier' -NotMessage 'Hemmelig'
Test-Scenario 'The guest is in another security group' { . $account; $S.GuestGroups.groups += $partners } -ExpectRemoved $gone @refused -Message 'sikkerhetsgruppe' -NotMessage 'Partnere'
Test-Scenario 'The guest is in a security group the creator owns' { . $account; $S.GuestGroups.groups += $partners; $S.OwnerOf['id-owner'] = @($SecGroupId) } -ExpectRemoved $gone @refused -Message 'sikkerhetsgruppe'
Test-Scenario 'The group list is unknown' { . $account; $S.GuestGroups = $null } -ExpectRemoved 'user:B' @refused -Message 'gruppene'
Test-Scenario 'The group list is incomplete' { . $account; $S.GuestGroups.complete = $false } -ExpectRemoved 'user:B' @refused -Message 'gruppene'
Test-Scenario 'The shared group is not found' { . $account; $S.EntraGroups = @() } -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Administrator -Remaining 'Kontoen er ikke slettet', 'Alle gjester'
Test-Scenario 'An older login on site B' { . $account; . $secondLogin } -ExpectRemoved 'user:B' @refused -Message 'samme e-postadresse'
Test-Scenario 'An older login on site C' { . $account; . $onSiteC; $S.Sites[$OtherUrl].Users[[object]30] = 'i:0#.f|membership|old_fabrikam.com#ext#@contoso.onmicrosoft.com' } -ExpectRemoved 'user:B' @refused -Message 'samme e-postadresse'
# Sites the runbook never touches
Test-Scenario 'Known site: the Bestillingsportalen site' { . $account; Add-Request $RequestsUrl } -ExpectRemoved 'user:B' @refused -Message 'som ikke kan behandles'
Test-Scenario 'Known site: OneDrive, never connected to' { . $account; Add-Request 'https://contoso-my.sharepoint.com/personal/x' } -ExpectRemoved 'user:B' @refused -Message 'som ikke kan behandles'
foreach ($template in 'SPSPERS', 'TENANTADMIN', 'APPCATALOG') {
    Test-Scenario "Known site with template $template" { . $account; . $onSiteC; $S.Sites[$OtherUrl].WebTemplate = $template } -ExpectRemoved 'user:B' @refused -Message 'som ikke kan behandles'
}
Test-Scenario 'In the Microsoft 365 group of the Bestillingsportalen site' {
    . $account; $S.Sites[$RequestsUrl].GroupId = [guid]$OtherM365Id; $S.GuestGroups.groups += $otherM365; $S.OwnerOf['id-owner'] = @($OtherM365Id)
} -ExpectRemoved 'user:B' @refused -Message 'som ikke kan behandles'
# Invitations that are not finished, and an account that is already deleted
Test-Scenario 'An invitation to site C is pending' { . $account; Add-Pending $OtherUrl } -ExpectRemoved 'user:B' @refused -Message $underWay, $kept -NotMessage 'sites/C'
Test-Scenario 'An invitation to this site is pending' { . $account; Add-Pending $TargetUrl } -ExpectRemoved 'user:B' @refused -Message $underWay, $pendingHere, $kept
Test-Scenario 'An invitation has been pending for more than a day' { . $account; Add-Pending $OtherUrl @{ Created = $old } } -ExpectRemoved $gone -DeleteAccount
Test-Scenario 'An invitation arrives during the removal' { . $account; Add-NewRequest @{ Status = 'Pending'; GuestId = $null; Created = $recent } } -ExpectRemoved 'user:B' @refused -Message $underWay, $kept
Test-Scenario 'An invitation arrives and is done during the removal' { . $account; Add-NewRequest } -ExpectRemoved 'user:B' @refused -Message 'ny invitasjon', $kept -NotMessage 'sites/C'
Test-Scenario 'A failed request for site C, which the creator does not own' { . $account; . $onSiteC; $S.GuestRequests[-1].Status = 'Failed'; $S.Sites[$OtherUrl].OwnerGroupUsers = @() } -ExpectRemoved 'user:B' @refused -Message 'som du ikke eier' -NotMessage 'sites/C'
foreach ($id in $GuestId, $GuestUpn) {
    Test-Scenario "Run twice, and the account was deleted the first time ($id)" {
        . $account; $S.Item.GuestUserId = $id
        $first = ("$(@(Invoke-Runbook)[-1])" -replace '^##RESULT##') | ConvertFrom-Json
        if (-not $first.deleteAccount) { throw 'The first run did not allow the deletion' }
        . $noAccount; $S.Removed.Clear()
    } -ExpectRemoved @() -AccountGone -Message $goneText
}
Test-Scenario 'The site is shared with everyone' { . $account; . $everyone } -ExpectRemoved $gone -DeleteAccount -Message $everyoneText
# What does not prove that Bestillingsportalen made the account
$noProof = 'at Bestillingsportalen opprettet kontoen'
Test-Scenario 'No row has a redeem URL' { . $account; $S.GuestRequests[0].InviteRedeemUrl = '' } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'No rows at all' { . $account; $S.GuestRequests = @() } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'Forged: the creator of the row wrote it last' { . $account; $S.GuestRequests[0].EditorId = 10 } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'Forged: an extra row by the creator' { . $account; $S.GuestRequests[0].InviteRedeemUrl = ''; Add-Request $TargetUrl @{ InviteRedeemUrl = 'x'; AuthorId = 10; EditorId = 10 } } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'Forged: written while the invitation ran, so the Logic App wrote last' { . $account; $S.GuestCreated = '2026-04-30T10:00:00Z' } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'The account was made long after the request' { . $account; $S.GuestCreated = '2026-05-03T10:00:00Z' } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'Nobody knows when the account was made' { . $account; $S.GuestCreated = $null } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'The row has no editor' { . $account; $S.GuestRequests[0].EditorId = $null } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'The row with the redeem URL failed' { . $account; $S.GuestRequests[0].Status = 'Failed' } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'The row with the redeem URL is for an earlier account' { . $account; $S.GuestRequests[0].GuestId = $MemberId } -ExpectRemoved $gone @refused -Message $noProof
Test-Scenario 'The row with the redeem URL has no guest id' { . $account; $S.GuestRequests[0].GuestId = '' } -ExpectRemoved $gone @refused -Message $noProof
# The checks pass, but a removal fails. A retry can help, so no administrator.
$failed = @{ ExpectStatus = 'PartiallyRemoved'; Remaining = 'Kontoen er ikke slettet' }
Test-Scenario 'Removal from site C fails' { . $account; . $onSiteC; $S.Failing = @('user:C') } -ExpectRemoved 'user:B' @failed -Message $kept
Test-Scenario 'Still on site C afterwards' { . $account; . $onSiteC; $S.Ignored = @('user:C') } -ExpectRemoved 'user:B', 'user:C' @failed
Test-Scenario 'Removal from site B fails' { . $account; . $onSiteC; $S.Failing = @('user:B') } -ExpectRemoved 'user:C' @failed
Test-Scenario 'Site B cannot be read back' { . $account; $S.FailReadBack = $true } -ExpectRemoved 'user:B' @failed
Test-Scenario 'Removal from another Microsoft 365 group fails' {
    . $account; $S.GuestGroups.groups += $otherM365; $S.MemberOf[$GuestId] += $OtherM365Id; $S.OwnerOf['id-owner'] = @($OtherM365Id); $S.Failing = @("m365:$OtherM365Id")
} -ExpectRemoved 'user:B' @failed
Test-Scenario 'Still in another Microsoft 365 group afterwards' {
    . $account; $S.GuestGroups.groups += $otherM365; $S.MemberOf[$GuestId] += $OtherM365Id; $S.OwnerOf['id-owner'] = @($OtherM365Id); $S.Ignored = @("m365:$OtherM365Id")
} -ExpectRemoved 'user:B', "m365:$OtherM365Id" @failed
Test-Scenario 'Removal from the shared group fails' { . $account; $S.Failing = @("m365:$SharedGroupId") } -ExpectRemoved 'user:B' @failed
Test-Scenario 'Not allowed, and a retry can help with site B' { . $account; $S.GuestGroups.groups += $partners; $S.Failing = @('user:B') } -ExpectRemoved @() @failed -Message 'sikkerhetsgruppe'

# --- Two removals of the same guest at the same time. The other one was first, so the guest
#     is gone, and that is not a failure. The shared group must not be kept because of it.
$GuestGroup = 'STAT-GUEST-24'
foreach ($when in @{ GoneAtRead = 1 }, @{ GoneAtRead = 2 }, @{ GoneAtRemoval = $true }) {
    $what = "$($when.Keys)=$($when.Values)"
    Test-Scenario "Another removal was first ($what)" { foreach ($k in $when.Keys) { $S[$k] = $when[$k] } } -ExpectRemoved @() -NotMessage 'odata.error', 'Unable to find'
    Test-Scenario "Another removal was first, with the shared group ($what)" { . $shared; foreach ($k in $when.Keys) { $S[$k] = $when[$k] } } -ExpectRemoved "m365:$SharedGroupId" -NotMessage 'fellestilgang'
}
Test-Scenario 'The user is not found, but is still on the site' { $S.Failing = @('user:B'); $S.FailureText = 'Unable to find user' } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining 'fortsatt i brukerlisten'

# --- SharePoint does not answer. Reading again is safe, and one lost answer must not stop a removal.
$GuestGroup = 'STAT-GUEST-22'
Test-Scenario 'The first call gets no answer' { $S.Timeouts = 1 } -ExpectRemoved 'user:B'
Test-Scenario 'Two calls get no answer' { $S.Timeouts = 2 } -ExpectRemoved 'user:B'
Test-Scenario 'SharePoint never answers' { $S.Timeouts = 99 } -ExpectError 'A task was canceled'
