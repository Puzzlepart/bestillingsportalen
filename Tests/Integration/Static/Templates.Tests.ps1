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

    It 'STAT-NAV-01: malen tømmer toppmenyen og legger ingen lenker der' {
        $main = Get-Content -LiteralPath (Join-Path $source 'Templates' 'Bestillingsportalen.xml') -Raw -Encoding utf8
        $main | Should -Match 'href="Objects/Navigation\.xml"' -Because 'uten navigasjonen i malen blir lenkene fra eldre versjoner stående i toppmenyen'
        $text = Get-Content -LiteralPath (Join-Path $source 'Templates' 'Objects' 'Navigation.xml') -Raw -Encoding utf8
        $text | Should -Match '<pnp:GlobalNavigation NavigationType="Structural">\s*(<!--.*?-->\s*)?<pnp:StructuralNavigation RemoveExistingNodes="true"\s*/>'
        $text | Should -Not -Match '<pnp:NavigationNode\b'
        $text | Should -Not -Match '<pnp:CurrentNavigation\b' -Because 'venstremenyen lages av listene (OnQuickLaunch), og malen skal ikke røre den'
    }

    It 'STAT-NAV-02: alle listene i malen står i venstremenyen, også Guest Requests' {
        $index = Get-Content -LiteralPath (Join-Path $source 'Templates' 'Objects' 'Lists' '@.xml') -Raw -Encoding utf8
        $files = @([regex]::Matches($index, 'href="Objects/Lists/([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
        $files | Should -Contain 'Guest Requests.xml'
        foreach ($file in $files) {
            # The files are fragments without the namespace declaration, so they are read as text
            $text = Get-Content -LiteralPath (Join-Path $source 'Templates' 'Objects' 'Lists' $file) -Raw -Encoding utf8
            $text | Should -Match '<pnp:ListInstance\b[^>]*\bOnQuickLaunch="true"' -Because "$file skal stå i venstremenyen"
        }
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

    It 'STAT-M201-01: Samarbeidsparter gir og leser roller på navn' {
        # A custom role such as «Ekstern Bidra» has RoleTypeKind 0. It must be found by name when
        # it is given, fail clearly when it is missing, and count as access when it is read.
        $folder = Join-Path $source 'SharePointFramework' 'ProvisionWebParts' 'src' 'services' 'parties'
        $service = Get-Content -LiteralPath (Join-Path $folder 'PartiesProvisioningService.ts') -Raw -Encoding utf8
        $service | Should -Match '\bbuiltinRoleKind\('
        $service | Should -Match "new PartyOperationError\('RoleMissing'"
        $model = Get-Content -LiteralPath (Join-Path $folder 'accessModel.ts') -Raw -Encoding utf8
        $model | Should -Match '\bCUSTOM_ROLE_STRENGTH\b'
        $model | Should -Match 'export const hasRole\b'
        foreach ($test in 'accessModel.test.ts', 'accessPlanner.test.ts', 'partyOperations.test.ts') {
            (Get-Content -LiteralPath (Join-Path $folder $test) -Raw -Encoding utf8) | Should -Match 'Ekstern Bidra'
        }
        (Get-Content -LiteralPath (Join-Path $folder 'partyOperations.test.ts') -Raw -Encoding utf8) | Should -Match "'RoleMissing'"
    }

    It 'STAT-PART-01: eget bibliotek følger typen, og manglende eiergruppe stopper Ny part' {
        $parties = Join-Path $source 'SharePointFramework' 'ProvisionWebParts' 'src' 'services' 'parties'
        $wizard = Join-Path $source 'SharePointFramework' 'ProvisionWebParts' 'src' 'components' 'ExternalParties' 'NewPartWizard.tsx'
        (Get-Content -LiteralPath (Join-Path $parties 'partyConfig.ts') -Raw -Encoding utf8) | Should -Match '\bownLibraryDefault\b'
        $wizardText = Get-Content -LiteralPath $wizard -Raw -Encoding utf8
        $wizardText | Should -Match 'ownLibraryDefault !== false'
        $wizardText | Should -Match '\bhasOwnerGroup\b'
        (Get-Content -LiteralPath (Join-Path $parties 'partyOperations.ts') -Raw -Encoding utf8) | Should -Match "'OwnerGroupMissing'"
        (Get-Content -LiteralPath (Join-Path $parties 'partyConfig.test.ts') -Raw -Encoding utf8) | Should -Match '\bownLibraryDefault\b'
        (Get-Content -LiteralPath (Join-Path $parties 'partyOperations.test.ts') -Raw -Encoding utf8) | Should -Match "'OwnerGroupMissing'"
    }

    It 'STAT-PART-02: lesetilgang per type gis i Ny part, og bibliotekene skjules i treet' {
        $parties = Join-Path $source 'SharePointFramework' 'ProvisionWebParts' 'src' 'services' 'parties'
        $components = Join-Path $source 'SharePointFramework' 'ProvisionWebParts' 'src' 'components' 'ExternalParties'
        (Get-Content -LiteralPath (Join-Path $parties 'partyConfig.ts') -Raw -Encoding utf8) | Should -Match 'readLibraries: parseLibraryList\('
        $operations = Get-Content -LiteralPath (Join-Path $parties 'partyOperations.ts') -Raw -Encoding utf8
        $operations | Should -Match "action: 'readAccess'"
        $operations | Should -Match "new PartyOperationWarning\('ReadLibraryMissing'"
        foreach ($drawer in 'NewPartWizard.tsx', 'GrantDrawer.tsx') {
            (Get-Content -LiteralPath (Join-Path $components $drawer) -Raw -Encoding utf8) | Should -Match '\bwithoutLibraries\('
        }
        (Get-Content -LiteralPath (Join-Path $parties 'partyOperations.test.ts') -Raw -Encoding utf8) | Should -Match "'ReadLibraryMissing'"
        (Get-Content -LiteralPath (Join-Path $parties 'partyConfig.test.ts') -Raw -Encoding utf8) | Should -Match '\breadLibraries\b'
    }

    It 'STAT-F24-01: tekst fra bestillingen escapes før den settes inn i JSON i Logic Appene' {
        # A Logic App that builds JSON as text with @{...} must escape what the person who ordered
        # typed: a " or a \ or a line break in the title or description makes the JSON invalid.
        # The escaping is the replace chain the Teams cards use: '\' to '\\' and '"' to '\"' first.
        $fields = "\['(?:body/)?(?:Title|Description|SpaceDisplayName|Comments|Purpose)'\]"
        $interpolation = '@\{((?:[^{}]|\{[^{}]*\})*)\}'
        $checked = 0
        $found = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $source 'ARMTemplates' 'LogicApps') -Filter '*.json') {
            $strings = [System.Collections.Generic.List[string]]::new()
            $walk = {
                param($node)
                if ($node -is [string]) { $strings.Add($node) }
                elseif ($node -is [System.Collections.IDictionary]) { foreach ($value in $node.Values) { & $walk $value } }
                elseif ($node -is [System.Collections.IEnumerable]) { foreach ($value in $node) { & $walk $value } }
            }
            & $walk (Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable)
            foreach ($text in $strings) {
                if ($text.TrimStart() -notmatch '^[\[{]') { continue }
                foreach ($m in [regex]::Matches($text, $interpolation)) {
                    $expression = $m.Groups[1].Value
                    if ($expression -notmatch $fields) { continue }
                    $checked++
                    $escaped = $expression.Contains("'\', '\\'") -and $expression.Contains("'`"', '\`"'")
                    if (-not $escaped) { "$($file.Name): @{$($expression.Substring(0, [Math]::Min(100, $expression.Length)))" }
                }
            }
        }
        $checked | Should -BeGreaterThan 10 -Because 'testen må finne feltene i kortene og i gruppe- og områdedataene'
        $found | Should -BeNullOrEmpty
    }
}
