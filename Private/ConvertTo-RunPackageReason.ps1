function ConvertTo-RunPackageReason {
    <#
    .SYNOPSIS
    Turns a selection reason, such as 'LastLogonDays=549 (LastLogonDateMoreThan=90)', into sentences.

    .DESCRIPTION
    The reports, the log and the data store keep the short form. It is converted here, so stored actions of earlier runs
    read the same way. Parts that are not known are kept as they are. How long something was inactive comes first.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][AllowEmptyString()][string] $Value
    )

    if ([string]::IsNullOrWhiteSpace($Value)) { return }
    $Whole = @{
        'Matched configured AD cleanup rules'                      = 'It matches the cleanup rules.'
        'Selected by account scope; no age criterion configured'   = 'It is in scope, and no age rule is set.'
    }
    if ($Whole.ContainsKey($Value)) { return $Whole[$Value] }

    # What was measured, and how it reads when it is not known.
    $Ages = @{
        LastLogonDays              = 'Last logon was {0} days ago', 'The last logon is not known'
        PasswordLastChangedDays    = 'The password was set {0} days ago', 'The date of the last password change is not known'
        CreatedDays                = 'Created {0} days ago', 'The creation date is not known'
        WhenCreatedDays            = 'Created {0} days ago', 'The creation date is not known'
        AzureLastSeenDays          = 'Last seen in Entra ID {0} days ago', 'The last activity in Entra ID is not known'
        AzureLastSyncDays          = 'Last synchronized to Entra ID {0} days ago', 'The last synchronization to Entra ID is not known'
        EntraLastSeenDays          = 'Last seen in Entra ID {0} days ago', 'The last activity in Entra ID is not known'
        IntuneLastSeenDays         = 'Last seen in Intune {0} days ago', 'The last activity in Intune is not known'
        JamfLastContactTimeDays    = 'Last contact with Jamf was {0} days ago', 'The last contact with Jamf is not known'
        RegisteredDays             = 'Registered {0} days ago', 'The registration date is not known'
        AutopilotLastContactedDays = 'Last contact with Autopilot was {0} days ago', 'The last contact with Autopilot is not known'
        PendingDays                = 'On the pending list for {0} days', 'The time on the pending list is not known'
    }
    $Dates = @{ LastLogonDate = 'Last logon was', 'The last logon is not known'; PasswordLastSet = 'The password was set', 'The date of the last password change is not known' }
    $Phrases = @{
        'gMSA password retrieval principals=0 (required)' = 'No principal can retrieve its password.'
        'RecordState=Matched'                             = 'Found in Entra ID and Intune.'
        'RecordState=EntraOnly'                           = 'Found only in Entra ID.'
        'RecordState=IntuneOnly'                          = 'Found only in Intune.'
        'IntuneLinkState=Healthy'                         = 'The link between Entra ID and Intune is healthy.'
        'IntuneLinkState=Broken'                          = 'The link between Entra ID and Intune is broken.'
        'IncludeEntraOnly=True'                           = 'The rules include devices found only in Entra ID.'
        'IncludeIntuneOnly=True'                          = 'The rules include devices found only in Intune.'
        'no device record is deleted by this stage'       = 'No device record is deleted by this step.'
    }
    $GetWords = { param([string] $Name) ($Name -creplace '(?<=[a-z])(?=[A-Z])', ' ').ToLowerInvariant() -replace '\bintune\b', 'Intune' -replace '\bentra\b', 'Entra' -replace '\bautopilot\b', 'Autopilot' }

    $First = [System.Collections.Generic.List[string]]::new()
    $Then = [System.Collections.Generic.List[string]]::new()
    foreach ($Part in $Value -split ';\s+') {
        $Part = $Part.Trim()
        if (-not $Part) { continue }
        $List = $Then
        $Sentence = if ($Phrases.ContainsKey($Part)) {
            $Phrases[$Part]
        } elseif ($Part -match '\A(\w+Days)=(-?\d+) (?:\(\w+=(\d+)\)|>=? (\d+)(?: \(.*\))?)\z' -and $Ages.ContainsKey($Matches[1])) {
            $List = $First
            $Limit = if ($Matches[3]) { $Matches[3] } else { $Matches[4] }
            "$($Ages[$Matches[1]][0] -f $Matches[2]); the limit is $Limit."
        } elseif ($Part -match '\A(\w+Days)=unknown\b' -and $Ages.ContainsKey($Matches[1])) {
            $List = $First
            "$($Ages[$Matches[1]][1]), and the rules allow that."
        } elseif ($Part -match '\A(LastLogonDate|PasswordLastSet)=(\d{4}-\d\d-\d\d|Unknown allowed) \(\w+=(.+)\)\z') {
            $List = $First
            $Text = $Dates[$Matches[1]]
            if ($Matches[2] -eq 'Unknown allowed') {
                "$($Text[1]), and the rules allow that."
            } else {
                $Found = $Matches[2]
                $Limit = $Matches[3]
                $Cutoff = [DateTime]::MinValue
                if ([DateTime]::TryParse($Limit, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref] $Cutoff)) { $Limit = $Cutoff.ToString('yyyy-MM-dd') }
                "$($Text[0]) on $Found; the limit is $Limit."
            }
        } elseif ($Part -match '\AEnabled=(True|False) \(') {
            if ($Matches[1] -eq 'True') { 'It is enabled.' } else { 'It is disabled.' }
        } elseif ($Part -match '\AServicePrincipalNameCount=(\d+) \(') {
            if ($Matches[1] -eq '0') { 'It has no service principal names.' } else { "It has $($Matches[1]) service principal names." }
        } elseif ($Part -match '\AOperatingSystem=(.*) \(IncludeSystems=.*\)\z') {
            "The operating system $($Matches[1]) is on the include list."
        } elseif ($Part -match '\AServicePrincipalName=(.*) \(IncludeServicePrincipalName=(.*)\)\z') {
            "The service principal name $($Matches[1]) matches $($Matches[2])."
        } elseif ($Part -match '\APreviousAction=(.+)\z') {
            "The previous action was $(& $GetWords $Matches[1])."
        } elseif ($Part -match '\A(Include|Exclude)([A-Z]\w+)=(.+)\z') {
            "The rules $($Matches[1].ToLowerInvariant()) the $(& $GetWords $Matches[2]) $($Matches[3] -replace ',(?=\S)', ', ')."
        } elseif ($Part -match '\A(?:Required)?([A-Z]\w+State)=(.+)\z') {
            "The rules require the $(& $GetWords $Matches[1]) $($Matches[2])."
        } elseif ($Part -match '[.!?]\z') {
            $Part
        } else {
            "$Part."
        }
        if (-not $First.Contains($Sentence) -and -not $Then.Contains($Sentence)) { $List.Add($Sentence) }
    }
    @($First) + @($Then) -join ' '
}
