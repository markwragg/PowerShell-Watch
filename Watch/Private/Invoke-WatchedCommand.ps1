function Invoke-WatchedCommand {
    <#
        .SYNOPSIS
            Runs the watched command once and returns its result, converted to strings for -AsString and with
            the items -Exclude/-ExcludePattern match left out.

        .DESCRIPTION
            If the matchers exclude every item the command returned, there is nothing to compare, so
            Watch-Command would wait without saying why. A warning explains this the first time it happens:
            pass the same -WarnedAllExcluded reference on every call so it isn't repeated on each check.
            -ExcludeParameterName is the parameter the matchers came from, for the warning.

            Errors the command writes (including a native command's stderr) are written again only when they
            differ from the previous check's, rather than on every check: pass the same -LastErrorText reference
            on every call. A terminating error still ends the watch.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [scriptblock]
        $ScriptBlock,

        [switch]
        $AsString,

        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]
        $ExcludeMatcher,

        [string]
        $ExcludeParameterName,

        [Parameter(Mandatory)]
        [ref]
        $WarnedAllExcluded,

        [ref]
        $LastErrorText = [ref]''
    )

    # Wrapped in a scriptblock so that 2>&1 captures the errors written inside it: on Invoke-Command itself, it
    # doesn't. Native commands' stderr lines are captured as errors too. Copied to a local because
    # PSScriptAnalyzer doesn't count uses inside the wrapping scriptblock.
    $Command = $ScriptBlock
    $RawResult = [System.Collections.Generic.List[object]]::new()
    $Errors = [System.Collections.Generic.List[System.Management.Automation.ErrorRecord]]::new()

    foreach ($Item in & { Invoke-Command $Command } 2>&1) {
        if ($Item -is [System.Management.Automation.ErrorRecord]) {
            $Errors.Add($Item)
        }
        else {
            $RawResult.Add($Item)
        }
    }

    $ErrorText = ($Errors | ForEach-Object { "$($_.FullyQualifiedErrorId)`0$_" }) -join "`n"

    if ($ErrorText -ne $LastErrorText.Value) {
        foreach ($ErrorRecord in $Errors) {
            $PSCmdlet.WriteError($ErrorRecord)
        }

        if (-not $Errors.Count) {
            Write-Verbose 'The command no longer writes errors.'
        }
    }
    elseif ($Errors.Count) {
        Write-Verbose "The command wrote the same $($Errors.Count) error(s) as on the previous check, which are not shown again."
    }

    $LastErrorText.Value = $ErrorText
    $RawResult = $RawResult.ToArray()

    # A fixed width, as Out-String otherwise formats to the console's width, so resizing the console would
    # change every line that reaches its edge and be reported as a change.
    if ($AsString) {
        $RawResult = @($RawResult | Out-String -Stream -Width 4096)
    }

    $KeptResult = @(Skip-ExcludedItem -InputObject $RawResult -Matcher $ExcludeMatcher)

    if ($ExcludeMatcher -and $RawResult.Count -and -not $KeptResult.Count -and -not $WarnedAllExcluded.Value) {
        $FirstItem = $RawResult[0]
        $FirstText = if ($FirstItem -is [System.IO.FileSystemInfo]) { $FirstItem.FullName } else { "$FirstItem" }

        Write-Warning "$ExcludeParameterName excluded every item the command returned, so there is nothing to watch until it returns something else. It matches each item's text (e.g. '$FirstText'), not its property names: to ignore some of an object's properties, use -ExcludeProperty."
        $WarnedAllExcluded.Value = $true
    }

    $KeptResult
}
