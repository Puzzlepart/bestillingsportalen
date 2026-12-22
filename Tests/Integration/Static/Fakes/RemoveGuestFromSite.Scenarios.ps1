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
        GuestRequests = @()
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
        GuestMail     = 'guest@fabrikam.com'
        UserPageSize  = 5000
        HideMembers   = $false   # Graph does not show the members of the groups
        FailReadBack  = $false
        Removed       = [System.Collections.Generic.List[string]]::new()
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
# Waiting for Entra ID to catch up takes no time in the tests
function global:Start-Sleep { }

function global:Connect-PnPOnline { param($Url, [switch]$ManagedIdentity, [switch]$ReturnConnection)
    $site = $global:S.Sites[$Url.TrimEnd('/')]
    if (-not $site) { throw "Cannot connect to $Url" }
    if ($ReturnConnection) { return [pscustomobject]@{ Site = $site } }
    $global:S.Current = $site }
function global:Get-PnPSite { param($Includes, $Connection)
    $site = if ($Connection) { $Connection.Site } else { $global:S.Current }
    return [pscustomobject]@{ Id = $site.SiteId; GroupId = $site.GroupId; Url = $site.Url } }
function global:Get-PnPWeb { param($Includes, $Connection)
    $site = if ($Connection) { $Connection.Site } else { $global:S.Current }
    return [pscustomobject]@{ WebTemplate = $site.WebTemplate } }
function global:Invoke-PnPSPRestMethod { param($Url, $Connection)
    $s = $global:S
    $site = if ($Connection) { $Connection.Site } else { $s.Current }
    $isRequestsSite = $site.Url -eq 'https://contoso.sharepoint.com/sites/bestillingsportalen'
    if ($s.FailReadBack -and $s.Removed.Count -gt 0) { throw 'Simulated read failure' }
    switch -Regex ($Url) {
        "lists\(guid'aaaaaaaa-[^']+'\)/items\(7\)" { if ($isRequestsSite) { return $s.Item }; throw '404 list' }
        "lists\(guid'bbbbbbbb-[^']+'\)/items\?" { if ($isRequestsSite) { return [pscustomobject]@{ value = @($s.GuestRequests) } }; throw '404 list' }
        "lists/getbytitle\('Provisioning Request Settings'\)/items\?.*Title eq '([^']+)'" {
            if (-not $isRequestsSite) { throw '404 list' }
            $name = $Matches[1]
            if (-not $s.Settings.ContainsKey($name)) { return [pscustomobject]@{ value = @() } }
            return [pscustomobject]@{ value = @([pscustomobject]@{ Title = $name; Value = $s.Settings[$name] }) } }
        'siteusers\?\$filter=IsSiteAdmin' { return [pscustomobject]@{ value = @($site.SiteAdmins | ForEach-Object { [pscustomobject]@{ LoginName = $_ } }) } }
        'associatedownergroup/users' { return [pscustomobject]@{ value = @($site.OwnerGroupUsers | ForEach-Object { [pscustomobject]@{ LoginName = $_ } }) } }
        'associatedownergroup\?' { if ($site.HasOwnerGroup) { return [pscustomobject]@{ Id = 3 } }; throw '404' }
        '/_api/web/siteusers\?' {
            $skip = if ($Url -match 'skip=(\d+)') { [int]$Matches[1] } else { 0 }
            $all = @($site.Users.Keys | ForEach-Object { [pscustomobject]@{ Id = $_; LoginName = $site.Users[[object]$_]; Email = $site.Emails[$_] } })
            # As in SharePoint, a property that is not selected is not there
            if ($Url -match 'select=' -and $Url -notmatch 'select=[^&]*Email') { $all = @($all | Select-Object Id, LoginName) }
            $page = [ordered]@{ value = @($all | Select-Object -Skip $skip -First $s.UserPageSize) }
            if ($skip + $s.UserPageSize -lt $all.Count) { $page['odata.nextLink'] = "$($site.Url)/_api/web/siteusers?skip=$($skip + $s.UserPageSize)" }
            return [pscustomobject]$page }
        'getuserbyid\((\d+)\)/groups' {
            $id = [int]$Matches[1]
            return [pscustomobject]@{ value = @($site.Groups.Keys | Where-Object { $site.Groups[$_].Members -contains $id } | ForEach-Object { [pscustomobject]@{ Id = $site.Groups[$_].Id; Title = $_ } }) } }
        '/_api/web/sitegroups\?' { return [pscustomobject]@{ value = @($site.Groups.Keys | ForEach-Object { [pscustomobject]@{ Id = $site.Groups[$_].Id; Title = $_ } }) } }
        default { throw "Unexpected REST call: $Url" }
    } }
function global:Invoke-PnPGraphMethod { param($Url, $Method = 'Get', $Content)
    $s = $global:S
    switch -Regex ("$Method $Url") {
        '^Get v1\.0/users/([^/?]+)\?\$select=id' {
            $user = Find-FakeUser ([uri]::UnescapeDataString($Matches[1]))
            return [pscustomobject]@{ id = $user.Id; userType = $user.UserType; mail = $s.GuestMail; userPrincipalName = $user.Upn } }
        '^Get v1\.0/groups/([^/]+)/owners' {
            $groupId = $Matches[1]
            return [pscustomobject]@{ value = @($s.OwnerOf.Keys | Where-Object { $s.OwnerOf[$_] -contains $groupId } | ForEach-Object { [pscustomobject]@{ id = $_ } }) } }
        '^Post v1\.0/users/([^/]+)/checkMemberGroups$' {
            $ids = @(@($s.MemberOf[$Matches[1]]) | Where-Object { -not $s.HideMembers -and $Content.groupIds -contains $_ })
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
    $id = $site.Users.Keys | Where-Object { $site.Users[[object]$_] -eq $Identity }
    if (-not $id) { throw 'User cannot be found' }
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
        requestItemId = '7'; guestEntraGroup = ''
        guestGroupsBase64 = $(if ($null -eq $groups) { '' } else { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($groups | ConvertTo-Json -Depth 5))) })
    }
    foreach ($k in $Overrides.Keys) { $p[$k] = $Overrides[$k] }
    & $RunbookPath @p
}

$results = [System.Collections.Generic.List[object]]::new()
# ExpectError: refused, and nothing is removed. Otherwise the removals, in order, and the result
# line. Each Message and Remaining text must be in the message or in one of the remaining lines.
function Test-Scenario([string] $Name, [scriptblock] $Arrange, [string] $ExpectError, [string[]] $ExpectRemoved, [string] $ExpectStatus = 'Removed', [string[]] $Message, [string[]] $NotMessage, [string[]] $Remaining, [hashtable] $Overrides = @{}) {
    New-State
    . $Arrange
    $err = $null; $out = $null; $result = $null
    try { $out = @(Invoke-Runbook $Overrides) } catch { $err = $_.Exception.Message }
    $removed = @($global:S.Removed)
    $why = @()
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
            if ($result.guestId -ne $GuestId) { $why += "guestId '$($result.guestId)'" }
            if ($result.deleteAccount -isnot [bool] -or $result.deleteAccount) { $why += "deleteAccount '$($result.deleteAccount)'" }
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
Test-Scenario 'The user is gone from Entra ID' { $S.Users.Remove($GuestUpn.ToLowerInvariant()) } -ExpectError 'was not found in Entra ID'

Test-Scenario 'OneDrive URL' { $S.Item.SiteUrl = 'https://contoso-my.sharepoint.com/personal/x' } -ExpectError "cannot be removed from 'https://contoso-my.sharepoint.com/personal/x': OneDrive"
Test-Scenario 'Admin center URL' { $S.Item.SiteUrl = 'https://contoso-admin.sharepoint.com' } -ExpectError "cannot be removed from 'https://contoso-admin.sharepoint.com': OneDrive and the SharePoint admin center"
Test-Scenario 'http URL' { $S.Item.SiteUrl = 'http://contoso.sharepoint.com/sites/B' } -ExpectError 'not an https URL'
Test-Scenario 'The Bestillingsportalen site' { $S.Item.SiteUrl = $RequestsUrl } -ExpectError 'cannot be removed from the Bestillingsportalen site itself'
Test-Scenario 'App catalog' { $S.Site.WebTemplate = 'APPCATALOG' } -ExpectError "cannot be removed from '$TargetUrl': OneDrive, the SharePoint admin center and app catalogs"
Test-Scenario 'OneDrive by template' { $S.Site.WebTemplate = 'SPSPERS' } -ExpectError "cannot be removed from '$TargetUrl': OneDrive"

Test-Scenario 'Unknown scope' { $S.Item.RemovalScope = 'Tenant' } -ExpectError 'Unknown scope'
Test-Scenario 'Empty scope' { $S.Item.RemovalScope = '' } -ExpectError 'Unknown scope'
Test-Scenario 'Account is not supported yet' { $S.Item.RemovalScope = 'Account'; $S.Settings.EnableGuestAccountDeletion = 'true' } -ExpectError 'Unknown scope'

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
    } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining $graphError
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
Test-Scenario 'Site: only the e-mail matches, so the user is left and reported' { . $otherLogin; Add-GuestTo 'Readers X' } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse'
Test-Scenario 'Site: e-mail match on a one-time code login' { $S.Site.Users[[object]30] = 'i:0#.f|membership|urn%3aspo%3aguest#guest@fabrikam.com' } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse'
Test-Scenario 'Site: a second guest user with the same e-mail is reported' {
    $S.Site.Users[[object]31] = 'i:0#.f|membership|old_fabrikam.com#ext#@contoso.onmicrosoft.com'; $S.Site.Emails[31] = 'guest@fabrikam.com'
} -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse'
Test-Scenario 'Site: another guest with another e-mail is not reported' { . $otherLogin; $S.Site.Emails[30] = 'other@fabrikam.com' } -ExpectRemoved @()
Test-Scenario 'Site: an internal user with the same e-mail is not reported' { $S.Site.Users[[object]30] = $StrangerLogin } -ExpectRemoved @()
Test-Scenario 'Site: users without an e-mail do not match a guest without one' { . $otherLogin; $S.Site.Emails[30] = ''; $S.GuestMail = $null } -ExpectRemoved @()
Test-Scenario 'SPGroup: only the e-mail matches, so the user is left and reported' { . $readersX; . $otherLogin; Add-GuestTo 'Readers X' } -ExpectRemoved @() -ExpectStatus 'PartiallyRemoved' -Remaining 'samme e-postadresse'
Test-Scenario 'Site: one step fails, the rest goes on' { . $wholeSite; $S.Failing = @("m365:$M365GroupId") } -ExpectRemoved "sp:$LinkGroup", 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining "Simulated failure for m365:$M365GroupId"
Test-Scenario 'Site: a failed sharing link is reported even when the user is gone' { . $wholeSite; $S.Failing = @("sp:$LinkGroup") } -ExpectRemoved "m365:$M365GroupId", 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Simulated failure for sp:'

$partners = @{ id = $SecGroupId; displayName = 'Partnere Øst ##RESULT##'; groupTypes = @() }
Test-Scenario 'Site: another Entra group has access' {
    $S.Site.Users[[object]40] = "c:0t.c|tenant|$SecGroupId"; $S.GuestGroups.groups = @($partners)
} -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Partnere Øst'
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
} -ExpectRemoved 'user:B' -ExpectStatus 'PartiallyRemoved' -Remaining 'Partnere Øst' -Message $unknownAccess
Test-Scenario 'Site: a group without an id' { $S.GuestGroups.groups = @(@{ id = ''; displayName = 'X'; groupTypes = @() }) } -ExpectRemoved 'user:B' -Message $unknownAccess
