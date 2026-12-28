function ConvertTo-RunPackageOrder {
    <#
    .SYNOPSIS
    Puts the rows of a run package table in the order they should be read, with what needs attention first.

    .DESCRIPTION
    Rank and Weight get a row and return a number, and smaller numbers come first. Rows with the same numbers keep their
    order. A list can have 200,000 rows, so the numbers and the position are combined into one key instead of using
    Sort-Object.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.List[object]] $Rows,
        # From 0 to 99.
        [Parameter(Mandatory)][scriptblock] $Rank,
        # Whole number from 0 to 9,999,999,999.
        [scriptblock] $Weight
    )

    $Keys = [long[]]::new($Rows.Count)
    for ($Index = 0; $Index -lt $Keys.Length; $Index++) {
        $Second = [long] 0
        if ($Weight) { $Second = [Math]::Min([Math]::Max([long] (& $Weight $Rows[$Index]), [long] 0), [long] 9999999999) }
        $Keys[$Index] = [long] (& $Rank $Rows[$Index]) * 10000000000000000 + $Second * 1000000 + $Index
    }
    [Array]::Sort($Keys)
    $Sorted = [object[]]::new($Keys.Length)
    for ($Index = 0; $Index -lt $Keys.Length; $Index++) { $Sorted[$Index] = $Rows[[int] ($Keys[$Index] % 1000000)] }
    , $Sorted
}
