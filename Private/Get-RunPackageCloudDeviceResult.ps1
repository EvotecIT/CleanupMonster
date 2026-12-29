function Get-RunPackageCloudDeviceResult {
    param([PSObject] $Record)
    switch ([string] $Record.ActionStatus) {
        'True' { 'Completed' }
        'False' { 'Failed' }
        'WhatIf' { 'WhatIf preview' }
        'Skipped' { 'Skipped' }
        default { 'Unknown result' }
    }
}
