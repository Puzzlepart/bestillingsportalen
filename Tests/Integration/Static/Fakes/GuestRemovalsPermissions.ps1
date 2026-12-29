# A fake requests site with permission levels, groups and role assignments, for
# EnsureGuestRemovalsPermissions (deploy.ps1) and CheckGuestRemovalsPermissions
# (Test-Installation.ps1). Dot-source it inside a script block, so the fake cmdlets do not
# reach other tests. The functions read what a real site would answer, and change $Site.

$script:requestsSiteUrl = 'https://contoso.sharepoint.com/sites/bp'
$guestRequestsListName = 'Guest Requests'
$guestRemovalsListName = 'Guest Removals'
$serviceAccount = 'svc@contoso.com'
$parameters = [pscustomobject]@{ serviceAccountUPN = [pscustomobject]@{ Value = $serviceAccount } }
$script:serviceAccountDeferred = $false
$script:siteConnection = 'fake'
$frontPage = @{ Languages = @{ 1044 = @{ RequestersGroup = 'Bestillingsportalen-bestillere' } } }
$addOnly = 'Legg til uten å endre'

function New-FakeRole([string]$Name, [string]$Kind, [string[]]$Permissions) {
    $base = [pscustomobject]@{ Names = $Permissions }
    $base | Add-Member -MemberType ScriptMethod -Name Has -Value { param($p) $this.Names -contains "$p" }
    [pscustomobject]@{ Name = $Name; RoleTypeKind = $Kind; BasePermissions = $base }
}

$change = 'AddListItems', 'EditListItems', 'DeleteListItems'
$Site = @{
    Roles  = [System.Collections.Generic.List[object]]@(
        (New-FakeRole 'Full kontroll' 'Administrator' (@('ViewListItems', 'ManageLists', 'ManagePermissions') + $change))
        (New-FakeRole 'Utforming' 'WebDesigner' (@('ViewListItems', 'ManageLists', 'ApproveItems') + $change))
        (New-FakeRole 'Rediger' 'Editor' (@('ViewListItems', 'ManageLists') + $change))
        (New-FakeRole 'Bidra' 'Contributor' (@('ViewListItems') + $change))
        (New-FakeRole 'Lese' 'Reader' @('ViewListItems'))
    )
    Admins = @($serviceAccount)
    Member = @{}
    # Securable -> principal title -> names of the permission levels. $null: inherits.
    Access = @{ Web = [ordered]@{}; 'Guest Requests' = $null; 'Guest Removals' = $null }
    Lists  = @('Guest Requests', 'Guest Removals')
    Writes = [System.Collections.Generic.List[string]]::new()
    FailOn = ''
}
$id = 0
foreach ($title in 'Eiere', 'Medlemmer', 'Besøkende', 'Bestillingsportalen-bestillere', 'Alle ansatte', 'Portaldrift') {
    $id++; $Site.Member[$title] = [pscustomobject]@{ Id = $id; Title = $title; LoginName = $title; PrincipalType = 'SharePointGroup' }
}
foreach ($user in 'kari@contoso.com', $serviceAccount) {
    $id++; $Site.Member[$user] = [pscustomobject]@{ Id = $id; Title = $user; LoginName = "i:0#.f|membership|$user"; PrincipalType = 'User' }
}
# As after EnsureRequestersGroup, on a site where administrators have given more access
$Site.Access.Web = [ordered]@{
    'Eiere' = @('Full kontroll'); 'Medlemmer' = @('Rediger'); 'Besøkende' = @('Lese')
    'Bestillingsportalen-bestillere' = @('Lese'); 'Alle ansatte' = @('Bidra')
}
$Site.Access['Guest Requests'] = [ordered]@{
    'Eiere' = @('Full kontroll'); 'Medlemmer' = @('Rediger'); 'Besøkende' = @('Lese')
    'Bestillingsportalen-bestillere' = @('Lese', 'Bidra'); 'Alle ansatte' = @('Bidra')
    'Portaldrift' = @('Full kontroll'); 'kari@contoso.com' = @('Bidra')
}

function Write-FakeChange([string]$Text) {
    if ($Site.FailOn -and $Text -like $Site.FailOn) { throw "Access denied. ($Text)" }
    $Site.Writes.Add($Text)
}
function Get-FakeAccess([string]$Name) { if ($Site.Access[$Name]) { $Site.Access[$Name] } else { $Site.Access.Web } }

function Write-Host { }
function RecordDeployStatus($Component, $Status, $Detail) { $script:Reported = [pscustomobject]@{ Status = $Status; Detail = "$Detail" } }
function RecordCheck($Name, $Status, $Detail, $Fix) { $script:Reported = [pscustomobject]@{ Status = $Status; Detail = "$Detail" } }
function RequireSiteConnection { $true }
function IsValidParam($param) { $param -and "$($param.Value)" -ne '' }

function Get-PnPWeb { param($Includes, $Connection) [pscustomobject]@{ Securable = 'Web' } }
function Get-PnPList {
    [CmdletBinding()] param($Identity, $Includes, $Connection)
    if ($Site.Lists -contains $Identity) { [pscustomobject]@{ Id = "id of $Identity"; Securable = $Identity; HasUniqueRoleAssignments = $null -ne $Site.Access[$Identity] } }
}
function Get-PnPProperty {
    [CmdletBinding()] param($ClientObject, $Property, $Connection)
    if ($Property -notcontains 'RoleAssignments') { return }
    $access = Get-FakeAccess $ClientObject.Securable
    # One object, as the real cmdlet returns the collection
    , @($access.Keys | ForEach-Object {
            $names = $access[$_]
            [pscustomobject]@{ Member = $Site.Member[$_]; RoleDefinitionBindings = @($Site.Roles | Where-Object { $names -contains $_.Name }) }
        })
}
function Get-PnPGroup {
    [CmdletBinding()] param([switch]$AssociatedOwnerGroup, [switch]$AssociatedMemberGroup, $Connection)
    $Site.Member[$(if ($AssociatedOwnerGroup) { 'Eiere' } else { 'Medlemmer' })]
}
function Get-PnPSiteCollectionAdmin { [CmdletBinding()] param() $Site.Admins | ForEach-Object { [pscustomobject]@{ LoginName = "i:0#.f|membership|$_" } } }
function Get-PnPRoleDefinition { [CmdletBinding()] param() $Site.Roles }
function Add-PnPRoleDefinition {
    [CmdletBinding()] param($RoleName, $Clone, $Include, $Description)
    Write-FakeChange "level $RoleName"
    $from = $Site.Roles | Where-Object Name -eq $Clone
    $Site.Roles.Add((New-FakeRole $RoleName 'None' (@($from.BasePermissions.Names) + $Include)))
}
function Set-PnPList {
    [CmdletBinding()] param($Identity, [switch]$BreakRoleInheritance, [switch]$CopyRoleAssignments)
    Write-FakeChange "break $Identity"
    $Site.Access[$Identity] = [ordered]@{}
    if ($CopyRoleAssignments) { foreach ($k in $Site.Access.Web.Keys) { $Site.Access[$Identity][$k] = @($Site.Access.Web[$k]) } }
}
function Set-PnPListPermission {
    [CmdletBinding()] param($Identity, $Group, $User, $AddRole, $RemoveRole)
    $who = if ($Group) { $Group } else { ("$User" -split '\|')[-1] }
    if ($AddRole) { Write-FakeChange "add $who $AddRole"; $Site.Access[$Identity][$who] = @(@($Site.Access[$Identity][$who]) + $AddRole | Where-Object { $_ }) }
    if ($RemoveRole) { Write-FakeChange "remove $who $RemoveRole"; $Site.Access[$Identity][$who] = @($Site.Access[$Identity][$who] | Where-Object { $_ -ne $RemoveRole }) }
}
