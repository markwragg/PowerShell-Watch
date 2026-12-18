function Invoke-WatchScriptBlock {
    <#
        .SYNOPSIS
            Runs a -Until or -Action scriptblock with $_ set to a result, and returns its output.

        .DESCRIPTION
            $_ is the item itself if -InputObject holds one item, as it would be when assigned to a variable, and
            otherwise all of the items (an empty array if there are none). So { $_.Status -eq 'Running' } works
            as expected for a single service, and $_.Count is the number of items either way.

            ForEach-Object runs the scriptblock where it was created (e.g. the caller's scope), so it can use the
            caller's variables, and its errors and output flow as normal.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [scriptblock]
        $ScriptBlock,

        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]
        $InputObject
    )

    $Items = @($InputObject)

    if ($Items.Count -eq 1) {
        , $Items[0] | ForEach-Object -Process $ScriptBlock
    }
    else {
        # The leading comma pipes the array as one object, rather than one item at a time.
        , $Items | ForEach-Object -Process $ScriptBlock
    }
}
