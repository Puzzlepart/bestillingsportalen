<#
.SYNOPSIS
    Makes the front page of the provisioning site once: the view the list on the page shows,
    the page itself, and - by fixed rules - the site's front page.

.DESCRIPTION
    The page is SitePages/Bestillingsportalen.aspx, made from Templates/FrontPage.xml: a
    banner, how to order next to the order web part, projects in Prosjektportalen, links to
    bestillingsportalen.no and to the lists an administrator uses, who can order, and the most
    recent requests. The names, the designs, the web parts, the view and the texts in each language
    are in FrontPage.psd1.

    deploy.ps1 runs the script after the SPFx packages are deployed, because the order web
    part must be in the app catalog when the page is made. In this order:

    1. Texts      The texts for the site's language, or English for a language
                  FrontPage.psd1 does not have.

    2. Page there If the page is already there, nothing is changed: not the page, not the
                  view, not the front page. A page is never overwritten or made again, so
                  the changes made to it on the site stay. The script only checks that the
                  view the list web part on the page shows is still in the list (by id, so
                  a view that was only renamed is fine).

                  The one exception is a page in an older design (Layouts in FrontPage.psd1)
                  that is still at version 1.0: FrontPage.ps1 published it and no one has
                  edited it since. It is replaced with the design FrontPage.xml makes now, at
                  the same address and with the same view: it goes to the recycle bin, and
                  steps 3-5 make it again. If the new page cannot be made, the old one is
                  restored from the recycle bin. A page that has been edited keeps its
                  design, with an INFO; -Replace replaces it anyway.

    3. View       The view 'Enkel visning' ('Simple view' in English) in 'Provisioning
                  Requests': title, status, type and created, the newest first, 10 rows.
                  A view with that title is used as it is; otherwise it is made. It is not
                  in the list template, because PnP deletes a view with the same title and
                  makes it again each time the template is applied - with a new id, which
                  the list web part would lose.

    4. Page       FrontPage.xml is applied with the texts and the id of the view. The text on
                  who can order links to the group for the people who order (RequestersGroup,
                  which deploy.ps1 makes), or to the site's permissions when it is not there.

    5. Check      The page must have all the web parts in FrontPage.psd1. A web part the
                  template could not add - most often the order web part, before its
                  package is deployed and published - leaves the page without it, and the
                  page is never made again. So a page that misses one goes to the recycle
                  bin, with a WARNING. The view stays, and the next run makes the page.

    6. Front page Without -IsUpgrade, a new installation: the new page becomes the front
                  page. With -IsUpgrade only if the front page is Home.aspx and Home.aspx is
                  as SharePoint made it - its four web parts and no text. Otherwise the
                  front page is left as it is, with an INFO on how to change it.

    Returns one object per result, with Component, Status (OK, INFO, WARNING or FAILED) and
    Detail. deploy.ps1 puts them in its report.

.PARAMETER SiteConnection
    PnP connection to the provisioning site (Connect-PnPOnline ... -ReturnConnection).

.PARAMETER IsUpgrade
    The site was there before this deployment. The new page then becomes the front page
    only if Home.aspx is the front page and has not been changed. Use it whenever you run
    the script on its own, so a front page the site has chosen stays.

.PARAMETER Replace
    Replace the page even if it has been edited on the site: it goes to the recycle bin,
    with the changes made to it, and is made again from FrontPage.xml. The front page is
    not changed, because the address stays the same.

.PARAMETER TemplateFolder
    The folder with FrontPage.xml. Default: ..\Templates, next to this folder.

.EXAMPLE
    $site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
    ./FrontPage.ps1 -SiteConnection $site -IsUpgrade -WhatIf

    Shows what the script would do on an existing installation, without changing anything.
    Run it again without -WhatIf to do it.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory = $true)]$SiteConnection,
    [switch]$IsUpgrade,
    [switch]$Replace,
    [string]$TemplateFolder = (Join-Path (Split-Path $PSScriptRoot -Parent) 'Templates')
)

$ErrorActionPreference = 'Stop'
$cmdlet = $PSCmdlet
$manifest = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'FrontPage.psd1')
$templateFile = Join-Path $TemplateFolder 'FrontPage.xml'
$pageUrl = "SitePages/$($manifest.PageName)"
$results = [System.Collections.Generic.List[object]]::new()

function AddResult([string]$Component, [string]$Status, [string]$Detail) {
    $results.Add([pscustomobject]@{ Component = $Component; Status = $Status; Detail = $Detail })
}

function FirstLine($ErrorRecord) {
    ("$($ErrorRecord.Exception.Message)" -split "`r?`n")[0]
}

function NormalizeId($Id) {
    "$Id".Trim().Trim('{', '}').ToLowerInvariant()
}

function IsText($Control) {
    $Control.GetType().Name -eq 'PageText' -or "$($Control.ControlType)" -eq '4'
}

# The texts for the site's language, or the fallback language's. Every parameter the
# template uses must be there, and no text may contain " or \ - the texts go into the web
# parts' JSON as they are.
function GetTexts {
    $web = Get-PnPWeb -Includes Language -Connection $SiteConnection
    $lcid = [int]$web.Language
    $texts = $manifest.Languages[$lcid]
    $note = "the texts for LCID $lcid"
    if ($null -eq $texts) {
        $texts = $manifest.Languages[$manifest.FallbackLanguage]
        $note = "the texts for LCID $($manifest.FallbackLanguage): FrontPage.psd1 has none for the site's LCID $lcid"
    }
    $used = @([regex]::Matches((Get-Content -LiteralPath $templateFile -Raw -Encoding utf8), '\{parameter:(\w+)\}') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $missing = @($used | Where-Object { $_ -ne 'RecentViewId' -and -not $texts.ContainsKey($_) })
    $unsafe = @($texts.Keys | Where-Object { "$($texts[$_])" -match '["\\]' })
    [pscustomobject]@{ Texts = $texts; Note = $note; Missing = $missing; Unsafe = $unsafe }
}

# Whether the page is in Site Pages. An empty answer means it is not there; a timeout or
# any other error stops the script. Get-PnPPage cannot tell the two apart, and a page
# taken for missing would be made over a customer's page - or moved to the recycle bin.
function PageItem([string]$Name) {
    $query = "<View><Query><Where><Eq><FieldRef Name='FileLeafRef'/><Value Type='File'>$Name</Value></Eq></Where></Query><RowLimit>1</RowLimit></View>"
    @(Get-PnPListItem -List 'SitePages' -Query $query -Connection $SiteConnection | Where-Object { $null -ne $_ })[0]
}

function PageExists([string]$Name) {
    $null -ne (PageItem $Name)
}

# The version of the page in Site Pages. A page FrontPage.ps1 made and no one has edited
# is at 1.0: published once. Saving it in the browser makes 1.1, publishing it 2.0.
function PageVersion([string]$Name) {
    "$((PageItem $Name).FieldValues['_UIVersionString'])"
}

# The layout of the page, as in Layouts in FrontPage.psd1: '<section type>:<background>:
# <web parts>' for each section, top to bottom, the web parts column by column. A web part
# that is not in RequiredWebParts is given by its id.
function PageLayout($Page) {
    $names = @{}
    foreach ($key in $manifest.RequiredWebParts.Keys) { $names[(NormalizeId $manifest.RequiredWebParts[$key])] = $key }
    $sections = @($Page.Controls | ForEach-Object { $_.Section } | Sort-Object Order -Unique)
    @(foreach ($section in $sections) {
            $controls = @($Page.Controls | Where-Object { $_.Section.Order -eq $section.Order } | Sort-Object { $_.Column.Order }, Order | ForEach-Object {
                    if (IsText $_) { 'Text' }
                    else { $id = NormalizeId $_.WebPartId; if ($names.ContainsKey($id)) { $names[$id] } else { $id } }
                })
            "$($section.Type):$([int]$section.ZoneEmphasis):$($controls -join ',')"
        }) -join '|'
}

# The design of the page by its layout, or nothing for a layout of its own.
function PageDesign($Page) {
    $layout = PageLayout $Page
    @($manifest.Layouts.Keys | Where-Object { $manifest.Layouts[$_] -eq $layout })[0]
}

# The page, or nothing if it is not there. Errors stop the script.
function GetPage([string]$Name) {
    if (PageExists $Name) { Get-PnPPage -Identity $Name -Connection $SiteConnection -ErrorAction Stop }
}

# The ids of the views the list web parts on the page show.
function PageViewIds($Page) {
    foreach ($control in @($Page.Controls | Where-Object { (NormalizeId $_.WebPartId) -eq (NormalizeId $manifest.RequiredWebParts.List) })) {
        $viewId = "$(("$($control.PropertiesJson)" | ConvertFrom-Json).selectedViewId)"
        if (-not [string]::IsNullOrWhiteSpace($viewId)) { NormalizeId $viewId }
    }
}

# The views the list web parts on the page show that are no longer in their list. A web
# part that shows the list's default view (no view id) has nothing to lose.
function MissingViews($Page) {
    foreach ($control in @($Page.Controls | Where-Object { (NormalizeId $_.WebPartId) -eq (NormalizeId $manifest.RequiredWebParts.List) })) {
        $properties = "$($control.PropertiesJson)" | ConvertFrom-Json
        $viewId = "$($properties.selectedViewId)"
        if ([string]::IsNullOrWhiteSpace($viewId)) { continue }
        $list = if ($properties.selectedListId) { Get-PnPList -Identity "$($properties.selectedListId)" -Connection $SiteConnection -ErrorAction SilentlyContinue }
        $views = if ($list) { @(Get-PnPView -List $list -Connection $SiteConnection) } else { @() }
        if (-not ($views | Where-Object { (NormalizeId $_.Id) -eq (NormalizeId $viewId) })) { $viewId }
    }
}

# The web parts the page lacks, as text: '<name> (<found> of <required>)'.
function MissingWebParts($Page) {
    foreach ($name in $manifest.RequiredCounts.Keys | Sort-Object) {
        $required = $manifest.RequiredCounts[$name]
        $found = if ($name -eq 'Text') {
            @($Page.Controls | Where-Object { IsText $_ }).Count
        }
        else {
            $id = NormalizeId $manifest.RequiredWebParts[$name]
            @($Page.Controls | Where-Object { (NormalizeId $_.WebPartId) -eq $id }).Count
        }
        if ($found -lt $required) { "$name ($found of $required)" }
    }
}

# Home.aspx as SharePoint made it: exactly its four web parts, and no text. A Home.aspx
# that cannot be read counts as changed, so the front page is left as it is.
function HomeIsUntouched {
    $homePage = try { GetPage 'Home.aspx' } catch { $null }
    if ($null -eq $homePage) { return $false }
    if (@($homePage.Controls | Where-Object { IsText $_ }).Count -gt 0) { return $false }
    $found = @($homePage.Controls | ForEach-Object { NormalizeId $_.WebPartId } | Where-Object { $_ } | Sort-Object -Unique)
    $expected = @($manifest.DefaultHomeWebParts | ForEach-Object { NormalizeId $_ } | Sort-Object -Unique)
    ($found -join ',') -eq ($expected -join ',')
}

function SetFrontPage {
    $current = "$(Get-PnPHomePage -Connection $SiteConnection)".TrimStart('/')
    if ($current -ieq $pageUrl) {
        AddResult 'front page' 'OK' "$pageUrl is the front page"
        return
    }
    $command = "Set-PnPHomePage -RootFolderRelativeUrl $pageUrl"
    if ($IsUpgrade) {
        $reason = if ($current -ine 'SitePages/Home.aspx') { "the front page is $current, not SitePages/Home.aspx" }
        elseif (-not (HomeIsUntouched)) { 'Home.aspx is not as SharePoint made it: it has other web parts, or text, or could not be read' }
        if ($reason) {
            AddResult 'front page' 'INFO' "Left as $current, because $reason. To make $pageUrl the front page, connect to the site and run: $command"
            return
        }
    }
    if (-not $cmdlet.ShouldProcess($current, "Make $pageUrl the front page")) {
        AddResult 'front page' 'INFO' "Would be changed from $current to $pageUrl$(if ($IsUpgrade) { ': Home.aspx is as SharePoint made it' })"
        return
    }
    Set-PnPHomePage -RootFolderRelativeUrl $pageUrl -Connection $SiteConnection
    AddResult 'front page' 'OK' "Changed from $current to $pageUrl"
}

Write-Host "Front page: checking $pageUrl..." -ForegroundColor Yellow

# 1. The texts
$language = GetTexts
if ($language.Missing.Count -gt 0 -or $language.Unsafe.Count -gt 0) {
    $problems = @()
    if ($language.Missing.Count -gt 0) { $problems += "missing: $($language.Missing -join ', ')" }
    if ($language.Unsafe.Count -gt 0) { $problems += "contain "" or \: $($language.Unsafe -join ', ')" }
    AddResult 'texts' 'FAILED' "Nothing was made. Fix $($language.Note) in FrontPage.psd1 ($($problems -join '; ')) and run FrontPage.ps1 -IsUpgrade again"
    return $results
}

# 2. A page that is there is kept as it is - unless it has an older design and no one has
#    edited it, or -Replace
$design = $manifest.Design
$oldPage = GetPage $manifest.PageName
$replaceReason = $null
if ($null -ne $oldPage) {
    $oldDesign = PageDesign $oldPage
    $version = PageVersion $manifest.PageName
    if ($Replace) {
        $replaceReason = '-Replace'
    }
    elseif ($null -ne $oldDesign -and $oldDesign -lt $design -and $version -eq '1.0') {
        $replaceReason = "it has design $oldDesign, and no one has edited it (version 1.0)"
    }
    else {
        $current = "$(Get-PnPHomePage -Connection $SiteConnection)".TrimStart('/')
        $frontPageText = if ($current -ieq $pageUrl) { 'it is the front page' } else { "the front page is $current" }
        AddResult 'page' 'OK' "Kept: $pageUrl exists and is never overwritten ($frontPageText)"
        if ($oldDesign -ne $design) {
            $what = if ($null -eq $oldDesign) { 'a layout of its own' } else { "design $oldDesign" }
            AddResult 'design' 'INFO' "$pageUrl keeps $what, because it has been edited on the site (version $version). To get design $design, run FrontPage.ps1 -IsUpgrade -Replace: it moves the page to the recycle bin, with the changes made to it, and makes it again"
        }
        if (@(MissingViews $oldPage).Count -gt 0) {
            AddResult 'view' 'WARNING' $manifest.ViewGoneMessage
        }
        return $results
    }
}

# 3. The view
$list = Get-PnPList -Identity $manifest.View.List -Connection $SiteConnection -ErrorAction SilentlyContinue
if ($null -eq $list) {
    AddResult 'view' 'FAILED' "The list '$($manifest.View.List)' is not on the site, so neither the view nor the page was made. Apply the PnP template (deploy.ps1) and run FrontPage.ps1 -IsUpgrade again"
    return $results
}
$viewTitle = $language.Texts.ViewTitle
$view = $null
if ($replaceReason) {
    # The view the page shows now, also if it has been renamed
    $shown = @(PageViewIds $oldPage)
    $view = @(Get-PnPView -List $list -Connection $SiteConnection | Where-Object { (NormalizeId $_.Id) -in $shown })[0]
    if ($null -ne $view) { $viewTitle = $view.Title }
}
if ($null -eq $view) {
    foreach ($candidate in @(Get-PnPView -List $list -Connection $SiteConnection | Where-Object { $_.Title -eq $viewTitle })) {
        if (-not (Get-PnPProperty -ClientObject $candidate -Property PersonalView -Connection $SiteConnection)) { $view = $candidate; break }
    }
}
if ($null -ne $view) {
    AddResult 'view' 'OK' "Uses '$viewTitle' ($($view.Id)) in '$($manifest.View.List)', which is there"
}
elseif ($cmdlet.ShouldProcess("$($manifest.View.List) / $viewTitle", 'Make the view')) {
    $view = Add-PnPView -List $list -Title $viewTitle -Fields $manifest.View.Fields -Query $manifest.View.Query -RowLimit $manifest.View.RowLimit -Paged -Connection $SiteConnection
    AddResult 'view' 'OK' "Made '$viewTitle' ($($view.Id)) in '$($manifest.View.List)'. The list on the front page shows it - do not delete it"
}
else {
    AddResult 'view' 'INFO' "Would make '$viewTitle' in '$($manifest.View.List)': $($manifest.View.Fields -join ', '), the newest first, $($manifest.View.RowLimit) rows"
}

# 4. The page. A page that is replaced goes to the recycle bin first, and comes back if the
#    new one cannot be made.
$action = if ($replaceReason) { "Replace the page with design $design from FrontPage.xml" } else { 'Make the page from FrontPage.xml' }
if (-not $cmdlet.ShouldProcess($pageUrl, $action)) {
    if ($replaceReason) {
        AddResult 'page' 'INFO' "Would replace $pageUrl with design $design, with $($language.Note), because $($replaceReason): the page would go to the recycle bin and be made again at the same address"
    }
    else {
        AddResult 'page' 'INFO' "Would make $pageUrl from FrontPage.xml, with $($language.Note)"
    }
    SetFrontPage
    return $results
}
$recycled = $null
if ($replaceReason) {
    # The id of the page in the recycle bin, to take it back if the new page cannot be made.
    # Older versions of PnP.PowerShell return no id: then it is the newest item with the
    # page's name in Site Pages.
    $removed = Remove-PnPPage -Identity $manifest.PageName -Recycle -Force -Connection $SiteConnection
    $recycled = if ($removed -and $removed.PSObject.Properties['RecycleBinItemId']) { $removed.RecycleBinItemId }
    if (-not $recycled) {
        $recycled = @(Get-PnPRecycleBinItem -FirstStage -Connection $SiteConnection | Where-Object { $_.LeafName -eq $manifest.PageName -and $_.DirName -match '/SitePages$' } | Sort-Object DeletedDate -Descending)[0].Id
    }
}

# Takes back the page that was replaced, after the new one is gone. Returns what happened.
function RestoreOldPage {
    try {
        if (-not $recycled) { throw 'its id in the recycle bin was not found' }
        Restore-PnPRecycleBinItem -Identity $recycled -Force -Connection $SiteConnection | Out-Null
        'The old page is back from the recycle bin'
    }
    catch {
        "The old page could not be taken back ($(FirstLine $_)): restore $($manifest.PageName) from the site's recycle bin"
    }
}

# The link to the group for the people who order goes where [group] is in RequestersText.
# The group is found by its name in any language in FrontPage.psd1. deploy.ps1 makes it, but
# this script also runs on its own: without the group, the link goes to the site's permissions.
$groupNames = @($manifest.Languages.Values | ForEach-Object { "$($_.RequestersGroup)" })
$groupLink = $null
try {
    $webUrl = "$((Get-PnPWeb -Includes Url -Connection $SiteConnection -ErrorAction Stop).Url)".TrimEnd('/')
    $requestersGroup = @(Get-PnPGroup -Connection $SiteConnection -ErrorAction Stop) | Where-Object { $groupNames -contains "$($_.Title)" } | Select-Object -First 1
    if ($requestersGroup) {
        $groupLink = "<a href='$webUrl/_layouts/15/people.aspx?MembershipGroupId=$($requestersGroup.Id)'>$($requestersGroup.Title)</a>"
    }
    else {
        $groupLink = "<a href='$webUrl/_layouts/15/user.aspx'>$($language.Texts.RequestersGroup)</a>"
        AddResult 'requesters group' 'INFO' "The group '$($language.Texts.RequestersGroup)' is not on the site, so the text on who can order links to the site's permissions. deploy.ps1 makes the group"
    }
}
catch {
    $groupLink = "$($language.Texts.RequestersGroup)"
    AddResult 'requesters group' 'INFO' "The group could not be looked up ($(FirstLine $_)), so the text on who can order names it without a link"
}

$parameters = @{ RecentViewId = "$($view.Id)" }
foreach ($key in $language.Texts.Keys) { $parameters[$key] = $language.Texts[$key] }
$parameters.RequestersText = "$($parameters.RequestersText)".Replace('[group]', $groupLink)
$templateError = $null
try {
    Invoke-PnPSiteTemplate -Path $templateFile -Parameters $parameters -Connection $SiteConnection
}
catch {
    $templateError = FirstLine $_
}

# 5. The page must have every web part - it is never made again
$page = GetPage $manifest.PageName
if ($null -eq $page) {
    $reason = if ($templateError) { $templateError } else { 'the template made no page' }
    if ($replaceReason) {
        AddResult 'page' 'FAILED' "Not replaced: $reason. $(RestoreOldPage)"
        return $results
    }
    AddResult 'page' 'FAILED' "Not made: $reason. The view '$viewTitle' stays. Run FrontPage.ps1 -IsUpgrade again"
    return $results
}
$missing = @(MissingWebParts $page)
if ($missing.Count -gt 0) {
    Remove-PnPPage -Identity $manifest.PageName -Recycle -Force -Connection $SiteConnection | Out-Null
    if ($replaceReason) {
        AddResult 'page' 'WARNING' "Not replaced: the new page lacked $($missing -join ', '), so it was moved to the recycle bin. $(RestoreOldPage)$(if ($templateError) { ". The template said: $templateError" })"
        return $results
    }
    $orderHint = if ($missing -match '^Order ') { ' The order web part is probably not deployed or published in the app catalog yet.' } else { '' }
    AddResult 'page' 'WARNING' "Not made: the page lacked $($missing -join ', '), so it was moved to the recycle bin.$orderHint Run FrontPage.ps1 -IsUpgrade again to make it, with the view '$viewTitle' that stays$(if ($templateError) { ". The template said: $templateError" })"
    return $results
}
$made = if ($replaceReason) { "Replaced $pageUrl with design $design, with $($language.Note), because $replaceReason. The old page is in the recycle bin" } else { "Made $pageUrl with $($language.Note)" }
if ($templateError) {
    AddResult 'page' 'WARNING' "$made. The template reported: $templateError. Check the page"
}
else {
    AddResult 'page' 'OK' $made
}

# 6. The front page
SetFrontPage
$results
