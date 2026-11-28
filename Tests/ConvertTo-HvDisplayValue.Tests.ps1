# Unit tests for the formatting of table cells, including the translated status values (-Label).
#
# Run from the repository root: Invoke-Pester -Path .\Tests\ConvertTo-HvDisplayValue.Tests.ps1

BeforeAll {
    . (Join-Path $PSScriptRoot '..\AsBuiltReport.Microsoft.HyperV\Src\Private\Helpers.ps1')
    $script:LanguageFolder = Join-Path $PSScriptRoot '..\AsBuiltReport.Microsoft.HyperV\Language'
}

Describe 'ConvertTo-HvDisplayValue' {

    Context 'German report' {

        BeforeAll {
            $script:reportTranslate = Import-LocalizedData -BaseDirectory $script:LanguageFolder -UICulture 'de-DE' -FileName 'MicrosoftHyperV.psd1'
        }

        It 'translates <Value> to <Expected> with -Label' -TestCases @(
            @{ Value = 'Healthy'; Expected = 'Fehlerfrei' }
            @{ Value = 'Up'; Expected = 'Aktiv' }
            @{ Value = 'NotInitiated'; Expected = 'Nicht gestartet' }
            @{ Value = 'Minor failure'; Expected = 'Geringfügiger Fehler' }
            @{ Value = 'Auto-Select'; Expected = 'Automatisch' }
            @{ Value = 'StorageScaleUnit'; Expected = 'Speicherknoten' }
        ) {
            param ($Value, $Expected)
            ConvertTo-HvDisplayValue $Value -Label | Should -BeExactly $Expected
        }

        It 'translates every item of a multi-value status' {
            ConvertTo-HvDisplayValue 'OK, Degraded' -Label | Should -BeExactly 'OK, Beeinträchtigt'
            ConvertTo-HvDisplayValue @('VHDX', 'Dynamic') -Label | Should -BeExactly 'VHDX, Dynamisch'
        }

        It 'keeps values without a translation' {
            ConvertTo-HvDisplayValue 'SomethingNew' -Label | Should -BeExactly 'SomethingNew'
        }

        It 'does not translate without -Label' {
            ConvertTo-HvDisplayValue 'Healthy' | Should -BeExactly 'Healthy'
        }

        It 'formats booleans and empty values also with -Label' {
            ConvertTo-HvDisplayValue $true -Label | Should -BeExactly 'Ja'
            ConvertTo-HvDisplayValue '' -Label | Should -BeExactly '--'
            ConvertTo-HvDisplayValue $null -Label | Should -BeExactly '--'
        }
    }

    Context 'English report' {

        BeforeAll {
            $script:reportTranslate = Import-LocalizedData -BaseDirectory $script:LanguageFolder -UICulture 'en-US' -FileName 'MicrosoftHyperV.psd1'
        }

        It 'shows the values as reported by Windows' {
            # The documentation generator reads English reports, so the English values stay unchanged.
            foreach ($Key in @($script:reportTranslate.HvCommon.Keys | Where-Object { $_ -like 'State*' })) {
                ($script:reportTranslate.HvCommon[$Key] -replace '[^A-Za-z0-9]', '') | Should -BeExactly ($Key -replace '^State', '') -Because "$Key shows the raw value"
            }
        }
    }
}
