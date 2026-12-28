function Invoke-CloudDevicesCleanup {
    <#
    .SYNOPSIS
    Cleans up stale Microsoft Entra registered cloud devices.

    .DESCRIPTION
    Handles staged cleanup for Microsoft Entra and Intune cloud device records.
    The default operating-system scope is iOS and Android because these are the
    intended mobile-device cleanup targets, but the scope can be changed with
    IncludeOperatingSystem and ExcludeOperatingSystem.

    The workflow supports three explicit stages:
    - Retire: retires stale Intune managed devices.
    - Disable: disables stale Microsoft Entra devices after matching criteria or pending-list age.
    - Delete: removes stale Microsoft Entra devices and, by default, eligible Intune records.
    - RemoveAutopilotIdentity: removes stale Windows Autopilot identities without deleting Entra or Intune records.

    The cmdlet keeps a datastore with PendingActions and History so staged actions
    can be reviewed over multiple runs. ReportOnly shows candidates without writing
    updated cleanup state. WhatIf and action-specific WhatIf modes save attempted
    previews in History, but do not add them to PendingActions.

    Same-name Windows Autopilot and hybrid/cloud-join duplicate groups are preserved
    from destructive cloud actions by default. This protects the by-design duplicate
    Entra objects created during Windows Autopilot Microsoft Entra hybrid deployments.
    Use PreserveDuplicateDeviceNames:$false only after reviewing the duplicate group.

    Blank activity timestamps are intentionally excluded from destructive actions by default.
    This follows Microsoft guidance for stale-device cleanup where activity timestamps can be empty
    even for active devices.
    Hybrid Azure AD joined, Azure AD joined, synchronized, non-registered, and unknown registration
    records are excluded by default. Use IncludeJoinType to opt in to supported joined-device cleanup paths,
    and use Invoke-ADComputersCleanup for hybrid Active Directory device lifecycle cleanup.

    .PARAMETER Retire
    Enables the Intune retire stage.

    .PARAMETER RetireLastSeenIntuneMoreThan
    Retire devices only when the Intune LastSeenDays value is greater than this number.
    Defaults to 120 days. Devices with blank Intune activity are not selected by this criterion.

    .PARAMETER RetireLastSeenEntraMoreThan
    Retire devices only when the Entra LastSeenDays value is greater than this number.
    Devices with blank Entra activity are not selected by this criterion.

    .PARAMETER RetireRegisteredMoreThan
    Retire devices only when the device registration/enrollment age is greater than this number of days.

    .PARAMETER RetireIncludeIntuneOnly
    Allows retire-stage processing of Intune-only orphan records.
    By default, orphan Intune records are discovered and reported but not actioned.

    .PARAMETER RetireLimit
    Maximum number of devices to retire in one run. 0 means unlimited. Default is 10.

    .PARAMETER Disable
    Enables the Microsoft Entra disable stage.

    .PARAMETER DisableLastSeenEntraMoreThan
    Disable devices only when the Entra LastSeenDays value is greater than this number.
    Entra-backed devices must have Enabled equal to $true; unknown enabled state is treated as unsafe.

    .PARAMETER DisableLastSeenIntuneMoreThan
    Disable devices only when the Intune LastSeenDays value is greater than this number.
    Devices with blank Intune activity are not selected by this criterion.

    .PARAMETER DisableRegisteredMoreThan
    Disable devices only when the device registration/enrollment age is greater than this number of days.

    .PARAMETER DisableListProcessedMoreThan
    Disable devices only after they were previously actioned and remained pending longer than this number of days.
    Defaults to 30 days.

    .PARAMETER DisableIncludeEntraOnly
    Allows disable-stage processing of Entra-only records.
    By default, Entra-only records are discovered and reported but not actioned.

    .PARAMETER DisableLimit
    Maximum number of devices to disable in one run. 0 means unlimited. Default is 10.

    .PARAMETER Delete
    Enables the final delete stage.

    .PARAMETER StageDisabledForDelete
    Adds already-disabled delete candidates to PendingActions without deleting them.
    Use this for daily automation where pre-disabled stale devices should wait the
    same DeleteListProcessedMoreThan grace period as devices disabled by CleanupMonster.

    .PARAMETER StageDisabledForDeleteLimit
    Maximum number of already-disabled devices to stage for later delete in one run.
    0 means unlimited. Default is 10.

    .PARAMETER DeleteLastSeenEntraMoreThan
    Delete devices only when the Entra LastSeenDays value is greater than this number.
    Entra-backed devices must have Enabled equal to $false; unknown enabled state is treated as unsafe.

    .PARAMETER DeleteLastSeenIntuneMoreThan
    Delete devices only when the Intune LastSeenDays value is greater than this number.
    Devices with blank Intune activity are not selected by this criterion.

    .PARAMETER DeleteRegisteredMoreThan
    Delete devices only when the device registration/enrollment age is greater than this number of days.

    .PARAMETER DeleteListProcessedMoreThan
    Delete devices only after they were previously actioned and remained pending longer than this number of days.
    Defaults to 30 days.

    .PARAMETER DeleteIncludeEntraOnly
    Allows delete-stage processing of Entra-only orphan records.

    .PARAMETER DeleteIncludeIntuneOnly
    Allows delete-stage processing of Intune-only orphan records.

    .PARAMETER DeleteLimit
    Maximum number of devices to delete in one run. 0 means unlimited. Default is 10.

    .PARAMETER DeleteRemoveIntuneRecord
    Controls whether delete-stage processing also removes eligible Intune managed-device records.
    Defaults to $true.

    .PARAMETER DeleteAutopilotIdentity
    Removes Windows Autopilot device identities before deleting Intune or Entra records.
    When enabled, Autopilot inventory must load successfully. If an onboarded device cannot
    have its Autopilot identity removed, the Intune and Entra record delete sub-actions are skipped.

    .PARAMETER RemoveAutopilotIdentity
    Removes selected Windows Autopilot device identities without deleting matching Intune or Entra records.
    Defaults to requiring a missing associated Intune managed-device id and a last-contact age greater than 90 days.

    .PARAMETER RemoveAutopilotIdentityLastContactMoreThan
    Removes Autopilot identities only when the Autopilot LastContacted age is greater than this number of days.
    Defaults to 90 days. Blank Autopilot last-contact values are excluded unless IncludeUnknownActivity is set.

    .PARAMETER RemoveAutopilotIdentityIntuneAssociationState
    Filters Autopilot identity removal by the Autopilot associated Intune managed-device id.
    Defaults to Missing.

    .PARAMETER RemoveAutopilotIdentityEntraAssociationState
    Filters Autopilot identity removal by the Autopilot associated Microsoft Entra device value.
    EqualsSerialNumber and NotEqualsSerialNumber compare the Autopilot resource/display name with the Autopilot serial number.

    .PARAMETER RemoveAutopilotIdentityLimit
    Maximum number of Autopilot identities to remove in one run. 0 means unlimited. Default is 10.

    .PARAMETER IncludeOperatingSystem
    Operating-system patterns to include when building cloud-device inventory.
    Defaults to iOS and Android patterns. Wildcards are supported.

    .PARAMETER IncludeJoinType
    Microsoft Entra join-type values to include when building cloud-device inventory.
    Defaults to AzureAD registered. Add AzureAD joined explicitly for Windows cloud-joined cleanup.

    .PARAMETER ExcludeOperatingSystem
    Operating-system patterns to exclude when building cloud-device inventory.
    Wildcards are supported.

    .PARAMETER IncludeOperatingSystemVersion
    Operating-system version patterns to include when building cloud-device inventory.

    .PARAMETER ExcludeOperatingSystemVersion
    Operating-system version patterns to exclude when building cloud-device inventory.

    .PARAMETER IncludeUnknownOperatingSystem
    Allows records with blank operating-system values to remain in inventory.

    .PARAMETER IncludeUnknownOperatingSystemVersion
    Allows records with blank operating-system-version values when version filters are set.

    .PARAMETER IncludeUnknownActivity
    Allows blank Entra and Intune activity timestamps to satisfy configured LastSeen*MoreThan filters.
    By default, unknown activity is treated as unsafe and excluded from destructive action selection.

    .PARAMETER ProtectRecentIntuneActivity
    For disable and delete stages with an Entra last-seen threshold, also require any matching
    Intune record to have a known last sync older than that stage's threshold. Entra-only
    records remain eligible using the Entra threshold.

    .PARAMETER IntuneLinkState
    Filters action candidates by the relationship between Microsoft Entra MDM metadata and Intune managed-device inventory.
    Broken means the Entra device claims Intune/MDM management but no matching Intune managed-device record exists.

    .PARAMETER AutopilotState
    Filters action candidates by Windows Autopilot inventory state: Any, Onboarded, or NotOnboarded.
    NotOnboarded only matches when Autopilot inventory was loaded successfully.

    .PARAMETER OwnerState
    Filters action candidates by owner presence: Any, WithOwner, or WithoutOwner.

    .PARAMETER ManagementState
    Filters action candidates by management state: Any, Managed, Unmanaged, Mdm, or NotMdm.

    .PARAMETER ComplianceState
    Filters action candidates by compliance state: Any, Compliant, NonCompliant, or Unknown.

    .PARAMETER EnabledState
    Filters action candidates by Microsoft Entra enabled state: Any, Enabled, Disabled, or Unknown.

    .PARAMETER IncludeManagementAgent
    Management-agent patterns to include for action candidates. Wildcards are supported.

    .PARAMETER ExcludeManagementAgent
    Management-agent patterns to exclude for action candidates. Wildcards are supported.

    .PARAMETER IncludeEnrollmentType
    Enrollment-type patterns to include for action candidates. Wildcards are supported.

    .PARAMETER ExcludeEnrollmentType
    Enrollment-type patterns to exclude for action candidates. Wildcards are supported.

    .PARAMETER IncludeDeviceRegistrationState
    Intune device-registration-state patterns to include for action candidates. Wildcards are supported.

    .PARAMETER ExcludeDeviceRegistrationState
    Intune device-registration-state patterns to exclude for action candidates. Wildcards are supported.

    .PARAMETER IncludeAutopilotGroupTag
    Autopilot group-tag patterns to include for action candidates. Wildcards are supported.

    .PARAMETER ExcludeAutopilotGroupTag
    Autopilot group-tag patterns to exclude for action candidates. Wildcards are supported.

    .PARAMETER Exclusions
    Device names, Entra object IDs, Intune managed-device IDs, or other supported identifiers to exclude from cleanup.

    .PARAMETER PreserveDuplicateDeviceNames
    Preserves same-name Windows Autopilot and hybrid/cloud-join duplicate groups from retire, disable, delete, and standalone Autopilot identity removal.
    Defaults to $true.

    .PARAMETER IncludeCompanyOwned
    Includes company-owned devices in candidate selection. By default company-owned devices are excluded from actions.

    .PARAMETER DataStorePath
    Path to the XML datastore that tracks PendingActions and History.
    Defaults to ProcessedCloudDevices.xml next to this function.

    .PARAMETER ReportOnly
    Generates inventory and reports without executing retire, disable, or delete actions and without writing updated cleanup state.
    Existing pending actions are still read so staged candidates can be reported accurately.

    .PARAMETER WhatIfRetire
    Previews retire actions only. Attempted previews are saved in History, not PendingActions.

    .PARAMETER WhatIfDisable
    Previews disable actions only. Attempted previews are saved in History, not PendingActions.

    .PARAMETER WhatIfStageDelete
    Previews staging already-disabled delete candidates. Attempted previews are saved in History, not PendingActions.

    .PARAMETER WhatIfDelete
    Previews delete actions only. Attempted previews are saved in History, not PendingActions.

    .PARAMETER WhatIfRemoveAutopilotIdentity
    Previews standalone Autopilot identity removal only. Attempted previews are saved in History, not PendingActions.

    .PARAMETER LogPath
    Path to a log file. Summary lines show the configured inventory scope, OS and correlation counts, Entra activity age bands, and the mix of selected candidates for each enabled action.
    Action entries include only attempted device IDs and outcomes, plus a per-stage count of candidates left without an action result.
    When omitted, file logging is not enabled.

    .PARAMETER LogMaximum
    Maximum number of rotated log files to keep. Default is 5.

    .PARAMETER LogShowTime
    Includes timestamps in log output.

    .PARAMETER LogTimeFormat
    Date/time format used when LogShowTime is enabled.

    .PARAMETER Suppress
    Suppresses returning the export object to the pipeline.

    .PARAMETER ShowHTML
    Opens the generated HTML report after the run.

    .PARAMETER Online
    Uses CDN-hosted CSS and JavaScript assets for the HTML report, reducing report file size.

    .PARAMETER ReportPath
    Path where the standalone HTML report is written. Includes all scoped inventory rows
    with focused decision fields; full normalized action snapshots remain in DataStorePath.
    Defaults to ProcessedCloudDevices.html next to this function.

    .PARAMETER SafetyEntraLimit
    Stops processing if the Entra inventory count is below this value.
    Use this as a guard against partial Graph inventory responses.

    .PARAMETER SafetyIntuneLimit
    Stops processing if the Intune inventory count is below this value.
    Use this as a guard against partial Graph inventory responses.

    .PARAMETER RunPackagePath
    Folder for run packages. When set, the data behind the report is written there as a run package, which TestimoX Service
    can import. It is also written for report-only and WhatIf runs, and includes
    the pending actions and the history from DataStorePath.
    All cleanup commands can use the same folder. A failed export is reported and never changes the cleanup.
    By default no package is written.

    .EXAMPLE
    Invoke-CloudDevicesCleanup -Disable -DisableLastSeenEntraMoreThan 180 -ReportOnly -RunPackagePath 'C:\RunPackages' -Suppress

    Changes nothing, and saves the data of the run for TestimoX Service.

    .EXAMPLE
    Invoke-CloudDevicesCleanup -Retire -ReportOnly -ShowHTML

    Builds a report of Intune retire candidates using the default stale threshold without changing devices or cleanup state.

    .EXAMPLE
    Invoke-CloudDevicesCleanup -Retire -Disable -Delete -RetireLastSeenIntuneMoreThan 120 -DisableListProcessedMoreThan 30 -DeleteListProcessedMoreThan 30

    Runs the full staged workflow: retire stale Intune devices, disable pending devices after 30 days, and delete pending devices after 30 days.

    .EXAMPLE
    Invoke-CloudDevicesCleanup -Retire -Disable -Delete -WhatIf -SafetyEntraLimit 1000 -SafetyIntuneLimit 1000 -ReportPath C:\Reports\CloudDevices.html -ShowHTML

    Previews all enabled stages, requires minimum inventory counts, writes an HTML report, and opens it for review.

    .EXAMPLE
    Invoke-CloudDevicesCleanup -Delete -DeleteIncludeIntuneOnly -DeleteRemoveIntuneRecord $true -DeleteLastSeenIntuneMoreThan 180 -WhatIfDelete

    Previews cleanup of stale Intune-only orphan records without deleting anything or updating the pending-action datastore.

    .EXAMPLE
    Invoke-CloudDevicesCleanup -RemoveAutopilotIdentity -IncludeJoinType 'AzureAD joined','AzureAD registered' -IncludeOperatingSystem '*' -IncludeUnknownOperatingSystem -RemoveAutopilotIdentityIntuneAssociationState Missing -RemoveAutopilotIdentityLastContactMoreThan 90 -WhatIfRemoveAutopilotIdentity -ShowHTML

    Previews removing stale Windows Autopilot identities whose associated Intune managed-device id is missing.

    .EXAMPLE
    Invoke-CloudDevicesCleanup -Disable -DisableIncludeEntraOnly -DisableListProcessedMoreThan $null -IntuneLinkState Broken -DisableLastSeenEntraMoreThan 90 -IncludeJoinType 'AzureAD joined','AzureAD registered' -IncludeOperatingSystem '*' -IncludeUnknownOperatingSystem -WhatIfDisable -ShowHTML

    Previews disabling Entra devices older than 90 days that claim Intune/MDM management but have no matching Intune managed-device record.

    .EXAMPLE
    $cloudCleanup = Invoke-CloudDevicesCleanup -Disable -DisableLastSeenEntraMoreThan 180 -IncludeOperatingSystem 'Android*' -ExcludeOperatingSystem '*Dedicated*' -Confirm
    $cloudCleanup.CurrentRun | Format-Table Name, Action, ActionStatus, ActionDate

    Disables matching Android Entra-backed devices after confirmation and reviews the current run.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [switch] $Retire,
        [nullable[int]] $RetireLastSeenIntuneMoreThan = 120,
        [nullable[int]] $RetireLastSeenEntraMoreThan,
        [nullable[int]] $RetireRegisteredMoreThan,
        [switch] $RetireIncludeIntuneOnly,
        [int] $RetireLimit = 10,

        [switch] $Disable,
        [nullable[int]] $DisableLastSeenEntraMoreThan,
        [nullable[int]] $DisableLastSeenIntuneMoreThan,
        [nullable[int]] $DisableRegisteredMoreThan,
        [nullable[int]] $DisableListProcessedMoreThan = 30,
        [switch] $DisableIncludeEntraOnly,
        [int] $DisableLimit = 10,

        [switch] $StageDisabledForDelete,
        [int] $StageDisabledForDeleteLimit = 10,

        [switch] $Delete,
        [nullable[int]] $DeleteLastSeenEntraMoreThan,
        [nullable[int]] $DeleteLastSeenIntuneMoreThan,
        [nullable[int]] $DeleteRegisteredMoreThan,
        [nullable[int]] $DeleteListProcessedMoreThan = 30,
        [switch] $DeleteIncludeEntraOnly,
        [switch] $DeleteIncludeIntuneOnly,
        [int] $DeleteLimit = 10,
        [bool] $DeleteRemoveIntuneRecord = $true,
        [switch] $DeleteAutopilotIdentity,

        [switch] $RemoveAutopilotIdentity,
        [nullable[int]] $RemoveAutopilotIdentityLastContactMoreThan = 90,
        [ValidateSet('Any', 'Missing', 'Present')]
        [string] $RemoveAutopilotIdentityIntuneAssociationState = 'Missing',
        [ValidateSet('Any', 'Missing', 'Present', 'EqualsSerialNumber', 'NotEqualsSerialNumber')]
        [string] $RemoveAutopilotIdentityEntraAssociationState = 'Any',
        [int] $RemoveAutopilotIdentityLimit = 10,

        [ValidateSet('Hybrid AzureAD', 'AzureAD joined', 'AzureAD registered', 'Not available')]
        [string[]] $IncludeJoinType = @('AzureAD registered'),
        [Array] $IncludeOperatingSystem = @('iOS*', 'Android*'),
        [Array] $ExcludeOperatingSystem = @(),
        [Array] $IncludeOperatingSystemVersion = @(),
        [Array] $ExcludeOperatingSystemVersion = @(),
        [switch] $IncludeUnknownOperatingSystem,
        [switch] $IncludeUnknownOperatingSystemVersion,
        [switch] $IncludeUnknownActivity,
        [switch] $ProtectRecentIntuneActivity,
        [ValidateSet('Any', 'Healthy', 'Broken', 'NotClaimed', 'IntuneOnly')]
        [string] $IntuneLinkState = 'Any',
        [ValidateSet('Any', 'Onboarded', 'NotOnboarded')]
        [string] $AutopilotState = 'Any',
        [ValidateSet('Any', 'WithOwner', 'WithoutOwner')]
        [string] $OwnerState = 'Any',
        [ValidateSet('Any', 'Managed', 'Unmanaged', 'Mdm', 'NotMdm')]
        [string] $ManagementState = 'Any',
        [ValidateSet('Any', 'Compliant', 'NonCompliant', 'Unknown')]
        [string] $ComplianceState = 'Any',
        [ValidateSet('Any', 'Enabled', 'Disabled', 'Unknown')]
        [string] $EnabledState = 'Any',
        [Array] $IncludeManagementAgent = @(),
        [Array] $ExcludeManagementAgent = @(),
        [Array] $IncludeEnrollmentType = @(),
        [Array] $ExcludeEnrollmentType = @(),
        [Array] $IncludeDeviceRegistrationState = @(),
        [Array] $ExcludeDeviceRegistrationState = @(),
        [Array] $IncludeAutopilotGroupTag = @(),
        [Array] $ExcludeAutopilotGroupTag = @(),
        [Array] $Exclusions = @(),
        [bool] $PreserveDuplicateDeviceNames = $true,
        [switch] $IncludeCompanyOwned,

        [string] $DataStorePath,
        [switch] $ReportOnly,
        [switch] $WhatIfRetire,
        [switch] $WhatIfDisable,
        [switch] $WhatIfStageDelete,
        [switch] $WhatIfDelete,
        [switch] $WhatIfRemoveAutopilotIdentity,
        [string] $LogPath,
        [int] $LogMaximum = 5,
        [switch] $LogShowTime,
        [string] $LogTimeFormat,
        [switch] $Suppress,
        [switch] $ShowHTML,
        [switch] $Online,
        [string] $ReportPath,
        [nullable[int]] $SafetyEntraLimit,
        [nullable[int]] $SafetyIntuneLimit,
        [string] $RunPackagePath
    )

    $RunStarted = Get-Date

    if ($WhatIfPreference) {
        if (-not $PSBoundParameters.ContainsKey('WhatIfRetire')) {
            $WhatIfRetire = $true
        }
        if (-not $PSBoundParameters.ContainsKey('WhatIfDisable')) {
            $WhatIfDisable = $true
        }
        if (-not $PSBoundParameters.ContainsKey('WhatIfStageDelete')) {
            $WhatIfStageDelete = $true
        }
        if (-not $PSBoundParameters.ContainsKey('WhatIfDelete')) {
            $WhatIfDelete = $true
        }
        if (-not $PSBoundParameters.ContainsKey('WhatIfRemoveAutopilotIdentity')) {
            $WhatIfRemoveAutopilotIdentity = $true
        }
    }

    Set-LoggingCapabilities -LogPath $LogPath -LogMaximum $LogMaximum -ShowTime:$LogShowTime -TimeFormat $LogTimeFormat -ScriptPath $MyInvocation.ScriptName

    if (-not $DataStorePath) {
        $DataStorePath = Join-Path -Path $MyInvocation.PSScriptRoot -ChildPath 'ProcessedCloudDevices.xml'
    }
    if (-not $ReportPath) {
        $ReportPath = Join-Path -Path $MyInvocation.PSScriptRoot -ChildPath 'ProcessedCloudDevices.html'
    }

    Set-ReportingCapabilities -ReportPath $ReportPath -ReportMaximum 0 -ScriptPath $MyInvocation.ScriptName

    Write-Color -Text '[i] ', 'Started process of cleaning up stale cloud devices' -Color Yellow, White
    Write-Color -Text '[i] ', 'Executed by: ', $Env:USERNAME -Color Yellow, White, Green

    $RunPackageMode = if (-not $ReportOnly -and -not $WhatIfPreference -and (($Retire -and -not $WhatIfRetire) -or ($Disable -and -not $WhatIfDisable) -or ($StageDisabledForDelete -and -not $WhatIfStageDelete) -or ($Delete -and -not $WhatIfDelete) -or ($RemoveAutopilotIdentity -and -not $WhatIfRemoveAutopilotIdentity))) { 'Applied' } else { 'PlanAndReport' }
    $RunPackageSplat = @{
        Path           = $RunPackagePath
        Started        = $RunStarted
        ProductVersion = $MyInvocation.MyCommand.Version
    }
    $RunPackageFailureSplat = @{
        RunMode = $RunPackageMode
        Page    = 'CloudDevices'
    }

    if (-not (Assert-CloudDeviceCleanupSettings)) {
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'The cleanup settings are not valid.' } }
        return
    }

    $processStageDisabledForDelete = $StageDisabledForDelete.IsPresent
    if ($processStageDisabledForDelete -and $null -eq $DeleteLastSeenEntraMoreThan -and $null -eq $DeleteLastSeenIntuneMoreThan -and $null -eq $DeleteRegisteredMoreThan) {
        Write-Color -Text '[e] ', 'StageDisabledForDelete requires at least one stale delete filter: DeleteLastSeenEntraMoreThan, DeleteLastSeenIntuneMoreThan, or DeleteRegisteredMoreThan.' -Color Yellow, Red
        $processStageDisabledForDelete = $false
    }

    if (-not $Retire -and -not $Disable -and -not $processStageDisabledForDelete -and -not $Delete -and -not $RemoveAutopilotIdentity) {
        Write-Color -Text '[i] ', 'No action can be taken. You need to enable Retire, Disable, StageDisabledForDelete, Delete or RemoveAutopilotIdentity.' -Color Yellow, Red
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'No cleanup action was enabled.' } }
        return
    }

    $otherCloudActionsEnabled = $Retire -or $Disable -or $processStageDisabledForDelete -or $Delete
    $autopilotRemovalIncludeOperatingSystem = @($IncludeOperatingSystem)
    if ($RemoveAutopilotIdentity -and -not $PSBoundParameters.ContainsKey('IncludeOperatingSystem')) {
        $autopilotRemovalIncludeOperatingSystem = @($autopilotRemovalIncludeOperatingSystem + 'Windows*') | Select-Object -Unique
    }
    $autopilotRemovalIncludeJoinType = @($IncludeJoinType)
    if ($RemoveAutopilotIdentity -and -not $PSBoundParameters.ContainsKey('IncludeJoinType')) {
        $autopilotRemovalIncludeJoinType = @($autopilotRemovalIncludeJoinType + 'AzureAD joined') | Select-Object -Unique
    }
    $autopilotRemovalUsesWidenedScope = $RemoveAutopilotIdentity -and (-not $PSBoundParameters.ContainsKey('IncludeOperatingSystem') -or -not $PSBoundParameters.ContainsKey('IncludeJoinType'))
    $useSeparateAutopilotRemovalInventory = $otherCloudActionsEnabled -and $autopilotRemovalUsesWidenedScope
    $primaryIncludeOperatingSystem = if ($RemoveAutopilotIdentity -and -not $otherCloudActionsEnabled) { $autopilotRemovalIncludeOperatingSystem } else { $IncludeOperatingSystem }
    $primaryIncludeJoinType = if ($RemoveAutopilotIdentity -and -not $otherCloudActionsEnabled) { $autopilotRemovalIncludeJoinType } else { $IncludeJoinType }

    $confirmActions = $PSBoundParameters.ContainsKey('Confirm') -and [bool] $PSBoundParameters['Confirm']

    $retireOnlyIf = [ordered] @{
        LastSeenIntuneMoreThan = $RetireLastSeenIntuneMoreThan
        LastSeenEntraMoreThan  = $RetireLastSeenEntraMoreThan
        RegisteredMoreThan     = $RetireRegisteredMoreThan
        IncludeUnknownActivity = $IncludeUnknownActivity.IsPresent
        PreserveDuplicateDeviceNames = $PreserveDuplicateDeviceNames
        ExcludeCompanyOwned    = -not $IncludeCompanyOwned
        IntuneLinkState        = $IntuneLinkState
        IncludeIntuneOnly      = $RetireIncludeIntuneOnly.IsPresent
        AutopilotState         = $AutopilotState
        OwnerState             = $OwnerState
        ManagementState        = $ManagementState
        ComplianceState        = $ComplianceState
        EnabledState           = $EnabledState
        IncludeManagementAgent = $IncludeManagementAgent
        ExcludeManagementAgent = $ExcludeManagementAgent
        IncludeEnrollmentType  = $IncludeEnrollmentType
        ExcludeEnrollmentType  = $ExcludeEnrollmentType
        IncludeDeviceRegistrationState = $IncludeDeviceRegistrationState
        ExcludeDeviceRegistrationState = $ExcludeDeviceRegistrationState
        IncludeAutopilotGroupTag = $IncludeAutopilotGroupTag
        ExcludeAutopilotGroupTag = $ExcludeAutopilotGroupTag
    }

    $disableOnlyIf = [ordered] @{
        LastSeenEntraMoreThan  = $DisableLastSeenEntraMoreThan
        LastSeenIntuneMoreThan = $DisableLastSeenIntuneMoreThan
        IntuneStaleWhenPresentMoreThan = if ($ProtectRecentIntuneActivity) { $DisableLastSeenEntraMoreThan } else { $null }
        RegisteredMoreThan     = $DisableRegisteredMoreThan
        ListProcessedMoreThan  = $DisableListProcessedMoreThan
        IncludeUnknownActivity = $IncludeUnknownActivity.IsPresent
        PreserveDuplicateDeviceNames = $PreserveDuplicateDeviceNames
        ExcludeCompanyOwned    = -not $IncludeCompanyOwned
        IntuneLinkState        = $IntuneLinkState
        IncludeEntraOnly       = $DisableIncludeEntraOnly.IsPresent
        AutopilotState         = $AutopilotState
        OwnerState             = $OwnerState
        ManagementState        = $ManagementState
        ComplianceState        = $ComplianceState
        EnabledState           = $EnabledState
        IncludeManagementAgent = $IncludeManagementAgent
        ExcludeManagementAgent = $ExcludeManagementAgent
        IncludeEnrollmentType  = $IncludeEnrollmentType
        ExcludeEnrollmentType  = $ExcludeEnrollmentType
        IncludeDeviceRegistrationState = $IncludeDeviceRegistrationState
        ExcludeDeviceRegistrationState = $ExcludeDeviceRegistrationState
        IncludeAutopilotGroupTag = $IncludeAutopilotGroupTag
        ExcludeAutopilotGroupTag = $ExcludeAutopilotGroupTag
    }

    $deleteOnlyIf = [ordered] @{
        LastSeenEntraMoreThan  = $DeleteLastSeenEntraMoreThan
        LastSeenIntuneMoreThan = $DeleteLastSeenIntuneMoreThan
        IntuneStaleWhenPresentMoreThan = if ($ProtectRecentIntuneActivity) { $DeleteLastSeenEntraMoreThan } else { $null }
        RegisteredMoreThan     = $DeleteRegisteredMoreThan
        ListProcessedMoreThan  = $DeleteListProcessedMoreThan
        IncludeUnknownActivity = $IncludeUnknownActivity.IsPresent
        PreserveDuplicateDeviceNames = $PreserveDuplicateDeviceNames
        ExcludeCompanyOwned    = -not $IncludeCompanyOwned
        IntuneLinkState        = $IntuneLinkState
        IncludeEntraOnly       = $DeleteIncludeEntraOnly.IsPresent
        IncludeIntuneOnly      = $DeleteIncludeIntuneOnly.IsPresent
        AutopilotState         = $AutopilotState
        OwnerState             = $OwnerState
        ManagementState        = $ManagementState
        ComplianceState        = $ComplianceState
        EnabledState           = $EnabledState
        IncludeManagementAgent = $IncludeManagementAgent
        ExcludeManagementAgent = $ExcludeManagementAgent
        IncludeEnrollmentType  = $IncludeEnrollmentType
        ExcludeEnrollmentType  = $ExcludeEnrollmentType
        IncludeDeviceRegistrationState = $IncludeDeviceRegistrationState
        ExcludeDeviceRegistrationState = $ExcludeDeviceRegistrationState
        IncludeAutopilotGroupTag = $IncludeAutopilotGroupTag
        ExcludeAutopilotGroupTag = $ExcludeAutopilotGroupTag
    }

    $removeAutopilotIdentityOnlyIf = [ordered] @{
        AutopilotLastContactMoreThan = $RemoveAutopilotIdentityLastContactMoreThan
        IncludeUnknownActivity       = $IncludeUnknownActivity.IsPresent
        PreserveDuplicateDeviceNames = $PreserveDuplicateDeviceNames
        ExcludeCompanyOwned          = -not $IncludeCompanyOwned
        IntuneLinkState              = $IntuneLinkState
        AutopilotState               = 'Onboarded'
        AutopilotIntuneAssociationState = $RemoveAutopilotIdentityIntuneAssociationState
        AutopilotEntraAssociationState = $RemoveAutopilotIdentityEntraAssociationState
        OwnerState                   = $OwnerState
        ManagementState              = $ManagementState
        ComplianceState              = $ComplianceState
        EnabledState                 = $EnabledState
        IncludeManagementAgent       = $IncludeManagementAgent
        ExcludeManagementAgent       = $ExcludeManagementAgent
        IncludeEnrollmentType        = $IncludeEnrollmentType
        ExcludeEnrollmentType        = $ExcludeEnrollmentType
        IncludeDeviceRegistrationState = $IncludeDeviceRegistrationState
        ExcludeDeviceRegistrationState = $ExcludeDeviceRegistrationState
        IncludeAutopilotGroupTag     = $IncludeAutopilotGroupTag
        ExcludeAutopilotGroupTag     = $ExcludeAutopilotGroupTag
    }

    $stageDeleteOnlyIf = [ordered] @{}
    foreach ($key in $deleteOnlyIf.Keys) {
        $stageDeleteOnlyIf[$key] = $deleteOnlyIf[$key]
    }
    $stageDeleteOnlyIf.ListProcessedMoreThan = $null

    $export = [ordered] @{
        Version        = Get-GitHubVersion -Cmdlet 'Invoke-CloudDevicesCleanup' -RepositoryOwner 'evotecit' -RepositoryName 'CleanupMonster'
        CurrentRun     = @()
        History        = @()
        PendingActions = [ordered] @{}
    }

    $processedDevices = Import-CloudDevicesData -DataStorePath $DataStorePath -Export $export
    if ($processedDevices -eq $false) {
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'The list of processed cloud devices could not be read.' } }
        return
    }

    $includeAutopilotInventory = ($PreserveDuplicateDeviceNames -or ($RemoveAutopilotIdentity -and -not $useSeparateAutopilotRemovalInventory) -or $DeleteAutopilotIdentity -or $AutopilotState -ne 'Any' -or $OwnerState -ne 'Any' -or $IncludeAutopilotGroupTag.Count -gt 0 -or $ExcludeAutopilotGroupTag.Count -gt 0)
    $initialCloudDeviceParameters = @{
        SafetyEntraLimit                    = $SafetyEntraLimit
        SafetyIntuneLimit                   = $SafetyIntuneLimit
        IncludeJoinType                     = $primaryIncludeJoinType
        IncludeOperatingSystem              = $primaryIncludeOperatingSystem
        ExcludeOperatingSystem              = $ExcludeOperatingSystem
        IncludeOperatingSystemVersion       = $IncludeOperatingSystemVersion
        ExcludeOperatingSystemVersion       = $ExcludeOperatingSystemVersion
        IncludeUnknownOperatingSystem       = $IncludeUnknownOperatingSystem
        IncludeUnknownOperatingSystemVersion = $IncludeUnknownOperatingSystemVersion
        Exclusions                          = $Exclusions
        LogPath                             = $LogPath
    }
    if ($includeAutopilotInventory) {
        $initialCloudDeviceParameters.IncludeAutopilotInventory = $true
    }
    if ($PreserveDuplicateDeviceNames) {
        $initialCloudDeviceParameters.IncludeDuplicateNameProtectionInventory = $true
    }
    $sourceStatistics = $null
    $initialCloudDeviceParameters.Statistics = [ref] $sourceStatistics
    $allDevices = Get-InitialCloudDevices @initialCloudDeviceParameters
    if ($allDevices -eq $false) {
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'Entra ID or Intune could not be read, or returned fewer devices than the safety limit.' } }
        return
    }
    $includedOs = if ($primaryIncludeOperatingSystem.Count) { $primaryIncludeOperatingSystem -join ',' } else { 'Any' }
    $excludedOs = if ($ExcludeOperatingSystem.Count) { $ExcludeOperatingSystem -join ',' } else { 'None' }
    $includedOsVersion = if ($IncludeOperatingSystemVersion.Count) { $IncludeOperatingSystemVersion -join ',' } else { 'Any' }
    $excludedOsVersion = if ($ExcludeOperatingSystemVersion.Count) { $ExcludeOperatingSystemVersion -join ',' } else { 'None' }
    Write-Color -Text '[i] ', "Cleanup scope join types: $($primaryIncludeJoinType -join ', ')." -Color Yellow, Cyan -LogFile $LogPath
    Write-Color -Text '[i] ', "Cleanup scope OS include: $includedOs; exclude: $excludedOs." -Color Yellow, Cyan -LogFile $LogPath
    Write-Color -Text '[i] ', "Cleanup scope OS unknown: $([bool] $IncludeUnknownOperatingSystem)." -Color Yellow, Cyan -LogFile $LogPath
    Write-Color -Text '[i] ', "Cleanup scope OS versions include: $includedOsVersion; exclude: $excludedOsVersion." -Color Yellow, Cyan -LogFile $LogPath
    Write-Color -Text '[i] ', "Cleanup scope version unknown: $([bool] $IncludeUnknownOperatingSystemVersion); explicit exclusions: $($Exclusions.Count)." -Color Yellow, Cyan -LogFile $LogPath
    $reportStatistics = [ordered] @{
        Entra             = if ($sourceStatistics) { $sourceStatistics.Entra } else { $null }
        Intune            = if ($sourceStatistics) { $sourceStatistics.Intune } else { $null }
        Scope             = Write-CloudDeviceStatistics -Label 'Cleanup scope (after filters and correlation)' -Devices $allDevices -Mode Scoped -LogPath $LogPath -PassThru
        Candidates        = [System.Collections.Generic.List[object]]::new()
        CandidateTotals   = [ordered] @{}
        AutopilotScope    = $null
        AutopilotEntra    = $null
        AutopilotIntune   = $null
    }
    $autopilotRemovalDevices = $allDevices
    if ($useSeparateAutopilotRemovalInventory) {
        $autopilotSourceStatistics = $null
        $autopilotRemovalDevices = Get-InitialCloudDevices -SafetyEntraLimit $SafetyEntraLimit -SafetyIntuneLimit $SafetyIntuneLimit -IncludeJoinType $autopilotRemovalIncludeJoinType -IncludeOperatingSystem $autopilotRemovalIncludeOperatingSystem -ExcludeOperatingSystem $ExcludeOperatingSystem -IncludeOperatingSystemVersion $IncludeOperatingSystemVersion -ExcludeOperatingSystemVersion $ExcludeOperatingSystemVersion -IncludeUnknownOperatingSystem:$IncludeUnknownOperatingSystem -IncludeUnknownOperatingSystemVersion:$IncludeUnknownOperatingSystemVersion -Exclusions $Exclusions -IncludeAutopilotInventory -IncludeDuplicateNameProtectionInventory:$PreserveDuplicateDeviceNames -LogPath $LogPath -Statistics ([ref] $autopilotSourceStatistics)
        if ($autopilotRemovalDevices -eq $false) {
            if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'The devices for Autopilot removal could not be read, or were fewer than the safety limit.' } }
            return
        }
        if ($autopilotSourceStatistics) {
            $reportStatistics.AutopilotEntra = $autopilotSourceStatistics.Entra
            $reportStatistics.AutopilotIntune = $autopilotSourceStatistics.Intune
        }
        $autopilotOsScope = if ($autopilotRemovalIncludeOperatingSystem.Count) { $autopilotRemovalIncludeOperatingSystem -join ',' } else { 'Any' }
        Write-Color -Text '[i] ', "Separate Autopilot removal scope: JoinType=$($autopilotRemovalIncludeJoinType -join ','); IncludeOS=$autopilotOsScope." -Color Yellow, Cyan -LogFile $LogPath
        $reportStatistics.AutopilotScope = Write-CloudDeviceStatistics -Label 'Autopilot removal scope' -Devices $autopilotRemovalDevices -Mode Scoped -LogPath $LogPath -PassThru
    }

    $today = Get-Date
    $reportRetired = @()
    $reportDisabled = @()
    $reportStagedForDelete = @()
    $stageDeleteReportCandidates = @()
    $reportDeleted = @()
    $reportAutopilotIdentityRemoved = @()
    $selectionDecisions = [ordered] @{}
    foreach ($stage in @('Retire', 'Disable', 'StageDelete', 'Delete', 'RemoveAutopilotIdentity')) {
        $selectionDecisions[$stage] = [System.Collections.Generic.List[object]]::new()
    }

    if ($Retire) {
        $devicesToRetire = @(Get-CloudDevicesToProcess -Type Retire -Devices $allDevices -ActionIf $retireOnlyIf -ProcessedDevices $processedDevices -Decisions $selectionDecisions.Retire)
        Write-Color -Text '[i] ', 'Devices to be retired: ', $devicesToRetire.Count, '. Current retire limit: ', $(if ($RetireLimit -eq 0) { 'Unlimited' } else { $RetireLimit }) -Color Yellow, Cyan, Green, Cyan, Yellow
        $reportStatistics.CandidateTotals.Retire = $devicesToRetire.Count
        if ($devicesToRetire.Count -gt 0) {
            $reportStatistics.Candidates.Add((Write-CloudDeviceStatistics -Label 'Retire candidates (after rules)' -Devices $devicesToRetire -Mode Candidates -LogPath $LogPath -PassThru))
        }

        $processRetire = $devicesToRetire.Count -gt 0
        if ($processRetire -and $confirmActions -and -not ($ReportOnly -or $WhatIfPreference -or $WhatIfRetire)) {
            $processRetire = $PSCmdlet.ShouldProcess("$($devicesToRetire.Count) cloud device(s)", 'Retire')
        }
        if ($processRetire) {
            $reportRetired = @(Request-CloudDevicesRetire -Devices $devicesToRetire -ProcessedDevices $processedDevices -Today $today -RetireLimit $RetireLimit -ReportOnly:$ReportOnly -WhatIfRetire:$WhatIfRetire -WhatIf:$WhatIfPreference)
        }
        Write-CloudDeviceActionLog -Action Retire -CandidateCount $devicesToRetire.Count -Limit $RetireLimit -Results $reportRetired -LogPath $LogPath -ConfirmationDeclined:($devicesToRetire.Count -gt 0 -and -not $processRetire)
    }

    if ($Disable) {
        $devicesToDisable = @(Get-CloudDevicesToProcess -Type Disable -Devices $allDevices -ActionIf $disableOnlyIf -ProcessedDevices $processedDevices -Decisions $selectionDecisions.Disable)
        Write-Color -Text '[i] ', 'Devices to be disabled: ', $devicesToDisable.Count, '. Current disable limit: ', $(if ($DisableLimit -eq 0) { 'Unlimited' } else { $DisableLimit }) -Color Yellow, Cyan, Green, Cyan, Yellow
        $reportStatistics.CandidateTotals.Disable = $devicesToDisable.Count
        if ($devicesToDisable.Count -gt 0) {
            $reportStatistics.Candidates.Add((Write-CloudDeviceStatistics -Label 'Disable candidates (after rules)' -Devices $devicesToDisable -Mode Candidates -LogPath $LogPath -PassThru))
        }

        $processDisable = $devicesToDisable.Count -gt 0
        if ($processDisable -and $confirmActions -and -not ($ReportOnly -or $WhatIfPreference -or $WhatIfDisable)) {
            $processDisable = $PSCmdlet.ShouldProcess("$($devicesToDisable.Count) cloud device(s)", 'Disable')
        }
        if ($processDisable) {
            $reportDisabled = @(Request-CloudDevicesDisable -Devices $devicesToDisable -ProcessedDevices $processedDevices -Today $today -DisableLimit $DisableLimit -ReportOnly:$ReportOnly -WhatIfDisable:$WhatIfDisable -WhatIf:$WhatIfPreference)
        }
        Write-CloudDeviceActionLog -Action Disable -CandidateCount $devicesToDisable.Count -Limit $DisableLimit -Results $reportDisabled -LogPath $LogPath -ConfirmationDeclined:($devicesToDisable.Count -gt 0 -and -not $processDisable)
    }

    if ($processStageDisabledForDelete) {
        $stageDeleteRunStatistics = @{ LimitStoppedIteration = $false; AlreadyPendingSkipped = 0 }
        $devicesToStageForDelete = @(Get-CloudDevicesToProcess -Type Delete -Devices $allDevices -ActionIf $stageDeleteOnlyIf -ProcessedDevices $processedDevices -Decisions $selectionDecisions.StageDelete)
        $stageDeleteReportCandidates = @(
            foreach ($device in $devicesToStageForDelete) {
                $device | Add-Member -NotePropertyName SelectionReason -NotePropertyValue (Get-CloudDeviceSelectionReason -Device $device -Type StageDelete -ActionIf $stageDeleteOnlyIf) -Force
                if (Test-CloudDeviceAlreadyPending -Device $device -ProcessedDevices $processedDevices) { continue }
                $candidate = $device | Select-Object *
                $candidate | Add-Member -NotePropertyName Action -NotePropertyValue 'StageDelete' -Force
                $candidate
            }
        )
        foreach ($decision in $selectionDecisions.StageDelete) {
            if ($decision.Classification -ne 'Selected by rules') { continue }
            if (Test-CloudDeviceAlreadyPending -Device $decision -ProcessedDevices $processedDevices) {
                $decision.Classification = 'Already pending'
                $decision.Reason = 'Already on the pending list; staging does not restart its pending period.'
            } else {
                $decision.Reason = 'Meets staging rules; no device record is deleted by this stage.'
            }
        }
        Write-Color -Text '[i] ', 'Devices to be staged for delete: ', $devicesToStageForDelete.Count, '. Current stage limit: ', $(if ($StageDisabledForDeleteLimit -eq 0) { 'Unlimited' } else { $StageDisabledForDeleteLimit }) -Color Yellow, Cyan, Green, Cyan, Yellow
        $reportStatistics.CandidateTotals.StageDelete = $devicesToStageForDelete.Count
        if ($devicesToStageForDelete.Count -gt 0) {
            $reportStatistics.Candidates.Add((Write-CloudDeviceStatistics -Label 'StageDelete candidates (after rules)' -Devices $devicesToStageForDelete -Mode Candidates -LogPath $LogPath -PassThru))
        }

        $processStageDelete = $devicesToStageForDelete.Count -gt 0
        if ($processStageDelete -and $confirmActions -and -not ($ReportOnly -or $WhatIfPreference -or $WhatIfStageDelete)) {
            $processStageDelete = $PSCmdlet.ShouldProcess("$($devicesToStageForDelete.Count) cloud device(s)", 'Stage for delete')
        }
        if ($processStageDelete) {
            $reportStagedForDelete = @(Request-CloudDevicesStageDelete -Devices $devicesToStageForDelete -ProcessedDevices $processedDevices -Today $today -StageLimit $StageDisabledForDeleteLimit -RunStatistics $stageDeleteRunStatistics -ReportOnly:$ReportOnly -WhatIfStageDelete:$WhatIfStageDelete -WhatIf:$WhatIfPreference)
        }
        Write-CloudDeviceActionLog -Action StageDelete -CandidateCount $devicesToStageForDelete.Count -Limit $StageDisabledForDeleteLimit -Results $reportStagedForDelete -LogPath $LogPath -ConfirmationDeclined:($devicesToStageForDelete.Count -gt 0 -and -not $processStageDelete) -LimitStoppedIteration $stageDeleteRunStatistics.LimitStoppedIteration -AlreadyPendingSkipped $stageDeleteRunStatistics.AlreadyPendingSkipped
    }

    if ($Delete) {
        $devicesToDelete = @(Get-CloudDevicesToProcess -Type Delete -Devices $allDevices -ActionIf $deleteOnlyIf -ProcessedDevices $processedDevices -Decisions $selectionDecisions.Delete)
        Write-Color -Text '[i] ', 'Devices to be deleted: ', $devicesToDelete.Count, '. Current delete limit: ', $(if ($DeleteLimit -eq 0) { 'Unlimited' } else { $DeleteLimit }) -Color Yellow, Cyan, Green, Cyan, Yellow
        $reportStatistics.CandidateTotals.Delete = $devicesToDelete.Count
        if ($devicesToDelete.Count -gt 0) {
            $reportStatistics.Candidates.Add((Write-CloudDeviceStatistics -Label 'Delete candidates (after rules)' -Devices $devicesToDelete -Mode Candidates -LogPath $LogPath -PassThru))
        }

        $processDelete = $devicesToDelete.Count -gt 0
        if ($processDelete -and $confirmActions -and -not ($ReportOnly -or $WhatIfPreference -or $WhatIfDelete)) {
            $processDelete = $PSCmdlet.ShouldProcess("$($devicesToDelete.Count) cloud device(s)", 'Delete')
        }
        if ($processDelete) {
            $reportDeleted = @(Request-CloudDevicesDelete -Devices $devicesToDelete -ProcessedDevices $processedDevices -Today $today -DeleteLimit $DeleteLimit -DeleteRemoveIntuneRecord:$DeleteRemoveIntuneRecord -DeleteAutopilotIdentity:$DeleteAutopilotIdentity -ReportOnly:$ReportOnly -WhatIfDelete:$WhatIfDelete -WhatIf:$WhatIfPreference)
        }
        Write-CloudDeviceActionLog -Action Delete -CandidateCount $devicesToDelete.Count -Limit $DeleteLimit -Results $reportDeleted -LogPath $LogPath -ConfirmationDeclined:($devicesToDelete.Count -gt 0 -and -not $processDelete)
    }

    if ($RemoveAutopilotIdentity) {
        $devicesToRemoveAutopilotIdentity = @(Get-CloudDevicesToProcess -Type RemoveAutopilotIdentity -Devices $autopilotRemovalDevices -ActionIf $removeAutopilotIdentityOnlyIf -ProcessedDevices $processedDevices -Decisions $selectionDecisions.RemoveAutopilotIdentity)
        $autopilotDeviceIdsHandledByDelete = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($deletedDevice in @($reportDeleted | Where-Object { $_.AutopilotIdentityRemoved -eq $true })) {
            if (-not [string]::IsNullOrWhiteSpace([string] $deletedDevice.AutopilotDeviceId)) {
                $null = $autopilotDeviceIdsHandledByDelete.Add([string] $deletedDevice.AutopilotDeviceId)
            }
        }
        if ($autopilotDeviceIdsHandledByDelete.Count -gt 0) {
            $devicesToRemoveAutopilotIdentity = @($devicesToRemoveAutopilotIdentity | Where-Object {
                    [string]::IsNullOrWhiteSpace([string] $_.AutopilotDeviceId) -or -not $autopilotDeviceIdsHandledByDelete.Contains([string] $_.AutopilotDeviceId)
                })
            foreach ($decision in $selectionDecisions.RemoveAutopilotIdentity) {
                if ($decision.Classification -eq 'Selected by rules' -and $autopilotDeviceIdsHandledByDelete.Contains([string] $decision.AutopilotDeviceId)) {
                    $decision.Classification = 'Already processed'
                    $decision.Reason = 'The Autopilot identity was already removed by Delete this run.'
                }
            }
        }
        Write-Color -Text '[i] ', 'Autopilot identities to be removed: ', $devicesToRemoveAutopilotIdentity.Count, '. Current remove limit: ', $(if ($RemoveAutopilotIdentityLimit -eq 0) { 'Unlimited' } else { $RemoveAutopilotIdentityLimit }) -Color Yellow, Cyan, Green, Cyan, Yellow
        $reportStatistics.CandidateTotals.RemoveAutopilotIdentity = $devicesToRemoveAutopilotIdentity.Count
        if ($devicesToRemoveAutopilotIdentity.Count -gt 0) {
            $reportStatistics.Candidates.Add((Write-CloudDeviceStatistics -Label 'Autopilot removal candidates (after rules)' -Devices $devicesToRemoveAutopilotIdentity -Mode Candidates -LogPath $LogPath -PassThru))
        }

        $processRemoveAutopilotIdentity = $devicesToRemoveAutopilotIdentity.Count -gt 0
        if ($processRemoveAutopilotIdentity -and $confirmActions -and -not ($ReportOnly -or $WhatIfPreference -or $WhatIfRemoveAutopilotIdentity)) {
            $processRemoveAutopilotIdentity = $PSCmdlet.ShouldProcess("$($devicesToRemoveAutopilotIdentity.Count) Windows Autopilot device identity(s)", 'Remove Autopilot identity')
        }
        if ($processRemoveAutopilotIdentity) {
            $reportAutopilotIdentityRemoved = @(Request-CloudDevicesRemoveAutopilotIdentity -Devices $devicesToRemoveAutopilotIdentity -Today $today -RemoveAutopilotIdentityLimit $RemoveAutopilotIdentityLimit -ReportOnly:$ReportOnly -WhatIfRemoveAutopilotIdentity:$WhatIfRemoveAutopilotIdentity -GlobalWhatIf:$WhatIfPreference)
        }
        Write-CloudDeviceActionLog -Action RemoveAutopilotIdentity -CandidateCount $devicesToRemoveAutopilotIdentity.Count -Limit $RemoveAutopilotIdentityLimit -Results $reportAutopilotIdentityRemoved -LogPath $LogPath -ConfirmationDeclined:($devicesToRemoveAutopilotIdentity.Count -gt 0 -and -not $processRemoveAutopilotIdentity)
    }

    $export.PendingActions = $processedDevices
    $export.CurrentRun = @(
        if ($reportRetired.Count -gt 0) { $reportRetired }
        if ($reportDisabled.Count -gt 0) { $reportDisabled }
        if ($reportStagedForDelete.Count -gt 0) { $reportStagedForDelete }
        if ($reportDeleted.Count -gt 0) { $reportDeleted }
        if ($reportAutopilotIdentityRemoved.Count -gt 0) { $reportAutopilotIdentityRemoved }
    )
    # Previewed attempts belong to the audit trail, but never to PendingActions.
    $persistedRun = @($export.CurrentRun | Where-Object { $_.ActionStatus -ne 'ReportOnly' })
    $export.History = @(
        if ($export.History) { $export.History }
        if ($persistedRun.Count -gt 0) { $persistedRun }
    )

    if (-not $ReportOnly) {
        try {
            $export | Export-Clixml -LiteralPath $DataStorePath -Encoding Unicode -WhatIf:$false -ErrorAction Stop
        } catch {
            $RunPackageSplat['DataStoreError'] = $_.Exception.Message
            Write-Color -Text '[-] Exporting processed cloud device list failed. Error: ', $_.Exception.Message -Color Yellow, Red
        }
    }

    $reportDevices = @($allDevices)
    if ($useSeparateAutopilotRemovalInventory) {
        $reportDevices = @(Merge-CloudDeviceReportInventory -PrimaryDevices $allDevices -AdditionalDevices $autopilotRemovalDevices)
    }

    $reportActionConfiguration = @(
        [pscustomobject] @{ Name = 'Retire'; Enabled = $Retire.IsPresent; Mode = if ($ReportOnly) { 'Report only' } elseif ($WhatIfPreference -or $WhatIfRetire) { 'WhatIf' } else { 'Live' }; Limit = $RetireLimit; Rules = $retireOnlyIf }
        [pscustomobject] @{ Name = 'Disable'; Enabled = $Disable.IsPresent; Mode = if ($ReportOnly) { 'Report only' } elseif ($WhatIfPreference -or $WhatIfDisable) { 'WhatIf' } else { 'Live' }; Limit = $DisableLimit; Rules = $disableOnlyIf }
        [pscustomobject] @{ Name = 'Stage for delete'; Enabled = $processStageDisabledForDelete; Mode = if ($ReportOnly) { 'Report only' } elseif ($WhatIfPreference -or $WhatIfStageDelete) { 'WhatIf' } else { 'Live' }; Limit = $StageDisabledForDeleteLimit; Rules = $stageDeleteOnlyIf }
        [pscustomobject] @{ Name = 'Delete'; Enabled = $Delete.IsPresent; Mode = if ($ReportOnly) { 'Report only' } elseif ($WhatIfPreference -or $WhatIfDelete) { 'WhatIf' } else { 'Live' }; Limit = $DeleteLimit; Rules = $deleteOnlyIf; Additional = "Remove Intune record: $DeleteRemoveIntuneRecord; remove Autopilot identity: $($DeleteAutopilotIdentity.IsPresent)" }
        [pscustomobject] @{ Name = 'Remove Autopilot identity'; Enabled = $RemoveAutopilotIdentity.IsPresent; Mode = if ($ReportOnly) { 'Report only' } elseif ($WhatIfPreference -or $WhatIfRemoveAutopilotIdentity) { 'WhatIf' } else { 'Live' }; Limit = $RemoveAutopilotIdentityLimit; Rules = $removeAutopilotIdentityOnlyIf }
    )
    $reportScopeConfiguration = [ordered] @{
        'Join types' = @($primaryIncludeJoinType) -join ', '
        'Included OS' = @($primaryIncludeOperatingSystem) -join ', '
        'Excluded OS' = if ($ExcludeOperatingSystem.Count) { @($ExcludeOperatingSystem) -join ', ' } else { 'None' }
        'Include unknown OS' = [string] [bool] $IncludeUnknownOperatingSystem
        'Included OS versions' = if ($IncludeOperatingSystemVersion.Count) { @($IncludeOperatingSystemVersion) -join ', ' } else { 'Any' }
        'Excluded OS versions' = if ($ExcludeOperatingSystemVersion.Count) { @($ExcludeOperatingSystemVersion) -join ', ' } else { 'None' }
        'Include unknown OS version' = [string] [bool] $IncludeUnknownOperatingSystemVersion
        'Explicit exclusions' = if ($Exclusions.Count) { '{0} pattern(s) applied' -f $Exclusions.Count } else { 'None' }
    }
    if ($useSeparateAutopilotRemovalInventory) {
        $reportScopeConfiguration['Separate Autopilot join types'] = @($autopilotRemovalIncludeJoinType) -join ', '
        $reportScopeConfiguration['Separate Autopilot included OS'] = @($autopilotRemovalIncludeOperatingSystem) -join ', '
    }
    $reportCandidates = @((@($devicesToRetire) + @($devicesToDisable) + $stageDeleteReportCandidates + @($devicesToDelete) + @($devicesToRemoveAutopilotIdentity)) | Where-Object { $null -ne $_ })
    if ($RunPackagePath) {
        # Written before the HTML report, so a problem with the report can't lose the data of the run.
        $CloudRunPackageSplat = @{
            Devices            = $reportDevices
            CandidateDevices   = $reportCandidates
            SelectionDecisions = $selectionDecisions
            Export             = $export
            CandidateTotals    = $reportStatistics.CandidateTotals
            RunMode            = $RunPackageMode
            DisableOnlyIf      = $disableOnlyIf
            DeleteOnlyIf       = $deleteOnlyIf
            Disable            = $Disable.IsPresent
            Delete             = $Delete.IsPresent
            Started            = $RunStarted
        }
        $RunPackageResult = Save-CleanupRunPackage @RunPackageSplat -Content { Get-CloudDeviceRunPackage @CloudRunPackageSplat }
    }
    New-HTMLProcessedCloudDevices -Export $export -Devices $reportDevices -PrimaryDeviceCount $allDevices.Count -CandidateDevices $reportCandidates -SelectionDecisions $selectionDecisions -Statistics $reportStatistics -ActionConfiguration $reportActionConfiguration -ScopeConfiguration $reportScopeConfiguration -FilePath $ReportPath -Online:$Online -ShowHTML:$ShowHTML -LogFile $LogPath

    Write-Color -Text '[i] ', 'Finished process of cleaning up stale cloud devices' -Color Green

    if (-not $Suppress) {
        $emailStages = @(
            [pscustomobject] @{ Action = 'Retire'; Name = 'Retire'; Enabled = $Retire.IsPresent; Candidates = $devicesToRetire.Count; Limit = $RetireLimit; Preview = $WhatIfRetire.IsPresent; ConfirmationDeclined = $devicesToRetire.Count -gt 0 -and -not $processRetire }
            [pscustomobject] @{ Action = 'Disable'; Name = 'Disable'; Enabled = $Disable.IsPresent; Candidates = $devicesToDisable.Count; Limit = $DisableLimit; Preview = $WhatIfDisable.IsPresent; ConfirmationDeclined = $devicesToDisable.Count -gt 0 -and -not $processDisable }
            [pscustomobject] @{ Action = 'StageDelete'; Name = 'Stage for delete'; Enabled = $processStageDisabledForDelete; Candidates = $devicesToStageForDelete.Count; Limit = $StageDisabledForDeleteLimit; Preview = $WhatIfStageDelete.IsPresent; ConfirmationDeclined = $devicesToStageForDelete.Count -gt 0 -and -not $processStageDelete; LimitStoppedIteration = $stageDeleteRunStatistics.LimitStoppedIteration; AlreadyPendingSkipped = $stageDeleteRunStatistics.AlreadyPendingSkipped }
            [pscustomobject] @{ Action = 'Delete'; Name = 'Delete'; Enabled = $Delete.IsPresent; Candidates = $devicesToDelete.Count; Limit = $DeleteLimit; Preview = $WhatIfDelete.IsPresent; ConfirmationDeclined = $devicesToDelete.Count -gt 0 -and -not $processDelete }
            [pscustomobject] @{ Action = 'RemoveAutopilotIdentity'; Name = 'Remove Autopilot identity'; Enabled = $RemoveAutopilotIdentity.IsPresent; Candidates = $devicesToRemoveAutopilotIdentity.Count; Limit = $RemoveAutopilotIdentityLimit; Preview = $WhatIfRemoveAutopilotIdentity.IsPresent; ConfirmationDeclined = $devicesToRemoveAutopilotIdentity.Count -gt 0 -and -not $processRemoveAutopilotIdentity }
        ) | Where-Object Enabled | ForEach-Object {
            Add-Member -InputObject $_ -MemberType NoteProperty -Name Mode -Value $(if ($ReportOnly) { 'Report only' } elseif ($WhatIfPreference -or $_.Preview) { 'WhatIf' } else { 'Live' }) -PassThru
        }
        if ($RunPackagePath) { $export.RunPackage = $RunPackageResult }
        $export.EmailBody = New-EmailBodyCloudDevices -CurrentRun $export.CurrentRun -StageConfiguration $emailStages
        $export
    }
}
