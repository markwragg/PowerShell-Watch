$PSVersion = $PSVersionTable.PSVersion.Major

# Remove any copy already loaded (e.g. the staged build) first: Windows PowerShell 5.1 can't re-import
# Watch.types.ps1xml over an existing one ("The member ToString is already present"), which fails Discovery.
Get-Module Watch | Remove-Module -Force
Import-Module "$PSScriptRoot/../../Watch" -Force

Describe "Invoke-WatchScriptBlock PS$PSVersion" {

    InModuleScope Watch {

        It 'Should return the scriptblock output, running it once' {
            @(Invoke-WatchScriptBlock -ScriptBlock { 'a'; 'b' } -InputObject @(1, 2, 3)) | Should -Be @('a', 'b')
        }

        It 'Should pass a single item that is itself a hashtable unchanged' {
            Invoke-WatchScriptBlock -ScriptBlock { $_.Name } -InputObject @(@{ Name = 'h' }) | Should -Be 'h'
        }
    }
}
