function Get-RunPackageStyle {
    <#
    .SYNOPSIS
    Returns what the run packages of all cleanup commands share: how results and decisions read, and the order of results.
    #>
    [CmdletBinding()]
    param()

    $ResultRank = @{
        'Failed' = 0; 'WhatIf error' = 1; 'Partially completed' = 2; 'Incomplete action' = 2; 'Incomplete WhatIf' = 2; 'Completed with issue' = 3; 'Unknown result' = 4; 'Skipped' = 5
    }
    @{
        ResultTones    = [ordered] @{
            'Failed'                = 'Danger'
            'WhatIf error'          = 'Danger'
            'Partially completed'   = 'Warning'
            'Incomplete action'     = 'Warning'
            'Incomplete WhatIf'     = 'Warning'
            'Completed with issue'  = 'Warning'
            'Unknown result'        = 'Warning'
            'Skipped'               = 'Warning'
            'WhatIf preview'        = 'Info'
            'Completed'             = 'Success'
        }
        # Failed first, then what was not finished, then the rest.
        GetResultRank  = { param($Row) if ($ResultRank.ContainsKey([string] $Row.result)) { $ResultRank[[string] $Row.result] } else { 6 } }.GetNewClosure()
        # Seconds until 2100. A row without a date comes last.
        GetNewestFirst = { param($Row) if ($Row.actionAt -is [DateTime]) { ([DateTime]::new(2100, 1, 1) - $Row.actionAt).TotalSeconds } else { 9999999999 } }
    }
}
