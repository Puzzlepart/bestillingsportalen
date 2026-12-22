<#
.SYNOPSIS
    One-off diagnosis for guest removal. Run it in a TEST tenant only.

.DESCRIPTION
    Answers two questions before guest removal is released:

      1. Does removing the user from the site (Remove-PnPUser) stop sharing links?
      2. Which guests in the site's Microsoft 365 group are missing from the site's
         user list (siteusers)?

    Without -Remove the script only reads. It writes the guest's siteusers row, the
    SharePoint groups the guest is in (also SharingLinks.*), direct role assignments
    on the site, and the guests in the Microsoft 365 group that siteusers lacks.
    With -Remove it takes the guest out of every SharingLinks.* group, runs
    Remove-PnPUser and writes the same again. -Remove is refused for internal users.

    It runs as a PowerShell 7.4 runbook with the Automation account's managed
    identity (runtime environment 'bestillingsportalen-ps74').

    BEFORE the run, a human prepares a test site and a test guest:
      - The guest is NOT a member of the site's Microsoft 365 group and has no other
        way to the two files. Otherwise the links cannot be tested. (For question 2,
        use a second guest: add them to the team and do not let them open the site.)
      - File A is shared with a "specific people" link that the guest HAS opened.
      - File B is shared with a "specific people" link that the guest has NOT opened.

    Then run it without -Remove, and again with -Remove.

    AFTER the run with -Remove, the guest tries both links in a private browser
    window. Write the result in the design
    (docs/superpowers/specs/2026-12-22-fjerne-gjester-design.md), under
    "Må prøves i en tenant før bygging".

.PARAMETER SiteUrl
    The test site.

.PARAMETER GuestUpn
    The guest's user principal name (name_domain#EXT#@tenant), not the e-mail address.

.PARAMETER Remove
    Remove the guest from the sharing-link groups and from the site. Leave it out to
    only read.

.EXAMPLE
    .\Invoke-DiagnosticRunbook.ps1 -ScriptPath .\Test-GuestRemoval.ps1 -Parameters @{
        SiteUrl = 'https://contoso.sharepoint.com/sites/guesttest'
        GuestUpn = 'kari_fabrikam.com#EXT#@contoso.onmicrosoft.com' }

.EXAMPLE
    # Same parameters and Remove = $true
    .\Invoke-DiagnosticRunbook.ps1 -ScriptPath .\Test-GuestRemoval.ps1 -Parameters @{
        SiteUrl = 'https://contoso.sharepoint.com/sites/guesttest'
        GuestUpn = 'kari_fabrikam.com#EXT#@contoso.onmicrosoft.com'; Remove = $true }
#>
[CmdletBinding()]
Param(
    [Parameter(Mandatory = $true)]  [string] $SiteUrl,
    [Parameter(Mandatory = $true)]  [string] $GuestUpn,
    [Parameter(Mandatory = $false)] [switch] $Remove
)

$ErrorActionPreference = 'Stop'

# A claims login name ends with the UPN: 'i:0#.f|membership|upn'
function Get-LoginUpn([string] $LoginName) { return $LoginName.Split('|')[-1] }

function Get-SiteUsers {
    return @((Invoke-PnPSPRestMethod -Url '/_api/web/siteusers?$select=Id,Title,LoginName,IsSiteAdmin&$top=5000').value)
}

# Only guests in the Microsoft 365 group. Graph pages the members.
function Get-GroupGuests([guid] $GroupId) {
    $url = "v1.0/groups/$GroupId/members/microsoft.graph.user?`$select=id,userPrincipalName,userType&`$top=999"
    while ($url) {
        $page = Invoke-PnPGraphMethod -Url $url -Method Get
        $page.value | Where-Object { $_.userType -eq 'Guest' }
        $url = $page.'@odata.nextLink'
    }
}

# Writes the whole picture to the job output. Returns nothing else, so do not assign it.
function Write-GuestState([string] $Heading) {
    Write-Output ''
    Write-Output "=== $Heading ==="

    $siteUsers = Get-SiteUsers
    $user = $siteUsers | Where-Object { (Get-LoginUpn $_.LoginName) -ieq $GuestUpn } | Select-Object -First 1

    Write-Output '--- siteusers row ---'
    if (-not $user) {
        Write-Output 'The guest is not in siteusers.'
    }
    else {
        Write-Output "Id=$($user.Id) Title='$($user.Title)' IsSiteAdmin=$($user.IsSiteAdmin) LoginName='$($user.LoginName)'"

        Write-Output '--- SharePoint groups ---'
        $groups = @((Invoke-PnPSPRestMethod -Url "/_api/web/getuserbyid($($user.Id))/groups?`$select=Id,Title").value)
        if ($groups.Count -eq 0) { Write-Output '(none)' }
        foreach ($group in $groups) { Write-Output "Id=$($group.Id) '$($group.Title)'" }

        Write-Output '--- Direct role assignments on the site ---'
        $assignments = @((Invoke-PnPSPRestMethod -Url '/_api/web/roleassignments?$select=PrincipalId,RoleDefinitionBindings/Name&$expand=RoleDefinitionBindings&$top=5000').value |
                Where-Object { [int]$_.PrincipalId -eq [int]$user.Id })
        if ($assignments.Count -eq 0) { Write-Output '(none)' }
        foreach ($assignment in $assignments) {
            Write-Output (@($assignment.RoleDefinitionBindings | ForEach-Object { $_.Name }) -join ', ')
        }
    }

    Write-Output '--- Guests in the Microsoft 365 group that are missing from siteusers ---'
    if ($groupId -eq [guid]::Empty) {
        Write-Output 'The site has no Microsoft 365 group.'
        return
    }
    $guests = @(Get-GroupGuests $groupId)
    $knownUpns = @($siteUsers | ForEach-Object { Get-LoginUpn $_.LoginName })
    $missing = @($guests | Where-Object { $knownUpns -inotcontains $_.userPrincipalName })
    Write-Output "$($missing.Count) of $($guests.Count) guests in the group are missing."
    foreach ($guest in $missing) { Write-Output $guest.userPrincipalName }
    if (@($guests | Where-Object { $_.userPrincipalName -ieq $GuestUpn }).Count -gt 0) {
        Write-Output 'WARNING: the guest is a member of the Microsoft 365 group and keeps access through it. The sharing links cannot be tested.'
    }
}

Connect-PnPOnline -Url $SiteUrl -ManagedIdentity
$groupId = [guid](Get-PnPSite -Includes GroupId).GroupId

Write-Output "Site : $SiteUrl"
Write-Output "Mode : $(if ($Remove) { 'remove' } else { 'read only' })"

Write-GuestState 'Current state'
if (-not $Remove) { return }

# Same rule as the product: only guests are ever removed.
$account = Invoke-PnPGraphMethod -Url "v1.0/users/$([System.Uri]::EscapeDataString($GuestUpn))?`$select=userType" -Method Get
if ($account.userType -ne 'Guest') {
    throw "'$GuestUpn' is not a guest (userType '$($account.userType)'). Nothing was removed."
}

$user = Get-SiteUsers | Where-Object { (Get-LoginUpn $_.LoginName) -ieq $GuestUpn } | Select-Object -First 1
if (-not $user) {
    Write-Output 'The guest is not in siteusers. Nothing to remove.'
    return
}

Write-Output ''
Write-Output '=== Removing ==='
$linkGroups = @((Invoke-PnPSPRestMethod -Url "/_api/web/getuserbyid($($user.Id))/groups?`$select=Id,Title").value |
        Where-Object { $_.Title -like 'SharingLinks.*' })
foreach ($group in $linkGroups) {
    Remove-PnPGroupMember -LoginName $user.LoginName -Group ([int]$group.Id)
    Write-Output "Removed from '$($group.Title)'"
}
Remove-PnPUser -Identity $user.LoginName -Force
Write-Output 'Remove-PnPUser done'

Write-GuestState 'After removal'
