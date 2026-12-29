function Get-RunPackageComputerOutcome {
    param([PSObject] $Record, [DateTime] $Started, [bool] $DisableAndMove)
    # Records saved by older versions have only the status and the error, not whether each step was attempted.
    if ($null -eq $Record.PSObject.Properties['ActionAttempted'] -and $null -eq $Record.PSObject.Properties['DisableActionResult']) {
        switch ([string] $Record.ActionStatus) {
            'True' { return 'Completed' }
            'WhatIf' { return 'WhatIf preview' }
            'False' { if (-not [string]::IsNullOrWhiteSpace([string] $Record.ActionComment)) { return 'Failed' } }
            default { return 'Unknown result' }
        }
    }
    (Get-ADComputerReportOutcome -Computer $Record -DisableAndMove:(Test-RunPackageDisableAndMove -Record $Record -Started $Started -DisableAndMove $DisableAndMove)).Label
}
