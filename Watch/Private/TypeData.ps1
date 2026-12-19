# Type extensions for the objects Watch-Command emits. Defined here once rather than with Add-Member on every
# object, which would cost time for each changed property on every check.
#
# Added with Update-TypeData -Force rather than a types.ps1xml file (TypesToProcess), because a types file can't
# replace a member that is already defined: loading a second copy of the module (e.g. the installed version
# after a copy loaded from source, or the staged build in the tests) failed with "The member ToString is already
# present". -Force replaces it instead.

# So a change reads as e.g. 'Length: 5 -> 10' when shown nested in a change summary.
Update-TypeData -TypeName 'Watch.PropertyChange' -MemberType ScriptMethod -MemberName 'ToString' -Value {
    "$($this.Property): $($this.PreviousValue) -> $($this.CurrentValue)"
} -Force
