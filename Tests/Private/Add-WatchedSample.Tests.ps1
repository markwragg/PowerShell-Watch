$PSVersion = $PSVersionTable.PSVersion.Major

# Remove any copy already loaded (e.g. the staged build) first: Windows PowerShell 5.1 can't re-import
# Watch.types.ps1xml over an existing one ("The member ToString is already present"), which fails Discovery.
Get-Module Watch | Remove-Module -Force
Import-Module "$PSScriptRoot/../../Watch" -Force

Describe "Add-WatchedSample PS$PSVersion" {

    InModuleScope Watch {

        It 'Should add one item of each type, skipping nulls' {
            $Samples = [ordered]@{}

            Add-WatchedSample -InputObject @($null, 'a', 'b', 1, 2) -Sample $Samples | Should -BeTrue

            @($Samples.Values) | Should -Be @('a', 1)
        }

        It 'Should tell PSCustomObjects with different properties apart' {
            $Samples = [ordered]@{}
            $Items = @(
                [PSCustomObject]@{ A = 1 }
                [PSCustomObject]@{ A = 2 }
                [PSCustomObject]@{ B = 3 }
            )

            $null = Add-WatchedSample -InputObject $Items -Sample $Samples

            @($Samples.Values).Count | Should -Be 2
            @($Samples.Values)[1].B | Should -Be 3
        }

        It 'Should return $true only when a result has a kind of item not seen before' {
            $Samples = [ordered]@{}

            Add-WatchedSample -InputObject @(Get-Item $TestDrive) -Sample $Samples | Should -BeTrue
            Add-WatchedSample -InputObject @(Get-Item $TestDrive) -Sample $Samples | Should -BeFalse

            Set-Content -Path "$TestDrive/file.txt" -Value 'x'
            Add-WatchedSample -InputObject @(Get-ChildItem $TestDrive) -Sample $Samples | Should -BeTrue
        }

        It 'Should return $false for an empty result' {
            Add-WatchedSample -InputObject @() -Sample ([ordered]@{}) | Should -BeFalse
            Add-WatchedSample -InputObject $null -Sample ([ordered]@{}) | Should -BeFalse
        }
    }
}
