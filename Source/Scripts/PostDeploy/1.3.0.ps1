<#
.SYNOPSIS
    Removes what 1.3.0 no longer uses from an existing installation.

.DESCRIPTION
    deploy.ps1 runs this script when it deploys 1.3.0 or later over an installation that
    was stamped with an older version, or not stamped at all. It can also be run on its
    own - see 'Oppgradere til 1.3.0' in Upgrade.md.

    What it removes is listed in 1.3.0.psd1:
    - rows in Provisioning Request Settings that nothing reads
    - columns that nothing reads or writes
    - the Business Units list
    - the SyncGroupSettings Logic App

    Everything is saved under -BackupFolder before it is removed. Removed list items and
    the list go to the site's recycle bin. A removed column cannot be restored from the
    recycle bin, so its values are saved in a CSV file - one per column, and only when
    the column holds values.

    The script only removes what it finds, so it can be run any number of times. A second
    run finds nothing and changes nothing.

.PARAMETER SiteConnection
    PnP connection to the provisioning site (Connect-PnPOnline ... -ReturnConnection).
    Without it the SharePoint part is not run.

.PARAMETER ResourceGroupName
    The installation's resource group. Without it the Azure part is not run. Needs a
    signed-in Azure CLI (az login).

.PARAMETER SubscriptionId
    The subscription of the resource group.

.PARAMETER BackupFolder
    Folder for the backup. The script creates the subfolder postdeploy-1.3.0-<time> in it,
    but only when there is something to remove.

.EXAMPLE
    $site = Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/bestillingsportalen -ClientId <pnpAppId> -Interactive -ReturnConnection
    ./1.3.0.ps1 -SiteConnection $site -ResourceGroupName <resourceGroupName> -SubscriptionId <subscriptionId> -BackupFolder ../logs -WhatIf

    Shows what would be removed. Run it again without -WhatIf to remove it.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    $SiteConnection,
    [string]$ResourceGroupName,
    [string]$SubscriptionId,
    [Parameter(Mandatory = $true)][string]$BackupFolder
)

$ErrorActionPreference = 'Stop'
$cmdlet = $PSCmdlet
$manifest = Import-PowerShellDataFile (Join-Path $PSScriptRoot '1.3.0.psd1')
$results = [System.Collections.Generic.List[object]]::new()
$backupDir = Join-Path $BackupFolder "postdeploy-1.3.0-$(Get-Date -Format 'yyyyMMdd-HHmmss')"

function AddResult([string]$Component, [string]$Status, [string]$Detail) {
    $results.Add([pscustomobject]@{ Component = $Component; Status = $Status; Detail = $Detail })
}

function FirstLine($ErrorRecord) {
    ("$($ErrorRecord.Exception.Message)" -split "`r?`n")[0]
}

function BackupPath([string]$FileName) {
    if (-not (Test-Path -LiteralPath $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir | Out-Null
    }
    Join-Path $backupDir $FileName
}

# A list item value as text for the CSV backup: lookups and people as their text or
# e-mail, links as the URL, multi-values separated by '; '.
function PlainValue($Value) {
    if ($null -eq $Value) { return '' }
    if ($Value -is [string]) { return $Value }
    if ($Value -is [datetime]) { return $Value.ToString('o') }
    if ($Value -is [System.Collections.IEnumerable]) {
        return (@($Value | ForEach-Object { PlainValue $_ }) -join '; ')
    }
    if ($Value.PSObject.Properties['Email'] -and $Value.Email) { return $Value.Email }
    if ($Value.PSObject.Properties['Url']) { return $Value.Url }
    if ($Value.PSObject.Properties['LookupValue']) { return "$($Value.LookupValue)" }
    return "$Value"
}

function GetList([string]$Title) {
    Get-PnPList -Identity $Title -Connection $SiteConnection -ErrorAction SilentlyContinue
}

function RemoveSettings {
    $component = "settings in '$($manifest.SettingsList)'"
    $list = GetList $manifest.SettingsList
    if ($null -eq $list) {
        AddResult $component 'WARNING' "The list was not found on the site"
        return
    }
    $items = @(Get-PnPListItem -List $list -PageSize 500 -Connection $SiteConnection |
        Where-Object { $manifest.Settings -contains "$($_.FieldValues['Title'])" })
    if ($items.Count -eq 0) {
        AddResult $component 'OK' "Nothing to remove"
        return
    }
    $titles = @($items | ForEach-Object { "$($_.FieldValues['Title'])" } | Sort-Object -Unique)
    if (-not $cmdlet.ShouldProcess($manifest.SettingsList, "Remove $($items.Count) row(s): $($titles -join ', ')")) { return }

    $csv = BackupPath "$($manifest.SettingsList).csv"
    $items | ForEach-Object {
        [pscustomobject]@{
            ID          = $_.Id
            Title       = PlainValue $_.FieldValues['Title']
            Value       = PlainValue $_.FieldValues['Value']
            Description = PlainValue $_.FieldValues['Description']
        }
    } | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding utf8

    foreach ($item in $items) {
        Remove-PnPListItem -List $list -Identity $item.Id -Recycle -Force -Connection $SiteConnection | Out-Null
    }
    AddResult $component 'OK' "Removed $($items.Count) row(s) to the recycle bin: $($titles -join ', '). Values saved in $csv"
}

# Returns $true when every column is gone afterwards.
function RemoveFields {
    $allGone = $true
    foreach ($entry in $manifest.Fields) {
        $component = "column '$($entry.Field)' in '$($entry.List)'"
        try {
            $list = GetList $entry.List
            if ($null -eq $list) { continue }
            $field = Get-PnPField -List $list -Identity $entry.Field -Connection $SiteConnection -ErrorAction SilentlyContinue
            # Identity also matches on display name - only remove our own column.
            if ($null -eq $field -or $field.InternalName -ne $entry.Field -or $field.FromBaseType) { continue }
            if (-not $cmdlet.ShouldProcess("$($entry.List) / $($entry.Field)", "Remove column")) { continue }

            $withValue = @(Get-PnPListItem -List $list -PageSize 500 -Fields 'Title', $entry.Field -Connection $SiteConnection |
                Where-Object { (PlainValue $_.FieldValues[$entry.Field]) -ne '' })
            $saved = ''
            if ($withValue.Count -gt 0) {
                $csv = BackupPath "$($entry.List) - $($entry.Field).csv"
                $withValue | ForEach-Object {
                    [pscustomobject]@{
                        ID    = $_.Id
                        Title = PlainValue $_.FieldValues['Title']
                        Value = PlainValue $_.FieldValues[$entry.Field]
                    }
                } | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding utf8
                $saved = " $($withValue.Count) value(s) saved in $csv"
            }

            Remove-PnPField -List $list -Identity $field.Id -Force -Connection $SiteConnection | Out-Null
            AddResult $component 'OK' "Removed.$saved"
        }
        catch {
            $allGone = $false
            AddResult $component 'FAILED' (FirstLine $_)
        }
    }
    return $allGone
}

function RemoveLists([bool]$FieldsGone) {
    foreach ($title in $manifest.Lists) {
        $component = "list '$title'"
        try {
            $list = GetList $title
            if ($null -eq $list) { continue }
            if (-not $FieldsGone) {
                AddResult $component 'WARNING' "Not removed: a column above could not be removed, and the Provisioning Requests column BusinessUnit may still point at this list. Run the script again."
                continue
            }
            if (-not $cmdlet.ShouldProcess($title, "Remove list")) { continue }

            $fields = @(Get-PnPField -List $list -Connection $SiteConnection |
                Where-Object { $_.InternalName -eq 'Title' -or (-not $_.Hidden -and -not $_.ReadOnlyField -and -not $_.FromBaseType) })
            $items = @(Get-PnPListItem -List $list -PageSize 500 -Connection $SiteConnection)
            $saved = ''
            if ($items.Count -gt 0) {
                $csv = BackupPath "$title.csv"
                $items | ForEach-Object {
                    $row = [ordered]@{ ID = $_.Id }
                    foreach ($f in $fields) { $row[$f.Title] = PlainValue $_.FieldValues[$f.InternalName] }
                    [pscustomobject]$row
                } | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding utf8
                $saved = " $($items.Count) item(s) saved in $csv"
            }

            Remove-PnPList -Identity $list -Recycle -Force -Connection $SiteConnection | Out-Null
            AddResult $component 'OK' "Removed to the recycle bin.$saved"
        }
        catch {
            AddResult $component 'FAILED' (FirstLine $_)
        }
    }
}

function RemoveLogicApps {
    foreach ($name in $manifest.LogicApps) {
        $component = "Logic App '$name'"
        $id = az resource list --resource-group $ResourceGroupName --subscription $SubscriptionId --resource-type 'Microsoft.Logic/workflows' --query "[?name=='$name'].id | [0]" --output tsv 2>$null
        if ($LASTEXITCODE -ne 0) {
            AddResult $component 'FAILED' "Could not list the Logic Apps in '$ResourceGroupName' (az exited with code $LASTEXITCODE)"
            continue
        }
        if ([string]::IsNullOrWhiteSpace($id)) { continue }
        if (-not $cmdlet.ShouldProcess($name, "Remove Logic App")) { continue }

        $json = BackupPath "$name.json"
        az resource show --ids $id --output json 2>$null | Set-Content -LiteralPath $json -Encoding utf8
        if ($LASTEXITCODE -ne 0) {
            AddResult $component 'FAILED' "Not removed: could not save its definition (az exited with code $LASTEXITCODE)"
            continue
        }
        az resource delete --ids $id --output none 2>$null
        if ($LASTEXITCODE -ne 0) {
            AddResult $component 'FAILED' "az resource delete exited with code $LASTEXITCODE. The definition is saved in $json"
            continue
        }
        AddResult $component 'OK' "Removed. The definition is saved in $json"
    }
}

if ($null -ne $SiteConnection) {
    Write-Host "Post-deploy 1.3.0: removing unused settings, columns and lists on the site..." -ForegroundColor Yellow
    try {
        RemoveSettings
    }
    catch {
        AddResult "settings in '$($manifest.SettingsList)'" 'FAILED' (FirstLine $_)
    }
    $fieldsGone = RemoveFields
    RemoveLists $fieldsGone
}
else {
    AddResult 'SharePoint' 'WARNING' "Not run: no connection to the provisioning site. Run PostDeploy/1.3.0.ps1 on its own later - see 'Oppgradere til 1.3.0' in Upgrade.md"
}

if (-not [string]::IsNullOrWhiteSpace($ResourceGroupName)) {
    Write-Host "Post-deploy 1.3.0: removing unused Logic Apps..." -ForegroundColor Yellow
    try {
        RemoveLogicApps
    }
    catch {
        AddResult 'Logic Apps' 'FAILED' (FirstLine $_)
    }
}
else {
    AddResult 'Azure' 'WARNING' "Not run: no resource group. Run PostDeploy/1.3.0.ps1 on its own later - see 'Oppgradere til 1.3.0' in Upgrade.md"
}

$results
