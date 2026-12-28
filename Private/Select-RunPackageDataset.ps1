function Select-RunPackageDataset {
    <#
    .SYNOPSIS
    Puts tables without rows last, because the first table is the one that opens.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Array] $Dataset
    )

    foreach ($Table in $Dataset) { if (@($Table.Rows).Count) { $Table } }
    foreach ($Table in $Dataset) { if (-not @($Table.Rows).Count) { $Table } }
}
