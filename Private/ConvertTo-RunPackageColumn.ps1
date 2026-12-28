function ConvertTo-RunPackageColumn {
    <#
    .SYNOPSIS
    Turns a compact list, key = 'Type|Label', into the columns of a run package dataset.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Definition
    )

    foreach ($Key in $Definition.Keys) {
        $Type, $Label = $Definition[$Key] -split '\|', 2
        @{ Key = $Key; Label = $Label; Type = $Type }
    }
}
