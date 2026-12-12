<#
.SYNOPSIS
    Gives each list on the provisioning site one standard view when the PnP template is
    applied.

.DESCRIPTION
    Each list in the PnP template, and the PnP Templates library, has one view: the
    standard view. PnP finds the view on the site by its title. A view with the same title
    is deleted and created again from the template; every other view is left as it is.

    The template therefore gives its view the title SharePoint gives the standard view of a
    new list in the site's language: 'Alle elementer' and 'Alle dokumenter' on a Norwegian
    site, 'All Items' and 'All Documents' on an English one. PnP then replaces SharePoint's
    view instead of adding one more. The titles are in ListViews.psd1.

    deploy.ps1 runs this script each time it applies the template, with one -Action at a
    time:

    TemplateParameters  Returns the titles for the site's language as template parameters
                        (ListViewTitle, LibraryViewTitle).

    BeforeTemplate      Runs right before the template. The template is about to replace
                        the view with its title. If that view has been changed - it is not
                        as the template or SharePoint made it - the view is backed up and
                        renamed '<title> (tilpasset)', so it is kept. The template then
                        creates a new view with the title next to it.

    AfterTemplate       Runs right after the template. Removes the views earlier versions of
                        the template made and the template no longer uses: views titled
                        'AllItems', 'All Items', 'Alle elementer' or 'All Documents' that are
                        exactly as a version of the template or SharePoint made them. Each
                        one is backed up first. A view that has been changed is kept.

    A view is as the template or SharePoint made it when it has the same columns in the same
    order, the same query (sorting, filter, grouping) and the same row limit as the view in
    the template, as a view an earlier version of the template had (ListViews.psd1), or as
    SharePoint's own standard view - and no view formatting, no totals and no other view
    type (board, gallery and so on). A column that is no longer in the list does not count:
    SharePoint removes a deleted column from the views too.

    A removed view does not go to the recycle bin. The backup is one JSON file per view under
    -BackupFolder\listviews-<time>, with the columns, the query and the whole view schema.

    The script only acts on what it finds, so it can be run any number of times. A list that
    is not on the site yet is skipped: the template creates it with one view.

.PARAMETER Action
    TemplateParameters, BeforeTemplate or AfterTemplate - see above.

.PARAMETER SiteConnection
    PnP connection to the provisioning site (Connect-PnPOnline ... -ReturnConnection).

.PARAMETER TemplateFolder
    The folder with Bestillingsportalen.xml. Default: ..\Templates, next to this folder.

.PARAMETER BackupFolder
    Folder for the backup. The script creates the subfolder listviews-<time> in it, but only
    when it renames or removes a view. Default: logs, next to this script.

.EXAMPLE
    $site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
    ./ListViews.ps1 -Action AfterTemplate -SiteConnection $site -WhatIf

    Shows which views are left from earlier versions of the template and would be removed.
    Run it again without -WhatIf to remove them.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('TemplateParameters', 'BeforeTemplate', 'AfterTemplate')]
    [string]$Action,
    [Parameter(Mandatory = $true)]$SiteConnection,
    [string]$TemplateFolder = (Join-Path (Split-Path $PSScriptRoot -Parent) 'Templates'),
    [string]$BackupFolder = (Join-Path $PSScriptRoot 'logs')
)

$ErrorActionPreference = 'Stop'
$cmdlet = $PSCmdlet
$manifest = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'ListViews.psd1')
$results = [System.Collections.Generic.List[object]]::new()
$backupDir = Join-Path $BackupFolder "listviews-$(Get-Date -Format 'yyyyMMdd-HHmmss')"

function AddResult([string]$Component, [string]$Status, [string]$Detail) {
    $results.Add([pscustomobject]@{ Component = $Component; Status = $Status; Detail = $Detail })
}

function FirstLine($ErrorRecord) {
    ("$($ErrorRecord.Exception.Message)" -split "`r?`n")[0]
}

# The titles and the suffix for the site's language. Another language gets the English ones.
function GetLanguage {
    $web = Get-PnPWeb -Includes Language -Connection $SiteConnection
    $language = $manifest.Languages[[int]$web.Language]
    if ($null -eq $language) { $language = $manifest.Languages[$manifest.FallbackLanguage] }
    $language
}

# The template's text with {parameter:<name>} replaced, for the parameters this script sets.
function ResolveParameters([string]$Text, [hashtable]$Parameters) {
    foreach ($name in $Parameters.Keys) {
        $Text = $Text.Replace("{parameter:$name}", $Parameters[$name])
    }
    if ($Text -match '\{parameter:') { throw "The template uses a parameter ListViews.ps1 does not set: $Text" }
    $Text
}

# The lists in the template, each with its view: the title in the site's language, the
# columns, the query and the row limit.
function ReadTemplateLists([hashtable]$Parameters) {
    $index = [xml](Get-Content -LiteralPath (Join-Path $TemplateFolder 'Objects/Lists/@.xml') -Raw -Encoding utf8)
    foreach ($include in @($index.DocumentElement.ChildNodes | Where-Object { $_.LocalName -eq 'include' })) {
        $file = Join-Path $TemplateFolder $include.GetAttribute('href')
        $listInstance = ([xml](Get-Content -LiteralPath $file -Raw -Encoding utf8)).DocumentElement
        $view = $listInstance.SelectSingleNode("./*[local-name()='Views']/View")
        if ($null -eq $view) { continue }
        $query = $view.SelectSingleNode('./Query')
        $rowLimit = $view.SelectSingleNode('./RowLimit')
        [pscustomobject]@{
            Title     = $listInstance.GetAttribute('Title')
            IsLibrary = $listInstance.GetAttribute('TemplateType') -eq '101'
            ViewTitle = ResolveParameters $view.GetAttribute('DisplayName') $Parameters
            View      = @{
                Fields   = @($view.SelectNodes('./ViewFields/FieldRef') | ForEach-Object { $_.GetAttribute('Name') })
                Query    = if ($query) { $query.InnerXml } else { '' }
                RowLimit = if ($rowLimit) { [int]$rowLimit.InnerText } else { $manifest.RowLimit }
            }
        }
    }
}

# Every definition of the list's view the template or SharePoint has made.
function KnownViews($TemplateList) {
    $TemplateList.View
    foreach ($definition in @($manifest.TemplateViews[$TemplateList.Title])) {
        if ($definition) { $definition + @{ RowLimit = $manifest.RowLimit } }
    }
    $standard = if ($TemplateList.IsLibrary) { $manifest.SharePointViews.Library } else { $manifest.SharePointViews.List }
    foreach ($definition in $standard) { $definition + @{ RowLimit = $manifest.RowLimit } }
}

function FieldNames($Fields) {
    if ($Fields -is [string]) { return @($Fields -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
    @($Fields)
}

# A query as text that can be compared: whitespace and comments left out, attributes in
# name order, TRUE/FALSE in capitals, Ascending="TRUE" left out (it is the default), and
# an empty query as sorting by ID (which is what SharePoint does without one). SharePoint
# may store a query in another form than the template wrote it.
function NormalizeQuery([string]$Caml) {
    if ([string]::IsNullOrWhiteSpace($Caml)) { $Caml = '<OrderBy><FieldRef Name="ID" /></OrderBy>' }
    $root = ([xml]"<Query>$Caml</Query>").DocumentElement
    (@($root.ChildNodes | ForEach-Object { NodeText $_ }) -join '')
}

function NodeText([System.Xml.XmlNode]$Node) {
    if ($Node -is [System.Xml.XmlElement]) {
        $attributes = foreach ($attribute in @($Node.Attributes | Sort-Object Name)) {
            $value = $attribute.Value
            if ($value -match '^(true|false)$') { $value = $value.ToUpperInvariant() }
            if ($attribute.Name -eq 'Ascending' -and $value -eq 'TRUE') { continue }
            " $($attribute.Name)=`"$value`""
        }
        $children = @($Node.ChildNodes | ForEach-Object { NodeText $_ }) -join ''
        return "<$($Node.Name)$(-join $attributes)>$children</$($Node.Name)>"
    }
    if ($Node -is [System.Xml.XmlText] -or $Node -is [System.Xml.XmlCDataSection]) { return $Node.Value.Trim() }
    ''
}

function SameView($View, [hashtable]$Definition, [string[]]$ListFields) {
    # SharePoint removes a deleted column from the views, so leave it out of the definition.
    $expected = @(FieldNames $Definition.Fields | Where-Object { $ListFields -contains $_ })
    if ((@($View.ViewFields) -join ',') -ne ($expected -join ',')) { return $false }
    if ((NormalizeQuery $View.ViewQuery) -ne (NormalizeQuery $Definition.Query)) { return $false }
    [int]$View.RowLimit -eq [int]$Definition.RowLimit
}

# True when the view is exactly as the template (any version) or SharePoint made it.
function MadeByTemplateOrSharePoint($View, $TemplateList, [string[]]$ListFields) {
    $formatted = -not [string]::IsNullOrWhiteSpace($View.CustomFormatter) -and $View.CustomFormatter.Trim() -ne '{}'
    $totals = "$($View.Aggregations)" -match '<FieldRef'
    if ($formatted -or $totals -or -not [string]::IsNullOrWhiteSpace($View.ViewType2)) { return $false }
    foreach ($definition in @(KnownViews $TemplateList)) {
        if (SameView $View $definition $ListFields) { return $true }
    }
    $false
}

function GetList([string]$Title) {
    Get-PnPList -Identity $Title -Connection $SiteConnection -ErrorAction SilentlyContinue
}

# The list's views, in the order PnP sees them, with what this script compares and backs up.
function GetViews($List) {
    foreach ($view in @(Get-PnPView -List $List -Connection $SiteConnection)) {
        Get-PnPProperty -ClientObject $view -Property Title, Id, DefaultView, Hidden, PersonalView, ServerRelativeUrl, ViewFields, ViewQuery, RowLimit, CustomFormatter, Aggregations, ViewType2, HtmlSchemaXml -Connection $SiteConnection | Out-Null
        $view
    }
}

function ListFieldNames($List) {
    @(Get-PnPField -List $List -Connection $SiteConnection | ForEach-Object { $_.InternalName })
}

function BackupView([string]$ListTitle, $View) {
    if (-not (Test-Path -LiteralPath $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir | Out-Null
    }
    $name = "$ListTitle - $($View.Title) - $("$($View.Id)".Substring(0, 8)).json"
    $file = Join-Path $backupDir ($name.Split([System.IO.Path]::GetInvalidFileNameChars()) -join '_')
    [ordered]@{
        List            = $ListTitle
        Title           = $View.Title
        Id              = "$($View.Id)"
        Url             = $View.ServerRelativeUrl
        DefaultView     = $View.DefaultView
        Fields          = @($View.ViewFields)
        Query           = $View.ViewQuery
        RowLimit        = $View.RowLimit
        CustomFormatter = $View.CustomFormatter
        Aggregations    = $View.Aggregations
        ViewType2       = $View.ViewType2
        SchemaXml       = $View.HtmlSchemaXml
    } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $file -Encoding utf8
    $file
}

function UniqueTitle($Views, [string]$Title) {
    $taken = @($Views | ForEach-Object { $_.Title })
    $candidate = $Title
    for ($n = 2; $taken -contains $candidate; $n++) { $candidate = "$Title $n" }
    $candidate
}

# The template is about to delete the view with its title and create it again. Keep that
# view under another name if it has been changed. An error stops the script, so deploy.ps1
# does not apply the template over a view this script could not check.
function KeepChangedViews($TemplateLists, $Language) {
    foreach ($templateList in $TemplateLists) {
        $list = GetList $templateList.Title
        if ($null -eq $list) { continue }
        $views = @(GetViews $list)
        # PnP replaces the first view with exactly this title.
        $view = $views | Where-Object { $_.Title -ceq $templateList.ViewTitle } | Select-Object -First 1
        if ($null -eq $view) { continue }
        if (MadeByTemplateOrSharePoint $view $templateList (ListFieldNames $list)) { continue }

        $title = $view.Title
        $component = "view '$title' in '$($templateList.Title)'"
        $newTitle = UniqueTitle $views "$title ($($Language.KeptSuffix))"
        if (-not $cmdlet.ShouldProcess("$($templateList.Title) / $title", "Rename the view to '$newTitle'")) { continue }
        $file = BackupView $templateList.Title $view
        Set-PnPView -List $list -Identity $view.Id -Values @{ Title = $newTitle } -Connection $SiteConnection | Out-Null
        AddResult $component 'WARNING' "Changed since it was made: kept as '$newTitle', and the template makes a new '$title' the standard view. Delete '$newTitle' if nobody needs it. Backup: $file"
    }
}

# Removes the views earlier versions of the template left behind, when nobody has changed them.
function RemoveLeftoverViews($TemplateLists) {
    # Old views the menu links to are kept and reported together on one OK line: they do no harm.
    $keptForMenu = [System.Collections.Generic.List[string]]::new()
    foreach ($templateList in $TemplateLists) {
        try {
            $list = GetList $templateList.Title
            if ($null -eq $list) { continue }
            $leftovers = @(GetViews $list | Where-Object {
                    -not $_.Hidden -and -not $_.PersonalView -and
                    $manifest.FormerTitles -ccontains $_.Title -and $_.Title -cne $templateList.ViewTitle
                })
            if ($leftovers.Count -eq 0) { continue }
            $listFields = ListFieldNames $list
            foreach ($view in $leftovers) {
                $component = "view '$($view.Title)' in '$($templateList.Title)'"
                if ($view.DefaultView) {
                    AddResult $component 'WARNING' "Kept: it is still the default view, so the template did not make '$($templateList.ViewTitle)' the default. Check the list, and run the template again."
                    continue
                }
                # The menu links to AllItems.aspx - removing the view there would break the link.
                if ($view.ServerRelativeUrl -match '/AllItems\.aspx$') {
                    $keptForMenu.Add($templateList.Title)
                    continue
                }
                if (-not (MadeByTemplateOrSharePoint $view $templateList $listFields)) {
                    AddResult $component 'OK' "Kept: it has been changed since an earlier version of the template made it. Delete it by hand if nobody needs it."
                    continue
                }
                if (-not $cmdlet.ShouldProcess("$($templateList.Title) / $($view.Title)", "Remove the view")) { continue }
                $file = BackupView $templateList.Title $view
                Remove-PnPView -List $list -Identity $view.Id -Force -Connection $SiteConnection | Out-Null
                AddResult $component 'OK' "Removed: an earlier version of the template made it, and '$($templateList.ViewTitle)' replaces it. Backup: $file"
            }
        }
        catch {
            AddResult "views in '$($templateList.Title)'" 'FAILED' (FirstLine $_)
        }
    }
    if ($keptForMenu.Count -gt 0) {
        AddResult 'kept for the menu' 'OK' "Kept $($keptForMenu.Count) old view(s) at AllItems.aspx, because the menu links there: $($keptForMenu -join ', '). They do no harm. Delete them by hand if you want one view per list."
    }
}

$language = GetLanguage
$parameters = @{ ListViewTitle = $language.ListViewTitle; LibraryViewTitle = $language.LibraryViewTitle }
if ($Action -eq 'TemplateParameters') {
    return $parameters
}

$templateLists = @(ReadTemplateLists $parameters)
if ($Action -eq 'BeforeTemplate') {
    Write-Host "List views: checking the views the template replaces..." -ForegroundColor Yellow
    KeepChangedViews $templateLists $language
}
else {
    Write-Host "List views: removing views left by earlier versions of the template..." -ForegroundColor Yellow
    RemoveLeftoverViews $templateLists
    if ($results.Count -eq 0) {
        AddResult 'leftovers' 'OK' "None: every list has one standard view from the template ('$($language.ListViewTitle)' / '$($language.LibraryViewTitle)'), besides views made on the site"
    }
}
$results
