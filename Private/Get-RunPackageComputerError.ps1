function Get-RunPackageComputerError {
    param([PSObject] $Record, [string] $Outcome)
    if (-not [string]::IsNullOrWhiteSpace([string] $Record.ActionComment)) {
        ([string] $Record.ActionComment).Trim()
    } elseif ($Outcome -eq 'Skipped' -and $Record.ProtectedFromAccidentalDeletion) {
        'It is protected from accidental deletion, so nothing was done.'
    } elseif ($Outcome -eq 'Partially completed' -and [string] $Record.DisableActionResult -eq 'True') {
        'It was disabled but not moved.'
    }
}
