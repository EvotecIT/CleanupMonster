function Get-FailedRunPackage {
    <#
    .SYNOPSIS
    Describes a run that stopped before it had a result, so it is not mistaken for a run that found nothing.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $Page,
        [Parameter(Mandatory)][string] $RunMode,
        [Parameter(Mandatory)][string] $Reason,
        [ValidateSet('Failed', 'Rejected')][string] $State = 'Failed',
        [AllowNull()][string[]] $Scope
    )

    $Description = Get-RunPackagePage -Name $Page
    $Reason = ConvertTo-RunPackageText -Value $Reason
    @{
        ProviderId  = $Description.ProviderId
        Title       = $Description.Title
        Page        = $Description.Page
        State       = $State
        StateReason = $Reason
        RunMode     = $RunMode
        Scope       = $Scope
        Verdict     = 'The run stopped before it had a result.'
    }
}
