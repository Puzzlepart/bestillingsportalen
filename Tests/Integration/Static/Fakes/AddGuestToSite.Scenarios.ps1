# Scenarios for Source/Runbooks/AddGuestToSite.ps1 (GHSA-gh2j-hpwr-4jjg), dot-sourced by
# GuestRequests.Tests.ps1 with $RunbookPath set. Every PnP command the runbook calls is
# replaced with a global function over an in-memory fake tenant ($global:S). Each scenario
# runs the runbook and checks what it refuses and what access it grants. The results are in
# $results, one per scenario, with the catalog ID of the test that checks it in Group.
# GuestRequests.Tests.ps1 removes the fake functions again in AfterAll.

$OwnersGroupId = 3; $MembersGroupId = 5; $VisitorsGroupId = 4
$M365GroupId = '11111111-1111-1111-1111-111111111111'
$SecGroupId = '22222222-2222-2222-2222-222222222222'
$ListId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
$TargetUrl = 'https://contoso.sharepoint.com/sites/B'
$RequestsUrl = 'https://contoso.sharepoint.com/sites/bestillingsportalen'
$OwnerLogin = 'i:0#.f|membership|owner@contoso.com'
$AttackerLogin = 'i:0#.f|membership|attacker@contoso.com'

# BasePermissions as SharePoint REST returns them.
$PermFull = @{ High = '2147483647'; Low = '4294967295' }
$PermEdit = @{ High = '432'; Low = '1011030767' }        # Edit: no ManagePermissions
$PermRead = @{ High = '176'; Low = '138612833' }
$PermManagePerms = @{ High = '0'; Low = "$(0x02000000 -bor 0x1)" } # custom: ManagePermissions

function New-Role($kind, $perm, $name) { [pscustomobject]@{ RoleTypeKind = $kind; BasePermissions = [pscustomobject]$perm; Name = $name } }

function New-State {
    $global:S = @{
        Item              = [pscustomobject]@{
            Id = 7; Title = 'guest@fabrikam.com'; SiteUrl = $TargetUrl
            M365GroupRole = 'None'; SPGroupAction = 'None'; SPGroupName = $null; SPPermissionLevel = $null
            AuthorId = 10; RequestedById = 10; Author = [pscustomobject]@{ Name = $AttackerLogin }
        }
        RequestsSiteId    = [guid]'99999999-9999-9999-9999-999999999999'
        TargetSiteId      = [guid]'88888888-8888-8888-8888-888888888888'
        GroupId           = [guid]::Empty
        WebTemplate       = 'STS'
        SiteAdmins        = @('i:0#.f|membership|admin@contoso.com')
        OwnerGroupUsers   = @('i:0#.f|membership|someoneelse@contoso.com')
        HasOwnerGroup     = $true
        M365Owners        = @()   # object ids
        UserIds           = @{ 'owner@contoso.com' = 'id-owner'; 'attacker@contoso.com' = 'id-attacker'; 'guest_fabrikam.com#ext#@contoso.onmicrosoft.com' = 'id-guest' }
        MemberOf          = @{}   # object id -> group ids (transitive)
        Groups            = @{
            'B Owners'   = [pscustomobject]@{ Id = $OwnersGroupId; Title = 'B Owners' }
            'B Members'  = [pscustomobject]@{ Id = $MembersGroupId; Title = 'B Members' }
            'B Visitors' = [pscustomobject]@{ Id = $VisitorsGroupId; Title = 'B Visitors' }
            'Readers X'  = [pscustomobject]@{ Id = 20; Title = 'Readers X' }
            'LibAdmins'  = [pscustomobject]@{ Id = 21; Title = 'LibAdmins' }
            'PermMgrs'   = [pscustomobject]@{ Id = 22; Title = 'PermMgrs' }
        }
        WebAssignments    = @(
            [pscustomobject]@{ PrincipalId = $OwnersGroupId; RoleDefinitionBindings = @(New-Role 5 $PermFull 'Full kontroll') }
            [pscustomobject]@{ PrincipalId = $MembersGroupId; RoleDefinitionBindings = @(New-Role 6 $PermEdit 'Redigering') }
            [pscustomobject]@{ PrincipalId = $VisitorsGroupId; RoleDefinitionBindings = @(New-Role 2 $PermRead 'Lese') }
            [pscustomobject]@{ PrincipalId = 20; RoleDefinitionBindings = @(New-Role 2 $PermRead 'Lese') }
            [pscustomobject]@{ PrincipalId = 22; RoleDefinitionBindings = @(New-Role 0 $PermManagePerms 'Tilgangsstyrer') }
        )
        ListAssignments   = @{
            'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' = @(
                [pscustomobject]@{ PrincipalId = 21; RoleDefinitionBindings = @(New-Role 5 $PermFull 'Full kontroll') }
            )
        }
        RoleDefinitions   = @(
            [pscustomobject]@{ Id = 1073741829; Name = 'Full kontroll'; RoleTypeKind = 5; BasePermissions = [pscustomobject]$PermFull }
            [pscustomobject]@{ Id = 1073741830; Name = 'Redigering'; RoleTypeKind = 6; BasePermissions = [pscustomobject]$PermEdit }
            [pscustomobject]@{ Id = 1073741826; Name = 'Lese'; RoleTypeKind = 2; BasePermissions = [pscustomobject]$PermRead }
            [pscustomobject]@{ Id = 1073741900; Name = 'Tilgangsstyrer'; RoleTypeKind = 0; BasePermissions = [pscustomobject]$PermManagePerms }
        )
        Timeouts          = 0   # so many calls to SharePoint get no answer before the rest do
        Granted           = [System.Collections.Generic.List[string]]::new()
        Connected         = [System.Collections.Generic.List[string]]::new()
    }
}

function global:Connect-PnPOnline { param($Url, [switch]$ManagedIdentity, [switch]$ReturnConnection)
    $global:S.Connected.Add($Url)
    if ($ReturnConnection) { return [pscustomobject]@{ Url = $Url } } }
function global:Get-PnPSite { param($Includes, $Connection)
    if ($Connection) { return [pscustomobject]@{ Id = $global:S.RequestsSiteId } }
    return [pscustomobject]@{ Id = $global:S.TargetSiteId; GroupId = $global:S.GroupId } }
function global:Get-PnPWeb { param($Includes) [pscustomobject]@{ WebTemplate = $global:S.WebTemplate } }
# Waiting before a new attempt takes no time in the tests
function global:Start-Sleep { }
function global:Invoke-PnPSPRestMethod { param($Url, $Connection)
    $s = $global:S
    if ($s.Timeouts -gt 0) { $s.Timeouts--; throw 'One or more errors occurred. (A task was canceled.)' }
    switch -Regex ($Url) {
        "items\(\d+\)" { return $s.Item }
        'siteusers\?' { return [pscustomobject]@{ value = @($s.SiteAdmins | ForEach-Object { [pscustomobject]@{ LoginName = $_ } }) } }
        'associatedownergroup/users' { return [pscustomobject]@{ value = @($s.OwnerGroupUsers | ForEach-Object { [pscustomobject]@{ LoginName = $_ } }) } }
        'associatedownergroup\?' { if ($s.HasOwnerGroup) { return [pscustomobject]@{ Id = $OwnersGroupId } } throw '404' }
        "^/_api/web/lists\?\`$select=Id,HasUniqueRoleAssignments" {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ Id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'; HasUniqueRoleAssignments = $true }
                    [pscustomobject]@{ Id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'; HasUniqueRoleAssignments = $false }) } }
        "^/_api/web/lists\(guid'([^']+)'\)/roleassignments" { return [pscustomobject]@{ value = @($s.ListAssignments[$Matches[1]]) } }
        '^/_api/web/roleassignments' { return [pscustomobject]@{ value = $s.WebAssignments } }
        'roledefinitions' { return [pscustomobject]@{ value = $s.RoleDefinitions } }
        '^/_api/web/lists\?\$select=Id,Title,Hidden' { return [pscustomobject]@{ value = @() } }
        default { throw "Unexpected REST call: $Url" }
    } }
function global:Invoke-PnPGraphMethod { param($Url, $Method, $Content)
    $s = $global:S
    switch -Regex ($Url) {
        '^v1\.0/users/([^/?]+)\?\$select=id' {
            $upn = [uri]::UnescapeDataString($Matches[1])
            if (-not $s.UserIds.ContainsKey($upn)) { throw "Graph 404 user $upn" }
            return [pscustomobject]@{ id = $s.UserIds[$upn] } }
        '^v1\.0/groups/([^/]+)/owners' { return [pscustomobject]@{ value = @($s.M365Owners | ForEach-Object { [pscustomobject]@{ id = $_ } }) } }
        '^v1\.0/users/([^/]+)/checkMemberGroups' {
            $ids = @($s.MemberOf[$Matches[1]]) | Where-Object { $Content.groupIds -contains $_ }
            return [pscustomobject]@{ value = @($ids) } }
        'members/\$ref' { $s.Granted.Add("entra:$Url"); return }
        default { throw "Unexpected Graph call: $Url" }
    } }
function global:Get-PnPGroup { [CmdletBinding()] param($Identity, [switch]$AssociatedMemberGroup, [switch]$AssociatedVisitorGroup)
    $s = $global:S
    if ($AssociatedMemberGroup) { return $s.Groups['B Members'] }
    if ($AssociatedVisitorGroup) { return $s.Groups['B Visitors'] }
    if ($s.Groups.ContainsKey($Identity)) { return $s.Groups[$Identity] }
    if ($PSBoundParameters['ErrorAction'] -eq 'SilentlyContinue') { return $null }
    throw "Group not found: $Identity" }
function global:Get-PnPContext {
    $web = [pscustomobject]@{}
    $web | Add-Member ScriptMethod EnsureUser { param($e) [pscustomobject]@{ LoginName = 'i:0#.f|membership|guest_fabrikam.com#ext#@contoso.onmicrosoft.com' } }
    $ctx = [pscustomobject]@{ Web = $web }
    $ctx | Add-Member ScriptMethod Load { param($o) }
    return $ctx }
function global:Invoke-PnPQuery { }
function global:Add-PnPGroupMember { param($LoginName, $Identity) $global:S.Granted.Add("sp:$($Identity.Title)") }
function global:Add-PnPMicrosoft365GroupMember { param($Identity, $Users) $global:S.Granted.Add("m365:$Identity") }
function global:New-PnPGroup { param($Title) $g = [pscustomobject]@{ Id = 50; Title = $Title }; $global:S.Granted.Add("newgroup:$Title"); return $g }
function global:Set-PnPGroupPermissions { param($Identity, $AddRole) $global:S.Granted.Add("role:$Identity=$AddRole") }
# The built-in permission levels. Runbooks before GHSA-gh2j-hpwr-4jjg looked up the level here.
function global:Get-PnPRoleDefinition {
    @(
        [pscustomobject]@{ Name = 'Full Control'; RoleTypeKind = 'Administrator' }
        [pscustomobject]@{ Name = 'Edit'; RoleTypeKind = 'Editor' }
        [pscustomobject]@{ Name = 'Contribute'; RoleTypeKind = 'Contributor' }
        [pscustomobject]@{ Name = 'Read'; RoleTypeKind = 'Reader' }
    )
}

function Invoke-Runbook([hashtable] $Overrides = @{}) {
    $i = $global:S.Item
    $p = @{
        siteUrl = $i.SiteUrl; guestEmail = $i.Title
        m365GroupRole = "$($i.M365GroupRole)"; spGroupAction = "$($i.SPGroupAction)"
        spGroupName = "$($i.SPGroupName)"; spPermissionLevel = "$($i.SPPermissionLevel)"
        guestEntraGroup = ''; requestsSiteUrl = $RequestsUrl; guestRequestsListId = $ListId
        requestItemId = '7'; authorizeOnly = 'false'
    }
    foreach ($k in $Overrides.Keys) { $p[$k] = $Overrides[$k] }
    # Only the parameters the runbook has: an older runbook without the item check then runs
    # as the Logic App called it, and the scenarios show what it grants
    $declared = (Get-Command -Name $RunbookPath).Parameters.Keys
    foreach ($k in @($p.Keys | Where-Object { $_ -notin $declared })) { $p.Remove($k) }
    $output = & $RunbookPath @p
    return $output
}

$results = [System.Collections.Generic.List[object]]::new()
function Test-Scenario([string] $Name, [scriptblock] $Arrange, [string] $ExpectError, [string[]] $ExpectGranted, [hashtable] $Overrides = @{}) {
    New-State
    & $Arrange
    $err = $null; $out = $null
    try { $out = Invoke-Runbook $Overrides } catch { $err = $_.Exception.Message }
    $granted = @($global:S.Granted)
    $ok = $true; $why = ''
    if ($ExpectError) {
        if (-not $err -or $err -notlike "*$ExpectError*") { $ok = $false; $why = "expected error '*$ExpectError*', got '$err'" }
        elseif ($granted.Count -gt 0) { $ok = $false; $why = "refused but granted: $($granted -join ', ')" }
    }
    else {
        if ($err) { $ok = $false; $why = "unexpected error: $err" }
        elseif ((@($ExpectGranted) -join '|') -ne ($granted -join '|')) { $ok = $false; $why = "granted '$($granted -join ', ')', expected '$(@($ExpectGranted) -join ', ')'" }
    }
    $results.Add([pscustomobject]@{ Group = $GuestGroup; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }); Scenario = $Name; Detail = $(if ($ok) { if ($err) { $err } else { ($out | Select-Object -Last 1) } } else { $why }) })
}

# --- Only owners of the site can invite: the advisory's proof of concept (non-owner,
# CreateNew + Full Control), and who counts as an owner.
$GuestGroup = 'STAT-GUEST-01'
Test-Scenario 'PoC: non-owner asks for Full Control group' {
    $S.Item.SPGroupAction = 'CreateNew'; $S.Item.SPGroupName = 'x'; $S.Item.SPPermissionLevel = 'Full Control'
} -ExpectError 'Only owners of the site'
Test-Scenario 'Non-owner asks for M365 membership' {
    $S.GroupId = [guid]$M365GroupId; $S.Item.M365GroupRole = 'Member'; $S.M365Owners = @('id-owner')
} -ExpectError 'Only owners of the site'
Test-Scenario 'Non-owner, authorizeOnly' { $S.Item.M365GroupRole = 'Member' } -ExpectError 'Only owners of the site' -Overrides @{ authorizeOnly = 'true' }

# --- Owners.
$asM365Owner = { $S.Item.Author.Name = $OwnerLogin; $S.GroupId = [guid]$M365GroupId; $S.M365Owners = @('id-owner') }
Test-Scenario 'M365 owner, Member, authorizeOnly grants nothing' { & $asM365Owner; $S.Item.M365GroupRole = 'Member' } -ExpectGranted @() -Overrides @{ authorizeOnly = 'true' }
Test-Scenario 'M365 owner, Member' { & $asM365Owner; $S.Item.M365GroupRole = 'Member' } -ExpectGranted @("m365:$M365GroupId")
Test-Scenario 'Site collection admin (direct login)' { $S.Item.Author.Name = $OwnerLogin; $S.SiteAdmins = @($OwnerLogin); $S.Item.M365GroupRole = 'Visitor' } -ExpectGranted @('sp:B Visitors')
Test-Scenario 'In owners group (direct login), case differs' { $S.Item.Author.Name = $OwnerLogin; $S.OwnerGroupUsers = @($OwnerLogin.ToUpper()); $S.Item.M365GroupRole = 'Member' } -ExpectGranted @('sp:B Members')
Test-Scenario 'In owners group via security group' {
    $S.Item.Author.Name = $OwnerLogin; $S.OwnerGroupUsers = @("c:0t.c|tenant|$SecGroupId"); $S.MemberOf = @{ 'id-owner' = @($SecGroupId) }; $S.Item.M365GroupRole = 'Visitor'
} -ExpectGranted @('sp:B Visitors')
Test-Scenario '_o claim in site admins, creator owns that group' {
    # Not group-connected, so there is no fast path: the claim decides.
    $S.Item.Author.Name = $OwnerLogin; $S.SiteAdmins = @("c:0o.c|federateddirectoryclaimprovider|$($M365GroupId)_o"); $S.M365Owners = @('id-owner')
    $S.Item.SPGroupAction = 'AddToExisting'; $S.Item.SPGroupName = 'Readers X'
} -ExpectGranted @('sp:Readers X')
Test-Scenario '_o claim in site admins, creator does not own that group' {
    $S.Item.Author.Name = $OwnerLogin; $S.SiteAdmins = @("c:0o.c|federateddirectoryclaimprovider|$($M365GroupId)_o"); $S.M365Owners = @('id-someone')
    $S.MemberOf = @{ 'id-owner' = @($M365GroupId) }  # a member, not an owner
    $S.Item.SPGroupAction = 'AddToExisting'; $S.Item.SPGroupName = 'Readers X'
} -ExpectError 'Only owners of the site'
Test-Scenario 'M365 members claim in owners group counts members' {
    $S.Item.Author.Name = $OwnerLogin; $S.OwnerGroupUsers = @("c:0o.c|federateddirectoryclaimprovider|$M365GroupId"); $S.MemberOf = @{ 'id-owner' = @($M365GroupId) }
    $S.Item.M365GroupRole = 'Visitor'
} -ExpectGranted @('sp:B Visitors')
Test-Scenario 'Security group the creator is NOT in' {
    $S.Item.Author.Name = $OwnerLogin; $S.OwnerGroupUsers = @("c:0t.c|tenant|$SecGroupId"); $S.MemberOf = @{}; $S.Item.M365GroupRole = 'Visitor'
} -ExpectError 'Only owners of the site'
Test-Scenario 'Everyone except external users in owners group does not count' {
    $S.OwnerGroupUsers = @('c:0-.f|rolemanager|spo-grid-all-users/tenantid'); $S.Item.M365GroupRole = 'Visitor'
} -ExpectError 'Only owners of the site'
Test-Scenario 'Creator not in Entra ID' {
    $S.Item.Author.Name = 'i:0#.f|membership|ghost@contoso.com'; $S.GroupId = [guid]$M365GroupId; $S.Item.M365GroupRole = 'Member'
} -ExpectError 'was not found in Entra ID'

# --- What an owner may ask for.
$GuestGroup = 'STAT-GUEST-02'
Test-Scenario 'Owner: CreateNew Full Control refused' { & $asM365Owner; $S.Item.SPGroupAction = 'CreateNew'; $S.Item.SPGroupName = 'Ext'; $S.Item.SPPermissionLevel = 'Full Control' } -ExpectError 'cannot get Full Control'
Test-Scenario 'Owner: CreateNew Edit uses localized role' { & $asM365Owner; $S.Item.SPGroupAction = 'CreateNew'; $S.Item.SPGroupName = 'Ext'; $S.Item.SPPermissionLevel = 'Edit' } -ExpectGranted @('newgroup:Ext', 'role:Ext=Redigering', 'sp:Ext')
Test-Scenario 'Owner: CreateNew custom level with ManagePermissions refused' { & $asM365Owner; $S.Item.SPGroupAction = 'CreateNew'; $S.Item.SPGroupName = 'Ext'; $S.Item.SPPermissionLevel = 'Tilgangsstyrer' } -ExpectError 'manage permissions'
Test-Scenario 'Owner: CreateNew with the owners group name refused' { & $asM365Owner; $S.Item.SPGroupAction = 'CreateNew'; $S.Item.SPGroupName = 'B Owners'; $S.Item.SPPermissionLevel = 'Read' } -ExpectError "group 'B Owners'"
Test-Scenario 'Owner: AddToExisting owners group refused' { & $asM365Owner; $S.Item.SPGroupAction = 'AddToExisting'; $S.Item.SPGroupName = 'B Owners' } -ExpectError "group 'B Owners'"
Test-Scenario 'Owner: AddToExisting group with Full Control on a list refused' { & $asM365Owner; $S.Item.SPGroupAction = 'AddToExisting'; $S.Item.SPGroupName = 'LibAdmins' } -ExpectError "group 'LibAdmins'"
Test-Scenario 'Owner: AddToExisting group with custom ManagePermissions refused' { & $asM365Owner; $S.Item.SPGroupAction = 'AddToExisting'; $S.Item.SPGroupName = 'PermMgrs' } -ExpectError "group 'PermMgrs'"
Test-Scenario 'Owner: AddToExisting ordinary group' { & $asM365Owner; $S.Item.SPGroupAction = 'AddToExisting'; $S.Item.SPGroupName = 'Readers X' } -ExpectGranted @('sp:Readers X')
Test-Scenario 'Owner: members group with Full Control (odd site) refused' {
    $S.Item.Author.Name = $OwnerLogin; $S.SiteAdmins = @($OwnerLogin); $S.Item.M365GroupRole = 'Member'
    $S.WebAssignments[1].RoleDefinitionBindings = @(New-Role 5 $PermFull 'Full kontroll')
} -ExpectError "group 'B Members'"
Test-Scenario 'Owner: M365 Owner role refused' { & $asM365Owner; $S.Item.M365GroupRole = 'Owner' } -ExpectError "'Owner' is not allowed"
Test-Scenario 'Owner: empty role and action mean nothing' { & $asM365Owner; $S.Item.M365GroupRole = $null; $S.Item.SPGroupAction = $null } -ExpectGranted @()

# --- Targets.
$GuestGroup = 'STAT-GUEST-03'
Test-Scenario 'OneDrive URL refused before connecting' { $S.Item.SiteUrl = 'https://contoso-my.sharepoint.com/personal/x' } -ExpectError 'OneDrive'
Test-Scenario 'Admin center URL refused' { $S.Item.SiteUrl = 'https://contoso-admin.sharepoint.com' } -ExpectError 'admin center'
Test-Scenario 'http URL refused' { $S.Item.SiteUrl = 'http://contoso.sharepoint.com/sites/B' } -ExpectError 'not an https URL'
Test-Scenario 'Bestillingsportalen site refused' { & $asM365Owner; $S.TargetSiteId = $S.RequestsSiteId; $S.Item.M365GroupRole = 'Member' } -ExpectError 'Bestillingsportalen site itself'
Test-Scenario 'App catalog refused' { & $asM365Owner; $S.WebTemplate = 'APPCATALOG' } -ExpectError 'app catalogs'
Test-Scenario 'OneDrive by template refused' { & $asM365Owner; $S.WebTemplate = 'SPSPERS' } -ExpectError 'OneDrive'

# --- Integrity of the item.
$GuestGroup = 'STAT-GUEST-04'
Test-Scenario 'Item changed after trigger (SiteUrl)' { & $asM365Owner; $S.Item.M365GroupRole = 'Member' } -ExpectError 'was changed after it was submitted (SiteUrl)' -Overrides @{ siteUrl = 'https://contoso.sharepoint.com/sites/C' }
Test-Scenario 'Item changed after trigger (permission level)' { & $asM365Owner; $S.Item.SPGroupAction = 'CreateNew'; $S.Item.SPGroupName = 'Ext'; $S.Item.SPPermissionLevel = 'Read' } -ExpectError '(SPPermissionLevel)' -Overrides @{ spPermissionLevel = 'Edit' }
Test-Scenario 'RequestedBy is someone else' { & $asM365Owner; $S.Item.RequestedById = 99 } -ExpectError 'Requested By'
Test-Scenario 'RequestedBy empty is fine' { & $asM365Owner; $S.Item.RequestedById = $null; $S.Item.M365GroupRole = 'Member' } -ExpectGranted @("m365:$M365GroupId")
Test-Scenario 'Outdated Logic App (no item id)' { } -ExpectError 'older than this runbook' -Overrides @{ requestItemId = '' }
Test-Scenario 'Item id not a number' { } -ExpectError 'not a list item id' -Overrides @{ requestItemId = '7) or (1' }

# --- SharePoint does not answer. Reading again is safe, and one lost answer must not stop an invitation.
$GuestGroup = 'STAT-GUEST-23'
Test-Scenario 'The first call gets no answer' { & $asM365Owner; $S.Item.M365GroupRole = 'Member'; $S.Timeouts = 1 } -ExpectGranted @("m365:$M365GroupId")
Test-Scenario 'SharePoint never answers' { & $asM365Owner; $S.Item.M365GroupRole = 'Member'; $S.Timeouts = 99 } -ExpectError 'A task was canceled'
