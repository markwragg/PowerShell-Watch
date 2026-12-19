$PSVersion = $PSVersionTable.PSVersion.Major
$Module = 'Watch'

Describe "Watch Module Tests PS$PSVersion" {

    BeforeAll {
        $Module = 'Watch'
        $Root = "$PSScriptRoot/.."

        Get-Module $Module | Remove-Module -Force
    }

    It "Should import $Module without errors" {
        { Import-Module (Join-Path $Root $Module) -Force -ErrorAction Stop } | Should -Not -Throw
    }

    It "Should import a second copy of $Module from another folder while one is loaded" {
        # Regression: with a types.ps1xml file, the second copy failed to load with "The member ToString is
        # already present" (e.g. the installed version after a copy loaded from source).
        Copy-Item -Path (Join-Path $Root $Module) -Destination "$TestDrive/$Module" -Recurse

        try {
            { Import-Module "$TestDrive/$Module" -Force -ErrorAction Stop } | Should -Not -Throw

            $Change = [pscustomobject]@{ PSTypeName = 'Watch.PropertyChange'; Property = 'Length'; PreviousValue = 5; CurrentValue = 10 }
            $Change.ToString() | Should -Be 'Length: 5 -> 10'
        }
        finally {
            Get-Module $Module | Remove-Module -Force
            Import-Module (Join-Path $Root $Module) -Force
        }
    }
}
