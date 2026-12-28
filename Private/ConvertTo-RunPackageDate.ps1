function ConvertTo-RunPackageDate {
    <#
    .SYNOPSIS
    Returns a date from Entra ID, Intune or Jamf as a date value, or nothing when there is no usable date.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][object] $Value
    )

    $Date = if ($Value -is [DateTime]) {
        $Value
    } elseif ($Value -is [DateTimeOffset]) {
        $Value.UtcDateTime
    } elseif ($Value -is [string]) {
        $Parsed = [DateTimeOffset]::MinValue
        # Text dates of these services are ISO 8601. Without an offset they are in UTC.
        if ([DateTimeOffset]::TryParse($Value, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref] $Parsed)) { $Parsed.UtcDateTime }
    }
    # These services write the first day of the calendar when they have no date.
    if ($Date -and $Date.Year -gt 1601) { $Date }
}
