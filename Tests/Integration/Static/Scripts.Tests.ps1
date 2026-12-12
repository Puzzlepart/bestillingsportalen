# Functions in Source/Scripts, taken out of the scripts and run without a tenant.

Describe 'Test-Installation.ps1' -Tag Static {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        Import-Module (Join-Path $root 'BP.TestKit.psm1') -Force
        $path = Join-Path $root '..' '..' 'Source' 'Scripts' 'Test-Installation.ps1'
        . ([scriptblock]::Create((Get-BpScriptText -Path $path -Variable 'azStrictUtf8', 'azAnsi' -Function 'ConvertAzText')))
    }

    It 'STAT-F14-01: ConvertAzText gir Åpen både fra UTF-8 og fra ANSI' {
        # InvokeAz reads the output of az as Latin-1, which keeps every byte; ConvertAzText
        # must make the text again from those bytes.
        $asRead = { param([byte[]]$Bytes) [System.Text.Encoding]::Latin1.GetString($Bytes) }
        $utf8 = [System.Text.Encoding]::UTF8.GetBytes('["Åpen","Intern","Fortrolig"]')
        ConvertAzText (& $asRead $utf8) | Should -BeExactly '["Åpen","Intern","Fortrolig"]'
        ConvertAzText 'plain ascii' | Should -BeExactly 'plain ascii'
        ConvertAzText '' | Should -BeExactly ''

        # az writes in the Windows ANSI code page when its output is piped (cp1252 on a
        # Norwegian Windows). Only a machine with that code page can check it.
        if ([System.Text.Encoding]::GetEncoding(0).CodePage -ne 1252) {
            Set-ItResult -Skipped -Because "ANSI-kodetabellen her er $([System.Text.Encoding]::GetEncoding(0).CodePage), ikke 1252: UTF-8-delen er testet"
            return
        }
        $ansi = [System.Text.Encoding]::GetEncoding(1252).GetBytes('["Åpen","Intern"]')
        ConvertAzText (& $asRead $ansi) | Should -BeExactly '["Åpen","Intern"]'
    }
}
