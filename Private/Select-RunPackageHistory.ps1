function Select-RunPackageHistory {
    <#
    .SYNOPSIS
    Returns the stored history for a run package, without the oldest entries when there are more than a dataset may hold.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][object] $History,
        [ValidateRange(1, 250000)][int] $Maximum = 200000
    )

    $Records = [System.Collections.Generic.List[object]]::new()
    foreach ($Record in $History) { if ($null -ne $Record) { $Records.Add($Record) } }
    $Note = ''
    if ($Records.Count -gt $Maximum) {
        # New entries are always added at the end.
        $Note = " It holds the newest $Maximum of $($Records.Count) entries; the others are in the data store of the cleanup."
        $Records = $Records.GetRange($Records.Count - $Maximum, $Maximum)
    }
    [PSCustomObject] @{ Records = $Records; Note = $Note }
}
