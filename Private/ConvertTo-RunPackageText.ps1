function ConvertTo-RunPackageText {
    <#
    .SYNOPSIS
    Prepares a text from the directory for a run package.

    .DESCRIPTION
    Joins several values with '; ', hides bare 32-character hexadecimal values and shortens the text to the length a run
    package accepts. Descriptions and service principal names are free text, and one GUID written without hyphens would
    otherwise make the importer refuse the whole package, because it looks like a password hash.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][object] $Value,
        [ValidateRange(10, 4000)][int] $MaximumLength = 4000
    )

    if ($null -eq $Value) { return }
    $Text = if ($Value -isnot [string] -and $Value -is [System.Collections.IEnumerable]) {
        @(foreach ($Item in $Value) { if (-not [string]::IsNullOrWhiteSpace([string] $Item)) { [string] $Item } }) -join '; '
    } else {
        [string] $Value
    }
    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    $Text = [regex]::Replace($Text, '(?<![0-9A-Fa-f])[0-9A-Fa-f]{32}(?![0-9A-Fa-f])', '(hidden 32-character value)')
    if ($Text.Length -gt $MaximumLength) {
        $Text = $Text.Substring(0, $MaximumLength - 4) + ' ...'
    }
    $Text
}
