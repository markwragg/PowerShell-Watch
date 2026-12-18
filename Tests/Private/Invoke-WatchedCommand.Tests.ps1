$PSVersion = $PSVersionTable.PSVersion.Major

# Remove any copy already loaded (e.g. the staged build) first: Windows PowerShell 5.1 can't re-import
# Watch.types.ps1xml over an existing one ("The member ToString is already present"), which fails Discovery.
Get-Module Watch | Remove-Module -Force
Import-Module "$PSScriptRoot/../../Watch" -Force

Describe "Invoke-WatchedCommand PS$PSVersion" {

    InModuleScope Watch {

        It 'Should return the result unchanged without -AsString or matchers' {
            $Warned = $false
            $Result = @(Invoke-WatchedCommand -ScriptBlock { 1, 2 } -WarnedAllExcluded ([ref]$Warned))

            $Result | Should -Be 1, 2
        }

        It 'Should return nothing, not $null, when the command returns nothing' {
            $Warned = $false
            @(Invoke-WatchedCommand -ScriptBlock { } -WarnedAllExcluded ([ref]$Warned)).Count | Should -Be 0
        }

        It 'Should convert the result to lines with -AsString, then leave out excluded lines' {
            $Warned = $false
            $Params = @{
                ScriptBlock       = { [PSCustomObject]@{ Name = 'a' } }
                AsString          = $true
                ExcludeMatcher    = [regex]::new('^\s*$')
                WarnedAllExcluded = [ref]$Warned
            }

            $Result = @(Invoke-WatchedCommand @Params)

            # Windows PowerShell 5.1 pads table rows with trailing spaces.
            $Result | Should -BeOfType [string]
            $Result.TrimEnd() | Should -Contain 'a'
            $Result | Should -Not -Contain ''
        }

        It "Should format -AsString lines to a fixed width, not the console's, so long lines aren't cut off" {
            $Warned = $false
            $Long = 'x' * 300
            $Result = @(Invoke-WatchedCommand -ScriptBlock { [PSCustomObject]@{ Name = $Long } } -AsString -WarnedAllExcluded ([ref]$Warned))

            ($Result | Where-Object { $_.Trim() -eq $Long }) | Should -Not -BeNullOrEmpty
        }

        It 'Should write errors only when they differ from the previous call, through -LastErrorText' {
            # GitHub Actions runs PowerShell steps with $ErrorActionPreference = 'Stop', which would make these
            # errors terminating.
            $ErrorActionPreference = 'Continue'
            $Warned = $false
            $LastErrorText = ''
            $Params = @{ WarnedAllExcluded = [ref]$Warned; LastErrorText = [ref]$LastErrorText }

            # The errors are written as soon as the command has run, so before its output is returned.
            $First = @(Invoke-WatchedCommand -ScriptBlock { 'out'; Write-Error 'boom' } @Params 2>&1)
            $Same = @(Invoke-WatchedCommand -ScriptBlock { 'out'; Write-Error 'boom' } @Params 2>&1)
            $None = @(Invoke-WatchedCommand -ScriptBlock { 'out' } @Params 2>&1)
            $Again = @(Invoke-WatchedCommand -ScriptBlock { 'out'; Write-Error 'boom' } @Params 2>&1)

            "$First" | Should -Be 'boom out'
            $Same | Should -Be 'out'
            $None | Should -Be 'out'
            "$Again" | Should -Be 'boom out'
        }

        It "Should leave a native command's stderr out of the result" {
            $Warned = $false
            $Native = if ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop') { { cmd /c 'echo out& echo err 1>&2' } } else { { sh -c 'echo out; echo err 1>&2' } }

            $Result = @(Invoke-WatchedCommand -ScriptBlock $Native -WarnedAllExcluded ([ref]$Warned) -ErrorAction SilentlyContinue)

            $Result.TrimEnd() | Should -Be 'out'
        }

        It 'Should warn only once, through -WarnedAllExcluded, when every item is excluded' {
            $Warned = $false
            $Params = @{
                ScriptBlock          = { 'noise' }
                ExcludeMatcher       = [regex]::new('noise')
                ExcludeParameterName = '-ExcludePattern'
                WarnedAllExcluded    = [ref]$Warned
            }

            $null = Invoke-WatchedCommand @Params -WarningVariable First -WarningAction SilentlyContinue
            $null = Invoke-WatchedCommand @Params -WarningVariable Second -WarningAction SilentlyContinue

            $Warned | Should -BeTrue
            "$($First[0])" | Should -BeLike "-ExcludePattern excluded every item*'noise'*"
            @($Second).Count | Should -Be 0
        }
    }
}
