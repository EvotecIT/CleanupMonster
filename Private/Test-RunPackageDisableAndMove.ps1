function Test-RunPackageDisableAndMove {
    param([PSObject] $Record, [DateTime] $Started, [bool] $DisableAndMove)
    # A move that never started leaves no trace on the record, so this run goes by its own setting. Stored records have
    # only their properties.
    if ([string] $Record.Action -ne 'Disable') { return $false }
    if ($Record.ActionDate -is [DateTime] -and $Record.ActionDate -ge $Started) { return $DisableAndMove }
    $null -ne $Record.PSObject.Properties['MoveActionResult']
}
