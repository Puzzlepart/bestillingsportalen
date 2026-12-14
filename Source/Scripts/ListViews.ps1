<#
.SYNOPSIS
    Gives each list on the provisioning site one standard view when the PnP template is
    applied.

.DESCRIPTION
    Each list in the PnP template, and the PnP Templates library, has one view: the
    standard view. It has the title SharePoint gives the standard view of a new list in the
    site's language - 'Alle elementer' and 'Alle dokumenter' on a Norwegian site, 'All Items'
    and 'All Documents' on an English one - and the address AllItems.aspx, which the menu
    links to. The titles are in ListViews.psd1.

    PnP finds the view on the site by its title. A view with the same title is deleted and
    created again from the template; every other view is left as it is.

    deploy.ps1 runs this script each time it applies the template, with one -Action at a
    time:

    TemplateParameters  Returns the titles for the site's language as template parameters
                        (ListViewTitle, LibraryViewTitle).

    BeforeTemplate      Runs right before the template. Removes the other views with a
                        standard title: the titles earlier versions of the template used
                        ('AllItems', 'All Items', 'Alle elementer', 'All Documents'), the
                        titles in the other language, and the copies earlier versions of
                        this script kept ('Alle elementer (tilpasset)', 'All Items
                        (customized) 2' and so on). The template then makes its view the
                        only standard view, at AllItems.aspx. The standard view belongs to
                        the template: changes made to it are not kept.

    AfterTemplate       Runs right after the template. Checks that each list has one
                        standard view, that it is the default view, and that it is at
                        AllItems.aspx.

    Views with other titles, made on the site, are never touched.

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
    when it removes a view. Default: logs, next to this script.

.EXAMPLE
    $site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
    ./ListViews.ps1 -Action BeforeTemplate -SiteConnection $site -WhatIf

    Shows which views the next upgrade removes before it applies the template.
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

# The titles for the site's language. Another language gets the English ones.
function GetLanguage {
    $web = Get-PnPWeb -Includes Language -Connection $SiteConnection
    $language = $manifest.Languages[[int]$web.Language]
    if ($null -eq $language) { $language = $manifest.Languages[$manifest.FallbackLanguage] }
    $language
}

# Every title a standard view has had: the titles in each language and the former ones.
function StandardTitles {
    $titles = [System.Collections.Generic.List[string]]::new()
    foreach ($language in $manifest.Languages.Values) {
        $titles.Add($language.ListViewTitle)
        $titles.Add($language.LibraryViewTitle)
    }
    foreach ($title in $manifest.FormerTitles) { $titles.Add($title) }
    @($titles | Select-Object -Unique)
}

# True for a standard title, and for a copy earlier versions of this script kept:
# '<standard title> (<suffix>)', perhaps followed by a number.
function IsStandardTitle([string]$Title) {
    foreach ($standard in StandardTitles) {
        if ($Title -ceq $standard) { return $true }
        foreach ($suffix in $manifest.KeptSuffixes) {
            if ($Title -cmatch "^$([regex]::Escape("$standard ($suffix)"))( \d+)?$") { return $true }
        }
    }
    $false
}

# The template's text with {parameter:<name>} replaced, for the parameters this script sets.
function ResolveParameters([string]$Text, [hashtable]$Parameters) {
    foreach ($name in $Parameters.Keys) {
        $Text = $Text.Replace("{parameter:$name}", $Parameters[$name])
    }
    if ($Text -match '\{parameter:') { throw "The template uses a parameter ListViews.ps1 does not set: $Text" }
    $Text
}

# The lists in the template, each with the title of its view in the site's language.
function ReadTemplateLists([hashtable]$Parameters) {
    $index = [xml](Get-Content -LiteralPath (Join-Path $TemplateFolder 'Objects/Lists/@.xml') -Raw -Encoding utf8)
    foreach ($include in @($index.DocumentElement.ChildNodes | Where-Object { $_.LocalName -eq 'include' })) {
        $file = Join-Path $TemplateFolder $include.GetAttribute('href')
        $listInstance = ([xml](Get-Content -LiteralPath $file -Raw -Encoding utf8)).DocumentElement
        $view = $listInstance.SelectSingleNode("./*[local-name()='Views']/View")
        if ($null -eq $view) { continue }
        [pscustomobject]@{
            Title     = $listInstance.GetAttribute('Title')
            ViewTitle = ResolveParameters $view.GetAttribute('DisplayName') $Parameters
        }
    }
}

function GetList([string]$Title) {
    Get-PnPList -Identity $Title -Connection $SiteConnection -ErrorAction SilentlyContinue
}

# The list's views that are not hidden and not personal, with what this script backs up.
function GetViews($List) {
    foreach ($view in @(Get-PnPView -List $List -Connection $SiteConnection)) {
        Get-PnPProperty -ClientObject $view -Property Title, Id, DefaultView, Hidden, PersonalView, ServerRelativeUrl, ViewFields, ViewQuery, RowLimit, CustomFormatter, Aggregations, ViewType2, HtmlSchemaXml -Connection $SiteConnection | Out-Null
        if (-not $view.Hidden -and -not $view.PersonalView) { $view }
    }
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

# Removes every view with a standard title except the template's own, which PnP replaces
# itself. That frees AllItems.aspx, so the template's view gets that address. All removed
# views are reported on one line.
function RemoveOtherStandardViews($TemplateLists) {
    $removed = [System.Collections.Generic.List[string]]::new()
    foreach ($templateList in $TemplateLists) {
        try {
            $list = GetList $templateList.Title
            if ($null -eq $list) { continue }
            $others = @(GetViews $list | Where-Object { $_.Title -cne $templateList.ViewTitle -and (IsStandardTitle $_.Title) })
            foreach ($view in $others) {
                if (-not $cmdlet.ShouldProcess("$($templateList.Title) / $($view.Title)", "Remove the view")) { continue }
                BackupView $templateList.Title $view | Out-Null
                Remove-PnPView -List $list -Identity $view.Id -Force -Connection $SiteConnection | Out-Null
                $removed.Add("'$($view.Title)' in '$($templateList.Title)'")
            }
        }
        catch {
            AddResult "views in '$($templateList.Title)'" 'FAILED' "$(FirstLine $_). The template still replaces its own view; run the upgrade again to remove the others."
        }
    }
    if ($removed.Count -gt 0) {
        AddResult 'old views' 'OK' "Removed $($removed.Count): $($removed -join ', '). The template makes its view the only standard view. Backup: $backupDir"
    }
}

# Each list should now have its one standard view, as the default view, at AllItems.aspx.
function CheckStandardViews($TemplateLists) {
    $problems = 0
    foreach ($templateList in $TemplateLists) {
        try {
            $list = GetList $templateList.Title
            if ($null -eq $list) { continue }
            $standard = @(GetViews $list | Where-Object { IsStandardTitle $_.Title })
            $view = $standard | Where-Object { $_.Title -ceq $templateList.ViewTitle } | Select-Object -First 1
            $component = "'$($templateList.Title)'"
            $problem = if ($null -eq $view) { "No view '$($templateList.ViewTitle)'" }
            elseif ($standard.Count -gt 1) { "$($standard.Count) standard views: $(@($standard | ForEach-Object { "'$($_.Title)'" }) -join ', ')" }
            elseif (-not $view.DefaultView) { "'$($view.Title)' is not the default view" }
            elseif ($view.ServerRelativeUrl -notmatch '/AllItems\.aspx$') { "'$($view.Title)' is at $($view.ServerRelativeUrl), not AllItems.aspx, so the link in the menu does not open it. Another view has that address" }
            if ($problem) {
                $problems++
                AddResult $component 'WARNING' "$problem. Run the upgrade again; if it stays, fix the views in the list by hand."
            }
        }
        catch {
            $problems++
            AddResult "views in '$($templateList.Title)'" 'FAILED' (FirstLine $_)
        }
    }
    if ($problems -eq 0) {
        AddResult 'standard view' 'OK' "Every list has one standard view at AllItems.aspx ('$($language.ListViewTitle)' / '$($language.LibraryViewTitle)'), besides views made on the site"
    }
}

$language = GetLanguage
$parameters = @{ ListViewTitle = $language.ListViewTitle; LibraryViewTitle = $language.LibraryViewTitle }
if ($Action -eq 'TemplateParameters') {
    return $parameters
}

$templateLists = @(ReadTemplateLists $parameters)
if ($Action -eq 'BeforeTemplate') {
    Write-Host "List views: removing old standard views before the template..." -ForegroundColor Yellow
    RemoveOtherStandardViews $templateLists
}
else {
    Write-Host "List views: checking the standard view in each list..." -ForegroundColor Yellow
    CheckStandardViews $templateLists
}
$results
