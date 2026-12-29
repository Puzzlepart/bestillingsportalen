# Helpers for the Guests level - see README.md in this folder. Needs BP.TestKit.psm1, which
# has the run, the tenant guard, the saved changes and the ledger.
#
# Two kinds of sign-in:
# - The administrator is the PnP connection and the Azure CLI account from BP.TestKit. They
#   set up the sites and read what is true in SharePoint and Entra ID.
# - Owner1 and Owner2 are ordinary users who write to the lists, as the web part does. PnP
#   keeps one token cache on disk and signs in silently as the account in it, so the owners
#   sign in here instead, and call SharePoint with their own token. The tokens are only kept
#   in memory.
#
# Guards: a test guest is an address made from GuestAddressPattern with the run id in it, or
# ExistingGuestAddress. Every other address is refused, and so is every site the run did not make.

$ErrorActionPreference = 'Stop'

$script:RequestsList = 'Guest Requests'
$script:RemovalsList = 'Guest Removals'
$script:Owners = @{}
$script:Sites = @{}
$script:SiteConnections = @{}
$script:SharedGroupId = $null
# The built-in permission levels have the same ids in every site language
$script:RoleIds = @{ Read = 1073741826; Edit = 1073741830 }

# ---------------------------------------------------------------------------
# Configuration and guards
# ---------------------------------------------------------------------------
# The problems with the guest part of a configuration, as text. Empty: it can be used.
function Test-BpGuestConfig {
    param([Parameter(Mandatory)][hashtable]$Config)
    $address = '^[^@\s]+@[^@\s]+\.[^@\s]+$'
    foreach ($k in 'Owner1', 'Owner2', 'GuestAddressPattern') { if (-not "$($Config[$k])".Trim()) { "$k mangler" } }
    foreach ($k in 'Owner1', 'Owner2', 'ExistingGuestAddress') {
        if ("$($Config[$k])".Trim() -and "$($Config[$k])" -notmatch $address) { "$k er ikke en adresse ('$($Config[$k])')" }
    }
    $pattern = "$($Config.GuestAddressPattern)"
    if ($pattern -and ([regex]::Matches($pattern, '\{0\}').Count -ne 1 -or $pattern.Replace('{0}', 'x') -notmatch $address -or $pattern.IndexOf('{0}') -gt $pattern.IndexOf('@'))) {
        "GuestAddressPattern må være en adresse med {0} én gang foran @, for eksempel navn-{0}@example.com"
    }
    # Microsoft Graph refuses to invite an address with a plus sign
    if ($pattern.Contains('+')) { "GuestAddressPattern kan ikke ha + i adressen, for Entra ID avviser invitasjonen" }
    if ("$($Config.Owner1)".Trim() -and "$($Config.Owner1)" -eq "$($Config.Owner2)") { 'Owner1 og Owner2 må være to ulike brukere' }
    if ("$($Config.ExistingGuestAddress)".Trim() -and "$($Config.ExistingGuestAddress)" -in "$($Config.Owner1)", "$($Config.Owner2)") { 'ExistingGuestAddress kan ikke være en av eierne' }
}

function Get-BpGuestAddress {
    param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9]{1,12}$')][string]$Name)
    $run = Get-BpTestRun
    return "$($run.Config.GuestAddressPattern)".Replace('{0}', "bp$($run.RunId)$Name").ToLowerInvariant()
}

# An address Entra ID refuses to invite: it is in the tenant's own domain, and nobody has it.
# It has the run id, so cleanup finds the account if Entra ID accepts it after all.
function Get-BpRefusedAddress {
    param([Parameter(Mandatory)][ValidatePattern('^[a-z0-9]{1,12}$')][string]$Name)
    $run = Get-BpTestRun
    return "bptest-bp$($run.RunId)$Name@$("$($run.Config.Owner1)".Trim().Split('@')[-1])".ToLowerInvariant()
}

function Assert-BpTestGuest {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Address)
    $run = Get-BpTestRun
    $parts = "$($run.Config.GuestAddressPattern)".ToLowerInvariant() -split '\{0\}'
    $isNew = $Address -match "^$([regex]::Escape($parts[0]))bp$($run.RunId)[a-z0-9]{1,12}$([regex]::Escape($parts[1]))$"
    $isExisting = "$($run.Config.ExistingGuestAddress)".Trim() -and $Address -eq "$($run.Config.ExistingGuestAddress)".Trim()
    if (-not $isNew -and -not $isExisting) { throw "'$Address' er ikke en testgjest i denne kjøringen" }
}

function Get-BpTestSite {
    param([Parameter(Mandatory)][string]$Name)
    if (-not $script:Sites.ContainsKey($Name)) { throw "Område $Name er ikke laget av denne kjøringen" }
    return $script:Sites[$Name]
}

# ---------------------------------------------------------------------------
# The owners
# ---------------------------------------------------------------------------
function ConvertTo-BpBase64Url([byte[]]$Bytes) { return [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_') }

function Set-BpOwnerToken([int]$Number, $Response) {
    $script:Owners[$Number] = @{ Token = $Response.access_token; Refresh = $Response.refresh_token; Expires = (Get-Date).AddSeconds([int]$Response.expires_in) }
}

# Signs an owner in with the browser (authorization code with PKCE), and checks that it is
# the right account and not an administrator of Bestillingsportalen.
function Connect-BpOwner {
    param([Parameter(Mandatory)][ValidateSet(1, 2)][int]$Number, [int]$TimeoutSeconds = 300)
    $run = Get-BpTestRun
    $c = $run.Config
    $expected = "$($c["Owner$Number"])".Trim()
    $random = { param($n) $b = [byte[]]::new($n); [Security.Cryptography.RandomNumberGenerator]::Fill($b); ConvertTo-BpBase64Url $b }
    $verifier = & $random 48
    $state = & $random 16
    $challenge = ConvertTo-BpBase64Url ([Security.Cryptography.SHA256]::HashData([Text.Encoding]::ASCII.GetBytes($verifier)))

    $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    $probe.Start(); $port = $probe.LocalEndpoint.Port; $probe.Stop()
    $redirect = "http://localhost:$port"
    $scope = "https://$($c.TenantName).sharepoint.com/.default offline_access"
    $login = "https://login.microsoftonline.com/$($c.TenantId)/oauth2/v2.0"
    $query = [ordered]@{ client_id = $c.PnPClientId; response_type = 'code'; redirect_uri = $redirect; response_mode = 'query'; scope = $scope; state = $state; code_challenge = $challenge; code_challenge_method = 'S256'; prompt = 'select_account'; login_hint = $expected }
    $url = "$login/authorize?" + (($query.GetEnumerator() | ForEach-Object { "$($_.Key)=$([Uri]::EscapeDataString("$($_.Value)"))" }) -join '&')

    $listener = [Net.HttpListener]::new()
    $listener.Prefixes.Add("$redirect/")
    $listener.Start()
    try {
        Write-Host "`nLogg inn som Eier ${Number}: $expected. Åpner nettleseren. Åpner den ikke, bruk denne adressen:" -ForegroundColor Yellow
        Write-Host $url
        try { Start-Process $url } catch { Write-Host '(Nettleseren kunne ikke åpnes automatisk.)' }
        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        $answer = $null
        while ($null -eq $answer) {
            $task = $listener.GetContextAsync()
            while (-not $task.Wait(500)) { if ((Get-Date) -ge $deadline) { throw "Ingen innlogging for Eier $Number innen $TimeoutSeconds sekunder" } }
            $context = $task.Result
            # The browser also asks for favicon.ico
            if ($context.Request.QueryString['code'] -or $context.Request.QueryString['error']) { $answer = $context.Request.QueryString }
            $bytes = [Text.Encoding]::UTF8.GetBytes('<meta charset="utf-8"><p>Ferdig. Du kan lukke fanen.</p>')
            $context.Response.ContentType = 'text/html; charset=utf-8'
            $context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
            $context.Response.Close()
        }
    }
    finally { $listener.Close() }
    if ($answer['state'] -cne $state) { throw 'Svaret fra innloggingen hører ikke til denne kjøringen' }
    if ($answer['error']) { throw "Innloggingen for Eier $Number feilet: $($answer['error_description'])" }
    Set-BpOwnerToken $Number (Invoke-RestMethod -Method Post -Uri "$login/token" -Body @{ client_id = $c.PnPClientId; grant_type = 'authorization_code'; code = $answer['code']; redirect_uri = $redirect; code_verifier = $verifier; scope = $scope })

    $me = Invoke-BpOwnerRest -Owner $Number -Path '/_api/web/currentuser?$select=Id,LoginName,Email,IsSiteAdmin'
    $upn = "$($me.LoginName)".Split('|')[-1]
    if ($expected -notin $upn, "$($me.Email)") { $script:Owners.Remove($Number); throw "Innlogget som $upn, ikke Eier $Number ($expected)" }
    if ($me.IsSiteAdmin) { $script:Owners.Remove($Number); throw "$expected er administrator av Bestillingsportalen. Eierne må være vanlige brukere, ellers tester vi ikke det de møter." }
    $script:Owners[$Number].Id = [int]$me.Id
    $script:Owners[$Number].LoginName = "$($me.LoginName)"
    $script:Owners[$Number].Upn = $upn
    Write-Host "Eier $Number er $upn." -ForegroundColor Green
}

function Get-BpOwner {
    param([Parameter(Mandatory)][int]$Number)
    if (-not $script:Owners.ContainsKey($Number)) { throw "Eier $Number er ikke logget inn" }
    $o = $script:Owners[$Number]
    return [pscustomobject]@{ Id = $o.Id; LoginName = $o.LoginName; Upn = $o.Upn }
}

# A call to the Bestillingsportalen site as one of the owners.
function Invoke-BpOwnerRest {
    param([Parameter(Mandatory)][int]$Owner, [Parameter(Mandatory)][string]$Path, [string]$Method = 'Get', $Body, [hashtable]$Headers = @{})
    if (-not $script:Owners.ContainsKey($Owner)) { throw "Eier $Owner er ikke logget inn" }
    $c = (Get-BpTestRun).Config
    if ($script:Owners[$Owner].Expires -lt (Get-Date).AddMinutes(5)) {
        $known = $script:Owners[$Owner]
        Set-BpOwnerToken $Owner (Invoke-RestMethod -Method Post -Uri "https://login.microsoftonline.com/$($c.TenantId)/oauth2/v2.0/token" -Body @{ client_id = $c.PnPClientId; grant_type = 'refresh_token'; refresh_token = $known.Refresh; scope = "https://$($c.TenantName).sharepoint.com/.default offline_access" })
        foreach ($k in 'Id', 'LoginName', 'Upn') { $script:Owners[$Owner][$k] = $known[$k] }
    }
    $p = @{ Uri = "$($c.SiteUrl)$Path"; Method = $Method; Headers = @{ Authorization = "Bearer $($script:Owners[$Owner].Token)"; Accept = 'application/json;odata=nometadata' } + $Headers }
    if ($null -ne $Body) { $p.Body = [Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 10 -Compress)); $p.ContentType = 'application/json;odata=nometadata' }
    $r = Invoke-RestMethod @p
    # A new list item has both Id and ID. Invoke-RestMethod cannot make an object of that, and
    # gives the JSON back as text.
    if ($r -is [string] -and $r.TrimStart().StartsWith('{')) {
        $values = [ordered]@{}
        foreach ($e in ($r | ConvertFrom-Json -AsHashtable).GetEnumerator()) { if (-not $values.Contains($e.Key)) { $values[$e.Key] = $e.Value } }
        $r = [pscustomobject]$values
    }
    return $r
}

function Get-BpListPath([string]$List) { return "/_api/web/lists/getbytitle('$([Uri]::EscapeDataString($List))')" }

# Changes an item as an owner. Throws when SharePoint refuses it.
function Set-BpOwnerItem {
    param([Parameter(Mandatory)][int]$Owner, [Parameter(Mandatory)][string]$List, [Parameter(Mandatory)][int]$Id, [Parameter(Mandatory)][hashtable]$Values)
    $null = Invoke-BpOwnerRest -Owner $Owner -Path "$(Get-BpListPath $List)/items($Id)" -Method Post -Body $Values -Headers @{ 'X-HTTP-Method' = 'MERGE'; 'IF-MATCH' = '*' }
}

function Remove-BpOwnerItem {
    param([Parameter(Mandatory)][int]$Owner, [Parameter(Mandatory)][string]$List, [Parameter(Mandatory)][int]$Id)
    $null = Invoke-BpOwnerRest -Owner $Owner -Path "$(Get-BpListPath $List)/items($Id)" -Method Post -Headers @{ 'X-HTTP-Method' = 'DELETE'; 'IF-MATCH' = '*' }
}

# Tries to write fields SharePoint sets itself (Author, Editor, Created), with the call that is
# meant for migrated documents. Returns the errors SharePoint gave, one text per field.
function Set-BpOwnerSystemField {
    param([Parameter(Mandatory)][int]$Owner, [Parameter(Mandatory)][string]$List, [Parameter(Mandatory)][int]$Id, [Parameter(Mandatory)][System.Collections.IDictionary]$Values)
    $body = @{ formValues = @($Values.Keys | ForEach-Object { @{ FieldName = $_; FieldValue = "$($Values[$_])" } }); bNewDocumentUpdate = $true }
    try {
        $r = Invoke-BpOwnerRest -Owner $Owner -Path "$(Get-BpListPath $List)/items($Id)/ValidateUpdateListItem" -Method Post -Body $body
        foreach ($v in @($r.value)) { if ($v.HasException) { "$($v.FieldName): $($v.ErrorMessage)" } }
    }
    catch { $_.Exception.Message }
}

# ---------------------------------------------------------------------------
# Items in Guest Requests and Guest Removals
# ---------------------------------------------------------------------------
# An invitation with the fields the web part writes (GuestRequestService.createMany).
function New-BpInvitation {
    param(
        [Parameter(Mandatory)][int]$Owner,
        [Parameter(Mandatory)][string]$Guest,
        [Parameter(Mandatory)][string]$Site,
        [string]$Group = '',
        [ValidateSet('None', 'Member')][string]$M365GroupRole = 'None',
        [hashtable]$Extra = @{},
        [string]$CaseId = ''
    )
    Assert-BpTestGuest $Guest
    $s = Get-BpTestSite $Site
    $values = @{ Title = $Guest; SiteUrl = $s.Url; SiteTitle = $s.Title; Status = 'Pending'; Company = 'BPTEST'; M365GroupRole = $M365GroupRole; SPGroupAction = $(if ($Group) { 'AddToExisting' } else { 'None' }); RequestedById = (Get-BpOwner $Owner).Id }
    if ($Group) { $values.SPGroupName = $Group }
    foreach ($k in $Extra.Keys) { $values[$k] = $Extra[$k] }
    $item = Invoke-BpOwnerRest -Owner $Owner -Path "$(Get-BpListPath $script:RequestsList)/items" -Method Post -Body $values
    Add-BpLedgerEntry -Kind ListItem -CaseId $CaseId -Id "$($item.Id)" -List $script:RequestsList -Title $Guest
    Write-Host "  Invitasjon $($item.Id): $Guest til $Site av Eier $Owner" -ForegroundColor Cyan
    return [int]$item.Id
}

# A removal with the fields the web part writes (GuestRemovalService.create). $Extra
# overrides or adds fields, for the tests of forged items.
function New-BpRemoval {
    param(
        [Parameter(Mandatory)][int]$Owner,
        [Parameter(Mandatory)][string]$Guest,
        [Parameter(Mandatory)][string]$GuestUserId,
        [Parameter(Mandatory)][string]$Site,
        [ValidateSet('SPGroup', 'M365Group', 'Site', 'Account')][string]$Scope = 'Site',
        [string]$Group = '',
        [hashtable]$Extra = @{},
        [string]$CaseId = ''
    )
    Assert-BpTestGuest $Guest
    $s = Get-BpTestSite $Site
    $values = @{ Title = $Guest; GuestUserId = $GuestUserId; GuestName = $Guest; SiteUrl = $s.Url; SiteTitle = $s.Title; RemovalScope = $Scope }
    if ($Group) { $values.SPGroupName = $Group }
    foreach ($k in $Extra.Keys) { $values[$k] = $Extra[$k] }
    $item = Invoke-BpOwnerRest -Owner $Owner -Path "$(Get-BpListPath $script:RemovalsList)/items" -Method Post -Body $values
    Add-BpLedgerEntry -Kind ListItem -CaseId $CaseId -Id "$($item.Id)" -List $script:RemovalsList -Title $Guest
    Write-Host "  Fjerning $($item.Id): $Guest fra $Site ($Scope) av Eier $Owner" -ForegroundColor Cyan
    return [int]$item.Id
}

# An item as the administrator reads it. $List is Requests or Removals.
function Get-BpGuestItem {
    param([Parameter(Mandatory)][ValidateSet('Requests', 'Removals')][string]$List, [Parameter(Mandatory)][int]$Id)
    $name = if ($List -eq 'Requests') { $script:RequestsList } else { $script:RemovalsList }
    $f = (Get-PnPListItem -List $name -Id $Id -Connection (Get-BpConnection)).FieldValues
    return [pscustomobject]@{
        Id = $Id; Title = "$($f['Title'])"; Status = "$($f['Status'])"; Created = $f['Created']
        AuthorId = [int]$f['Author'].LookupId; EditorId = [int]$f['Editor'].LookupId
        GuestId = "$($f['GuestId'])"; InviteRedeemUrl = "$($f['InviteRedeemUrl'])"
        Message = "$(if ($List -eq 'Requests') { $f['ErrorMessage'] } else { $f['ResultMessage'] })"
    }
}

# Waits until no item is Pending, and returns them in the order of $Id. One still Pending at
# the timeout is returned as it is. A guest the run invited goes in the ledger for cleanup.
function Wait-BpGuestItem {
    param([Parameter(Mandatory)][ValidateSet('Requests', 'Removals')][string]$List, [Parameter(Mandatory)][int[]]$Id, [int]$TimeoutMinutes = 25)
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    $done = @{}
    while ($true) {
        foreach ($i in $Id) {
            if ($done.ContainsKey($i)) { continue }
            $item = Get-BpGuestItem -List $List -Id $i
            if ($item.Status -eq 'Pending') { continue }
            $done[$i] = $item
            Write-Host "  $(Get-Date -Format HH:mm:ss)  $List $i  $($item.Status)  $($item.Message)" -ForegroundColor DarkGray
        }
        if ($done.Count -eq @($Id | Select-Object -Unique).Count -or (Get-Date) -ge $deadline) { break }
        Start-Sleep -Seconds 15
    }
    $items = @(foreach ($i in $Id) { if ($done.ContainsKey($i)) { $done[$i] } else { Get-BpGuestItem -List $List -Id $i } })
    if ($List -eq 'Requests') { foreach ($item in $items) { Add-BpGuestToLedger -Address $item.Title } }
    return , $items
}

function Add-BpGuestToLedger {
    param([Parameter(Mandatory)][string]$Address)
    if ($Address -notmatch "bp$((Get-BpTestRun).RunId)") { return }
    $user = Get-BpGuestUser -Address $Address
    if ($user) { Add-BpLedgerEntry -Kind User -Id $user.id -Title $Address }
}

# ---------------------------------------------------------------------------
# What is true: Entra ID and SharePoint, read by the administrator
# ---------------------------------------------------------------------------
function Get-BpGuestUser {
    param([Parameter(Mandatory)][string]$Address)
    $filter = [Uri]::EscapeDataString("mail eq '$($Address.Replace("'", "''"))' and userType eq 'Guest'")
    $users = @((Invoke-BpEntraGraph -Path "users?`$filter=$filter&`$select=id,mail,userPrincipalName,userType,createdDateTime").value)
    if ($users.Count -gt 1) { throw "Entra ID har $($users.Count) gjester med adressen $Address" }
    if ($users.Count -eq 0) { return $null }
    return $users[0]
}

# Whether the account is there, by object id: a lookup by address can be out of date.
function Test-BpAccount {
    param([Parameter(Mandatory)][string]$Id)
    try { return [bool](Invoke-BpEntraGraph -Path "users/${Id}?`$select=id").id }
    catch { if ("$($_.Exception.Message) $($_.ErrorDetails.Message)" -match '\b404\b|NotFound') { return $false }; throw }
}

function Restore-BpAccount {
    param([Parameter(Mandatory)][string]$Id)
    $null = Invoke-BpEntraGraph -Path "directory/deletedItems/$Id/restore" -Method Post
}

function Test-BpInEntraGroup {
    param([Parameter(Mandatory)][string]$GroupId, [Parameter(Mandatory)][string]$UserId)
    $path = "groups/$GroupId/members?`$select=id&`$top=999"
    while ($path) {
        $page = Invoke-BpEntraGraph -Path $path
        if ($UserId -in @($page.value | ForEach-Object { $_.id })) { return $true }
        $next = "$($page.'@odata.nextLink')"
        $path = if ($next) { $next -replace '^https://graph\.microsoft\.com/v1\.0/', '' } else { '' }
    }
    return $false
}

# The Entra ID groups a user is in, also through other groups.
function Get-BpEntraGroups {
    param([Parameter(Mandatory)][string]$UserId)
    return , @((Invoke-BpEntraGraph -Path "users/$UserId/transitiveMemberOf/microsoft.graph.group?`$select=id,displayName,groupTypes&`$top=999").value)
}

function Add-BpEntraMember {
    param([Parameter(Mandatory)][string]$GroupId, [Parameter(Mandatory)][string]$UserId)
    $null = Invoke-BpEntraGraph -Path "groups/$GroupId/members/`$ref" -Method Post -Body @{ '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$UserId" }
}

# guestEntraGroup from the installation's parameter file, as an object id. Empty: not in use.
function Get-BpSharedGroupId {
    if ($null -ne $script:SharedGroupId) { return $script:SharedGroupId }
    $parameters = Get-Content -LiteralPath (Get-BpTestRun).Config.ParametersPath -Raw -Encoding utf8 | ConvertFrom-Json
    $value = "$($parameters.guestEntraGroup.value)".Trim()
    if ($value -and $value -notmatch '^[0-9a-fA-F]{8}-([0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$') {
        $groups = @((Invoke-BpEntraGraph -Path "groups?`$filter=$([Uri]::EscapeDataString("displayName eq '$($value.Replace("'", "''"))'"))&`$select=id").value)
        if ($groups.Count -ne 1) { throw "guestEntraGroup '$value' passer med $($groups.Count) grupper" }
        $value = $groups[0].id
    }
    $script:SharedGroupId = $value
    return $value
}

function Invoke-BpSiteRest {
    param([Parameter(Mandatory)][string]$Site, [Parameter(Mandatory)][string]$Path, [string]$Method = 'Get', $Body)
    $p = @{ Url = $Path; Method = $Method; Connection = $script:SiteConnections[(Get-BpTestSite $Site).Name] }
    # A Post without content fails in SharePoint (InvalidClientQueryException): send an empty object
    if ($null -eq $Body -and $Method -eq 'Post') { $Body = @{} }
    if ($null -ne $Body) { $p.Content = $Body; $p.ContentType = 'application/json;odata=nometadata' }
    return Invoke-PnPSPRestMethod @p
}

function Get-BpSiteUser {
    param([Parameter(Mandatory)][string]$Site, [Parameter(Mandatory)][string]$Upn)
    return @((Invoke-BpSiteRest -Site $Site -Path '/_api/web/siteusers?$select=Id,LoginName,Email&$top=5000').value | Where-Object { "$($_.LoginName)".Split('|')[-1] -eq $Upn }) | Select-Object -First 1
}

# What a guest has on a site now.
function Get-BpGuestState {
    param([Parameter(Mandatory)][string]$Guest, [Parameter(Mandatory)][string]$Site)
    Assert-BpTestGuest $Guest
    $s = Get-BpTestSite $Site
    $state = [ordered]@{ Exists = $false; Id = ''; Upn = ''; OnSite = $false; Groups = @(); InM365Group = $false; InSharedGroup = $false }
    $user = Get-BpGuestUser -Address $Guest
    if ($user) {
        $state.Exists = $true; $state.Id = "$($user.id)"; $state.Upn = "$($user.userPrincipalName)"
        $siteUser = Get-BpSiteUser -Site $Site -Upn $state.Upn
        if ($siteUser) {
            $state.OnSite = $true
            $state.Groups = @((Invoke-BpSiteRest -Site $Site -Path "/_api/web/getuserbyid($($siteUser.Id))/groups?`$select=Title").value | ForEach-Object { "$($_.Title)" } | Sort-Object)
        }
        if ($s.GroupId) { $state.InM365Group = Test-BpInEntraGroup -GroupId $s.GroupId -UserId $state.Id }
        $shared = Get-BpSharedGroupId
        if ($shared) { $state.InSharedGroup = Test-BpInEntraGroup -GroupId $shared -UserId $state.Id }
    }
    return [pscustomobject]$state
}

# ---------------------------------------------------------------------------
# The test sites
# ---------------------------------------------------------------------------
# Orders A (group, Owner1), B (communication site, Owner1) and C (group, Owner2), and gives
# each the groups 'BPTEST Les' and 'BPTEST Rediger'.
function New-BpGuestSites {
    $run = Get-BpTestRun
    $plan = @(
        @{ Name = 'A'; Owner = 1; Type = 'Office 365 Group' }
        @{ Name = 'B'; Owner = 1; Type = 'Communication Site' }
        @{ Name = 'C'; Owner = 2; Type = 'Office 365 Group' }
    )
    foreach ($p in $plan) { $p.Order = New-BpTestOrder -CaseId "GUEST-SITE-$($p.Name)" -SpaceTypeInternal $p.Type -Fields @{ Owners = @((Get-BpOwner $p.Owner).Upn); ExternalSharingRequired = $true } }
    $done = Wait-BpTestOrder -Id @($plan | ForEach-Object { $_.Order.Id }) -TimeoutMinutes $run.Config.OrderTimeoutMinutes
    foreach ($o in $done) { if ($o.Status -ne 'Space Created') { throw "Bestilling $($o.Id) ble '$($o.Status)': $($o.StatusReason)" } }
    foreach ($p in $plan) {
        $o = $done | Where-Object Id -eq $p.Order.Id
        $groupId = if ($o.GroupId -and $o.GroupId -ne [guid]::Empty) { $o.GroupId } else { '' }
        if ($groupId) { Add-BpLedgerEntry -Kind Group -CaseId "GUEST-SITE-$($p.Name)" -Id $groupId -Url $o.SiteUrl -Title $p.Order.Title }
        else { Add-BpLedgerEntry -Kind Site -CaseId "GUEST-SITE-$($p.Name)" -Url $o.SiteUrl -Title $p.Order.Title }
        # The administrator must read the site. The runbooks ask about the owner, so this
        # does not change who may invite and remove.
        Set-PnPTenantSite -Identity $o.SiteUrl -Owners $run.Me -SharingCapability ExternalUserSharingOnly -Connection (Get-BpConnection)
        $script:Sites[$p.Name] = [pscustomobject]@{ Name = $p.Name; Url = "$($o.SiteUrl)".TrimEnd('/'); Title = $p.Order.Title; Alias = $p.Order.Alias; GroupId = $groupId; Owner = $p.Owner }
        $script:SiteConnections[$p.Name] = Connect-BpSpace -Url $o.SiteUrl
        foreach ($g in @{ Title = 'BPTEST Les'; Role = 'Read' }, @{ Title = 'BPTEST Rediger'; Role = 'Edit' }) {
            $group = Invoke-BpSiteRest -Site $p.Name -Path '/_api/web/sitegroups' -Method Post -Body @{ Title = $g.Title }
            Add-BpSiteRole -Site $p.Name -PrincipalId $group.Id -Role $g.Role
        }
    }
}

# Gives a principal a permission level on the site, or on a file with its own permissions.
function Add-BpSiteRole {
    param([Parameter(Mandatory)][string]$Site, [Parameter(Mandatory)][int]$PrincipalId, [ValidateSet('Read', 'Edit')][string]$Role = 'Read', [string]$FileUrl = '')
    $target = '/_api/web'
    if ($FileUrl) {
        $target = "/_api/web/getfilebyserverrelativeurl('$FileUrl')/listitemallfields"
        $null = Invoke-BpSiteRest -Site $Site -Path "$target/breakroleinheritance(copyRoleAssignments=true,clearSubscopes=true)" -Method Post
    }
    $null = Invoke-BpSiteRest -Site $Site -Path "$target/roleassignments/addroleassignment(principalid=$PrincipalId,roledefid=$($script:RoleIds[$Role]))" -Method Post
}

# A small text file in the default library. Returns its server relative address.
function New-BpTestFile {
    param([Parameter(Mandatory)][string]$Site, [Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+$')][string]$Name)
    $conn = $script:SiteConnections[(Get-BpTestSite $Site).Name]
    $library = Invoke-BpSiteRest -Site $Site -Path '/_api/web/defaultdocumentlibrary/rootfolder?$select=ServerRelativeUrl'
    $path = Join-Path (Get-BpTestRun).Folder "$Name.txt"
    'BPTEST' | Set-Content -LiteralPath $path
    $relative = "$($library.ServerRelativeUrl)".Substring(([Uri](Get-BpTestSite $Site).Url).AbsolutePath.Length).Trim('/')
    $null = Add-PnPFile -Path $path -Folder $relative -Connection $conn
    return "$($library.ServerRelativeUrl)/$Name.txt"
}

# Whether a principal has its own permission on a file.
function Test-BpFileRole {
    param([Parameter(Mandatory)][string]$Site, [Parameter(Mandatory)][string]$FileUrl, [Parameter(Mandatory)][int]$PrincipalId)
    $r = Invoke-BpSiteRest -Site $Site -Path "/_api/web/getfilebyserverrelativeurl('$FileUrl')/listitemallfields/roleassignments?`$select=PrincipalId"
    return $PrincipalId -in @($r.value | ForEach-Object { [int]$_.PrincipalId })
}

# Gives the Microsoft 365 group of one test site read access to another test site.
function Add-BpGroupToSite {
    param([Parameter(Mandatory)][string]$GroupOf, [Parameter(Mandatory)][string]$Site)
    $login = "c:0o.c|federateddirectoryclaimprovider|$((Get-BpTestSite $GroupOf).GroupId)"
    $user = Invoke-BpSiteRest -Site $Site -Path '/_api/web/ensureuser' -Method Post -Body @{ logonName = $login }
    Add-BpSiteRole -Site $Site -PrincipalId $user.Id -Role Read
}

function Remove-BpFromSiteGroup {
    param([Parameter(Mandatory)][string]$Site, [Parameter(Mandatory)][string]$Guest, [Parameter(Mandatory)][string]$Group)
    $state = Get-BpGuestState -Guest $Guest -Site $Site
    $user = Get-BpSiteUser -Site $Site -Upn $state.Upn
    $null = Invoke-BpSiteRest -Site $Site -Path "/_api/web/sitegroups/getbyname('$([Uri]::EscapeDataString($Group))')/users/removebyid($($user.Id))" -Method Post
}

# A Microsoft 365 group nobody but the administrator owns, for the tests of other groups.
function New-BpOtherGroup {
    param([Parameter(Mandatory)][string]$CaseId)
    $name = Get-BpTestName -CaseId $CaseId
    $g = Invoke-BpEntraGraph -Path 'groups' -Method Post -Body @{ displayName = $name.Title; mailNickname = $name.Alias; mailEnabled = $true; securityEnabled = $false; groupTypes = @('Unified'); visibility = 'Private' }
    Add-BpLedgerEntry -Kind Group -CaseId $CaseId -Id $g.id -Title $name.Title
    return "$($g.id)"
}

# Sets a request to Failed, as when the Logic App fails after the guest got access. The
# administrator writes it, so the row was last written by somebody else than its creator.
function Set-BpRequestFailed {
    param([Parameter(Mandatory)][int]$Id)
    $ledger = Get-BpLedger -Path (Get-BpTestRun).LedgerPath
    $mine = @($ledger | Where-Object { $_.Kind -eq 'ListItem' -and $_.List -eq $script:RequestsList -and "$($_.Id)" -eq "$Id" })
    if (-not $mine) { throw "Invitasjon $Id er ikke laget av denne kjøringen" }
    $null = Set-PnPListItem -List $script:RequestsList -Identity $Id -Values @{ Status = 'Failed' } -Connection (Get-BpConnection)
}

# What stops the run from asking for deletion of a guest's account: anything the guest has
# that the run did not give. Should a check in the product fail, nothing else is lost.
function Get-BpUnknownAccess {
    param([Parameter(Mandatory)][string]$Guest, [string[]]$KnownGroupIds = @())
    Assert-BpTestGuest $Guest
    $user = Get-BpGuestUser -Address $Guest
    if (-not $user) { return }
    $known = @($KnownGroupIds) + @($script:Sites.Values | ForEach-Object { $_.GroupId }) + @(Get-BpSharedGroupId) | Where-Object { $_ }
    foreach ($g in (Get-BpEntraGroups -UserId $user.id)) { if ($g.id -notin $known) { "gruppen «$($g.displayName)»" } }
    $urls = @($script:Sites.Values | ForEach-Object { $_.Url })
    foreach ($row in @(Get-PnPListItem -List $script:RequestsList -PageSize 2000 -Connection (Get-BpConnection))) {
        $f = $row.FieldValues
        if ("$($f['GuestId'])" -ne "$($user.id)" -and "$($f['Title'])" -ne $Guest) { continue }
        if ("$($f['SiteUrl'])".TrimEnd('/') -notin $urls) { "området $($f['SiteUrl'])" }
    }
}

function Read-BpAnswer {
    param([Parameter(Mandatory)][string]$Question)
    while ($true) {
        $a = "$(Read-Host "$Question (ja/nei/hopp over)")".Trim().ToLowerInvariant()
        if ($a -in 'ja', 'nei', 'hopp over') { return $a }
    }
}

Export-ModuleMember -Function @(
    'Test-BpGuestConfig', 'Get-BpGuestAddress', 'Get-BpRefusedAddress', 'Assert-BpTestGuest', 'Get-BpTestSite',
    'Connect-BpOwner', 'Get-BpOwner', 'Set-BpOwnerItem', 'Remove-BpOwnerItem', 'Set-BpOwnerSystemField',
    'New-BpInvitation', 'New-BpRemoval', 'Get-BpGuestItem', 'Wait-BpGuestItem', 'Add-BpGuestToLedger',
    'Get-BpGuestUser', 'Test-BpAccount', 'Restore-BpAccount', 'Get-BpEntraGroups', 'Add-BpEntraMember', 'Get-BpSharedGroupId', 'Get-BpGuestState', 'Get-BpSiteUser',
    'New-BpGuestSites', 'Add-BpSiteRole', 'New-BpTestFile', 'Test-BpFileRole', 'Add-BpGroupToSite', 'Remove-BpFromSiteGroup', 'New-BpOtherGroup', 'Set-BpRequestFailed', 'Get-BpUnknownAccess',
    'Read-BpAnswer'
)
