function ConvertTo-RunPackageColumn {
    <#
    .SYNOPSIS
    Turns a compact list, key = 'Type|Label', into the columns of a run package dataset.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Definition,
        # How the values of a column read: key = @{ value = 'Success', 'Warning', 'Danger' or 'Info' }
        [System.Collections.IDictionary] $Tones = @{}
    )

    foreach ($Key in $Definition.Keys) {
        $Type, $Label = $Definition[$Key] -split '\|', 2
        $Column = @{ Key = $Key; Label = $Label; Type = $Type }
        if ($Tones.Contains($Key)) { $Column['Tones'] = $Tones[$Key] }
        $Column
    }
}
