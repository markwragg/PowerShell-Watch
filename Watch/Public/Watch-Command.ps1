Function Watch-Command {
    <#
        .SYNOPSIS
            Runs a scriptblock or the preceding pipeline repeatedly until there is change.

        .DESCRIPTION
            The Watch-Command cmdlet runs a specified scriptblock repeatedly at the specified interval (or
            every 1 second by default) and returns the result of the scriptblock when the output has changed.
            For the command to work the specified scriptblock must return a result to the pipeline.

            Errors the command writes are shown when they first occur and whenever they change, rather than on
            every check. A terminating error ends the watch. $Error and -ErrorVariable still record every error.

        .PARAMETER ScriptBlock
            The scriptblock to execute, specified via curly braces. If you provide input via the pipeline that
            isn't a scriptblock then the entire invocation line that preceded the cmdlet will be used as the
            scriptblock input. When the commands are piped in, a number given by position is used as -Seconds
            instead, so that e.g. Get-Service | Watch-Command 5 checks every 5 seconds.

        .PARAMETER InputObject
            Receives the pipeline input, which selects the pipeline shorthand. The piped values themselves are
            discarded: the commands that were piped in are re-run on each check instead. If a scriptblock is
            piped in, it is run as -ScriptBlock.

        .PARAMETER Seconds
            Number of seconds to wait between checks. Can be a fraction, e.g. 0.5. Must be at least 0.001
            (1 millisecond). You can also use 'Interval' or 'n' as an alias. Default = 1

        .PARAMETER Difference
            Switch: Use to only output items in the collection that have changed
            (additions or modifications). A check that finds only removed items is not reported, and watching
            continues.

        .PARAMETER ChangeSummary
            Switch: Instead of returning raw objects, reports each change as a clean object with
            DetectedAt (when the change was detected), ChangeType ('Added', 'Removed' or 'Modified'), Key,
            ChangedProperties, Changes (each changed property with its PreviousValue and CurrentValue), and
            the whole item before and after the change as PreviousItem and CurrentItem. Unlike -Difference,
            this also reports items that were removed. Cannot be combined with -Difference.

            -Key is optional. Without it, changes are only reported as 'Added' or 'Removed' (a changed item
            appears as its old version removed and its new version added), and Key, ChangedProperties and
            Changes are $null. With -Key, items are paired up between checks, so a changed item is reported
            as 'Modified', with its key value in Key, the names of the properties that changed in
            ChangedProperties, and their previous and current values in Changes.

        .PARAMETER Key
            One or more property names that uniquely identify an item across checks (e.g. Name or Id).
            Items are paired up by this key between checks so that in-place changes are reported as
            'Modified' (with the specific properties that changed) rather than appearing as an unrelated
            removal and addition. Implies -ChangeSummary, so specifying -ChangeSummary as well is optional.
            Cannot be used with -Difference or -AsString.

        .PARAMETER Continuous
            Switch: Run continuously (even after a change has occurred) until exited with CTRL+C, or until
            -Timeout or -Count is reached.

        .PARAMETER Until
            A scriptblock that is checked against every result, including the first. Watching continues, with
            each change output as with -Continuous, until it returns $true. In the scriptblock, $_ is the result:
            the item itself if the command returned one item, otherwise all of them. For example,
            { $_.Status -eq 'Running' } waits for a service to start. If the first result already meets the
            condition, Watch-Command returns straight away with no output (use -PassThru to output it).

        .PARAMETER Timeout
            The most seconds to watch for. Can be a fraction, e.g. 0.5. If it is reached while waiting for a
            change, or for the -Until condition, a non-terminating error (ErrorId 'WatchCommandTimeout') is
            written, so you can use -ErrorAction Stop to throw instead. With -Continuous or -Count, it just stops
            watching.

        .PARAMETER Count
            The number of changes to output before stopping: each check that finds something to report counts as
            one. Implies -Continuous.

        .PARAMETER Action
            A scriptblock to run after each change is output, e.g. to send a notification. In the scriptblock, $_
            is what was output for the change: the item itself if there was one, otherwise all of them. Anything
            it outputs is passed down the pipeline after the change.

        .PARAMETER AsString
            Switch: Converts the result of the scriptblock into an array of strings for comparison. Lines are
            formatted up to 4096 characters wide rather than to the width of the console, so resizing the
            console isn't seen as a change, and a change at the end of a long line isn't cut off.

        .PARAMETER ClearScreen
            Switch: Clears the screen between each different result. You can also use 'cls' as an alias. A
            header line shows the interval, the command being watched and when the change was detected, e.g.
            'Every 1s: Get-Service    Changed at 18/12/2026 17:30:00', unless -NoHeader is used. The screen is
            only redrawn when there is a change, so the time is when the last change was detected, not the
            current time. The screen is also cleared when watching starts, with a header showing 'Started at'
            and a line saying what it is waiting for (or, with -PassThru, the first result).

        .PARAMETER NoHeader
            Switch: Leaves out the header line that -ClearScreen shows above each result, and the line saying
            what it is waiting for when watching starts. The screen is still cleared.

        .PARAMETER PassThru
            Switch: Passes through the initial result from the command (before any change has occurred).

        .PARAMETER Property
            Manually specify one or more property names to be used for comparison. If not specified,
            the default display property set is used. If there is not a default display property set,
            all properties are used. You can also use '*' to force all properties.

        .PARAMETER ExcludeProperty
            One or more property names to leave out of the comparison, so changes to them are ignored.
            Wildcards are supported (case-insensitive, e.g. 'Last*Time'). They are removed from whichever
            properties would otherwise be compared (see -Property), so they can be combined with -Property *.
            The properties are still output, as only the comparison changes. Cannot be used with -AsString.

        .PARAMETER Exclude
            One or more wildcard patterns (case-insensitive, e.g. '*Lease*'). Items whose text matches any of
            them are dropped from every result before comparing, so they are neither watched nor output. Each
            pattern must match the whole text, so use * either side to match part of it. For text output
            (e.g. from a native command, or with -AsString) this excludes matching lines. For objects it
            matches each object's string form; for files and folders that is their full path. This drops
            whole items: to ignore some of an object's properties, use -ExcludeProperty. Cannot be combined
            with -ExcludePattern.

        .PARAMETER ExcludePattern
            One or more regular expressions (case-insensitive). Works like -Exclude, but matches with regular
            expressions instead of wildcards, which match anywhere in the text unless anchored with ^ or $.
            Cannot be combined with -Exclude.

        .PARAMETER CaseSensitive
            Switch: Compares text case-sensitively, so a change that only alters case (e.g. a file renamed from
            readme.txt to README.txt) is detected. By default, case is ignored. -Key values are always paired up
            case-sensitively, and -Exclude, -ExcludePattern and -ExcludeProperty always ignore case.

        .EXAMPLE
            Watch-Command -ScriptBlock { Get-Process }

            Runs Get-Process and returns the result when the data has changed.

        .EXAMPLE
            Get-Service | Watch-Command -Diff -Cont

            Runs Get-Service and returns any differences in the resultant data, continuously until interrupted
            by CTRL+C.

        .EXAMPLE
            Watch-Command { Get-Content test.txt } -Difference -Verbose -ClearScreen

            Uses Get-Content to monitor test.txt. Shows any changes and clears the screen between changes.

        .EXAMPLE
            Get-ChildItem | Watch-Command -Difference -AsString

            Monitors the result of Get-ChildItem for changes, returns any differences. Treats the input as
            strings not objects.

        .EXAMPLE
            Get-Process | Watch-Command -Difference -Property processname,id -Continuous

            Monitors Get-Process for differences in the specified properties only, continues until interrupted
            by CTRL+C.

        .EXAMPLE
            Get-ChildItem C:\Temp | Watch-Command -ChangeSummary -Key Name -Continuous

            Monitors a folder and reports each change as an 'Added', 'Removed' or 'Modified' object,
            including which properties changed and their previous/current values, continuously until
            interrupted by CTRL+C.

        .EXAMPLE
            ipconfig /all | Watch-Command -ChangeSummary -Continuous -Exclude '*Lease*'

            Monitors the network configuration for changes, excluding the lease times, which ipconfig can show
            shifting back and forth by a second between runs.

        .EXAMPLE
            ipconfig /all | Watch-Command -ChangeSummary -Continuous -ExcludePattern 'Lease (Obtained|Expires)'

            As above, but uses a regular expression to exclude only the lease time lines.

        .EXAMPLE
            Get-Service Spooler | Watch-Command -Until { $_.Status -eq 'Running' } -Timeout 60 -ErrorAction Stop

            Waits for the Spooler service to be running, checking every second, and throws if it isn't running
            within 60 seconds.

        .EXAMPLE
            Get-ChildItem C:\Drop | Watch-Command -Key Name -Continuous -Action { $_ | Where-Object ChangeType -eq 'Added' | ForEach-Object { Write-Host "New file: $($_.Key)" } }

            Runs a scriptblock each time a file in C:\Drop is added, removed or modified, which here writes the
            name of each file that was added.

        .EXAMPLE
            Get-ChildItem C:\Temp | Watch-Command -ChangeSummary -Key Name -ExcludeProperty LastWriteTime*

            Monitors a folder like the example above, but ignores changes that only affect when the files were
            last written to.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseProcessBlockForPipelineCommand', '', Justification = 'Piped input only selects the pipeline shorthand: the piped values are discarded and the upstream commands are re-run from their source text, so there must be one watch, not one per item.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'The -ClearScreen header is only for the screen, like the title line of the Unix watch command, so it must not be output.')]
    [cmdletbinding(DefaultParameterSetName = 'Default')]
    Param(
        # Not bound from the pipeline, so a number given by position (e.g. Get-Date | Watch-Command 5) can bind
        # here alongside piped input rather than failing, and be used as -Seconds.
        [parameter(Position = 0)]
        [object]
        $ScriptBlock,

        [parameter(ValueFromPipeline, DontShow)]
        [object]
        $InputObject,

        # The range keeps Start-Sleep's milliseconds within an [int]; 0 would re-run the command without pausing.
        [parameter(Position = 1)]
        [alias('Interval', 'n')]
        [ValidateRange(0.001, 2147483.0)]
        [double]
        $Seconds = 1,

        [parameter(ParameterSetName = 'Difference', Mandatory)]
        [switch]
        $Difference,

        [parameter(ParameterSetName = 'ChangeSummary')]
        [switch]
        $ChangeSummary,

        [parameter(ParameterSetName = 'ChangeSummary')]
        [string[]]
        $Key,

        [switch]
        $Continuous,

        [parameter(ParameterSetName = 'Default')]
        [parameter(ParameterSetName = 'Difference')]
        [parameter(ParameterSetName = 'ChangeSummary')]
        [switch]
        $AsString,

        [scriptblock]
        $Until,

        [ValidateRange(0.001, 2147483.0)]
        [double]
        $Timeout,

        [ValidateRange(1, 2147483647)]
        [int]
        $Count,

        [scriptblock]
        $Action,

        [alias('cls')]
        [switch]
        $ClearScreen,

        [switch]
        $NoHeader,

        [switch]
        $PassThru,

        [parameter(Position = 2)]
        [string[]]
        $Property,

        [ValidateNotNullOrEmpty()]
        [string[]]
        $ExcludeProperty,

        [ValidateNotNullOrEmpty()]
        [string[]]
        $Exclude,

        [ValidateNotNullOrEmpty()]
        [string[]]
        $ExcludePattern,

        [switch]
        $CaseSensitive
    )

    if ($Exclude -and $ExcludePattern) {
        Throw '-Exclude and -ExcludePattern cannot be used together. Use -Exclude for wildcards or -ExcludePattern for regular expressions.'
    }

    if ($ExcludeProperty) {
        if ($AsString) {
            Throw '-ExcludeProperty cannot be used with -AsString, as strings have no properties to compare.'
        }

        # Only checks the patterns are valid, so a bad one fails straight away. Resolve-WatchedProperty uses -like.
        $null = New-WildcardMatcher -Pattern $ExcludeProperty -ParameterName '-ExcludeProperty'
    }

    # Built up front, so an invalid pattern fails straight away rather than on the first check. Both
    # [WildcardPattern] and [regex] have IsMatch(). The regexes are combined into one so each item is only
    # matched once.
    $ExcludeMatchers = if ($Exclude) {
        New-WildcardMatcher -Pattern $Exclude -ParameterName '-Exclude'
    }
    elseif ($ExcludePattern) {
        try {
            [regex]::new((($ExcludePattern | ForEach-Object { "(?:$_)" }) -join '|'), 'IgnoreCase')
        }
        catch {
            Throw "-ExcludePattern contains an invalid regular expression: $($_.Exception.InnerException.Message)"
        }
    }

    # -Key only has meaning for a change summary, so it turns one on without needing -ChangeSummary too.
    if ($Key) {
        if ($AsString) {
            Throw '-Key cannot be used with -AsString, as strings have no properties to pair items up by.'
        }

        $ChangeSummary = [switch]$true
    }

    # ExpectingInput rather than PipelinePosition: PipelinePosition only counts commands, so it is 1 for
    # pipelines that start with an expression (e.g. $Items | Watch-Command or 1..5 | Watch-Command).
    $IsPiped = $MyInvocation.ExpectingInput

    if ($null -ne $ScriptBlock -and $ScriptBlock -isnot [scriptblock]) {
        if (-not $IsPiped) {
            Throw 'The -ScriptBlock parameter must be provided an object of type ScriptBlock unless invoked via the Pipeline.'
        }

        # With piped input, a value given by position is the interval, as in Get-Service | Watch-Command 5.
        if ($PSBoundParameters.ContainsKey('Seconds')) {
            Throw "-Seconds was given twice: by name or position, and as the first positional value ('$ScriptBlock'), which is used as -Seconds when the commands are piped in."
        }

        if ($null -eq ($ScriptBlock -as [double])) {
            Throw "When the commands are piped in, the first positional value is used as -Seconds, so it must be a number, not '$ScriptBlock'. Name any other parameter, e.g. -Property $ScriptBlock."
        }

        # Assigning to the parameter variable re-runs its [ValidateRange], so this is checked like -Seconds.
        $Seconds = $ScriptBlock
        $ScriptBlock = $null
    }

    if ($null -eq $ScriptBlock -and $InputObject -is [scriptblock]) {
        $ScriptBlock = $InputObject
    }

    if ($ScriptBlock -isnot [scriptblock]) {
        if (-not $IsPiped) {
            Throw 'The -ScriptBlock parameter must be provided an object of type ScriptBlock unless invoked via the Pipeline.'
        }

        $CallerExtent = (Get-PSCallStack | Select-Object -Skip 1 -First 1).Position
        $PipelineText = Get-PipelineText -Invocation $MyInvocation -CallerExtent $CallerExtent

        if (-not $PipelineText) {
            Throw 'Could not determine the commands piped into Watch-Command. Use -ScriptBlock { ... } instead.'
        }

        $ScriptBlock = Get-PipelineScriptBlock -Text $PipelineText -SessionState $PSCmdlet.SessionState
        $Description = $PipelineText
    }
    else {
        $Description = $ScriptBlock.ToString().Trim()
    }

    Write-Verbose "Started executing $Description"

    $WarnedAllExcluded = $false
    $LastErrorText = ''
    $InvokeParams = @{
        ScriptBlock          = $ScriptBlock
        AsString             = $AsString
        ExcludeMatcher       = $ExcludeMatchers
        ExcludeParameterName = if ($Exclude) { '-Exclude' } else { '-ExcludePattern' }
        WarnedAllExcluded    = [ref]$WarnedAllExcluded
        LastErrorText        = [ref]$LastErrorText
    }

    # Shown with -ClearScreen, like the title line of the Unix watch command. Written to the host, not output.
    # Unlike that command, the screen is only redrawn when there's a change, so the time is labelled to make
    # clear it isn't the current time.
    $Header = 'Every {0}s: {1}' -f $Seconds, ($Description -replace '\s+', ' ')

    $ShowScreen = {
        param($Label, $At)

        Clear-Host

        if (-not $NoHeader) {
            Write-Host "$Header    $Label $At`n"
        }
    }

    # The watched properties and the -Key check both need an item, which isn't available until the command
    # returns something (e.g. when watching an empty folder for the first file to appear). They're worked out
    # from one item of each kind the command has returned, and again whenever it returns a new kind (e.g. the
    # first file in a folder that only held folders), so each kind has its own properties compared. -AsString
    # results are strings, so there's nothing to work out.
    $PropertyParams = @{
        Property        = $Property
        ExcludeProperty = $ExcludeProperty
        Key             = $Key
    }
    $Samples = [ordered]@{}

    $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $FirstResult = Invoke-WatchedCommand @InvokeParams

    if (-not $AsString -and (Add-WatchedSample -InputObject $FirstResult -Sample $Samples)) {
        $Property = (Get-WatchedProperty -InputObject @($Samples.Values) @PropertyParams).Property
    }

    # -Until and -Count keep watching after a change, as -Continuous does, until they're met.
    $KeepWatching = $Continuous -or $Until -or $Count
    $ReportedCount = 0
    $WaitingFor = if ($Until) { 'the -Until condition to be met' } else { 'a change' }
    $Finished = $Until -and (Test-WatchCondition -Condition $Until -InputObject $FirstResult)

    if ($Finished) {
        Write-Verbose 'The -Until condition was met by the first result.'
    }

    # -ClearScreen clears the screen straight away, so the header shows what is being watched while waiting for
    # the first change, rather than the screen staying as it was with no sign that anything is happening. It's
    # skipped if -Until is already met (and there's no -PassThru result to show), as there's nothing to wait for.
    if ($ClearScreen -and ($PassThru -or -not $Finished)) {
        & $ShowScreen 'Started at' (Get-Date)

        if (-not $PassThru -and -not $NoHeader) {
            Write-Host "Waiting for $WaitingFor..."
        }
    }

    if ($PassThru) {
        Write-Output $FirstResult
    }

    # Warn about each duplicated -Key value only once, rather than on every check.
    $WarnedKey = [System.Collections.Generic.HashSet[string]]::new()
    $IsFirstCheck = $true

    while (-not $Finished) {
        # The first check runs straight away; every later one waits, including when the command returned
        # nothing (previously an empty result skipped the wait and re-ran the command without pausing).
        if (-not $IsFirstCheck) {
            $Wait = $Seconds

            if ($Timeout) {
                $Remaining = $Timeout - $Stopwatch.Elapsed.TotalSeconds

                if ($Remaining -le 0) {
                    if ($Until -or -not $KeepWatching) {
                        $TimeoutError = [System.Management.Automation.ErrorRecord]::new(
                            [System.TimeoutException]::new("Watch-Command timed out after $Timeout seconds waiting for $WaitingFor."),
                            'WatchCommandTimeout',
                            [System.Management.Automation.ErrorCategory]::OperationTimeout,
                            $Description
                        )
                        $PSCmdlet.WriteError($TimeoutError)
                    }
                    else {
                        Write-Verbose "Stopped watching after the -Timeout of $Timeout seconds."
                    }

                    break
                }

                # The last check happens when the timeout is reached, rather than up to -Seconds before it.
                $Wait = [math]::Min($Seconds, $Remaining)
            }

            Start-Sleep -Milliseconds ([math]::Max(1, [int]($Wait * 1000)))
        }
        $IsFirstCheck = $false

        $Result = Invoke-WatchedCommand @InvokeParams

        if (-not $AsString -and (Add-WatchedSample -InputObject $Result -Sample $Samples)) {
            $Property = (Get-WatchedProperty -InputObject @($Samples.Values) @PropertyParams).Property
        }

        $CompareParams = @{
            ReferenceObject  = @($FirstResult | Select-Object)
            DifferenceObject = @($Result | Select-Object)
        }

        if ($Property) {
            $CompareParams.Add('Property', $Property)
        }

        if ($CaseSensitive) {
            $CompareParams.Add('CaseSensitive', $true)
        }

        $Diff = Compare-Object @CompareParams -PassThru
        $Reported = $false

        if ($Diff) {
            # Captured once per check so every change found in the same check shares one timestamp.
            $DetectedAt = Get-Date

            $Output = @(
                if ($ChangeSummary) {
                    if ($Key) {
                        Get-KeyedChange -PreviousResult @($FirstResult) -CurrentResult @($Result) -Key $Key -Property $Property -DetectedAt $DetectedAt -WarnedKey $WarnedKey -CaseSensitive:$CaseSensitive
                    }
                    else {
                        Get-UnkeyedChange -Difference @($Diff) -DetectedAt $DetectedAt
                    }
                }
                elseif ($Difference) {
                    $Diff | Where-Object { $_.SideIndicator -eq '=>' }
                }
                else {
                    $Result
                }
            )

            # Compare-Object -PassThru attaches SideIndicator to the original objects it returns, which are
            # output (directly, or as a change summary's PreviousItem/CurrentItem) and also kept as the next
            # check's baseline. Remove it so it isn't reported with them, and so a later check can't change the
            # value on an object that has already been output (e.g. from '=>' to '<=' when the item changes again).
            foreach ($DiffItem in $Diff) {
                $DiffItem.PSObject.Properties.Remove('SideIndicator')
            }

            # -Difference outputs only added and changed items, and a change summary compares items itself
            # (pairing them up by -Key), so either can find nothing to report for a difference Compare-Object
            # found (e.g. -Difference when items were only removed). Treat that as no change and keep watching,
            # rather than returning (or clearing the screen) with no output.
            $Reported = -not ($ChangeSummary -or $Difference) -or $Output.Count -gt 0

            if ($Reported) {
                if ($ClearScreen) {
                    & $ShowScreen 'Changed at' $DetectedAt
                }

                Write-Verbose "Change occurred at $DetectedAt"

                $Output

                if ($Action) {
                    Invoke-WatchScriptBlock -ScriptBlock $Action -InputObject $Output
                }

                $ReportedCount++
            }
            else {
                Write-Verbose "A difference was detected at $DetectedAt but there was no change to report. Still watching."
            }

            $FirstResult = $Result
        }

        if ($Until -and (Test-WatchCondition -Condition $Until -InputObject $Result)) {
            Write-Verbose 'The -Until condition was met.'
            $Finished = $true
        }
        elseif ($Count -and $ReportedCount -ge $Count) {
            Write-Verbose "Stopped watching after $Count change(s)."
            $Finished = $true
        }
        elseif ($Reported -and -not $KeepWatching) {
            $Finished = $true
        }
    }
}
