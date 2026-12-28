function Get-SIDHistoryObjectGuid {
    <#
    .SYNOPSIS
    Reads the object GUIDs of objects with SID history for the run package.

    .DESCRIPTION
    The inventory has no object GUID. This has to run before the cleanup, because an object without its last SID history
    entry can't be found with this filter anymore. It never throws, so it can't stop the cleanup.
    Guids has the distinguished name as key.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][Array] $Objects,
        [Parameter(Mandatory)][System.Collections.IDictionary] $ForestInformation
    )

    $Guids = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $Problems = foreach ($Domain in @($Objects | Where-Object { $null -ne $_ } | ForEach-Object { $_.Domain } | Select-Object -Unique)) {
        try {
            $Server = $ForestInformation['QueryServers'][$Domain].HostName[0]
            foreach ($Entry in Get-ADObject -LDAPFilter '(sidHistory=*)' -Server $Server -ErrorAction Stop) {
                if ($Entry.ObjectGUID) { $Guids[[string] $Entry.DistinguishedName] = ([guid] $Entry.ObjectGUID).ToString('D') }
            }
        } catch {
            "The object GUIDs of domain $Domain could not be read. $($_.Exception.Message)"
        }
    }
    @{ Guids = $Guids; Errors = @($Problems) }
}
