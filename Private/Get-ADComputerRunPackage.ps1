function Get-ADComputerRunPackage {
    <#
    .SYNOPSIS
    Collects the data of one AD computer cleanup run for its run package.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Report,
        [System.Collections.IDictionary] $Decisions = @{},
        [AllowNull()][object] $PendingComputers,
        [AllowNull()][Array] $CurrentRun,
        [AllowNull()][object] $History,
        [string] $DataStorePath,
        [bool] $ReportOnly,
        [string] $RunMode,
        [bool] $Disable,
        [bool] $DisableAndMove,
        [bool] $Move,
        [bool] $Delete,
        [System.Collections.IDictionary] $MoveOnlyIf,
        [System.Collections.IDictionary] $DeleteOnlyIf,
        [nullable[int]] $SafetyADLimit,
        [bool] $SafetyLimitSatisfied = $true,
        [bool] $WritesSuppressed,
        [Parameter(Mandatory)][DateTime] $Started
    )

    $Now = Get-Date
    $Style = Get-RunPackageStyle
    $Gaps = [System.Collections.Generic.List[string]]::new()
    $Domains = [System.Collections.Generic.List[string]]::new()
    foreach ($Domain in $Report.Keys) {
        if ($Report[$Domain].QueryStatus -eq 'Succeeded') {
            $Domains.Add($Domain)
        } else {
            $Gaps.Add((ConvertTo-RunPackageText -Value "Domain $Domain could not be read. $($Report[$Domain].QueryError)"))
        }
    }

    # A report-only run does not load the data store for its decisions, so the stored list and history are read here.
    $StoreRead = $true
    if ($ReportOnly) {
        $Stored = [ordered] @{ History = $null }
        $PendingComputers = Import-ComputersData -Export $Stored -DataStorePath $DataStorePath
        $History = $Stored['History']
        if ($PendingComputers -isnot [System.Collections.IDictionary]) {
            $StoreRead = $false
            $PendingComputers = $null
            $History = $null
            $Gaps.Add('The list of pending computers and the history could not be read from the data store.')
        }
    }

    # A move that never started leaves no trace on the record, so this run goes by its own setting. Stored records have
    # only their properties.
    $IsDisableAndMove = {
        param([PSObject] $Record)
        if ([string] $Record.Action -ne 'Disable') { return $false }
        if ($Record.ActionDate -is [DateTime] -and $Record.ActionDate -ge $Started) { return $DisableAndMove }
        $null -ne $Record.PSObject.Properties['MoveActionResult']
    }
    $GetOutcome = {
        param([PSObject] $Record)
        # Records saved by older versions have only the status and the error, not whether each step was attempted.
        if ($null -eq $Record.PSObject.Properties['ActionAttempted'] -and $null -eq $Record.PSObject.Properties['DisableActionResult']) {
            switch ([string] $Record.ActionStatus) {
                'True' { return 'Completed' }
                'WhatIf' { return 'WhatIf preview' }
                'False' { if (-not [string]::IsNullOrWhiteSpace([string] $Record.ActionComment)) { return 'Failed' } }
                default { return 'Unknown result' }
            }
        }
        (Get-ADComputerReportOutcome -Computer $Record -DisableAndMove:(& $IsDisableAndMove $Record)).Label
    }
    $GetError = {
        param([PSObject] $Record, [string] $Outcome)
        if (-not [string]::IsNullOrWhiteSpace([string] $Record.ActionComment)) {
            ([string] $Record.ActionComment).Trim()
        } elseif ($Outcome -eq 'Skipped' -and $Record.ProtectedFromAccidentalDeletion) {
            'It is protected from accidental deletion, so nothing was done.'
        } elseif ($Outcome -eq 'Partially completed' -and [string] $Record.DisableActionResult -eq 'True') {
            'It was disabled but not moved.'
        }
    }
    $GetIdentity = {
        param([PSObject] $Computer)
        $Name = if ($Computer.SamAccountName) { ([string] $Computer.SamAccountName).TrimEnd('$') } else { $Computer.DNSHostName }
        [ordered] @{
            name       = ConvertTo-RunPackageText -Value $Name -MaximumLength 512
            domain     = $Computer.DomainName
            objectGuid = if ($Computer.ObjectGuid) { ([guid] $Computer.ObjectGuid).ToString('D') }
        }
    }
    $StageNames = @{ Disable = 'Disable'; Move = 'Move'; Delete = 'Delete'; 'Not required' = 'Keep'; ExcludedByFilter = 'Excluded by filter'; ExcludedBySetting = 'Excluded by setting' }

    $HandledNow = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $NewActionRow = {
        param([PSObject] $Record)
        $Outcome = & $GetOutcome $Record
        $Row = & $GetIdentity $Record
        $Row['action'] = if (& $IsDisableAndMove $Record) { 'Disable and move' } else { [string] $Record.Action }
        $Row['result'] = $Outcome
        $Row['error'] = ConvertTo-RunPackageText -Value (& $GetError $Record $Outcome)
        $Row['actionAt'] = $Record.ActionDate
        $Row['reason'] = ConvertTo-RunPackageText -Value (ConvertTo-RunPackageReason -Value $Record.SelectionReason)
        $Row['operatingSystem'] = ConvertTo-RunPackageText -Value $Record.OperatingSystem
        $Row['lastLogon'] = $Record.LastLogonDate
        $Row['passwordLastSet'] = $Record.PasswordLastSet
        $Row['organizationalUnit'] = ConvertTo-RunPackageText -Value $Record.OrganizationalUnit
        $Row['distinguishedName'] = ConvertTo-RunPackageText -Value $Record.DistinguishedName
        $Row['distinguishedNameAfterMove'] = ConvertTo-RunPackageText -Value $Record.DistinguishedNameAfterMove
        $Row
    }
    $DoneResults = 'Completed', 'Completed with issue'
    $SatisfiedResults = $DoneResults + 'Already satisfied'
    $FailedResults = 'Failed', 'Partially completed', 'Completed with issue', 'Incomplete action'
    $ActionRows = [System.Collections.Generic.List[object]]::new()
    $Completed = @{ Disable = 0; Move = 0; Delete = 0 }
    $FailedObjects = [System.Collections.Generic.List[object]]::new()
    foreach ($Record in $CurrentRun) {
        if ($null -eq $Record) { continue }
        $Row = & $NewActionRow $Record
        $ActionRows.Add($Row)
        $HandledNow["$($Record.SamAccountName)@$($Record.DomainName)"] = $Row
        if ($Row.result -in $DoneResults) {
            $Completed[[string] $Record.Action]++
        }
        if ($Row.result -in $FailedResults) {
            $FailedObjects.Add(@{ Name = $Row.name; Kind = 'computer'; ObjectGuid = $Row.objectGuid; Domain = $Row.domain; Reason = $(if ($Row.error) { "$($Row.action): $($Row.error)" } else { "$($Row.action): $($Row.result)" }) })
        }
    }

    $ComputerRows = [System.Collections.Generic.List[object]]::new()
    $Selected = @{ Disable = [System.Collections.Generic.List[object]]::new(); Move = [System.Collections.Generic.List[object]]::new(); Delete = [System.Collections.Generic.List[object]]::new() }
    $Totals = @{ Disable = 0; Move = 0; Delete = 0 }
    $ProtectedObjects = [System.Collections.Generic.List[object]]::new()
    $Guids = @{}
    $CountEnabled = 0
    foreach ($Domain in $Domains) {
        foreach ($Computer in $Report[$Domain]['Computers']) {
            if ($null -eq $Computer) { continue }
            $Key = "$($Computer.SamAccountName)@$($Computer.DomainName)"
            if ($Computer.Enabled -eq $true) { $CountEnabled++ }
            $Action = [string] $Computer.Action
            $IsSelected = $Selected.ContainsKey($Action)
            $Reason = if ($IsSelected) {
                ConvertTo-RunPackageReason -Value $Computer.SelectionReason
            } elseif ($Decisions.Contains($Key)) {
                $Stages = $Decisions[$Key]
                @(foreach ($Stage in $Stages.Keys) { "${Stage}: $($Stages[$Stage])" }) -join ' '
            }
            $Row = & $GetIdentity $Computer
            if ($Row['objectGuid']) { $Guids[$Key] = $Row['objectGuid'] }
            $PendingRecord = if ($PendingComputers) { $PendingComputers[$Key] }
            # The rules can select a computer that is already disabled, and then there is nothing left to disable.
            $IsAlreadyDisabled = $Action -eq 'Disable' -and -not $DisableAndMove -and $Computer.Enabled -eq $false
            $Row['decision'] = if ($IsAlreadyDisabled) { 'Already disabled' } elseif ($StageNames.ContainsKey($Action)) { $StageNames[$Action] } else { $Action }
            $Row['reason'] = ConvertTo-RunPackageText -Value $Reason
            $Handled = $null
            if ($HandledNow.TryGetValue($Key, [ref] $Handled)) { $Row['result'] = $Handled.result }
            $Row['enabled'] = $Computer.Enabled
            $Row['lastLogon'] = $Computer.LastLogonDate
            $Row['lastLogonDays'] = $Computer.LastLogonDays
            $Row['passwordLastSet'] = $Computer.PasswordLastSet
            $Row['passwordAgeDays'] = $Computer.PasswordLastChangedDays
            if ($StoreRead) { $Row['onPendingList'] = $null -ne $PendingRecord }
            $Row['operatingSystem'] = ConvertTo-RunPackageText -Value $Computer.OperatingSystemLong
            if (-not $Row['operatingSystem']) { $Row['operatingSystem'] = ConvertTo-RunPackageText -Value $Computer.OperatingSystem }
            $Row['operatingSystemVersion'] = ConvertTo-RunPackageText -Value $Computer.OperatingSystemVersion
            $Row['organizationalUnit'] = ConvertTo-RunPackageText -Value $Computer.OrganizationalUnit
            $Row['protected'] = $Computer.ProtectedFromAccidentalDeletion
            $Row['azureLastSeen'] = ConvertTo-RunPackageDate -Value $Computer.AzureLastSeen
            $Row['azureLastSync'] = ConvertTo-RunPackageDate -Value $Computer.AzureLastSync
            $Row['azureOwner'] = ConvertTo-RunPackageText -Value $(if ($Computer.AzureOwnerUPN) { $Computer.AzureOwnerUPN } else { $Computer.AzureOwner })
            $Row['intuneLastSeen'] = ConvertTo-RunPackageDate -Value $Computer.IntuneLastSeen
            $Row['intuneUser'] = ConvertTo-RunPackageText -Value $(if ($Computer.IntuneUserUPN) { $Computer.IntuneUserUPN } else { $Computer.IntuneUser })
            $Row['jamfLastContact'] = ConvertTo-RunPackageDate -Value $Computer.JamfLastContactTime
            $Row['dnsHostName'] = ConvertTo-RunPackageText -Value $Computer.DNSHostName
            $Row['samAccountName'] = ConvertTo-RunPackageText -Value $Computer.SamAccountName
            $Row['managedBy'] = ConvertTo-RunPackageText -Value $Computer.ManagedBy
            $Row['description'] = ConvertTo-RunPackageText -Value $Computer.Description
            $Row['servicePrincipalNames'] = ConvertTo-RunPackageText -Value $Computer.ServicePrincipalName
            $Row['logonCount'] = $Computer.LogonCount
            $Row['created'] = $Computer.WhenCreated
            $Row['changed'] = $Computer.WhenChanged
            $Row['distinguishedName'] = ConvertTo-RunPackageText -Value $Computer.DistinguishedName
            $ComputerRows.Add($Row)

            if ($IsSelected -and -not $IsAlreadyDisabled) {
                $Totals[$Action]++
                $Object = @{ Name = $Row.name; Kind = 'computer'; ObjectGuid = $Row.objectGuid; Domain = $Row.domain; Reason = $Row.reason }
                if ($Row['result'] -notin $SatisfiedResults) { $Selected[$Action].Add($Object) }
                $NeedsUnprotect = $Action -in 'Move', 'Delete' -or ($Action -eq 'Disable' -and $DisableAndMove)
                if ($Computer.ProtectedFromAccidentalDeletion -eq $true -and $NeedsUnprotect -and $Row['result'] -notin $SatisfiedResults) { $ProtectedObjects.Add($Object) }
            }
        }
    }

    $PendingRows = [System.Collections.Generic.List[object]]::new()
    if ($PendingComputers) {
        foreach ($Key in @($PendingComputers.Keys)) {
            $Record = $PendingComputers[$Key]
            if ($null -eq $Record) { continue }
            $Row = & $GetIdentity $Record
            if (-not $Row['objectGuid'] -and $Guids.ContainsKey($Key)) { $Row['objectGuid'] = $Guids[$Key] }
            $Row['lastAction'] = [string] $Record.Action
            $Row['addedAt'] = $Record.ActionDate
            if ($Record.ActionDate -is [DateTime]) {
                $Row['daysPending'] = (New-TimeSpan -Start $Record.ActionDate -End $Now).Days
                $IsMoved = $Record.Action -eq 'Move' -or $Record.DistinguishedNameAfterMove
                $NextAction, $WaitDays = if ($Move -and -not $IsMoved -and $null -ne $MoveOnlyIf.ListProcessedMoreThan) {
                    'Move', $MoveOnlyIf.ListProcessedMoreThan
                } elseif ($Delete -and $null -ne $DeleteOnlyIf.ListProcessedMoreThan) {
                    'Delete', $DeleteOnlyIf.ListProcessedMoreThan
                }
                if ($NextAction) {
                    # The rules require more than this number of whole days on the list.
                    $Row['nextAction'] = $NextAction
                    $Row['dueAt'] = $Record.ActionDate.AddDays($WaitDays + 1)
                    $Row['isDue'] = $Row['dueAt'] -le $Now
                }
            }
            $Row['reason'] = ConvertTo-RunPackageText -Value (ConvertTo-RunPackageReason -Value $Record.SelectionReason)
            $Row['operatingSystem'] = ConvertTo-RunPackageText -Value $Record.OperatingSystem
            $Row['lastLogon'] = $Record.LastLogonDate
            $Row['passwordLastSet'] = $Record.PasswordLastSet
            $Row['organizationalUnit'] = ConvertTo-RunPackageText -Value $Record.OrganizationalUnit
            $Row['distinguishedName'] = ConvertTo-RunPackageText -Value $(if ($Record.DistinguishedNameAfterMove) { $Record.DistinguishedNameAfterMove } else { $Record.DistinguishedName })
            $PendingRows.Add($Row)
        }
    }

    $HistoryRows = [System.Collections.Generic.List[object]]::new()
    $HistoryKept = Select-RunPackageHistory -History $History
    $HistoryActions = [System.Collections.Generic.List[object]]::new()
    $FigureKeys = @{ Disable = 'disabled'; Move = 'moved'; Delete = 'deleted' }
    foreach ($Record in $HistoryKept.Records) {
        $Row = & $NewActionRow $Record
        $HistoryRows.Add($Row)
        $HistoryActions.Add([PSCustomObject] @{
                Date   = $Record.ActionDate
                Key    = $FigureKeys[[string] $Record.Action]
                Done   = $Row.result -in $DoneResults
                Failed = $Row.result -in $FailedResults
            })
    }

    $Description = Get-RunPackagePage -Name 'Computers'
    $Package = @{
        ProviderId = $Description.ProviderId
        Title      = $Description.Title
        Page       = $Description.Page
        RunMode    = $RunMode
        Scope      = $Domains.ToArray()
        Gap        = $Gaps.ToArray()
    }
    if ($Report.Keys.Count -eq 0 -or $Domains.Count -eq 0) {
        $Package['State'] = 'Failed'
        $Package['StateReason'] = 'No domain could be read.'
    } elseif (-not $SafetyLimitSatisfied) {
        $Package['State'] = 'Rejected'
        $Package['StateReason'] = "Only $($ComputerRows.Count) computers were read, which is below the safety limit of $SafetyADLimit. Nothing was changed."
    }

    $ActionCount = $Completed.Disable + $Completed.Move + $Completed.Delete
    $SelectedCount = $Totals.Disable + $Totals.Move + $Totals.Delete
    $Package['Verdict'] = if ($Package.ContainsKey('State')) {
        'The run was stopped before it could change anything.'
    } elseif ($WritesSuppressed) {
        "$SelectedCount of $($ComputerRows.Count) computers match the cleanup rules. Nothing was changed, because the inventory was not complete."
    } elseif ($RunMode -eq 'Applied') {
        "$SelectedCount of $($ComputerRows.Count) computers match the cleanup rules. $ActionCount were handled in this run and $($FailedObjects.Count) had a problem."
    } else {
        "$SelectedCount of $($ComputerRows.Count) computers match the cleanup rules. This run was not allowed to change anything."
    }

    if (-not $Package.ContainsKey('State')) {
        $Package['Figure'] = @(
            if ($Disable) { @{ Key = 'to-disable'; Label = 'To disable'; Kind = 'Count'; Value = $Totals.Disable } }
            if ($Delete) { @{ Key = 'to-delete'; Label = 'To delete'; Kind = 'Count'; Value = $Totals.Delete } }
            if ($StoreRead) { @{ Key = 'pending'; Label = 'On the pending list'; Kind = 'Count'; Value = $PendingRows.Count } }
            @{ Key = 'failed'; Label = 'Failed actions'; Kind = 'Count'; Value = $FailedObjects.Count }
            if ($Move) { @{ Key = 'to-move'; Label = 'To move'; Kind = 'Count'; Value = $Totals.Move } }
            if ($Disable) { @{ Key = 'disabled'; Label = 'Disabled in this run'; Kind = 'Count'; Value = $Completed.Disable } }
            if ($Move) { @{ Key = 'moved'; Label = 'Moved in this run'; Kind = 'Count'; Value = $Completed.Move } }
            if ($Delete) { @{ Key = 'deleted'; Label = 'Deleted in this run'; Kind = 'Count'; Value = $Completed.Delete } }
            @{ Key = 'computers-read'; Label = 'Computers read'; Kind = 'Count'; Value = $ComputerRows.Count }
            @{ Key = 'computers-enabled'; Label = 'Enabled computers'; Kind = 'Count'; Value = $CountEnabled }
        )
        $FigureNames = @($Package['Figure'].Key)
        $Package['History'] = @(Get-RunPackageTrend -Action $HistoryActions -Before $Started -Figure $FigureNames)
        $Package['Finding'] = @(
            if ($FailedObjects.Count) { @{ Id = 'computer-cleanup-failed'; Severity = 'High'; Area = 'Cleanup'; Title = 'Cleanup actions failed'; Detail = 'The cleanup tried to change these computers and at least one step did not succeed.'; Fix = 'Check the error of each computer and the permissions of the account that runs the cleanup.'; Objects = $FailedObjects.ToArray() } }
            if ($Selected.Disable.Count) { @{ Id = 'computers-to-disable'; Severity = 'Medium'; Area = 'Stale computers'; Title = 'Stale computers to disable'; Detail = 'These computers match the rules for disabling and are still waiting for it.'; Fix = 'Review the computers, exclude those still in use, and let the cleanup disable the rest.'; Objects = $Selected.Disable.ToArray() } }
            if ($Selected.Move.Count) { @{ Id = 'computers-to-move'; Severity = 'Low'; Area = 'Stale computers'; Title = 'Stale computers to move'; Detail = 'These computers match the rules for moving and are still waiting for it.'; Fix = 'Let the cleanup move them to the configured organizational unit.'; Objects = $Selected.Move.ToArray() } }
            if ($Selected.Delete.Count) { @{ Id = 'computers-to-delete'; Severity = 'Medium'; Area = 'Stale computers'; Title = 'Stale computers to delete'; Detail = 'These computers match the rules for deletion and are still waiting for it.'; Fix = 'Review the computers and let the cleanup delete them.'; Objects = $Selected.Delete.ToArray() } }
            if ($ProtectedObjects.Count) { @{ Id = 'computers-protected-from-deletion'; Severity = 'Low'; Area = 'Stale computers'; Title = 'Protection from accidental deletion blocks the cleanup'; Detail = 'These stale computers are protected from accidental deletion, so they are not moved or deleted unless the cleanup may remove the protection.'; Fix = 'Remove the protection, or run the cleanup with RemoveProtectedFromAccidentalDeletionFlag.'; Objects = $ProtectedObjects.ToArray() } }
        )
    }

    $ActionColumns = @(ConvertTo-RunPackageColumn -Tones @{ result = $Style.ResultTones } -Definition ([ordered] @{
                name = 'Text|Computer'; action = 'Text|Action'; result = 'Text|Result'; actionAt = 'DateTime|When'; error = 'Text|Error'; reason = 'Text|Why it was selected'; lastLogon = 'DateTime|Last logon'; passwordLastSet = 'DateTime|Password last set'
                domain = 'Text|Domain'; operatingSystem = 'Text|Operating system'
                organizationalUnit = 'Text|Organizational unit'; distinguishedName = 'Text|Distinguished name'; distinguishedNameAfterMove = 'Text|Distinguished name after the move'; objectGuid = 'Text|Object GUID'
            }))
    $ActionFilters = 'result', 'action', 'domain'
    $DecisionRank = @{ Delete = 1; Move = 2; Disable = 3; 'Already disabled' = 4; Keep = 5 }
    $HistoryRows.Reverse()
    $Package['Dataset'] = @(Select-RunPackageDataset -Dataset @(
            if ($StoreRead) {
                @{
                    Key = 'pending-computers'; ObjectKind = 'computer'; Title = 'Pending computers'; Description = 'Computers that were disabled or moved and wait for the next step. Due means that the waiting period is over; the other rules still apply.'
                    Filters = 'isDue', 'nextAction', 'lastAction', 'domain'
                    Columns = @(ConvertTo-RunPackageColumn -Definition ([ordered] @{
                                name = 'Text|Computer'; nextAction = 'Text|Next step'; dueAt = 'DateTime|Due'; isDue = 'Boolean|Is due'; addedAt = 'DateTime|Added to the list'; daysPending = 'Number|Days on the list'
                                lastAction = 'Text|Last action'; reason = 'Text|Why it was selected'; domain = 'Text|Domain'; operatingSystem = 'Text|Operating system'; lastLogon = 'DateTime|Last logon'
                                passwordLastSet = 'DateTime|Password last set'; organizationalUnit = 'Text|Organizational unit'; distinguishedName = 'Text|Distinguished name'; objectGuid = 'Text|Object GUID'
                            }))
                    Rows = ConvertTo-RunPackageOrder -Rows $PendingRows -Rank { 0 } -Weight { param($Row) if ($Row['dueAt']) { ($Row['dueAt'] - [DateTime]::new(2000, 1, 1)).TotalMinutes } else { 9999999999 } }
                }
            }
            @{
                Key = 'actions'; ObjectKind = 'computer'; Title = 'Actions in this run'; Description = 'What this run did or previewed, with the result and the error. Empty for a report-only run.'
                Filters = $ActionFilters; Columns = $ActionColumns
                Rows = ConvertTo-RunPackageOrder -Rows $ActionRows -Rank $Style.GetResultRank
            }
            @{
                Key = 'computers'; ObjectKind = 'computer'; Title = 'Computers'; Description = 'Every computer the run read, with the values it was judged by, the decision and the reason.'
                Filters = 'decision', 'result', 'onPendingList', 'protected', 'domain'
                Columns = @(ConvertTo-RunPackageColumn -Tones @{ result = $Style.ResultTones; decision = @{ Delete = 'Warning'; Move = 'Warning'; Disable = 'Warning' } } -Definition ([ordered] @{
                            name = 'Text|Computer'; decision = 'Text|Decision'; reason = 'Text|Reason'; result = 'Text|Result in this run'
                            lastLogon = 'DateTime|Last logon'; lastLogonDays = 'Number|Days since last logon'; passwordLastSet = 'DateTime|Password last set'; passwordAgeDays = 'Number|Password age in days'
                            enabled = 'Boolean|Enabled'; onPendingList = 'Boolean|On the pending list'; operatingSystem = 'Text|Operating system'; operatingSystemVersion = 'Text|Operating system version'; domain = 'Text|Domain'; organizationalUnit = 'Text|Organizational unit'
                            protected = 'Boolean|Protected from accidental deletion'; azureLastSeen = 'DateTime|Last seen in Entra ID'; azureLastSync = 'DateTime|Last synchronized to Entra ID'; azureOwner = 'Text|Entra ID owner'
                            intuneLastSeen = 'DateTime|Last seen in Intune'; intuneUser = 'Text|Intune user'; jamfLastContact = 'DateTime|Last contact with Jamf'
                            dnsHostName = 'Text|DNS name'; samAccountName = 'Text|Account name'; managedBy = 'Text|Managed by'; description = 'Text|Description'; servicePrincipalNames = 'Text|Service principal names'
                            logonCount = 'Number|Logon count'; created = 'DateTime|Created'; changed = 'DateTime|Changed'; distinguishedName = 'Text|Distinguished name'; objectGuid = 'Text|Object GUID'
                        }))
                Rows = ConvertTo-RunPackageOrder -Rows $ComputerRows -Rank {
                    param($Row)
                    if ($Row['result'] -in $FailedResults) { 0 } elseif ($DecisionRank.ContainsKey([string] $Row.decision)) { $DecisionRank[[string] $Row.decision] } else { 6 }
                } -Weight {
                    param($Row)
                    # The computers that were inactive for the longest time first. A computer that never logged on comes before them.
                    if ($null -eq $Row['lastLogonDays']) { 0 } else { 1000000 - $Row['lastLogonDays'] }
                }
            }
            if ($StoreRead) {
                @{ Key = 'history'; ObjectKind = 'computer'; Title = 'History'; Description = "Every stored action of earlier runs and of this run, including previews, newest first.$($HistoryKept.Note)"; Filters = $ActionFilters; Columns = $ActionColumns; Rows = ConvertTo-RunPackageOrder -Rows $HistoryRows -Rank { 0 } -Weight $Style.GetNewestFirst }
            }
            @{
                Key = 'domains'; Title = 'Domains'; Description = 'Which domains were read, and from which domain controller.'; Filters = 'status'
                Columns = @(ConvertTo-RunPackageColumn -Tones @{ status = @{ Failed = 'Danger'; Succeeded = 'Success' } } -Definition ([ordered] @{ domain = 'Text|Domain'; status = 'Text|Status'; computers = 'Number|Computers'; server = 'Text|Domain controller'; attempts = 'Number|Query attempts'; error = 'Text|Error' }))
                Rows = @(foreach ($Domain in $Report.Keys | Sort-Object -Property { $Report[$_].QueryStatus -eq 'Succeeded' }, { $_ }) {
                        $Row = @{ domain = $Domain; status = [string] $Report[$Domain].QueryStatus; server = $Report[$Domain].Server; attempts = $Report[$Domain].QueryAttempts; error = ConvertTo-RunPackageText -Value $Report[$Domain].QueryError }
                        if ($Report[$Domain].QueryStatus -eq 'Succeeded') { $Row['computers'] = $Report[$Domain].ComputerCount }
                        $Row
                    })
            }
        ))
    $Package
}
