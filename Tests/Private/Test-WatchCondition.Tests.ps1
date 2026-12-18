$PSVersion = $PSVersionTable.PSVersion.Major

# Remove any copy already loaded (e.g. the staged build) first: Windows PowerShell 5.1 can't re-import
# Watch.types.ps1xml over an existing one ("The member ToString is already present"), which fails Discovery.
Get-Module Watch | Remove-Module -Force
Import-Module "$PSScriptRoot/../../Watch" -Force

Describe "Test-WatchCondition PS$PSVersion" {

    InModuleScope Watch {

        It 'Should set $_ to the item itself when there is one' {
            Test-WatchCondition -Condition { $_.Code -eq 0 } -InputObject ([pscustomobject]@{ Code = 0 }) | Should -BeTrue
            Test-WatchCondition -Condition { $_ -is [array] } -InputObject @('only') | Should -BeFalse
        }

        It 'Should set $_ to all of the items when there are several or none' {
            Test-WatchCondition -Condition { $_.Count -eq 3 } -InputObject @(1, 2, 3) | Should -BeTrue
            Test-WatchCondition -Condition { $_.Count -eq 0 } -InputObject @() | Should -BeTrue
            Test-WatchCondition -Condition { $_.Count -eq 0 } -InputObject $null | Should -BeTrue
        }

        It 'Should treat the output as an if statement would' -ForEach @(
            @{ Output = { }; Expected = $false }
            @{ Output = { $false }; Expected = $false }
            @{ Output = { 0 }; Expected = $false }
            @{ Output = { '' }; Expected = $false }
            @{ Output = { 'x' }; Expected = $true }
            @{ Output = { $false; $false }; Expected = $true }
        ) {
            Test-WatchCondition -Condition $Output -InputObject 1 | Should -Be $Expected
        }
    }
}
