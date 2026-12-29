function Get-RunPackageSidDomain {
    param([string] $Sid, [System.Collections.IDictionary] $Output)
    $DomainSid = $Sid -replace '-\d+$'
    $Known = if ($Output['DomainSIDs'] -and $DomainSid) { $Output['DomainSIDs'][$DomainSid] }
    if ($Known) { $Known.Domain } else { $DomainSid }
}
