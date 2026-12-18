function Test-WatchCondition {
    <#
        .SYNOPSIS
            Returns whether a -Until scriptblock is met by a result, i.e. whether its output is true, as it would
            be in an if statement.

        .DESCRIPTION
            See Invoke-WatchScriptBlock for what $_ is. Output of no items is false, one item is as true as that
            item is (e.g. $false, 0 and '' are false), and several items are true, as in an if statement.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [scriptblock]
        $Condition,

        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]
        $InputObject
    )

    $Value = @(Invoke-WatchScriptBlock -ScriptBlock $Condition -InputObject $InputObject)

    if ($Value.Count -eq 1) {
        [System.Management.Automation.LanguagePrimitives]::IsTrue($Value[0])
    }
    else {
        $Value.Count -gt 1
    }
}
