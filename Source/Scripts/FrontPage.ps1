<#
.SYNOPSIS
    Makes the front page of the provisioning site once: the view the list on the page shows,
    the page itself, and - by fixed rules - the site's front page.

.DESCRIPTION
    The page is SitePages/Bestillingsportalen.aspx, made from Templates/FrontPage.xml: an
    introduction, links to bestillingsportalen.no, the order web part, the most recent
    requests and links to the lists an administrator uses. The names, the web parts, the
    view and the texts in each language are in FrontPage.psd1.

    deploy.ps1 runs the script after the SPFx packages are deployed, because the order web
    part must be in the app catalog when the page is made. In this order:

    1. Texts      The texts for the site's language, or English for a language
                  FrontPage.psd1 does not have.

    2. Page there If the page is already there, nothing is changed: not the page, not the
                  view, not the front page. A page is never overwritten or made again, so
                  the changes made to it on the site stay. The script only checks that the
                  view the list web part on the page shows is still in the list (by id, so
                  a view that was only renamed is fine).

    3. View       The view 'Enkel visning' ('Simple view' in English) in 'Provisioning
                  Requests': title, status, type and created, the newest first, 10 rows.
                  A view with that title is used as it is; otherwise it is made. It is not
                  in the list template, because PnP deletes a view with the same title and
                  makes it again each time the template is applied - with a new id, which
                  the list web part would lose.

    4. Page       FrontPage.xml is applied with the texts and the id of the view.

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
function PageExists([string]$Name) {
    $query = "<View><Query><Where><Eq><FieldRef Name='FileLeafRef'/><Value Type='File'>$Name</Value></Eq></Where></Query><RowLimit>1</RowLimit></View>"
    @(Get-PnPListItem -List 'SitePages' -Query $query -Connection $SiteConnection | Where-Object { $null -ne $_ }).Count -gt 0
}

# The page, or nothing if it is not there. Errors stop the script.
function GetPage([string]$Name) {
    if (PageExists $Name) { Get-PnPPage -Identity $Name -Connection $SiteConnection -ErrorAction Stop }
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

# 2. A page that is there is kept as it is
$page = GetPage $manifest.PageName
if ($null -ne $page) {
    $current = "$(Get-PnPHomePage -Connection $SiteConnection)".TrimStart('/')
    $frontPageText = if ($current -ieq $pageUrl) { 'it is the front page' } else { "the front page is $current" }
    AddResult 'page' 'OK' "Kept: $pageUrl exists and is never overwritten ($frontPageText)"
    if (@(MissingViews $page).Count -gt 0) {
        AddResult 'view' 'WARNING' $manifest.ViewGoneMessage
    }
    return $results
}

# 3. The view
$list = Get-PnPList -Identity $manifest.View.List -Connection $SiteConnection -ErrorAction SilentlyContinue
if ($null -eq $list) {
    AddResult 'view' 'FAILED' "The list '$($manifest.View.List)' is not on the site, so neither the view nor the page was made. Apply the PnP template (deploy.ps1) and run FrontPage.ps1 -IsUpgrade again"
    return $results
}
$viewTitle = $language.Texts.ViewTitle
$view = $null
foreach ($candidate in @(Get-PnPView -List $list -Connection $SiteConnection | Where-Object { $_.Title -eq $viewTitle })) {
    if (-not (Get-PnPProperty -ClientObject $candidate -Property PersonalView -Connection $SiteConnection)) { $view = $candidate; break }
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

# 4. The page
if (-not $cmdlet.ShouldProcess($pageUrl, 'Make the page from FrontPage.xml')) {
    AddResult 'page' 'INFO' "Would make $pageUrl from FrontPage.xml, with $($language.Note)"
    SetFrontPage
    return $results
}
$parameters = @{ RecentViewId = "$($view.Id)" }
foreach ($key in $language.Texts.Keys) { $parameters[$key] = $language.Texts[$key] }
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
    AddResult 'page' 'FAILED' "Not made$(if ($templateError) { ": $templateError" } else { ': the template made no page' }). The view '$viewTitle' stays. Run FrontPage.ps1 -IsUpgrade again"
    return $results
}
$missing = @(MissingWebParts $page)
if ($missing.Count -gt 0) {
    Remove-PnPPage -Identity $manifest.PageName -Recycle -Force -Connection $SiteConnection | Out-Null
    $orderHint = if ($missing -match '^Order ') { ' The order web part is probably not deployed or published in the app catalog yet.' } else { '' }
    AddResult 'page' 'WARNING' "Not made: the page lacked $($missing -join ', '), so it was moved to the recycle bin.$orderHint Run FrontPage.ps1 -IsUpgrade again to make it, with the view '$viewTitle' that stays$(if ($templateError) { ". The template said: $templateError" })"
    return $results
}
if ($templateError) {
    AddResult 'page' 'WARNING' "Made $pageUrl with $($language.Note), but the template reported: $templateError. Check the page"
}
else {
    AddResult 'page' 'OK' "Made $pageUrl with $($language.Note)"
}

# 6. The front page
SetFrontPage
$results
