$PSVersion = $PSVersionTable.PSVersion.Major

# Remove any copy already loaded (e.g. the staged build) first: Windows PowerShell 5.1 can't re-import
# Watch.types.ps1xml over an existing one ("The member ToString is already present"), which fails Discovery.
Get-Module Watch | Remove-Module -Force
Import-Module "$PSScriptRoot/../../Watch" -Force

Describe "Watch-Command PS$PSVersion" {

    InModuleScope Watch {

        BeforeAll {
            $InvokeCommand = Get-Command Invoke-Command
            Mock Invoke-Command { & $InvokeCommand -ScriptBlock $ScriptBlock -ArgumentList $ArgumentList } -Verifiable
        }

        Context 'Invoked via pipeline' {

            BeforeAll {
                Get-Date | Select-Object Hour, Minute, Second | Watch-Command
            }

            It 'Should execute all verifiable mocks' {
                Should -InvokeVerifiable
            }
            It 'Should call Invoke-Command at least 2 times' {
                Should -Invoke Invoke-Command -Times 2 -Scope Context
            }
        }

        Context 'Invoked via scriptblock' {

            BeforeAll {
                Watch-Command -ScriptBlock { Get-Date } -Difference -AsString
            }

            It 'Should execute all verifiable mocks' {
                Should -InvokeVerifiable
            }
            It 'Should call Invoke-Command at least 2 times' {
                Should -Invoke Invoke-Command -Times 2 -Scope Context
            }
        }

        Context 'Invoked via wc Alias' {

            BeforeAll {
                Get-Date | wc
            }

            It 'Should execute all verifiable mocks' {
                Should -InvokeVerifiable
            }
            It 'Should call Invoke-Command at least 2 times' {
                Should -Invoke Invoke-Command -Times 2 -Scope Context
            }
        }

        Context 'Invoked via watch Alias' {

            BeforeAll {
                Get-Date | watch
            }

            It 'Should execute all verifiable mocks' {
                Should -InvokeVerifiable
            }
            It 'Should call Invoke-Command at least 2 times' {
                Should -Invoke Invoke-Command -Times 2 -Scope Context
            }
        }

        Context 'Pipeline shorthand only re-runs the commands piped into Watch-Command' {

            It 'Should ignore an assignment before the pipeline' {
                $Assigned = Get-Date | Select-Object Second | Watch-Command
                $Assigned.Second | Should -BeOfType [int]
            }

            It 'Should ignore statements before a ; and commands after Watch-Command' {
                $null = 'x'; $Piped = Get-Date | Select-Object Second | Watch-Command | ForEach-Object { $_.Second }
                $Piped | Should -BeOfType [int]
            }

            It 'Should recover a pipeline that spans several lines' {
                $MultiLine = Get-Date |
                    Select-Object Second |
                    Watch-Command
                $MultiLine.Second | Should -BeOfType [int]
            }

            It 'Should accept a pipeline that starts with an expression' {
                $Expression = (Get-Date).Second | Watch-Command
                $Expression | Should -BeOfType [int]
            }

            It "Should run the piped commands in the caller's scope, so they can see its local variables" {
                function Test-CallerLocal {
                    $LocalFormat = 'ss'
                    Get-Date -Format $LocalFormat | Watch-Command
                }
                Test-CallerLocal | Should -Match '^\d{2}$'
            }
        }

        Context 'Expected exceptions' {
            It 'Should throw if a ScriptBlock is not provided unless via Pipeline' {
                { Watch-Command -ScriptBlock Get-Date } | Should -Throw 'The -ScriptBlock parameter must be provided an object of type ScriptBlock unless invoked via the Pipeline.'
            }

            It 'Should reject -ChangeSummary and -Difference together (parameter sets)' {
                { Watch-Command -ScriptBlock { [pscustomobject]@{ Id = 1 } } -ChangeSummary -Difference } |
                    Should -Throw -ErrorId 'AmbiguousParameterSet,Watch-Command'
            }

            It 'Should reject -Key combined with -Difference, since -Key implies -ChangeSummary (parameter sets)' {
                { Watch-Command -ScriptBlock { [pscustomobject]@{ Id = 1 } } -Key Id -Difference } |
                    Should -Throw -ErrorId 'AmbiguousParameterSet,Watch-Command'
            }

            It 'Should reject -Key combined with -AsString' {
                { Watch-Command -ScriptBlock { [pscustomobject]@{ Id = 1 } } -ChangeSummary -Key Id -AsString } |
                    Should -Throw '-Key cannot be used with -AsString*'
            }

            It 'Should accept -ChangeSummary (with or without -Key) when the command is piped in' {
                # Regression: separate -ChangeSummary/-Key parameter sets made the pipeline shorthand fail with
                # AmbiguousParameterSet, as the set is chosen before the piped input is bound.
                function Get-TestCounter {
                    $global:WatchTestCounter++
                    [pscustomobject]@{ Id = 1; Count = $global:WatchTestCounter }
                }

                $global:WatchTestCounter = 0
                $Unkeyed = Get-TestCounter | Watch-Command -ChangeSummary -Seconds 0.01
                @($Unkeyed).ChangeType | Should -Be @('Added', 'Removed')

                $global:WatchTestCounter = 0
                $Keyed = Get-TestCounter | Watch-Command -Key Id -Seconds 0.01
                $Keyed.ChangeType | Should -Be 'Modified'

                Remove-Variable -Name WatchTestCounter -Scope Global
            }

            It 'Should keep -Property as the third positional parameter, as in previous releases' {
                (Get-Command Watch-Command).Parameters['Property'].ParameterSets.Values.Position | Select-Object -Unique | Should -Be 2
                (Get-Command Watch-Command).Parameters['Key'].ParameterSets.Values.Position | Select-Object -Unique | Should -BeLessThan 0
            }

            It 'Should throw if -Key names a property that does not exist on the result' {
                { Watch-Command -ScriptBlock { [pscustomobject]@{ Id = 1 } } -ChangeSummary -Key Nonexistent } |
                    Should -Throw "The property 'Nonexistent' specified via -Key was not found on the ScriptBlock's result."
            }
        }

        Context 'Default property selection excludes computed properties (regression for #3)' {

            BeforeAll {
                # Compare-Object is mocked so the comparison properties it's called with can be inspected
                # directly, and so the do-until loop exits after a single comparison instead of waiting for
                # a real difference.
                $script:CapturedProperty = $null
                Mock Compare-Object {
                    $script:CapturedProperty = $Property
                    [pscustomobject]@{ SideIndicator = '=>' }
                }

                # A FileInfo's Target/LinkType members behave the same way: no DefaultDisplayPropertySet,
                # and a computed property that throws when the item it refers to no longer exists.
                $Obj = [pscustomobject]@{ Name = 'a.txt'; Length = 5 }
                $Obj | Add-Member -MemberType ScriptProperty -Name 'Target' -Value { throw 'Simulated live property failure' }

                Watch-Command -ScriptBlock { $Obj } -Seconds 1 | Out-Null
            }

            It 'Should not include computed (ScriptProperty) members in the comparison' {
                $CapturedProperty | Should -Not -Contain 'Target'
            }

            It 'Should still include real data properties in the comparison' {
                $CapturedProperty | Should -Contain 'Name'
                $CapturedProperty | Should -Contain 'Length'
            }
        }

        Context 'Default property selection excludes last-access times' {

            BeforeAll {
                $script:CapturedProperty = $null
                Mock Compare-Object {
                    $script:CapturedProperty = $Property
                    [pscustomobject]@{ SideIndicator = '=>' }
                }

                # A DirectoryInfo has no DefaultDisplayPropertySet, so it falls back to comparing every property.
                Watch-Command -ScriptBlock { Get-Item $TestDrive } -Seconds 1 | Out-Null
            }

            It 'Should not include LastAccessTime or LastAccessTimeUtc, which change when an item is merely read' {
                $CapturedProperty | Should -Not -Contain 'LastAccessTime'
                $CapturedProperty | Should -Not -Contain 'LastAccessTimeUtc'
            }

            It 'Should still include the other timestamps' {
                $CapturedProperty | Should -Contain 'LastWriteTime'
                $CapturedProperty | Should -Contain 'CreationTime'
            }
        }

        Context 'Last-access times can still be watched when named explicitly' {

            BeforeAll {
                $script:CapturedProperty = $null
                Mock Compare-Object {
                    $script:CapturedProperty = $Property
                    [pscustomobject]@{ SideIndicator = '=>' }
                }

                Watch-Command -ScriptBlock { Get-Item $TestDrive } -Property 'Name', 'LastAccessTime' -Seconds 1 | Out-Null
            }

            It 'Should use LastAccessTime when it is passed to -Property' {
                $CapturedProperty | Should -Be @('Name', 'LastAccessTime')
            }
        }

        Context 'Explicit -Property parameter is used as-is' {

            BeforeAll {
                $script:CapturedProperty = $null
                Mock Compare-Object {
                    $script:CapturedProperty = $Property
                    [pscustomobject]@{ SideIndicator = '=>' }
                }

                Watch-Command -ScriptBlock { [pscustomobject]@{ Name = 'a'; Length = 1 } } -Property 'Name' -Seconds 1 | Out-Null
            }

            It 'Should use exactly the specified property' {
                $CapturedProperty | Should -Be 'Name'
            }
        }

        Context 'Explicit -Property * forces every property, including computed ones' {

            BeforeAll {
                $script:CapturedProperty = $null
                Mock Compare-Object {
                    $script:CapturedProperty = $Property
                    [pscustomobject]@{ SideIndicator = '=>' }
                }

                $Obj = [pscustomobject]@{ Name = 'a' }
                $Obj | Add-Member -MemberType ScriptProperty -Name 'Computed' -Value { 'x' }

                Watch-Command -ScriptBlock { $Obj } -Property '*' -Seconds 1 | Out-Null
            }

            It 'Should include the computed property when * is explicitly requested' {
                $CapturedProperty | Should -Contain 'Computed'
            }
        }

        Context 'Invoked with -Difference' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Id = 1 }
                    }
                    else {
                        [pscustomobject]@{ Id = 1 }
                        [pscustomobject]@{ Id = 2 }
                    }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -Difference
            }

            It 'Should only return the item that was added' {
                $Result.Id | Should -Be 2
            }

            It 'Should not leak the SideIndicator property added internally by Compare-Object' {
                $Result.PSObject.Properties.Name | Should -Not -Contain 'SideIndicator'
            }
        }

        Context 'Invoked with -Difference when items are only removed' {

            BeforeAll {
                Mock Start-Sleep {}
                Mock Clear-Host {}
            }

            It 'Should keep watching, rather than returning with no output, until an item is added or changed' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    switch ($script:CallCount) {
                        1 { 'a', 'b' }
                        2 { 'a' }
                        default { 'a', 'c' }
                    }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -Difference -ClearScreen)

                $script:CallCount | Should -Be 3
                $Result | Should -Be 'c'
                # Once when watching starts, and once for the addition: not for the check that only removed an item.
                Should -Invoke Clear-Host -Times 2 -Exactly
            }
        }

        Context 'Invoked with -Difference -Continuous when the same item changes again' {

            BeforeAll {
                Mock Start-Sleep {}

                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    [pscustomobject]@{ Name = 'a'; Value = [math]::Min($script:CallCount, 3) }
                }

                $script:Result = @(Watch-Command -ScriptBlock $Sb -Difference -Continuous | Select-Object -First 2)
            }

            It 'Should output each new version of the item' {
                $Result.Value | Should -Be @(2, 3)
            }

            It 'Should not change an object after it has been output' {
                # Compare-Object -PassThru used to set SideIndicator '<=' on the object already output for the
                # first change when it was compared as the previous version on the next check.
                $Result[0].PSObject.Properties.Name | Should -Not -Contain 'SideIndicator'
            }
        }

        Context 'Seconds between checks' {

            BeforeAll {
                Mock Start-Sleep {}

                $script:WatchCounter = 0
                # Returns 1, then 2 from the third run on. The first check runs straight away, so this gives the
                # watch one pause (to check the interval of) before it sees a change.
                function Get-WatchCounter {
                    $script:WatchCounter++
                    [int]($script:WatchCounter -ge 3) + 1
                }
            }

            BeforeEach {
                $script:WatchCounter = 0
            }

            It 'Should accept <_> as an alias for -Seconds' -ForEach 'Interval', 'n' {
                $Params = @{ ScriptBlock = { Get-WatchCounter }; $_ = 0.25 }
                Watch-Command @Params | Should -Be 2
                Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Milliseconds -eq 250 }
            }

            It 'Should accept a fraction of a second' {
                Watch-Command -ScriptBlock { Get-WatchCounter } -Seconds 0.5 | Should -Be 2
                Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Milliseconds -eq 500 }
            }

            It 'Should reject an interval of <_> seconds, which would re-run the command without pausing' -ForEach 0, -1 {
                { Watch-Command -ScriptBlock { 1 } -Seconds $_ } | Should -Throw -ErrorId 'ParameterArgumentValidationError,Watch-Command'
            }

            It 'Should use a number given by position as -Seconds when the commands are piped in' {
                # The piped commands also run once to feed the pipeline, before the watch re-runs them.
                $script:WatchCounter = -1
                Get-WatchCounter | Watch-Command 2.5 | Should -Be 2
                Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Milliseconds -eq 2500 }
            }

            It 'Should use a number given by position as -Seconds when a scriptblock is piped in' {
                { Get-WatchCounter } | Watch-Command 3 | Should -Be 2
                Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Milliseconds -eq 3000 }
            }

            It 'Should still check a positional interval is in range' {
                { Get-WatchCounter | Watch-Command 0 } | Should -Throw
            }

            It 'Should explain that a positional value must be a number when the commands are piped in' {
                { Get-WatchCounter | Watch-Command Name } | Should -Throw "When the commands are piped in, the first positional value is used as -Seconds*"
            }

            It 'Should reject an interval given both by the first position and as -Seconds' {
                { Get-WatchCounter | Watch-Command 1 2 } | Should -Throw '-Seconds was given twice*'
            }
        }

        Context 'Invoked with -CaseSensitive' {

            BeforeAll {
                Mock Start-Sleep {}
            }

            It 'Should ignore a change that only alters case by default' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    switch ($script:CallCount) {
                        1 { 'readme' }
                        2 { 'README' }
                        default { 'README', 'new' }
                    }
                }

                Watch-Command -ScriptBlock $Sb -Difference | Should -Be 'new'
                $script:CallCount | Should -Be 3
            }

            It 'Should detect a change that only alters case' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) { 'readme' } else { 'README' }
                }

                Watch-Command -ScriptBlock $Sb -Difference -CaseSensitive | Should -BeExactly 'README'
            }

            It 'Should report a property whose value only changes case as Modified with -Key' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    [PSCustomObject]@{ Id = 1; Name = if ($script:CallCount -eq 1) { 'abc' } else { 'ABC' } }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Key Id -CaseSensitive

                $Result.ChangeType | Should -Be 'Modified'
                $Result.Changes.PreviousValue | Should -BeExactly 'abc'
                $Result.Changes.CurrentValue | Should -BeExactly 'ABC'
            }
        }

        Context 'Results that contain different kinds of item' {

            BeforeAll {
                Mock Start-Sleep {}
            }

            It 'Should detect a change to a property that the first item does not have' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    [pscustomobject]@{ Name = 'file'; Length = 1 }
                    [pscustomobject]@{ Name = 'folder'; Other = [math]::Min($script:CallCount, 2) }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Key Name

                $Result.ChangeType | Should -Be 'Modified'
                $Result.Key | Should -Be 'folder'
                $Result.ChangedProperties | Should -Be 'Other'
            }

            It 'Should compare the properties of a kind of item that first appears after watching starts' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    [pscustomobject]@{ Name = 'folder' }
                    if ($script:CallCount -ge 2) {
                        [pscustomobject]@{ Name = 'file'; Length = [math]::Min($script:CallCount, 3) }
                    }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -Key Name -Continuous | Select-Object -First 2)

                $Result[0].ChangeType | Should -Be 'Added'
                $Result[1].ChangeType | Should -Be 'Modified'
                $Result[1].ChangedProperties | Should -Be 'Length'
            }

            It "Should compare a file's Length when Get-ChildItem lists a folder first" {
                New-Item -Path "$TestDrive/mixed/folder" -ItemType Directory -Force | Out-Null
                Set-Content -Path "$TestDrive/mixed/file.txt" -Value 'short'

                $script:CapturedProperty = $null
                Mock Compare-Object {
                    $script:CapturedProperty = $Property
                    [pscustomobject]@{ SideIndicator = '=>' }
                }

                Watch-Command -ScriptBlock { Get-ChildItem "$TestDrive/mixed" } | Out-Null

                $CapturedProperty | Should -Contain 'Length'
                $CapturedProperty | Should -Contain 'Parent'
            }
        }

        Context 'Invoked with -Until' {

            BeforeAll {
                Mock Start-Sleep {}
            }

            It 'Should keep watching, outputting each change, until the condition is met' {
                $script:CallCount = 0
                # Counts down to 0, so the condition compares against a value that is itself false.
                $Sb = { $script:CallCount++; [pscustomobject]@{ Code = [math]::Max(0, 3 - $script:CallCount) } }

                $Result = @(Watch-Command -ScriptBlock $Sb -Until { $_.Code -eq 0 })

                $script:CallCount | Should -Be 3
                $Result.Code | Should -Be @(1, 0)
            }

            It 'Should set $_ to all of the items when the command returns several' {
                $script:CallCount = 0
                $Sb = { $script:CallCount++; 1..$script:CallCount }

                $Result = @(Watch-Command -ScriptBlock $Sb -Until { $_.Count -ge 3 })

                $script:CallCount | Should -Be 3
                $Result[-1] | Should -Be 3
            }

            It 'Should return straight away with no output if the first result meets the condition' {
                $script:CallCount = 0
                $Sb = { $script:CallCount++; 'ready' }

                @(Watch-Command -ScriptBlock $Sb -Until { $_ -eq 'ready' }).Count | Should -Be 0
                $script:CallCount | Should -Be 1
            }

            It 'Should output the first result with -PassThru when it already meets the condition' {
                Watch-Command -ScriptBlock { 'ready' } -Until { $_ -eq 'ready' } -PassThru | Should -Be 'ready'
            }

            It 'Should check the condition even when nothing that is compared has changed' {
                $script:CallCount = 0
                $Sb = { $script:CallCount++; [pscustomobject]@{ Name = 'svc'; Status = if ($script:CallCount -ge 3) { 'Running' } else { 'Stopped' } } }

                @(Watch-Command -ScriptBlock $Sb -Property Name -Until { $_.Status -eq 'Running' }).Count | Should -Be 0
                $script:CallCount | Should -Be 3
            }
        }

        Context 'Invoked with -Timeout' {

            It 'Should write a WatchCommandTimeout error when no change occurs in time' {
                $Elapsed = Measure-Command {
                    Watch-Command -ScriptBlock { 1 } -Seconds 0.05 -Timeout 0.3 -ErrorVariable TimeoutErrors -ErrorAction SilentlyContinue
                }

                $TimeoutErrors.Count | Should -Be 1
                $TimeoutErrors[0].FullyQualifiedErrorId | Should -Be 'WatchCommandTimeout,Watch-Command'
                "$($TimeoutErrors[0])" | Should -BeLike '*timed out after 0.3 seconds waiting for a change.'
                $Elapsed.TotalSeconds | Should -BeLessThan 2
            }

            It 'Should throw with -ErrorAction Stop' {
                { Watch-Command -ScriptBlock { 1 } -Seconds 0.05 -Timeout 0.2 -ErrorAction Stop } |
                    Should -Throw -ErrorId 'WatchCommandTimeout,Watch-Command'
            }

            It 'Should say when it was waiting for the -Until condition' {
                Watch-Command -ScriptBlock { 1 } -Until { $_ -eq 2 } -Seconds 0.05 -Timeout 0.2 -ErrorVariable TimeoutErrors -ErrorAction SilentlyContinue

                "$($TimeoutErrors[0])" | Should -BeLike '*waiting for the -Until condition to be met.'
            }

            It 'Should stop without an error with -Continuous, having output the changes' {
                $script:CallCount = 0
                $Result = @(Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -Continuous -Seconds 0.05 -Timeout 0.3 -ErrorVariable TimeoutErrors)

                $TimeoutErrors.Count | Should -Be 0
                $Result.Count | Should -BeGreaterThan 1
            }

            It 'Should not wait for a change once it has occurred' {
                $script:CallCount = 0
                $Result = Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -Seconds 0.05 -Timeout 30 -ErrorVariable TimeoutErrors

                $Result | Should -Be 2
                $TimeoutErrors.Count | Should -Be 0
            }
        }

        Context 'Invoked with -Count' {

            BeforeAll {
                Mock Start-Sleep {}
            }

            It 'Should stop after outputting that many changes' {
                $script:CallCount = 0
                $Result = @(Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -Count 3)

                $Result | Should -Be @(2, 3, 4)
            }

            It 'Should only count checks that report a change' {
                $script:CallCount = 0
                # Only removes items on the 2nd check, which -Difference doesn't report.
                $Sb = {
                    $script:CallCount++
                    switch ($script:CallCount) {
                        1 { 'a', 'b' }
                        2 { 'a' }
                        default { 'a', "c$script:CallCount" }
                    }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -Difference -Count 2)

                $Result | Should -Be @('c3', 'c4')
            }

            It 'Should reject a -Count of 0' {
                { Watch-Command -ScriptBlock { 1 } -Count 0 } | Should -Throw -ErrorId 'ParameterArgumentValidationError,Watch-Command'
            }
        }

        Context 'Invoked with -Action' {

            BeforeAll {
                Mock Start-Sleep {}
            }

            It 'Should run after each change, with $_ set to the item that was output, and pass on its output' {
                $script:CallCount = 0
                $Result = @(Watch-Command -ScriptBlock { $script:CallCount++; [math]::Min($script:CallCount, 2) } -Action { "saw $_" })

                $Result | Should -Be @(2, 'saw 2')
            }

            It 'Should set $_ to every change found in the same check' {
                $script:CallCount = 0
                $Sb = { $script:CallCount++; if ($script:CallCount -eq 1) { 'a' } else { 'b', 'c' } }

                $Result = @(Watch-Command -ScriptBlock $Sb -ChangeSummary -Action { "changes: $($_.Count)" })

                $Result[-1] | Should -Be 'changes: 3'
            }

            It "Should run in the caller's scope, so it can use the caller's variables" {
                $script:CallCount = 0
                $Prefix = 'from caller'
                Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -Action { $Prefix } | Select-Object -Last 1 | Should -Be 'from caller'
            }

            It 'Should not run when nothing is reported' {
                $script:ActionCount = 0
                $script:CallCount = 0
                $Sb = { $script:CallCount++; switch ($script:CallCount) { 1 { 'a', 'b' } 2 { 'a' } default { 'a', 'c' } } }

                $null = Watch-Command -ScriptBlock $Sb -Difference -Action { $script:ActionCount++ }

                $script:ActionCount | Should -Be 1
            }
        }

        Context 'Errors written by the command' {

            BeforeAll {
                Mock Start-Sleep {}
            }

            It 'Should write an error that repeats on every check only once' {
                # GitHub Actions runs PowerShell steps with $ErrorActionPreference = 'Stop', which would make these
                # errors terminating.
                $ErrorActionPreference = 'Continue'
                $script:CallCount = 0
                $Sb = { $script:CallCount++; Write-Error 'same error'; if ($script:CallCount -ge 4) { 'b' } else { 'a' } }

                $All = @(Watch-Command -ScriptBlock $Sb 2>&1)

                @($All | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }).Count | Should -Be 1
                $All[-1] | Should -Be 'b'
            }

            It 'Should write the errors again when they change' {
                # GitHub Actions runs PowerShell steps with $ErrorActionPreference = 'Stop', which would make these
                # errors terminating.
                $ErrorActionPreference = 'Continue'
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    Write-Error $(if ($script:CallCount -le 2) { 'first error' } else { 'second error' })
                    if ($script:CallCount -ge 4) { 'b' } else { 'a' }
                }

                $Errors = @(Watch-Command -ScriptBlock $Sb 2>&1 | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })

                "$Errors" | Should -Be 'first error second error'
            }

            It 'Should still end the watch on a terminating error' {
                { Watch-Command -ScriptBlock { throw 'fatal' } } | Should -Throw 'fatal'
            }
        }

        Context 'Header shown with -ClearScreen' {

            BeforeAll {
                Mock Start-Sleep {}
                Mock Clear-Host {}
            }

            It 'Should show the interval and the command above each change, without outputting it' {
                $script:CallCount = 0
                $All = @(Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -Seconds 2 -ClearScreen 6>&1)

                "$($All[2])" | Should -BeLike 'Every 2s: $script:CallCount++; $script:CallCount    Changed at *'
                $All[3] | Should -Be 2

                $script:CallCount = 0
                Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -ClearScreen 6>$null | Should -Be 2
            }

            It 'Should clear the screen when watching starts, showing the header and what it is waiting for' {
                $script:CallCount = 0
                $All = @(Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -Seconds 2 -ClearScreen 6>&1)

                "$($All[0])" | Should -BeLike 'Every 2s: $script:CallCount++; $script:CallCount    Started at *'
                "$($All[1])" | Should -Be 'Waiting for a change...'
                Should -Invoke Clear-Host -Times 2 -Exactly
            }

            It 'Should say when it is waiting for the -Until condition' {
                $script:CallCount = 0
                $All = @(Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -Until { $_ -ge 3 } -ClearScreen 6>&1)

                "$($All[1])" | Should -Be 'Waiting for the -Until condition to be met...'
            }

            It 'Should not clear the screen when the first result already meets the -Until condition' {
                @(Watch-Command -ScriptBlock { 'ready' } -Until { $_ -eq 'ready' } -ClearScreen 6>&1).Count | Should -Be 0
                Should -Invoke Clear-Host -Times 0 -Exactly
            }

            It "Should label the first result 'Started at' with -PassThru" {
                $script:CallCount = 0
                $All = @(Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -ClearScreen -PassThru 6>&1)

                "$($All[0])" | Should -BeLike '*    Started at *'
                $All[1] | Should -Be 1
                "$($All[2])" | Should -BeLike '*    Changed at *'
                $All[3] | Should -Be 2
            }

            It 'Should leave the header out with -NoHeader' {
                $script:CallCount = 0
                $All = @(Watch-Command -ScriptBlock { $script:CallCount++; $script:CallCount } -ClearScreen -NoHeader 6>&1)

                $All | Should -Be 2
                # Still cleared when watching starts, so -ClearScreen behaves the same either way.
                Should -Invoke Clear-Host -Times 2 -Exactly
            }
        }

        Context 'Invoked with -ChangeSummary (no -Key): item added' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Id = 1 }
                    }
                    else {
                        [pscustomobject]@{ Id = 1 }
                        [pscustomobject]@{ Id = 2 }
                    }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -ChangeSummary
            }

            It 'Should report the new item as Added' {
                $Result.ChangeType | Should -Be 'Added'
                $Result.CurrentItem.Id | Should -Be 2
                $Result.PreviousItem | Should -BeNullOrEmpty
            }

            It 'Should not leak the SideIndicator property added internally by Compare-Object' {
                $Result.CurrentItem.PSObject.Properties.Name | Should -Not -Contain 'SideIndicator'
            }
        }

        Context 'Invoked with -ChangeSummary (no -Key): item removed' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Id = 1 }
                        [pscustomobject]@{ Id = 2 }
                    }
                    else {
                        [pscustomobject]@{ Id = 1 }
                    }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -ChangeSummary
            }

            It 'Should report the missing item as Removed' {
                $Result.ChangeType | Should -Be 'Removed'
                $Result.PreviousItem.Id | Should -Be 2
                $Result.CurrentItem | Should -BeNullOrEmpty
            }
        }

        Context 'Invoked with -ChangeSummary (no -Key): .NET objects such as FileInfo are labelled correctly' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [System.IO.FileInfo]::new((Join-Path $TestDrive 'old.txt'))
                    }
                    else {
                        [System.IO.FileInfo]::new((Join-Path $TestDrive 'new.txt'))
                    }
                }

                $script:Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -ChangeSummary -Property Name
            }

            It 'Should report the new item as Added and the old one as Removed (not both as Removed)' {
                ($script:Result | Where-Object ChangeType -EQ 'Added').CurrentItem.Name | Should -Be 'new.txt'
                ($script:Result | Where-Object ChangeType -EQ 'Removed').PreviousItem.Name | Should -Be 'old.txt'
            }
        }

        Context 'Invoked with -ChangeSummary -Key: Added, Removed and Modified in one pass' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Id = 1; Status = 'Running' }
                        [pscustomobject]@{ Id = 2; Status = 'Running' }
                    }
                    else {
                        [pscustomobject]@{ Id = 1; Status = 'Stopped' }
                        [pscustomobject]@{ Id = 3; Status = 'Running' }
                    }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -ChangeSummary -Key Id

                $script:ModifiedResult = $Result | Where-Object ChangeType -EQ 'Modified'
                $script:AddedResult = $Result | Where-Object ChangeType -EQ 'Added'
                $script:RemovedResult = $Result | Where-Object ChangeType -EQ 'Removed'
            }

            It 'Should report the changed item as Modified, naming only the properties that changed' {
                $script:ModifiedResult.Key | Should -Be 1
                $script:ModifiedResult.ChangedProperties | Should -Be 'Status'
                $script:ModifiedResult.PreviousItem.Status | Should -Be 'Running'
                $script:ModifiedResult.CurrentItem.Status | Should -Be 'Stopped'
            }

            It 'Should list each changed property with its previous and current value in Changes' {
                $script:ModifiedResult.Changes.Count | Should -Be 1
                $script:ModifiedResult.Changes[0].Property | Should -Be 'Status'
                $script:ModifiedResult.Changes[0].PreviousValue | Should -Be 'Running'
                $script:ModifiedResult.Changes[0].CurrentValue | Should -Be 'Stopped'
                "$($script:ModifiedResult.Changes[0])" | Should -Be 'Status: Running -> Stopped'
            }

            It 'Should leave Changes empty for Added and Removed items' {
                $script:AddedResult.Changes | Should -BeNullOrEmpty
                $script:RemovedResult.Changes | Should -BeNullOrEmpty
            }

            It 'Should report the new item as Added, keyed by Id' {
                $script:AddedResult.Key | Should -Be 3
                $script:AddedResult.CurrentItem.Id | Should -Be 3
            }

            It 'Should report the missing item as Removed, keyed by Id' {
                $script:RemovedResult.Key | Should -Be 2
                $script:RemovedResult.PreviousItem.Id | Should -Be 2
            }

            It 'Should not leak the SideIndicator property added internally by Compare-Object onto PreviousItem/CurrentItem' {
                $script:ModifiedResult.PreviousItem.PSObject.Properties.Name | Should -Not -Contain 'SideIndicator'
                $script:ModifiedResult.CurrentItem.PSObject.Properties.Name | Should -Not -Contain 'SideIndicator'
                $script:AddedResult.CurrentItem.PSObject.Properties.Name | Should -Not -Contain 'SideIndicator'
                $script:RemovedResult.PreviousItem.PSObject.Properties.Name | Should -Not -Contain 'SideIndicator'
            }

            It 'Should tag every summary object with the Watch.ChangeSummary type name' {
                foreach ($Item in @($script:ModifiedResult, $script:AddedResult, $script:RemovedResult)) {
                    $Item.PSObject.TypeNames[0] | Should -Be 'Watch.ChangeSummary'
                }
            }

            It 'Should stamp every summary object from the same check with one shared DetectedAt datetime' {
                $Stamps = @($script:ModifiedResult, $script:AddedResult, $script:RemovedResult).DetectedAt
                $Stamps | ForEach-Object { $_ | Should -BeOfType [datetime] }
                @($Stamps | Select-Object -Unique).Count | Should -Be 1
                $Stamps[0] | Should -BeLessOrEqual (Get-Date)
                $Stamps[0] | Should -BeGreaterThan (Get-Date).AddMinutes(-5)
            }

            It 'Should have a fixed-width table view registered for Watch.ChangeSummary (so -Continuous output is not buffered)' {
                $View = Get-FormatData -TypeName 'Watch.ChangeSummary'
                $View | Should -Not -BeNullOrEmpty
                $Headers = $View.FormatViewDefinition[0].Control.Headers
                $Headers.Label | Should -Be @('Time', 'ChangeType', 'Key', 'Details')
                $Headers[0..2].Width | Should -Not -Contain 0
            }

            It 'Should render the table view without error' {
                $Rendered = $Result | Format-Table | Out-String
                $Rendered | Should -Match '\d{2}:\d{2}:\d{2}\s+Modified\s+1\s+Status: Running -> Stopped'
            }
        }

        Context 'Invoked with -Exclude or -ExcludePattern' {

            BeforeAll {
                Mock Start-Sleep {}
            }

            It 'Should not report a change in lines that match -ExcludePattern' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    'IPv4 Address : 10.0.0.1'
                    # Flickers on every check, as ipconfig's lease times can.
                    "Lease Expires : $script:CallCount"
                    if ($script:CallCount -ge 4) { 'Default Gateway : 10.0.0.254' }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -ChangeSummary -ExcludePattern 'Lease (Obtained|Expires)')

                $script:CallCount | Should -Be 4
                $Result.Count | Should -Be 1
                $Result[0].ChangeType | Should -Be 'Added'
                $Result[0].CurrentItem | Should -Be 'Default Gateway : 10.0.0.254'
            }

            It 'Should combine several patterns and match case-insensitively' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    "first $script:CallCount"
                    "SECOND $script:CallCount"
                    if ($script:CallCount -ge 3) { 'third' }
                }

                # The first result is entirely excluded, which warns.
                $Result = @(Watch-Command -ScriptBlock $Sb -ChangeSummary -ExcludePattern '^first', '^second' -WarningAction SilentlyContinue)

                $script:CallCount | Should -Be 3
                $Result.CurrentItem | Should -Be 'third'
            }

            It 'Should leave ignored items out of the output and -PassThru' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    'keep'
                    "noise $script:CallCount"
                    if ($script:CallCount -ge 3) { 'new' }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -PassThru -ExcludePattern 'noise')

                $Result | Should -Be @('keep', 'keep', 'new')
            }

            It 'Should match objects by their string form' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    [pscustomobject]@{ Name = 'app.log'; Length = $script:CallCount }
                    [pscustomobject]@{ Name = 'data.txt'; Length = [int]($script:CallCount -ge 3) }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -Key Name -ExcludePattern '\.log\b')

                $script:CallCount | Should -Be 3
                $Result.Count | Should -Be 1
                $Result[0].Key | Should -Be 'data.txt'
            }

            It 'Should throw straight away for an invalid regular expression' {
                $script:CallCount = 0
                { Watch-Command -ScriptBlock { $script:CallCount++; 'x' } -ExcludePattern '(' } |
                    Should -Throw '-ExcludePattern contains an invalid regular expression*'
                $script:CallCount | Should -Be 0
            }

            It 'Should not report a change in lines that match -Exclude wildcards, case-insensitively' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    'IPv4 Address : 10.0.0.1'
                    "Lease Obtained : $script:CallCount"
                    "Lease Expires : $script:CallCount"
                    if ($script:CallCount -ge 4) { 'Default Gateway : 10.0.0.254' }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -ChangeSummary -Exclude '*lease*')

                $script:CallCount | Should -Be 4
                $Result.Count | Should -Be 1
                $Result[0].CurrentItem | Should -Be 'Default Gateway : 10.0.0.254'
            }

            It 'Should require an -Exclude wildcard to match the whole text' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    "Lease Expires : $script:CallCount"
                    if ($script:CallCount -ge 3) { 'new' }
                }

                # 'Lease' alone doesn't match 'Lease Expires : n', so the first change is still reported.
                $Result = @(Watch-Command -ScriptBlock $Sb -ChangeSummary -Exclude 'Lease')

                $script:CallCount | Should -Be 2
                $Result.ChangeType | Should -Be @('Added', 'Removed')
            }

            It 'Should match files by their full path with -Exclude' {
                $script:Folder = Join-Path $TestDrive 'exclude'
                $null = New-Item -Path $script:Folder -ItemType Directory -Force
                Set-Content -Path (Join-Path $script:Folder 'app.log') -Value 'a'
                Set-Content -Path (Join-Path $script:Folder 'data.txt') -Value 'a'
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 2) {
                        Add-Content -Path (Join-Path $script:Folder 'app.log') -Value 'more'
                    }
                    if ($script:CallCount -eq 3) {
                        Add-Content -Path (Join-Path $script:Folder 'data.txt') -Value 'more'
                    }
                    Get-ChildItem -Path $script:Folder
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -Key Name -Property Name, Length -Exclude (Join-Path $script:Folder '*.log'))

                $Result.Count | Should -Be 1
                $Result[0].Key | Should -Be 'data.txt'
            }

            It 'Should throw straight away for an invalid -Exclude wildcard' {
                $script:CallCount = 0
                { Watch-Command -ScriptBlock { $script:CallCount++; 'x' } -Exclude '[abc' } |
                    Should -Throw "-Exclude contains an invalid wildcard pattern '``[abc'*"
                $script:CallCount | Should -Be 0
            }

            It 'Should reject -Exclude and -ExcludePattern together' {
                { Watch-Command -ScriptBlock { 'x' } -Exclude '*a*' -ExcludePattern 'a' } |
                    Should -Throw '-Exclude and -ExcludePattern cannot be used together*'
            }

            It 'Should warn once when every item is excluded, then keep watching' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -ge 4) { 'kept' } else { "excluded $script:CallCount" }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -ChangeSummary -ExcludePattern '^excluded' -WarningVariable Warnings -WarningAction SilentlyContinue)

                @($Warnings).Count | Should -Be 1
                "$($Warnings[0])" | Should -BeLike "-ExcludePattern excluded every item*e.g. 'excluded 1'*-ExcludeProperty*"
                $Result.Count | Should -Be 1
                $Result[0].CurrentItem | Should -Be 'kept'
            }

            It 'Should name -Exclude in the warning when that was used' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -ge 2) { 'kept' } else { 'excluded' }
                }

                $null = Watch-Command -ScriptBlock $Sb -Exclude 'excluded' -WarningVariable Warnings -WarningAction SilentlyContinue

                "$($Warnings[0])" | Should -BeLike '-Exclude excluded every item*'
            }

            It "Should quote a file's full path in the warning, as that is what is matched" {
                $script:Folder = Join-Path $TestDrive 'warn-exclude'
                $null = New-Item -Path $script:Folder -ItemType Directory -Force
                Set-Content -Path (Join-Path $script:Folder 'app.log') -Value 'a'
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -ge 2) { 'kept' } else { Get-ChildItem -Path $script:Folder }
                }

                $null = Watch-Command -ScriptBlock $Sb -Exclude '*.log' -WarningVariable Warnings -WarningAction SilentlyContinue

                "$($Warnings[0])" | Should -BeLike "*e.g. '$(Join-Path $script:Folder 'app.log')'*"
            }

            It 'Should not warn when the command returns nothing at all' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -ge 2) { 'kept' }
                }

                $null = Watch-Command -ScriptBlock $Sb -ExcludePattern 'excluded' -WarningVariable Warnings -WarningAction SilentlyContinue

                @($Warnings).Count | Should -Be 0
            }
        }

        Context 'Invoked with -ExcludeProperty' {

            BeforeAll {
                Mock Start-Sleep {}

                # Noise changes on every check; Value only changes on the 4th.
                $script:NewItem = {
                    [PSCustomObject]@{
                        Name       = 'item'
                        Value      = if ($script:CallCount -ge 4) { 'changed' } else { 'same' }
                        NoiseA     = $script:CallCount
                        NoiseB     = -$script:CallCount
                    }
                }
            }

            It 'Should ignore changes to excluded properties, matched by wildcard' {
                $script:CallCount = 0
                $Sb = { $script:CallCount++; & $script:NewItem }

                $Result = @(Watch-Command -ScriptBlock $Sb -Key Name -ExcludeProperty 'noise*')

                $script:CallCount | Should -Be 4
                $Result.Count | Should -Be 1
                $Result[0].ChangeType | Should -Be 'Modified'
                $Result[0].Changes.Property | Should -Be 'Value'
            }

            It 'Should combine with -Property *' {
                $script:CallCount = 0
                $Sb = { $script:CallCount++; & $script:NewItem }

                $Result = @(Watch-Command -ScriptBlock $Sb -Difference -Property * -ExcludeProperty NoiseA, NoiseB)

                $script:CallCount | Should -Be 4
                $Result.Value | Should -Be 'changed'
            }

            It 'Should still output the excluded properties' {
                $script:CallCount = 0
                $Sb = { $script:CallCount++; & $script:NewItem }

                $Result = @(Watch-Command -ScriptBlock $Sb -ExcludeProperty 'Noise*')

                $Result[0].NoiseA | Should -Be 4
            }

            It 'Should throw when every property is excluded' {
                { Watch-Command -ScriptBlock { [PSCustomObject]@{ A = 1; B = 2 } } -ExcludeProperty * } |
                    Should -Throw '-ExcludeProperty excludes every property*'
            }

            It 'Should throw when used with -AsString' {
                { Watch-Command -ScriptBlock { 'x' } -AsString -ExcludeProperty Length } |
                    Should -Throw '-ExcludeProperty cannot be used with -AsString*'
            }

            It 'Should throw straight away for an invalid wildcard' {
                $script:CallCount = 0
                { Watch-Command -ScriptBlock { $script:CallCount++; 'x' } -ExcludeProperty '[abc' } |
                    Should -Throw "-ExcludeProperty contains an invalid wildcard pattern '``[abc'*"
                $script:CallCount | Should -Be 0
            }

            It 'Should warn that it has no effect on text output' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -ge 2) { 'b' } else { 'a' }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -ExcludeProperty Length -WarningVariable Warnings -WarningAction SilentlyContinue)

                $Result | Should -Be 'b'
                @($Warnings).Count | Should -Be 1
                "$($Warnings[0])" | Should -BeLike '-ExcludeProperty has no effect here*'
            }
        }

        Context 'Invoked via a pipeline split over several lines, outside a script file' {

            BeforeAll {
                Mock Start-Sleep {}
                # Call 1 is the pipeline itself, whose output is discarded; Watch-Command re-runs it from call 2.
                # Throws rather than looping forever if the shorthand doesn't work.
                function Get-TestCounter {
                    $script:CallCount++
                    if ($script:CallCount -gt 5) { throw 'Watch-Command did not stop' }
                    if ($script:CallCount -ge 3) { 'changed' } else { 'first' }
                }
            }

            It 'Should re-run the piped commands' {
                $script:CallCount = 0

                $Result = @(& ([scriptblock]::Create("Get-TestCounter |`n    Watch-Command -PassThru")))

                $Result | Should -Be 'first', 'changed'
                $script:CallCount | Should -Be 3
            }
        }

        Context 'Invoked via pipeline when the piped commands cannot be determined' {

            It 'Should throw rather than watch nothing' {
                Mock Get-PipelineText {}

                { 1 | Watch-Command } | Should -Throw 'Could not determine the commands piped into Watch-Command*'
            }

            # A host running the command directly has no caller frame on the call stack, and no source text.
            It 'Should throw the same error when a host pipes input to it directly' {
                $PowerShell = [powershell]::Create()

                try {
                    # This runs inside the module (InModuleScope), so ask it for its own path: Get-Module Watch
                    # can't see the module from here, as the test file imported it into Pester's scope.
                    $null = $PowerShell.AddCommand('Import-Module').AddParameter('Name', $ExecutionContext.SessionState.Module.Path).Invoke()
                    $PowerShell.Commands.Clear()
                    $null = $PowerShell.AddCommand('Watch-Command')

                    { $PowerShell.Invoke(@(1)) } | Should -Throw '*Could not determine the commands piped into Watch-Command*'
                }
                finally {
                    $PowerShell.Dispose()
                }
            }
        }

        Context 'Invoked with -ClearScreen and -PassThru' {

            BeforeAll {
                Mock Start-Sleep {}
                Mock Clear-Host {}
            }

            It 'Should clear the screen before outputting the first result' {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -ge 2) { 'changed' } else { 'first' }
                }

                $Result = @(Watch-Command -ScriptBlock $Sb -PassThru -ClearScreen)

                $Result | Should -Be 'first', 'changed'
                Should -Invoke Clear-Host -Exactly -Times 2
            }
        }

        Context 'Invoked with -Key when the first result is empty' {

            BeforeAll {
                Mock Start-Sleep {}
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    # Empty for the first result, the immediate first check and one more check.
                    if ($script:CallCount -ge 4) {
                        [pscustomobject]@{ Name = 'first.txt'; Length = 1 }
                    }
                }

                $script:Result = Watch-Command -ScriptBlock $Sb -Key Name
            }

            It 'Should not throw, and should report the first item to appear as Added' {
                $script:Result.ChangeType | Should -Be 'Added'
                $script:Result.Key | Should -Be 'first.txt'
            }

            It 'Should still wait between checks while the command returns nothing' {
                Should -Invoke Start-Sleep -Times 2 -Exactly -Scope Context
            }

            It 'Should still validate -Key once an item appears' {
                $script:CallCount = 0
                { Watch-Command -ScriptBlock $Sb -Key Nonexistent } |
                    Should -Throw "The property 'Nonexistent' specified via -Key was not found on the ScriptBlock's result."
            }
        }

        Context 'Invoked with -Key when several items share a key value' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    # Only the first of the two 'svchost' items changes.
                    [pscustomobject]@{ Name = 'svchost'; Id = 1; Cpu = $script:CallCount }
                    [pscustomobject]@{ Name = 'svchost'; Id = 2; Cpu = 1 }
                }

                $script:Result = @(Watch-Command -ScriptBlock $Sb -Key Name -Property Cpu -WarningVariable script:Warnings -WarningAction SilentlyContinue)
            }

            It 'Should still report the change, as Removed and Added rows for that key' {
                ($script:Result | Where-Object ChangeType -EQ 'Removed').PreviousItem.Id | Should -Be 1
                ($script:Result | Where-Object ChangeType -EQ 'Added').CurrentItem.Id | Should -Be 1
                $script:Result.Key | Select-Object -Unique | Should -Be 'svchost'
            }

            It 'Should warn that the key value is not unique' {
                $script:Warnings | Should -HaveCount 1
                "$($script:Warnings[0])" | Should -Match "share the -Key value 'svchost'"
            }
        }

        Context 'Invoked with -Key when key values differ only by case' {

            BeforeAll {
                # Length changes too because Compare-Object, which decides whether anything changed, ignores case.
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Name = 'a.txt'; Length = 1 }
                    }
                    else {
                        [pscustomobject]@{ Name = 'A.TXT'; Length = 2 }
                    }
                }

                $script:Result = @(Watch-Command -ScriptBlock $Sb -Key Name)
            }

            It 'Should report the old and new names once each, as Removed and Added' {
                $script:Result | Should -HaveCount 2
                ($script:Result | Where-Object ChangeType -EQ 'Removed').Key | Should -BeExactly 'a.txt'
                ($script:Result | Where-Object ChangeType -EQ 'Added').Key | Should -BeExactly 'A.TXT'
            }
        }

        Context 'Invoked with -ChangeSummary when a detected difference has nothing to summarise' {

            BeforeAll {
                Mock Start-Sleep {}
                $script:RealCompareObject = Get-Command Compare-Object -CommandType Cmdlet
                $script:CompareCount = 0
                Mock Compare-Object {
                    $script:CompareCount++
                    if ($script:CompareCount -eq 1) {
                        # A difference the keyed comparison won't agree with: the items are identical.
                        [pscustomobject]@{ SideIndicator = '=>' }
                    }
                    else {
                        $Params = @{ ReferenceObject = $ReferenceObject; DifferenceObject = $DifferenceObject; PassThru = $PassThru }
                        if ($Property) {
                            $Params.Property = $Property
                        }
                        & $script:RealCompareObject @Params
                    }
                }

                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    [pscustomobject]@{ Id = 1; Status = if ($script:CallCount -le 2) { 'Running' } else { 'Stopped' } }
                }

                $script:Result = @(Watch-Command -ScriptBlock $Sb -Key Id)
            }

            It 'Should keep watching instead of returning nothing, and report the next real change' {
                $script:Result | Should -HaveCount 1
                $script:Result.ChangeType | Should -Be 'Modified'
                $script:Result.ChangedProperties | Should -Be 'Status'
            }
        }

        Context 'Verbose output describes the watched command' {

            It 'Should show the piped commands when using the pipeline shorthand' {
                $Verbose = Get-Date | Select-Object Second | Watch-Command -Verbose 4>&1 |
                    Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -like 'Started executing*' }
                $Verbose.Message | Should -Be 'Started executing Get-Date | Select-Object Second'
            }

            It 'Should show the ScriptBlock when one is passed' {
                $Verbose = Watch-Command -ScriptBlock { (Get-Date).Second } -Verbose 4>&1 |
                    Where-Object { $_ -is [System.Management.Automation.VerboseRecord] -and $_.Message -like 'Started executing*' }
                $Verbose.Message | Should -Be 'Started executing (Get-Date).Second'
            }
        }

        Context 'Invoked with -Key alone: implies -ChangeSummary' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    [pscustomobject]@{ Id = 1; Status = if ($script:CallCount -eq 1) { 'Running' } else { 'Stopped' } }
                }

                $script:Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -Key Id
            }

            It 'Should return a change summary with the item reported as Modified' {
                $script:Result.PSObject.TypeNames[0] | Should -Be 'Watch.ChangeSummary'
                $script:Result.ChangeType | Should -Be 'Modified'
                $script:Result.Key | Should -Be 1
                $script:Result.ChangedProperties | Should -Be 'Status'
            }
        }

        Context 'Invoked with -ChangeSummary -Key: object-valued properties are compared by value, not reference' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    # Each call creates new DirectoryInfo instances, mimicking Get-ChildItem's Parent/Root.
                    $Parent = [System.IO.DirectoryInfo]::new('C:\Temp')
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Name = 'a'; Parent = $Parent; Status = 'Running' }
                        [pscustomobject]@{ Name = 'b'; Parent = $Parent; Status = 'Running' }
                    }
                    else {
                        [pscustomobject]@{ Name = 'a'; Parent = $Parent; Status = 'Running' }
                    }
                }

                $script:Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -ChangeSummary -Key Name
            }

            It 'Should report only the removed item, not unchanged items with equivalent object-valued properties' {
                @($script:Result).Count | Should -Be 1
                $script:Result.ChangeType | Should -Be 'Removed'
                $script:Result.Key | Should -Be 'b'
            }
        }

        Context 'Invoked without -Difference' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Id = 1 }
                    }
                    else {
                        [pscustomobject]@{ Id = 1 }
                        [pscustomobject]@{ Id = 2 }
                    }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Seconds 1
            }

            It 'Should return the entire new result set, not just the difference' {
                $Result.Id | Should -Be @(1, 2)
            }
        }

        Context 'Invoked with -PassThru' {

            BeforeAll {
                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -le 2) {
                        [pscustomobject]@{ Id = 1 }
                    }
                    else {
                        [pscustomobject]@{ Id = 2 }
                    }
                }

                $Result = Watch-Command -ScriptBlock $Sb -Seconds 1 -PassThru
            }

            It 'Should emit the initial result immediately, before any change has occurred' {
                $Result[0].Id | Should -Be 1
            }

            It 'Should also emit the result once a change occurs' {
                $Result[-1].Id | Should -Be 2
            }
        }

        Context 'Invoked with -ClearScreen' {

            BeforeAll {
                Mock Clear-Host {}

                $script:CallCount = 0
                $Sb = {
                    $script:CallCount++
                    if ($script:CallCount -eq 1) {
                        [pscustomobject]@{ Id = 1 }
                    }
                    else {
                        [pscustomobject]@{ Id = 2 }
                    }
                }

                Watch-Command -ScriptBlock $Sb -Seconds 1 -ClearScreen | Out-Null
            }

            It 'Should clear the screen when watching starts and once a change is detected' {
                Should -Invoke Clear-Host -Times 2 -Exactly -Scope Context
            }
        }
    }
}
