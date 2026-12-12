# The PnP templates in Source/Templates and the SPFx code for the parties web part: the
# fixes from 1.3.0 that live in a file, not in logic.

Describe 'Maler og webdeler' -Tag Static {
    BeforeAll {
        $source = Join-Path (Split-Path -Parent $PSScriptRoot) '..' '..' 'Source'
    }

    It 'STAT-F02-01: Teams Templates.xml legger ikke inn rader' {
        # The file is a fragment of a template, without the namespace declaration, so it is read as text
        $text = Get-Content -LiteralPath (Join-Path $source 'Templates' 'Objects' 'Lists' 'Teams Templates.xml') -Raw -Encoding utf8
        [regex]::Matches($text, '<pnp:ListInstance\b').Count | Should -Be 1
        $text | Should -Not -Match '<pnp:DataRows?\b'
    }

    It 'STAT-F21-01: forsiden har middels høy liste uten kommandolinje, og ingen kommentarer' {
        $path = Join-Path $source 'Templates' 'FrontPage.xml'
        [xml]$xml = Get-Content -LiteralPath $path -Raw -Encoding utf8
        $page = @($xml.SelectNodes("//*[local-name()='ClientSidePage']"))
        $page.Count | Should -Be 1
        $page[0].EnableComments | Should -Be 'false'

        $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $source 'Scripts' 'FrontPage.psd1')
        $listId = $manifest.RequiredWebParts.List
        $lists = @($xml.SelectNodes("//*[local-name()='CanvasControl']") | Where-Object { "$($_.WebPartType)" -eq 'List' -or "$($_.ControlId)".Trim('{', '}') -eq $listId })
        $lists.Count | Should -Be 1
        $json = $lists[0].JsonControlData | ConvertFrom-Json
        $json.properties.webpartHeightKey | Should -Be 2
        $json.properties.hideCommandBar | Should -BeTrue
    }

    It 'STAT-F17-01: partgruppen får eiergruppen som eier med CSOM' {
        $folder = Join-Path $source 'SharePointFramework' 'ProvisionWebParts' 'src' 'services' 'parties'
        $service = Get-Content -LiteralPath (Join-Path $folder 'PartiesProvisioningService.ts') -Raw -Encoding utf8
        $service | Should -Match "import \{[^}]*\bbuildSetGroupOwnerXml\b[^}]*\} from '\./groupOwnerCsom'"
        $service | Should -Match '\bensureGroupOwner\('
        $service | Should -Not -Match '\bsetUserAsOwner\b'
        Test-Path -LiteralPath (Join-Path $folder 'groupOwnerCsom.ts') | Should -BeTrue
        $jest = Join-Path $folder 'groupOwnerCsom.test.ts'
        Test-Path -LiteralPath $jest | Should -BeTrue
        (Get-Content -LiteralPath $jest -Raw) | Should -Match '\bbuildSetGroupOwnerXml\b'
    }
}
