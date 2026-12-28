function Get-RunPackageTrend {
    <#
    .SYNOPSIS
    Counts the actions of earlier runs from the stored history, so trends do not start at the first run package.

    .DESCRIPTION
    Each action has Date, Key (the figure it counts for), Done and Failed. Actions belong to one run when they are not
    further apart than MaximumGap. A run says nothing about an action it did not record, so that figure is left out.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyCollection()][object[]] $Action,
        [Parameter(Mandatory)][DateTime] $Before,
        [Parameter(Mandatory)][string[]] $Figure,
        [TimeSpan] $MaximumGap = [TimeSpan]::Zero
    )

    $Run = $null
    $Sorted = foreach ($Entry in $Action) {
        if ($Entry.Date -is [DateTime] -and $Entry.Date -lt $Before -and $Entry.Key) { $Entry }
    }
    foreach ($Entry in @($Sorted | Sort-Object -Property Date)) {
        if ($null -eq $Entry) { continue }
        if ($null -eq $Run -or ($Entry.Date - $Run.Ended) -gt $MaximumGap) {
            if ($Run -and $Run.Values.Count) { $Run }
            $Run = @{ Ended = $Entry.Date; Values = @{} }
            if ('failed' -in $Figure) { $Run.Values['failed'] = 0 }
        }
        $Run.Ended = $Entry.Date
        if ($Entry.Key -in $Figure) { $Run.Values[$Entry.Key] = [int] $Run.Values[$Entry.Key] + [int] [bool] $Entry.Done }
        if ('failed' -in $Figure -and $Entry.Failed) { $Run.Values['failed']++ }
    }
    if ($Run -and $Run.Values.Count) { $Run }
}
