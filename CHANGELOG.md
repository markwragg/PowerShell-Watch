# Change Log

## [1.5.1] - 2026-12-19

* [Fix] Importing a second copy of the module while one was loaded (e.g. the installed version after a copy loaded from source, or two installed versions) failed with 'Error in TypeData "Watch.PropertyChange": The member ToString is already present'. The type extension is now added in code with `Update-TypeData -Force`, which replaces an existing definition, instead of from a `types.ps1xml` file. Loading a fixed copy after an older version still fails until the older one is removed with `Remove-Module Watch`.

## [1.5.0] - 2026-12-18

* [Feature] Added an `-Until` parameter to `Watch-Command`, which keeps watching (outputting each change, as with `-Continuous`) until a scriptblock condition is true, e.g. `Get-Service Spooler | Watch-Command -Until { $_.Status -eq 'Running' }`. `$_` is the result: the item itself if there's one, otherwise all of them.
* [Feature] Added a `-Timeout` parameter, the most seconds to watch for. If it's reached while waiting for a change or for the `-Until` condition, a `WatchCommandTimeout` error is written (so `-ErrorAction Stop` throws). With `-Continuous` it just stops watching.
* [Feature] Added a `-Count` parameter, which stops watching after that many changes have been output.
* [Feature] Added an `-Action` parameter, a scriptblock that runs after each change is output, with `$_` set to what was output.
* [Feature] `-ClearScreen` now shows a header line above each result with the interval, the command being watched and when the change was detected (e.g. `Every 1s: Get-Service    Changed at 18/12/2026 17:30:00`), like the Unix `watch` command. It also now clears the screen when watching starts, showing the header and what it's waiting for, rather than leaving the screen as it was until the first change. Use the new `-NoHeader` switch to leave the header out.
* [Feature] Errors the watched command writes are now shown when they first occur and whenever they change, rather than on every check. This includes a native command's error output, which is now written as errors.

## [1.4.0] - 2026-12-18

* [Feature] Added a `-CaseSensitive` switch to `Watch-Command`, so changes that only alter case (e.g. a file renamed from `readme.txt` to `README.txt`, or a property value changing from `abc` to `ABC`) are detected. By default, case is still ignored.
* [Feature] `-Seconds` can also be given as `-Interval` or `-n` (as with the Unix `watch -n`).
* [Feature] `-Seconds` now accepts fractions of a second, e.g. `-Seconds 0.5`. Previously it was an `[int]`, so `0.5` was silently rounded to `0`.
* [Feature] When the commands are piped in, a number given by position is used as the interval, e.g. `Get-Service | Watch-Command 5`. Previously this failed with 'The input object cannot be bound to any parameters'.
* [Fix] `-Difference` returned with no output (or, with `-Continuous -ClearScreen`, cleared the screen and showed nothing) when the only change was an item being removed. A check that only finds removed items is now ignored, and watching continues.
* [Fix] Which properties to compare was worked out from the first item only, so when the command returned different kinds of object, changes to the properties of the others were missed. For example, `Get-ChildItem` lists folders first, so a file's `Length` was never compared, and a change to a property the first item didn't have wasn't detected at all. The properties of every kind of object are now combined, and updated when a new kind first appears.
* [Fix] `-Seconds 0` or a negative value made `Watch-Command` re-run the command without pausing (writing a `Start-Sleep` error on every check for a negative value). `-Seconds` must now be at least `0.001`.
* [Fix] `-AsString` formatted the result to the console's width, so resizing the console changed every line that reached its edge and was reported as a change, and a change beyond the edge of a long line was missed. Lines are now formatted up to 4096 characters wide.
* [Fix] The `SideIndicator` property that `Compare-Object` adds is no longer left on output objects. With `-Difference -Continuous`, an item that changed again had the `SideIndicator` of the object already output for its previous change switched from `=>` to `<=`.
* [Fix] The Help, Manifest and PSScriptAnalyzer tests tested another project when `BHProjectPath` and the related variables were left over from building it (e.g. in the same terminal). They now only use those variables if they point at this repository.

## [1.3.0] - 2026-11-18

* [Feature] Added `-Exclude` (wildcards) and `-ExcludePattern` (regular expressions) parameters to `Watch-Command`. Items whose text matches are left out of every result, so they're neither compared nor output. If they exclude every item the command returns, a warning explains that there is nothing to watch (rather than it silently waiting forever).
* [Feature] Added an `-ExcludeProperty` parameter to `Watch-Command`, which leaves one or more properties (wildcards supported) out of the comparison so changes to them are ignored, e.g. `Get-Date | Watch-Command -Property * -ExcludeProperty Second, Millisecond, Microsecond, Nanosecond, Ticks, TimeOfDay`.
* [Feature] The default table view for `-ChangeSummary` output now shows what changed as it happens: a new `Details` column lists each changed property with its previous and current values (e.g. `Length: 5 -> 10`) for `Modified` changes, and the item for `Added` and `Removed` changes. This replaces the `ChangedProperties` and `Item` columns. Long rows now wrap rather than being cut off at the console width.
* [Fix] `-ChangeSummary` (without `-Key`) failed with a 'Parameter set cannot be resolved' error when the command was piped into `Watch-Command` (e.g. `Get-ChildItem | Watch-Command -ChangeSummary`). It only worked with `-ScriptBlock { ... }`.
* [Fix] The pipeline shorthand now works when a pipeline split across several lines is typed interactively (or run outside a script file), e.g. `Get-Date |` on one line and `Watch-Command` on the next. Previously this always failed with 'Could not determine the commands piped into Watch-Command', including on PowerShell 7.4 and later, where it was documented as working.

## [1.2.0] - 2026-11-17

* [Feature] Added a `-ChangeSummary` switch to `Watch-Command` that reports each change as a clean object (`DetectedAt` timestamp, `ChangeType` of `Added`, `Removed` or `Modified`, plus the whole item before and after the change as `PreviousItem`/`CurrentItem`) instead of raw `Compare-Object` output, and fixes removed items never being reported (previously only additions/modifications surfaced under `-Difference`). Use the new `-Key` parameter (e.g. `-Key Name`, which implies `-ChangeSummary`) to pair up the same logical item across checks and detect in-place modifications, including which properties changed (`ChangedProperties`) and their before and after values (`Changes`, with `PreviousValue`/`CurrentValue` for each property). Change summaries display as a fixed-width table by default, so with `-Continuous` each change appears as soon as it is detected (rather than being held back by `Format-Table` until the next change arrives).
* [Fix] The pipeline shorthand (e.g. `Get-ChildItem | Watch-Command`) now parses the command rather than splitting the line text, so it re-runs only the commands piped into `Watch-Command`. Previously an assignment (`$r = Get-ChildItem | Watch-Command`) or an earlier `;`-separated statement on the same line was re-run as part of every check, pipelines split across several lines in a script didn't work, and pipelines starting with an expression (e.g. `$Items | Watch-Command`) were rejected. The piped commands also now run in the caller's scope, so they can use a calling function's local variables.
* [Fix] When `-Property` isn't specified and `Watch-Command` falls back to comparing every property (e.g. when `Get-ChildItem` lists a folder first), `LastAccessTime` and `LastAccessTimeUtc` are no longer compared. Reading a file updates them, and NTFS only updates the folder listing's copy at some later point, so files were reported as changed at seemingly random times. They can still be watched by naming them with `-Property`.
* [Fix] When the watched command returned nothing (e.g. an empty folder), `Watch-Command` re-ran it continuously without waiting `-Seconds` between checks. It also chose which properties to compare from the first result only, so if that was empty, later modifications to items that appeared were never detected. Both now work once the command returns its first item.

## [1.1.0] - 2026-09-23

* [Fix] Fixed `Watch-Command` repeatedly throwing `Compare-Object` errors (and never detecting a change) when the default "compare all properties" fallback picked up live-computed properties, such as a `FileInfo`'s `Target`/`LinkType`, which throw when accessed after the watched item has been deleted. Fixes [#3](https://github.com/markwragg/PowerShell-Watch/issues/3) (Thanks [@gregor-hh](https://github.com/gregor-hh)!)

## [1.0.31] - 2024-08-31

* [Fix] Fixed the `-ClearScreen` switch to only clear the screen after a difference has occurred when `-Diff` is used and before returning the first result when `-PassThru` is used. (Thanks [@ZHider](https://github.com/ZHider)!)

## [1.0.30] - 2023-03-08

* [Feature] Added a `-PassThru` parameter to `Watch-Command` so that the initial result is immediately returned, per the suggestion from [@th0th](https://github.com/th0th) in [#2](https://github.com/markwragg/PowerShell-Watch/issues/2)

## [1.0.29] - 2019-09-10

* Test deployment.
