function Add-WatchedSample {
    <#
        .SYNOPSIS
            Adds one item of each shape in a result to -Sample, so the properties to compare can be worked out
            from every kind of item the command returns, not just the first. Returns $true if any were added.

        .DESCRIPTION
            An item's shape is its type name. For a PSCustomObject (e.g. from Select-Object or
            [pscustomobject]@{}) it also includes its property names, as they can differ between items of the
            same type. Items whose shape is already in -Sample are skipped, so pass the same dictionary on every
            call: it then returns $true only when the command returns a kind of item it hasn't returned before.

            For example, Get-ChildItem usually lists folders first, so working out the properties from the first
            item alone missed a file's Length, and a change to an item whose properties the first item lacked
            wasn't detected at all.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]
        $InputObject,

        [Parameter(Mandatory)]
        [System.Collections.Specialized.OrderedDictionary]
        $Sample
    )

    $Added = $false

    foreach ($Item in $InputObject) {
        if ($null -eq $Item) {
            continue
        }

        $Shape = $Item.PSObject.TypeNames[0]

        if ($Item.PSObject.BaseObject -is [System.Management.Automation.PSCustomObject]) {
            $Shape += "`0" + ($Item.PSObject.Properties.Name -join "`0")
        }

        if (-not $Sample.Contains($Shape)) {
            $Sample.Add($Shape, $Item)
            $Added = $true
        }
    }

    $Added
}
