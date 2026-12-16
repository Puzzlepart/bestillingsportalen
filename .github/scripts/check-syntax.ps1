#Requires -Version 7.0
<#
.SYNOPSIS
    Checks that the ARM templates are valid JSON, the PnP templates valid XML and the
    PowerShell scripts parse.

.DESCRIPTION
    Run from anywhere in the repo, on Windows or Linux (PowerShell 7):

        .github/scripts/check-syntax.ps1 [-Check Json, Xml, PowerShell]

    The pull request workflow (.github/workflows/pr-checks.yml) runs one check per job.

        Json        Every *.json under Source/ARMTemplates/, parsed strictly: no comments
                    and no trailing commas.
        Xml         Every *.xml under Source/Templates/.
        PowerShell  Every *.ps1 in the repo, through the PowerShell parser. Syntax only:
                    nothing is run, and no PSScriptAnalyzer rules are applied.

    Checks the files git knows about, committed or new, so node_modules and other ignored
    files are left out. Prints file:line:column and the error for each one - in GitHub
    Actions also as an annotation on the line in the pull request - and exits with 1 if
    any file fails.

.PARAMETER Check
    The checks to run. Default: all three.
#>
[CmdletBinding()]
param
(
    [ValidateSet('Json', 'Xml', 'PowerShell')]
    [string[]]$Check = @('Json', 'Xml', 'PowerShell')
)

$ErrorActionPreference = 'Stop'

# git prints paths as UTF-8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$root = (git rev-parse --show-toplevel 2>$null | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or -not $root) {
    Write-Host "::error::Not inside a git repository"
    exit 1
}
$root = (Resolve-Path $root).Path
$inActions = $env:GITHUB_ACTIONS -eq 'true'
$script:errorCount = 0

function Write-CheckError([string]$File, [int]$Line, [int]$Column, [string]$Message) {
    $script:errorCount++
    $text = "${File}:${Line}:${Column}: $($Message.Trim())"
    if ($inActions) {
        # A workflow command: shown in the log and as an annotation on the line in the PR
        $data = $text -replace '%', '%25' -replace "`r", '%0D' -replace "`n", '%0A'
        $path = $File -replace '%', '%25' -replace ':', '%3A' -replace ',', '%2C'
        Write-Host "::error file=$path,line=$Line,col=$Column::$data"
    }
    else {
        Write-Host $text -ForegroundColor Red
    }
}

# Files that match a git pathspec ('*' also matches '/'), relative to the repo root
function Get-RepoFile([string]$Pattern) {
    # -z: paths as they are, without git's quoting of special characters
    $listed = git -C $root ls-files -z --cached --others --exclude-standard -- $Pattern
    if ($LASTEXITCODE -ne 0) { throw "git ls-files failed for '$Pattern'" }
    @(($listed -join '') -split "`0" |
        Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) } |
        Sort-Object -Unique)
}

# .NET exceptions thrown from a method call come wrapped in a MethodInvocationException
function Get-InnerException([System.Exception]$Exception) {
    while ($Exception -is [System.Management.Automation.MethodInvocationException] -and $Exception.InnerException) {
        $Exception = $Exception.InnerException
    }
    $Exception
}

function Test-Files([string]$Name, [string]$Pattern, [scriptblock]$Test) {
    $files = Get-RepoFile $Pattern
    if ($files.Count -eq 0) {
        # A pattern that matches nothing would let the check pass without checking anything
        Write-CheckError $Pattern 1 1 "No files match '$Pattern' - has the folder moved?"
        return
    }
    $before = $script:errorCount
    Write-Host "Checking $($files.Count) $Name files ($Pattern)"
    foreach ($file in $files) {
        & $Test $file (Join-Path $root $file)
    }
    $found = $script:errorCount - $before
    if ($found -eq 0) { Write-Host "  OK" -ForegroundColor Green }
    else { Write-Host "  $found error(s)" -ForegroundColor Red }
}

if ('Json' -in $Check) {
    Add-Type -AssemblyName System.Text.Json
    $jsonOptions = [System.Text.Json.JsonDocumentOptions]::new()
    # Logic App definitions nest deeper than the default limit of 64
    $jsonOptions.MaxDepth = 512
    Test-Files 'JSON' 'Source/ARMTemplates/*.json' {
        param($file, $path)
        try {
            # ReadAllText drops a byte order mark, which the JSON parser would reject
            $document = [System.Text.Json.JsonDocument]::Parse([System.IO.File]::ReadAllText($path), $jsonOptions)
            $document.Dispose()
        }
        catch {
            $e = Get-InnerException $_.Exception
            if ($e -is [System.Text.Json.JsonException] -and $null -ne $e.LineNumber) {
                # LineNumber and BytePositionInLine count from 0, as does the end of the message
                $message = $e.Message -replace '\s*LineNumber: \d+ \| BytePositionInLine: \d+\.\s*$', ''
                Write-CheckError $file ($e.LineNumber + 1) ($e.BytePositionInLine + 1) $message
            }
            else {
                Write-CheckError $file 1 1 $e.Message
            }
        }
    }
}

if ('Xml' -in $Check) {
    Test-Files 'XML' 'Source/Templates/*.xml' {
        param($file, $path)
        $reader = $null
        try {
            $reader = [System.Xml.XmlReader]::Create($path)
            while ($reader.Read()) { }
        }
        catch {
            $e = Get-InnerException $_.Exception
            if ($e -is [System.Xml.XmlException]) {
                # The position is already in front of the message
                $message = $e.Message -replace '\s*Line \d+, position \d+\.\s*$', ''
                Write-CheckError $file $e.LineNumber $e.LinePosition $message
            }
            else {
                Write-CheckError $file 1 1 $e.Message
            }
        }
        finally {
            if ($reader) { $reader.Dispose() }
        }
    }
}

if ('PowerShell' -in $Check) {
    Test-Files 'PowerShell' '*.ps1' {
        param($file, $path)
        $tokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$parseErrors)
        foreach ($parseError in $parseErrors) {
            Write-CheckError $file $parseError.Extent.StartLineNumber $parseError.Extent.StartColumnNumber "$($parseError.Message) ($($parseError.ErrorId))"
        }
    }
}

if ($script:errorCount -gt 0) {
    Write-Host "$($script:errorCount) error(s)" -ForegroundColor Red
    exit 1
}
