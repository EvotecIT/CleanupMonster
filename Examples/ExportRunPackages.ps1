<#
.SYNOPSIS
Saves the data of report-only cleanup runs for TestimoX Service.

.DESCRIPTION
Every cleanup command writes its own run package to the same folder. Nothing is changed in Active Directory, Entra ID or
Intune, and the data stores are only read, so the first import already has the pending objects and the earlier runs.

Use the same rules and data stores as in your scheduled cleanup. In the scheduled cleanup itself, add only RunPackagePath.
#>

Import-Module .\CleanupMonster.psd1 -Force

$RunPackagePath = 'C:\RunPackages'

$invokeADComputersCleanupSplat = @{
    Disable                       = $true
    DisableLastLogonDateMoreThan  = 90
    Delete                        = $true
    DeleteListProcessedMoreThan   = 60
    ReportOnly                    = $true
    DataStorePath                 = "$PSScriptRoot\DeleteComputers_ListProcessed.xml"
    ReportPath                    = "$PSScriptRoot\Reports\Computers.html"
    RunPackagePath                = $RunPackagePath
}
$Computers = Invoke-ADComputersCleanup @invokeADComputersCleanupSplat

# The result says where the package is, or why it could not be written.
$Computers.RunPackage

Invoke-ADServiceAccountsCleanup -Disable -DisableLastLogonDateMoreThan 90 -ReportOnly -RunPackagePath $RunPackagePath -Suppress

Invoke-ADSIDHistoryCleanup -IncludeType 'External' -ReportOnly -DataStorePath "$PSScriptRoot\ProcessedSIDHistory.xml" -RunPackagePath $RunPackagePath -Suppress

Invoke-CloudDevicesCleanup -Disable -DisableLastSeenEntraMoreThan 180 -ReportOnly -DataStorePath "$PSScriptRoot\ProcessedCloudDevices.xml" -RunPackagePath $RunPackagePath -Suppress
