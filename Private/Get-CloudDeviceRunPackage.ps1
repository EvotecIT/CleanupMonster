function Get-CloudDeviceRunPackage {
    <#
    .SYNOPSIS
    Collects the data of one cloud device cleanup run for its run package.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()][Array] $Devices,
        [AllowNull()][Array] $CandidateDevices,
        [Parameter(Mandatory)][System.Collections.IDictionary] $SelectionDecisions,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Export,
        [Parameter(Mandatory)][System.Collections.IDictionary] $CandidateTotals,
        [string] $RunMode,
        [System.Collections.IDictionary] $DisableOnlyIf,
        [System.Collections.IDictionary] $DeleteOnlyIf,
        [bool] $Disable,
        [bool] $Delete,
        [Parameter(Mandatory)][DateTime] $Started
    )

    $Now = Get-Date
    # Candidates, results and findings use the same names and order for the stages.
    $Stages = [ordered] @{
        Disable                 = @{ Name = 'Disable'; Figure = 'to-disable'; Label = 'To disable'; Done = 'disabled'; DoneLabel = 'Disabled in this run' }
        Delete                  = @{ Name = 'Delete'; Figure = 'to-delete'; Label = 'To delete'; Done = 'deleted'; DoneLabel = 'Deleted in this run' }
        Retire                  = @{ Name = 'Retire'; Figure = 'to-retire'; Label = 'To retire'; Done = 'retired'; DoneLabel = 'Retired in this run' }
        StageDelete             = @{ Name = 'Stage for deletion'; Figure = 'to-stage'; Label = 'To stage for deletion'; Done = 'staged'; DoneLabel = 'Staged for deletion in this run' }
        RemoveAutopilotIdentity = @{ Name = 'Remove Autopilot identity'; Figure = 'autopilot-to-remove'; Label = 'Autopilot identities to remove'; Done = 'autopilot-removed'; DoneLabel = 'Autopilot identities removed in this run' }
    }
    $GetBoolean = { param([object] $Value) if ($Value -is [bool]) { $Value } }
    $GetNumber = { param([object] $Value) if ($null -ne $Value -and $Value -isnot [string]) { [int] $Value } }
    $GetIdentifiers = {
        param([PSObject] $Device)
        [ordered] @{
            entraObjectId     = ConvertTo-RunPackageText -Value $Device.EntraDeviceObjectId
            entraDeviceId     = ConvertTo-RunPackageText -Value $Device.DeviceId
            intuneDeviceId    = ConvertTo-RunPackageText -Value $Device.ManagedDeviceId
            autopilotDeviceId = ConvertTo-RunPackageText -Value $Device.AutopilotDeviceId
        }
    }
    $GetName = {
        param([PSObject] $Device)
        $Name = foreach ($Value in $Device.Name, $Device.AutopilotSerialNumber, $Device.EntraDeviceObjectId, $Device.ManagedDeviceId, $Device.AutopilotDeviceId) {
            if (-not [string]::IsNullOrWhiteSpace([string] $Value)) { $Value; break }
        }
        ConvertTo-RunPackageText -Value $Name -MaximumLength 512
    }
    $GetResult = {
        param([PSObject] $Record)
        switch ([string] $Record.ActionStatus) {
            'True' { 'Completed' }
            'False' { 'Failed' }
            'WhatIf' { 'WhatIf preview' }
            'Skipped' { 'Skipped' }
            default { 'Unknown result' }
        }
    }
    $NewActionRow = {
        param([PSObject] $Record)
        $Action = [string] $Record.Action
        $Row = [ordered] @{
            name            = & $GetName $Record
            action          = if ($Stages.Contains($Action)) { $Stages[$Action].Name } else { $Action }
            result          = & $GetResult $Record
            actionAt        = ConvertTo-RunPackageDate -Value $Record.ActionDate
            details         = ConvertTo-RunPackageText -Value $Record.ActionNotes
            reason          = ConvertTo-RunPackageText -Value $Record.SelectionReason
            operatingSystem = ConvertTo-RunPackageText -Value $Record.OperatingSystem
            owner           = ConvertTo-RunPackageText -Value $Record.OwnerUserPrincipalName
            intuneUser      = ConvertTo-RunPackageText -Value $Record.IntuneUserPrincipalName
            entraLastSeen   = ConvertTo-RunPackageDate -Value $Record.EntraLastSeen
            intuneLastSeen  = ConvertTo-RunPackageDate -Value $Record.IntuneLastSeen
        }
        $Identifiers = & $GetIdentifiers $Record
        foreach ($Key in $Identifiers.Keys) { $Row[$Key] = $Identifiers[$Key] }
        $Row
    }

    # A report-only run records the devices it would have handled. Those are decisions, not actions.
    $ActionRows = [System.Collections.Generic.List[object]]::new()
    $FailedObjects = [System.Collections.Generic.List[object]]::new()
    $Completed = @{}
    foreach ($Stage in $Stages.Keys) { $Completed[$Stage] = 0 }
    foreach ($Record in $Export['CurrentRun']) {
        if ($null -eq $Record -or [string] $Record.ActionStatus -eq 'ReportOnly') { continue }
        $Row = & $NewActionRow $Record
        $ActionRows.Add($Row)
        if ($Row.result -eq 'Completed') { $Completed[[string] $Record.Action]++ }
        if ($Row.result -eq 'Failed') {
            $FailedObjects.Add(@{ Name = $(if ($Row.name) { $Row.name } else { 'Unnamed device' }); Kind = 'cloud device'; Reason = "$($Row.action): $($Row.details)" })
        }
    }

    $DeviceRows = [System.Collections.Generic.List[object]]::new()
    $Waiting = @{}
    foreach ($Stage in $Stages.Keys) { $Waiting[$Stage] = [System.Collections.Generic.List[object]]::new() }
    $RecordStates = @{ Matched = 'Entra ID and Intune'; EntraOnly = 'Entra ID only'; IntuneOnly = 'Intune only' }
    $Selection = Get-CloudDeviceReportSelection -Devices @($Devices | Where-Object { $null -ne $_ }) -Export $Export -CandidateDevices @($CandidateDevices | Where-Object { $null -ne $_ }) -SelectionDecisions $SelectionDecisions
    foreach ($Item in $Selection) {
        $Device = $Item.Device
        $Projection = ConvertTo-CloudDeviceReportRow -Device $Device -Scope 'Cleanup' -Candidates $Item.Candidates -Decisions $Item.Decisions -CurrentActions $Item.CurrentActions -PendingAction $Item.PendingAction
        $Actions = @($Item.CurrentActions | Where-Object { [string] $_.ActionStatus -ne 'ReportOnly' })
        $SelectedStages = @($Item.Candidates.Action | Where-Object { $_ } | Select-Object -Unique)
        $PendingStage = [string] $Item.PendingAction.Action
        $Row = [ordered] @{
            name                   = & $GetName $Device
            decision               = if ($SelectedStages.Count) { @(foreach ($Stage in $SelectedStages) { $Stages[[string] $Stage].Name }) -join '; ' } else { $Projection.Classification }
            reason                 = ConvertTo-RunPackageText -Value $Projection.Reason
            result                 = ConvertTo-RunPackageText -Value @(foreach ($Action in $Actions) { "$($Stages[[string] $Action.Action].Name): $(& $GetResult $Action)" })
            enabled                = & $GetBoolean $Device.Enabled
            entraLastSeen          = ConvertTo-RunPackageDate -Value $Device.EntraLastSeen
            entraLastSeenDays      = & $GetNumber $Device.EntraLastSeenDays
            intuneLastSeen         = ConvertTo-RunPackageDate -Value $Device.IntuneLastSeen
            intuneLastSeenDays     = & $GetNumber $Device.IntuneLastSeenDays
            registered             = ConvertTo-RunPackageDate -Value $Device.FirstSeen
            registeredDays         = & $GetNumber $Device.RegisteredDays
            pendingAction          = $(if ($Stages.Contains($PendingStage)) { $Stages[$PendingStage].Name } else { $PendingStage })
            source                 = if ($RecordStates.ContainsKey([string] $Device.RecordState)) { $RecordStates[[string] $Device.RecordState] } else { [string] $Device.RecordState }
            operatingSystem        = ConvertTo-RunPackageText -Value $Device.OperatingSystem
            operatingSystemVersion = ConvertTo-RunPackageText -Value $Device.OperatingSystemVersion
            joinType               = ConvertTo-RunPackageText -Value $Device.TrustType
            owner                  = ConvertTo-RunPackageText -Value $Device.OwnerUserPrincipalName
            intuneUser             = ConvertTo-RunPackageText -Value $Device.IntuneUserPrincipalName
            intuneLink             = ConvertTo-RunPackageText -Value $Device.IntuneLinkState
            isManaged              = & $GetBoolean $Device.IsManaged
            isCompliant            = & $GetBoolean $Device.IsCompliant
            complianceState        = ConvertTo-RunPackageText -Value $Device.ComplianceState
            managementAgent        = ConvertTo-RunPackageText -Value $Device.ManagementAgent
            autopilotSerialNumber  = ConvertTo-RunPackageText -Value $Device.AutopilotSerialNumber
            autopilotLastContact   = ConvertTo-RunPackageDate -Value $Device.AutopilotLastContacted
        }
        $Identifiers = & $GetIdentifiers $Device
        foreach ($Key in $Identifiers.Keys) { $Row[$Key] = $Identifiers[$Key] }
        $DeviceRows.Add($Row)

        foreach ($Stage in $SelectedStages) {
            if (@($Actions | Where-Object { [string] $_.Action -eq $Stage -and [string] $_.ActionStatus -eq 'True' }).Count) { continue }
            $StageReason = @($Item.Candidates | Where-Object { [string] $_.Action -eq $Stage })[0].SelectionReason
            $Waiting[[string] $Stage].Add(@{ Name = $(if ($Row.name) { $Row.name } else { 'Unnamed device' }); Kind = 'cloud device'; Reason = ConvertTo-RunPackageText -Value $StageReason })
        }
    }

    $PendingRows = [System.Collections.Generic.List[object]]::new()
    if ($Export['PendingActions']) {
        foreach ($Record in @($Export['PendingActions'].Values)) {
            if ($null -eq $Record) { continue }
            $Action = [string] $Record.Action
            $AddedAt = ConvertTo-RunPackageDate -Value $Record.ActionDate
            $Row = [ordered] @{ name = & $GetName $Record }
            if ($AddedAt) {
                $Row['daysPending'] = (New-TimeSpan -Start $AddedAt -End $Now).Days
                $NextAction, $WaitDays = if ($Action -eq 'Retire' -and $Disable -and $null -ne $DisableOnlyIf.ListProcessedMoreThan) {
                    'Disable', $DisableOnlyIf.ListProcessedMoreThan
                } elseif ($Action -in 'Disable', 'StageDelete' -and $Delete -and $null -ne $DeleteOnlyIf.ListProcessedMoreThan) {
                    'Delete', $DeleteOnlyIf.ListProcessedMoreThan
                }
                if ($NextAction) {
                    $Row['nextAction'] = $NextAction
                    $Row['dueAt'] = $AddedAt.AddDays($WaitDays)
                    $Row['isDue'] = $Row['dueAt'] -le $Now
                }
            }
            $Row['addedAt'] = $AddedAt
            $Row['lastAction'] = if ($Stages.Contains($Action)) { $Stages[$Action].Name } else { $Action }
            $Row['reason'] = ConvertTo-RunPackageText -Value $Record.SelectionReason
            $Row['operatingSystem'] = ConvertTo-RunPackageText -Value $Record.OperatingSystem
            $Row['owner'] = ConvertTo-RunPackageText -Value $Record.OwnerUserPrincipalName
            $Row['intuneUser'] = ConvertTo-RunPackageText -Value $Record.IntuneUserPrincipalName
            $Identifiers = & $GetIdentifiers $Record
            foreach ($Key in $Identifiers.Keys) { $Row[$Key] = $Identifiers[$Key] }
            $PendingRows.Add($Row)
        }
    }

    $HistoryRows = [System.Collections.Generic.List[object]]::new()
    $HistoryActions = [System.Collections.Generic.List[object]]::new()
    $HistoryKept = Select-RunPackageHistory -History $Export['History']
    foreach ($Record in $HistoryKept.Records) {
        $Row = & $NewActionRow $Record
        $HistoryRows.Add($Row)
        $Stage = [string] $Record.Action
        $HistoryActions.Add([PSCustomObject] @{ Date = $Record.ActionDate; Key = $(if ($Stages.Contains($Stage)) { $Stages[$Stage].Done }); Done = $Row.result -eq 'Completed'; Failed = $Row.result -eq 'Failed' })
    }

    $Selected = 0
    $CompletedCount = 0
    foreach ($Stage in $Stages.Keys) {
        if ($CandidateTotals.Contains($Stage)) { $Selected += [int] $CandidateTotals[$Stage] }
        $CompletedCount += $Completed[$Stage]
    }
    $EnabledStages = @($Stages.Keys | Where-Object { $CandidateTotals.Contains($_) })
    $Figures = @(
        foreach ($Stage in $EnabledStages) { @{ Key = $Stages[$Stage].Figure; Label = $Stages[$Stage].Label; Kind = 'Count'; Value = [int] $CandidateTotals[$Stage] } }
        @{ Key = 'pending'; Label = 'On the pending list'; Kind = 'Count'; Value = $PendingRows.Count }
        @{ Key = 'failed'; Label = 'Failed actions'; Kind = 'Count'; Value = $FailedObjects.Count }
        foreach ($Stage in $EnabledStages) { @{ Key = $Stages[$Stage].Done; Label = $Stages[$Stage].DoneLabel; Kind = 'Count'; Value = $Completed[$Stage] } }
        @{ Key = 'devices-read'; Label = 'Devices read'; Kind = 'Count'; Value = $DeviceRows.Count }
    )
    $FindingText = @{
        Retire                  = @{ Id = 'cloud-devices-to-retire'; Severity = 'Medium'; Title = 'Stale cloud devices to retire'; Fix = 'Review the devices, exclude those still in use, and let the cleanup retire the rest.' }
        Disable                 = @{ Id = 'cloud-devices-to-disable'; Severity = 'Medium'; Title = 'Stale cloud devices to disable'; Fix = 'Review the devices, exclude those still in use, and let the cleanup disable the rest.' }
        StageDelete             = @{ Id = 'cloud-devices-to-stage'; Severity = 'Low'; Title = 'Disabled cloud devices to stage for deletion'; Fix = 'Let the cleanup put them on the pending list, which starts the waiting period.' }
        Delete                  = @{ Id = 'cloud-devices-to-delete'; Severity = 'Medium'; Title = 'Stale cloud devices to delete'; Fix = 'Review the devices and let the cleanup delete them.' }
        RemoveAutopilotIdentity = @{ Id = 'cloud-devices-autopilot-to-remove'; Severity = 'Medium'; Title = 'Stale Autopilot identities to remove'; Fix = 'Review the devices and let the cleanup remove their Autopilot identities.' }
    }

    $Description = Get-RunPackagePage -Name 'CloudDevices'
    $ActionColumns = @(ConvertTo-RunPackageColumn -Definition ([ordered] @{
                name = 'Text|Device'; action = 'Text|Action'; result = 'Text|Result'; actionAt = 'DateTime|When'; details = 'Text|Details'; reason = 'Text|Why it was selected'
                operatingSystem = 'Text|Operating system'; owner = 'Text|Owner'; intuneUser = 'Text|Intune user'; entraLastSeen = 'DateTime|Last seen in Entra ID'; intuneLastSeen = 'DateTime|Last seen in Intune'
                entraObjectId = 'Text|Entra object ID'; entraDeviceId = 'Text|Entra device ID'; intuneDeviceId = 'Text|Intune device ID'; autopilotDeviceId = 'Text|Autopilot identity ID'
            }))
    @{
        ProviderId = $Description.ProviderId
        Title      = $Description.Title
        Page       = $Description.Page
        RunMode    = $RunMode
        Verdict    = if ($RunMode -eq 'Applied') {
            "The rules selected $Selected actions for $($DeviceRows.Count) devices. $CompletedCount were completed in this run and $($FailedObjects.Count) failed."
        } else {
            "The rules selected $Selected actions for $($DeviceRows.Count) devices. This run was not allowed to change anything."
        }
        Figure     = $Figures
        History    = @(Get-RunPackageTrend -Action $HistoryActions -Before $Started -Figure $Figures.Key)
        Finding    = @(
            if ($FailedObjects.Count) { @{ Id = 'cloud-device-cleanup-failed'; Severity = 'High'; Area = 'Cleanup'; Title = 'Cleanup actions failed'; Detail = 'The cleanup tried to change these devices and did not succeed.'; Fix = 'Check the details of each device and the permissions of the application that runs the cleanup.'; Objects = $FailedObjects.ToArray() } }
            foreach ($Stage in $Stages.Keys) {
                if ($Waiting[$Stage].Count) {
                    @{ Id = $FindingText[$Stage].Id; Severity = $FindingText[$Stage].Severity; Area = 'Stale cloud devices'; Title = $FindingText[$Stage].Title; Detail = 'These devices match the rules of this step and are still waiting for it.'; Fix = $FindingText[$Stage].Fix; Objects = $Waiting[$Stage].ToArray() }
                }
            }
        )
        Dataset    = @(
            @{
                Key = 'devices'; Title = 'Cloud devices'; Description = 'Every device the run read, with the values it was judged by, the decision and the reason.'
                Columns = @(ConvertTo-RunPackageColumn -Definition ([ordered] @{
                            name = 'Text|Device'; decision = 'Text|Decision'; reason = 'Text|Reason'; result = 'Text|Result in this run'; enabled = 'Boolean|Enabled'
                            entraLastSeen = 'DateTime|Last seen in Entra ID'; entraLastSeenDays = 'Number|Days since seen in Entra ID'; intuneLastSeen = 'DateTime|Last seen in Intune'; intuneLastSeenDays = 'Number|Days since seen in Intune'
                            registered = 'DateTime|Registered'; registeredDays = 'Number|Days since registration'; pendingAction = 'Text|Pending after'; source = 'Text|Found in'; operatingSystem = 'Text|Operating system'; operatingSystemVersion = 'Text|Operating system version'
                            joinType = 'Text|Join type'; owner = 'Text|Owner'; intuneUser = 'Text|Intune user'; intuneLink = 'Text|Intune link'; isManaged = 'Boolean|Managed'; isCompliant = 'Boolean|Compliant in Entra ID'; complianceState = 'Text|Intune compliance'; managementAgent = 'Text|Management agent'
                            autopilotSerialNumber = 'Text|Autopilot serial number'; autopilotLastContact = 'DateTime|Last Autopilot contact'
                            entraObjectId = 'Text|Entra object ID'; entraDeviceId = 'Text|Entra device ID'; intuneDeviceId = 'Text|Intune device ID'; autopilotDeviceId = 'Text|Autopilot identity ID'
                        }))
                Rows = $DeviceRows
            }
            @{
                Key = 'pending-devices'; Title = 'Pending devices'; Description = 'Devices that wait for the next step. Due means that the waiting period is over; the other rules still apply.'
                Columns = @(ConvertTo-RunPackageColumn -Definition ([ordered] @{
                            name = 'Text|Device'; nextAction = 'Text|Next step'; dueAt = 'DateTime|Due'; isDue = 'Boolean|Is due'; addedAt = 'DateTime|Added to the list'; daysPending = 'Number|Days on the list'; lastAction = 'Text|Last action'
                            reason = 'Text|Why it was selected'; operatingSystem = 'Text|Operating system'; owner = 'Text|Owner'; intuneUser = 'Text|Intune user'
                            entraObjectId = 'Text|Entra object ID'; entraDeviceId = 'Text|Entra device ID'; intuneDeviceId = 'Text|Intune device ID'; autopilotDeviceId = 'Text|Autopilot identity ID'
                        }))
                Rows = $PendingRows
            }
            @{ Key = 'actions'; Title = 'Actions in this run'; Description = 'What this run did or previewed, with the result and details. Empty for a report-only run.'; Columns = $ActionColumns; Rows = $ActionRows }
            @{ Key = 'history'; Title = 'History'; Description = "Every stored action of earlier runs and of this run, including previews.$($HistoryKept.Note)"; Columns = $ActionColumns; Rows = $HistoryRows }
        )
    }
}
