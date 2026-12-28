function Get-RunPackagePage {
    <#
    .SYNOPSIS
    Returns the provider ID and title of a cleanup command's run package, and how its page is presented.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('Computers', 'ServiceAccounts', 'SIDHistory', 'CloudDevices')][string] $Name
    )

    $ProviderId, $Title, $PageTitle, $Summary, $Icon = switch ($Name) {
        'Computers' { 'cleanupmonster-computers', 'Active Directory computer cleanup', 'Stale AD computers', 'Computer accounts nobody uses, what the cleanup did or would do, and why.', 'computer' }
        'ServiceAccounts' { 'cleanupmonster-service-accounts', 'Service account cleanup', 'Stale service accounts', 'Managed service accounts nobody uses, what the cleanup did or would do, and why.', 'key' }
        'SIDHistory' { 'cleanupmonster-sid-history', 'SID history cleanup', 'SID history', 'Objects that still carry SIDs from other domains, and which entries were removed.', 'shield' }
        'CloudDevices' { 'cleanupmonster-cloud-devices', 'Cloud device cleanup', 'Stale cloud devices', 'Entra ID and Intune devices nobody uses, what the cleanup did or would do, and why.', 'cleanup' }
    }
    @{
        ProviderId = $ProviderId
        Title      = $Title
        Page       = @{ Title = $PageTitle; Summary = $Summary; Icon = $Icon; Group = 'Directory hygiene' }
    }
}
