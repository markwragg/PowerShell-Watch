# PowerShell-Watch

[<img src="watch-logo.png" align="right" width="100">](https://www.powershellgallery.com/packages/watch)

[![Build Status](https://github.com/markwragg/PowerShell-Watch/actions/workflows/build.yml/badge.svg)](https://github.com/markwragg/PowerShell-Watch/actions/workflows/build.yml)
![coverage](https://img.shields.io/badge/coverage-99%25-brightgreen.svg)
[![PowerShell Gallery Version](https://img.shields.io/powershellgallery/v/watch?label=PS%20Gallery)](https://www.powershellgallery.com/packages/watch)
[![PowerShell Gallery Downloads](https://img.shields.io/powershellgallery/dt/watch?color=D3D3D3)](https://www.powershellgallery.com/packages/watch)

This PowerShell module contains a `Watch-Command` cmdlet (Aliases: `watch` and `wc`) that repeatedly runs a PowerShell command or scriptblock and returns its output when it has changed.

- **Add it to any command:** append `| watch` to an existing pipeline, e.g. `Get-Service | watch`, rather than wrapping it in a scriptblock. See [Pipeline shorthand](#pipeline-shorthand).
- **See exactly what changed:** output only what was added or changed (`-Difference`), or get a summary of each change: what was added, removed or modified, which properties changed, and their before and after values (`-ChangeSummary` / `-Key`). See [Change summaries](#change-summaries).
- **Wait for something to happen:** keep watching until a condition is true, with an optional timeout, e.g. to wait for a service to start in a script (`-Until`, `-Timeout`). See [Waiting for a condition](#waiting-for-a-condition).
- **Run it continuously:** keep watching after each change (`-Continuous`), redraw the screen like the Unix `watch` command (`-ClearScreen`), or run a scriptblock on each change, such as a notification (`-Action`). See [Running an action on each change](#running-an-action-on-each-change).
- **Ignore the noise:** choose which properties to compare, or leave out ones that change without anything meaningful changing (`-Property`, `-ExcludeProperty`), and drop whole items or lines of text that match a pattern (`-Exclude`, `-ExcludePattern`). See [Choosing which properties to compare](#choosing-which-properties-to-compare).
- **Watch native commands too:** monitor the text output of commands like `ipconfig` or `git status`. See [Native commands](#native-commands).

![Watch-Command Get-Service Example](/Media/watch-command-get-service-continuous.png)

## Installation

The module is published in the PowerShell Gallery and works with Windows PowerShell 5.1 and PowerShell 7+. Install it by running:

```powershell
Install-Module Watch
```

Or:

```powershell
Install-PSResource Watch
```

## Cmdlets

The module includes the following cmdlets / aliases:

Cmdlet          | Description
----------------|-------------------------------------------------------------------------------
`Watch-Command` | Runs a scriptblock or the preceding pipeline repeatedly until there is change.
`watch`         | Alias for `Watch-Command`
`wc`            | Alias for `Watch-Command`

> [!NOTE]
> On Linux and macOS, PowerShell aliases take precedence over native commands, so while this module is imported `watch` and `wc` will run `Watch-Command` rather than the native `watch` and `wc` (which are not necessarily present).
>
> To use the native commands instead, remove the aliases after importing the module (add this to your profile to make it permanent):
>
> ```powershell
> Get-Alias wc, watch | Remove-Alias
> ```
>
> You can still use `Watch-Command` by its full name.

## Parameters

`Watch-Command` (aliases: `watch`, `wc`) has the following parameters:

Parameter          | Alias               | Description
-------------------|---------------------|------------------------------------------------------------
`-ScriptBlock`     |                     | The scriptblock to run. Can be omitted when using the [pipeline shorthand](#pipeline-shorthand).
`-Seconds`         | `-Interval`, `-n`   | Number of seconds to wait between checks, which can be a fraction (e.g. `0.5`). Default: `1`.
`-Difference`      |                     | Output only the items that have been added or changed. A check that only finds removed items isn't reported.
`-ChangeSummary`   |                     | Output each change as an object describing what was added, removed or modified.
`-Key`             |                     | One or more properties that uniquely identify an item, used to detect modifications. Implies `-ChangeSummary`.
`-Continuous`      |                     | Keep running after a change has occurred, until interrupted with CTRL+C (or until `-Timeout` or `-Count` is reached).
`-Until`           |                     | A scriptblock condition: keep watching, outputting each change, until it's true. See [Waiting for a condition](#waiting-for-a-condition).
`-Timeout`         |                     | The most seconds to watch for. Writes an error if it's reached while waiting for a change or for `-Until`.
`-Count`           |                     | Stop after this many changes have been output. Implies `-Continuous`.
`-Action`          |                     | A scriptblock to run after each change is output, with `$_` set to what was output. See [Running an action on each change](#running-an-action-on-each-change).
`-AsString`        |                     | Convert the result into an array of strings before comparing. Lines are formatted up to 4096 characters wide, rather than to the console's width, so resizing the console isn't seen as a change.
`-ClearScreen`     | `-cls`              | Clear the screen before each change is output, and show a header line with the interval, the command and when the change was detected.
`-NoHeader`        |                     | Leave out the header line that `-ClearScreen` shows.
`-PassThru`        |                     | Return the initial result immediately as a baseline before monitoring continues. This does not disable change detection or prevent later change output.
`-Property`        |                     | One or more property names to compare. Use `*` for all properties.
`-ExcludeProperty` |                     | One or more property names (wildcards supported, case-insensitive) to leave out of the comparison, so changes to them are ignored. They're still output.
`-Exclude`         |                     | One or more wildcard patterns (case-insensitive, e.g. `*Lease*`). Items whose text matches are excluded: they're not compared and not output. For text output this excludes matching lines; for objects it matches their string form (the full path for files and folders). Each pattern must match the whole text, so use `*` either side to match part of it. This drops whole items, not properties: use `-ExcludeProperty` for those.
`-ExcludePattern`  |                     | Like `-Exclude`, but takes one or more regular expressions (case-insensitive), which match anywhere in the text unless anchored with `^` or `$`.
`-CaseSensitive`   |                     | Detect changes that only alter case (e.g. `readme.txt` renamed to `README.txt`). By default, case is ignored.

Some parameters can't be combined:

- `-ChangeSummary` and `-Difference` are mutually exclusive.
- `-Key` implies `-ChangeSummary`, so it can't be used with `-Difference` either.
- `-Key` and `-ExcludeProperty` can't be used with `-AsString`.
- `-Exclude` and `-ExcludePattern` are mutually exclusive.

See [Documentation/Watch-Command.md](Documentation/Watch-Command.md) or run `Get-Help Watch-Command -Full` for the full reference.

## Usage

Provide `Watch-Command` with a ScriptBlock:

```powershell
Watch-Command -ScriptBlock { Get-Process }
```

By default the ScriptBlock is run every 1 second, and its output is returned in full once it has changed from the first iteration. You can change the interval between checks via the `-Seconds` parameter.

### Pipeline shorthand

If `Watch-Command` receives any pipeline input other than a ScriptBlock, it treats the commands that preceded it in the pipeline as the ScriptBlock to run. This means you can quickly add `| Watch-Command` (or its aliases `| watch` or `| wc`) to the end of an existing command:

```powershell
Get-Service | wc
```

When the commands are piped in, a number given straight after `Watch-Command` is the interval in seconds, so this checks every 5 seconds:

```powershell
Get-Service | wc 5
```

> [!NOTE]
> The shorthand works by re-reading the source of the command, and re-runs only the commands that are piped into `Watch-Command`. Anything else on the line, such as an assignment (`$Result = ...`) or an earlier statement separated by `;`, is not re-run. A pipeline can span several lines, both in a script and when typed interactively. If the shorthand can't work out the piped commands, it says so, and you can use `-ScriptBlock { ... }` instead.

### Continuous and difference mode

- `-Continuous` keeps running (until interrupted via CTRL+C), returning output each time a change occurs.
- `-Difference` returns only the objects in a collection that have been added or changed. It does not report removed items, and a check that only finds removed items is ignored, so it keeps watching (see [Change summaries](#change-summaries) to report removals).
- `-Verbose` writes a timestamp before each change is output, which is particularly useful alongside `-Continuous` and `-Difference`.
- `-ClearScreen` (alias `-cls`) clears the console before each change is output, with a header line like `Every 1s: Get-Service    Changed at 18/12/2026 17:30:00` above it (use `-NoHeader` to leave it out). The screen is only redrawn when there's a change, so the time is when the last change was detected, not the current time. The screen is also cleared when watching starts, showing the header with `Started at` and a line saying what it's waiting for (or, with `-PassThru`, the first result).
- `-PassThru` returns the initial result immediately as a baseline before monitoring continues. It does not disable change detection or prevent later change output.

For example:

```powershell
Get-Service | Watch-Command -Difference -Continuous -Verbose
```

This command continually outputs services each time one of their default properties changes, with a verbose timestamp above each change showing when it occurred:

You can also include `-PassThru` to show the initial service list before subsequent changes:

```powershell
Get-Service | Watch-Command -Difference -Continuous -PassThru
```

> [!TIP]
> PowerShell lets you shorten parameter names as long as they remain unambiguous, so `-Diff -Cont` works as well as `-Difference -Continuous`.

#### Keeping the output after CTRL+C

`-Continuous` only stops when you press CTRL+C, which also stops the assignment in `$Changes = ... | Watch-Command -Continuous`, so the variable is left empty. To keep everything that was output, use `-OutVariable`:

```powershell
Get-ChildItem C:\Temp | Watch-Command -ChangeSummary -Key Name -Continuous -OutVariable Changes

# After pressing CTRL+C:
$Changes | Where-Object ChangeType -eq 'Removed'
```

Give the variable name without the `$`. Prefix it with `+` (e.g. `-OutVariable +Changes`) to add to the variable's existing contents instead of replacing them, for example across several watch sessions.

### Waiting for a condition

Use `-Until` with a scriptblock to keep watching until a condition is true. Each change is output as it happens, as with `-Continuous`. In the scriptblock, `$_` is the result: the item itself if the command returned one item, otherwise all of them (so `$_.Count` is the number of items either way). For example, to wait for a service to start:

```powershell
Get-Service Spooler | Watch-Command -Until { $_.Status -eq 'Running' }
```

The condition is checked against every result, including the first. If the first result already meets it, `Watch-Command` returns straight away with no output (add `-PassThru` to output the first result).

To give up after a while, add `-Timeout` with a number of seconds. If it's reached while waiting for the `-Until` condition (or, without `-Until`, for a change), `Watch-Command` writes a `WatchCommandTimeout` error. Add `-ErrorAction Stop` to throw instead, for example in a script:

```powershell
Get-Service Spooler | Watch-Command -Until { $_.Status -eq 'Running' } -Timeout 60 -ErrorAction Stop
```

With `-Continuous` (and no `-Until`), `-Timeout` just stops watching after that long, without an error. To stop after a number of changes instead, use `-Count`, e.g. `-Count 5`.

### Running an action on each change

Use `-Action` with a scriptblock to run something each time a change is output, such as sending a notification. In the scriptblock, `$_` is what was output for that change: the item itself if there was one, otherwise all of them. With `-ChangeSummary`, that's every change found in the same check:

```powershell
Get-ChildItem C:\Drop | Watch-Command -Key Name -Continuous -Action {
    $_ | Where-Object ChangeType -eq 'Added' | ForEach-Object { Write-Host "New file: $($_.Key)" }
}
```

The scriptblock runs in your scope, so it can use your variables. Anything it outputs is passed down the pipeline after the change.

### Errors

Errors the watched command writes (including a native command's error output) are shown when they first occur and whenever they change, rather than on every check. A terminating error, such as one from `-ErrorAction Stop` in the command, ends the watch. `$Error` and `-ErrorVariable` still record every error.

### Change summaries

`-ChangeSummary` reports each change as a clean object instead of the raw output, and unlike `-Difference` it also reports items that were removed. Each object has the following properties:

Property          | Description
------------------|------------------------------------------------------------------
DetectedAt        | When the change was detected, as a `[datetime]`. This can be up to `-Seconds` after the change actually happened. Every change found in the same check has the same value.
ChangeType        | `Added`, `Removed` or `Modified`.
Key               | The value of the `-Key` property (or properties) for the item, if `-Key` was specified.
ChangedProperties | For `Modified` changes, the names of the properties that changed.
Changes           | For `Modified` changes, one entry per changed property, with its `Property` name, `PreviousValue` and `CurrentValue`.
PreviousItem      | The whole item as it was before the change (`$null` for `Added`).
CurrentItem       | The whole item as it is after the change (`$null` for `Removed`).

Use `-Key` to name one or more properties that uniquely identify an item (e.g. `Name` or `Id`). Items are then paired up by key between checks, so an in-place change is reported as `Modified` (with the changed properties) rather than an unrelated removal and addition.

Key values are compared case-sensitively, so items whose keys differ only by case are treated as different items. (Detecting whether anything has changed at all ignores case, though, so renaming an item from `A` to `a` is not detected unless you use `-CaseSensitive`, which reports it as `A` removed and `a` added.)

For example:

```powershell
Get-ChildItem C:\Temp | Watch-Command -ChangeSummary -Key Name -Continuous
```

This monitors a folder and reports each file that is added, removed or modified, including which properties changed and their previous and current values.

By default, change summaries are shown as a table with `Time` (the time part of `DetectedAt`), `ChangeType`, `Key` and `Details` columns, and each row appears as soon as the change is detected. For a `Modified` change, `Details` shows each property that changed with its previous and current values, so you can see what changed as it happens. For an `Added` or `Removed` change, it shows the item:

```plaintext
Time     ChangeType Key                       Details
----     ---------- ---                       -------
17:52:03 Modified   test.txt                  Length: 5 -> 10; LastWriteTime: 11/17/2026 17:48:26 -> 11/17/2026 17:52:03
17:52:09 Added      new.txt                   C:\Temp\new.txt
```

Use `Format-List` to see every property:

```powershell
Get-ChildItem C:\Temp | Watch-Command -ChangeSummary -Key Name -Continuous | Format-List
```

To see the before and after values of a change as a table, expand `Changes`:

```powershell
$Change = Get-ChildItem C:\Temp | Watch-Command -Key Name
$Change.Changes

Property      PreviousValue        CurrentValue
Length        5                    10
LastWriteTime 17/11/2026 17:48:26  17/11/2026 17:52:03
```

### Choosing which properties to compare

`Watch-Command` uses `Compare-Object` to compare each result with the previous one. Which properties are compared is decided as follows:

1. If you specify `-Property`, only those properties are compared.
2. Otherwise, if the object has a default display property set (the properties shown by default in the console), those properties are compared.
3. Otherwise, all of the object's regular properties are compared. Computed members, such as script properties, are excluded because they are evaluated live and can throw errors (for example on a deleted file).

If the command returns different kinds of object, steps 2 and 3 are applied to each kind and the properties are combined, so each kind has its own properties compared. For example, `Get-ChildItem` lists folders first, but a file's `Length` is still compared. This is updated whenever a new kind of object first appears, such as the first file in a folder that only held folders.

You can force the use of all properties by specifying `-Property *`.

```powershell
Get-Process | Watch-Command -Difference -Continuous -Property Id
```

![Watch-Command Get-Process Example](/Media/watch-command-get-process-id-continuous.png)

This command continually outputs processes each time the set of process IDs changes (e.g. a new process has started).

To ignore changes to some properties instead, use `-ExcludeProperty`. It removes properties (wildcards are supported) from whichever ones would otherwise be compared, so it also works with `-Property *`. For example, to wait for the minute to change, ignoring the properties of the current time that change more often:

```powershell
Get-Date | Watch-Command -Property * -ExcludeProperty Second, Millisecond, Microsecond, Nanosecond, Ticks, TimeOfDay
```

`-ExcludeProperty` only affects which properties are compared: the objects that are output still have all of their properties.

> [!NOTE]
> `-Exclude` and `-ExcludePattern` do something different: they drop whole items whose text matches, which is useful for lines of text (see [Native commands](#native-commands)). For an object, the text is its string form, such as `11/18/2026 12:30:00` for `Get-Date`, not its property names. If they exclude every item a command returns, there's nothing to compare, so `Watch-Command` warns you.

### Native commands

You can also use `Watch-Command` to monitor non-PowerShell command output, which is generally treated as strings. Here's an example of monitoring the output of `ipconfig /all` for a change to the network configuration:

```powershell
ipconfig /all | Watch-Command -Verbose -Difference -Continuous -Seconds 5
```

![Watch-Command ipconfig Example](/Media/watch-command-ipconfig.png)

Some lines can change without anything meaningful changing. For example, `ipconfig` can show the lease times shifting back and forth by a second between runs. Use `-Exclude` to leave out the lines that match one or more wildcard patterns:

```powershell
ipconfig /all | Watch-Command -ChangeSummary -Continuous -Exclude '*Lease*'
```

Or use `-ExcludePattern` to match with regular expressions instead:

```powershell
ipconfig /all | Watch-Command -ChangeSummary -Continuous -ExcludePattern 'Lease (Obtained|Expires)'
```

To force `Watch-Command` to treat the result of any command as an array of strings, regardless of the object type returned, use the `-AsString` parameter.
