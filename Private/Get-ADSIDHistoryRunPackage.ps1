function Get-ADSIDHistoryRunPackage {
    <#
    .SYNOPSIS
    Collects the data of one SID history cleanup run for its run package.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Output,
        # The result of Get-SIDHistoryObjectGuid.
        [Parameter(Mandatory)][System.Collections.IDictionary] $ObjectGuids,
        [AllowNull()][object] $ObjectsToProcess,
        [System.Collections.IDictionary] $Decisions = @{},
        [AllowNull()][object] $CurrentRun,
        [AllowNull()][object] $History,
        [string] $RunMode,
        [bool] $LimitReached,
        [AllowNull()][object] $ReadErrors,
        [Parameter(Mandatory)][DateTime] $Started
    )

    $Style = Get-RunPackageStyle
    $Gaps = [System.Collections.Generic.List[string]]::new()
    $SeenErrors = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($ReadError in $ReadErrors) {
        $Message = ConvertTo-RunPackageText -Value "SID history could not be read completely. $ReadError"
        if ($SeenErrors.Add($Message)) { $Gaps.Add($Message) }
    }

    foreach ($Message in $ObjectGuids.Errors) { $Gaps.Add((ConvertTo-RunPackageText -Value $Message)) }
    $Guids = $ObjectGuids.Guids
    $Objects = @($Output['All'] | Where-Object { $null -ne $_ })
    $GetGuid = {
        param([string] $DistinguishedName)
        $Guid = $null
        if ($DistinguishedName -and $Guids.TryGetValue($DistinguishedName, [ref] $Guid)) { $Guid }
    }
    $GetSidDomain = {
        param([string] $Sid)
        $DomainSid = $Sid -replace '-\d+$'
        $Known = if ($Output['DomainSIDs'] -and $DomainSid) { $Output['DomainSIDs'][$DomainSid] }
        if ($Known) { $Known.Domain } else { $DomainSid }
    }

    $DoneResults = 'Completed', 'Completed with issue'
    $FailedResults = 'Failed', 'Completed with issue'
    # Only these can be enabled or disabled.
    $AccountClasses = 'user', 'computer', 'inetOrgPerson', 'msDS-ManagedServiceAccount', 'msDS-GroupManagedServiceAccount'
    $ActionRows = [System.Collections.Generic.List[object]]::new()
    $FailedObjects = [ordered] @{}
    $Removed = 0
    $FailedActions = 0
    $RemovedPerObject = @{}
    $RemovedSids = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $NewActionRow = {
        param([PSObject] $Record, [string] $Sid)
        $Result = switch ([string] $Record.ActionStatus) {
            'Success' {
                # Remove-ADSIDHistory checks each entry after its removal. An entry that is still there was not removed.
                if ($Record.VerificationError -like '*is still present after the removal call*') { 'Failed' } elseif ($Record.VerificationError) { 'Completed with issue' } else { 'Completed' }
            }
            'Failed' { 'Failed' }
            'WhatIf' { 'WhatIf preview' }
            'Skipped' { 'Skipped' }
            default { 'Unknown result' }
        }
        [ordered] @{
            name              = ConvertTo-RunPackageText -Value $Record.ObjectName -MaximumLength 512
            sid               = $Sid
            sidDomain         = & $GetSidDomain $Sid
            result            = $Result
            actionAt          = $Record.ActionDate
            error             = ConvertTo-RunPackageText -Value @($Record.ActionError, $Record.VerificationError)
            domain            = $Record.ObjectDomain
            distinguishedName = ConvertTo-RunPackageText -Value $Record.ObjectDN
            objectGuid        = & $GetGuid $Record.ObjectDN
        }
    }
    foreach ($Record in $CurrentRun) {
        if ($null -eq $Record -or -not $Record.SIDAttempted) { continue }
        $Row = & $NewActionRow $Record ([string] $Record.SIDAttempted)
        $ActionRows.Add($Row)
        $Key = [string] $Record.ObjectDN
        if ($Row.result -in $DoneResults) { $Removed++; $RemovedPerObject[$Key] = 1 + [int] $RemovedPerObject[$Key]; $null = $RemovedSids.Add("$($Row.sid)|$Key") }
        if ($Row.result -in $FailedResults) {
            $FailedActions++
            if (-not $FailedObjects.Contains($Key)) {
                $FailedObjects[$Key] = @{ Name = $Row.name; Kind = 'directory object'; ObjectGuid = $Row.objectGuid; Domain = $Row.domain; Reason = "$($Row.sid): $($Row.error)" }
            }
        }
    }

    # One object can be selected once for each SID domain.
    $Targeted = @{}
    $TargetedCount = 0
    foreach ($Item in $ObjectsToProcess) {
        if ($null -eq $Item) { continue }
        $Key = [string] $Item.Object.DistinguishedName
        if (-not $Targeted.ContainsKey($Key)) { $Targeted[$Key] = [System.Collections.Generic.List[string]]::new() }
        foreach ($Sid in $Item.SIDHistoryToRemove) { $Targeted[$Key].Add([string] $Sid); $TargetedCount++ }
    }

    $ObjectRows = [System.Collections.Generic.List[object]]::new()
    $Waiting = [System.Collections.Generic.List[object]]::new()
    $Unselected = [System.Collections.Generic.List[object]]::new()
    $EntryCount = 0
    foreach ($Object in $Objects) {
        $Key = [string] $Object.DistinguishedName
        $Entries = @($Object.SIDHistory).Count
        $EntryCount += $Entries
        $ToRemove = if ($Targeted.ContainsKey($Key)) { $Targeted[$Key].Count } else { 0 }
        $Reasons = [System.Collections.Generic.List[string]]::new()
        if ($ToRemove) { $Reasons.Add("$ToRemove of $Entries entries match the cleanup rules.") }
        if ($Decisions.Contains($Key)) {
            foreach ($SidDomain in $Decisions[$Key].Keys) {
                $Known = if ($Output['DomainSIDs']) { $Output['DomainSIDs'][$SidDomain] }
                $Reasons.Add("$(if ($Known) { $Known.Domain } else { $SidDomain }): $($Decisions[$Key][$SidDomain])")
            }
        }
        if ($Reasons.Count -eq 0) { $Reasons.Add($(if ($LimitReached) { 'Not evaluated, because the object limit of this run was reached.' } else { 'Not evaluated in this run.' })) }
        $Row = [ordered] @{
            name              = ConvertTo-RunPackageText -Value $(if ($Object.Name) { $Object.Name } else { $Object.SamAccountName }) -MaximumLength 512
            decision          = if ($ToRemove -and $ToRemove -ge $Entries) { 'Remove all' } elseif ($ToRemove) { 'Remove some' } elseif ($Decisions.Contains($Key)) { 'Keep' } else { 'Not evaluated' }
            reason            = ConvertTo-RunPackageText -Value ($Reasons -join ' ')
            entries           = $Entries
            entriesToRemove   = $ToRemove
            entriesRemoved    = [int] $RemovedPerObject[$Key]
            objectType        = [string] @($Object.ObjectClass)[-1]
            enabled           = $(if (@($Object.ObjectClass)[-1] -in $AccountClasses) { $Object.Enabled })
            sidDomains        = ConvertTo-RunPackageText -Value $Object.DomainsExpanded
            internalEntries   = @($Object.Internal | Where-Object { $_ }).Count
            externalEntries   = @($Object.External | Where-Object { $_ }).Count
            unknownEntries    = @($Object.Unknown | Where-Object { $_ }).Count
            sidHistory        = ConvertTo-RunPackageText -Value $Object.SIDHistory
            lastLogon         = $Object.LastLogon
            passwordLastSet   = $Object.PasswordLastSet
            created           = $Object.WhenCreated
            changed           = $Object.WhenChanged
            domain            = $Object.Domain
            samAccountName    = ConvertTo-RunPackageText -Value $Object.SamAccountName
            userPrincipalName = ConvertTo-RunPackageText -Value $Object.UserPrincipalName
            distinguishedName = ConvertTo-RunPackageText -Value $Key
            objectGuid        = & $GetGuid $Key
        }
        $ObjectRows.Add($Row)
        $Item = @{ Name = $Row.name; Kind = $(if ($Row.objectType) { $Row.objectType } else { 'directory object' }); ObjectGuid = $Row.objectGuid; Domain = $Row.domain; Reason = $Row.reason }
        if ($ToRemove -gt $Row.entriesRemoved) { $Waiting.Add($Item) }
        elseif ($Object.Unknown | Where-Object { $_ -and -not $RemovedSids.Contains("$_|$Key") }) { $Unselected.Add($Item) }
    }

    $SidDomainRows = [System.Collections.Generic.List[object]]::new()
    foreach ($Key in $Output.Keys) {
        if ($Key -in 'Statistics', 'Trusts', 'DomainSIDs', 'DuplicateSIDs', 'All') { continue }
        $Known = if ($Output['DomainSIDs']) { $Output['DomainSIDs'][$Key] }
        $Entries = 0
        foreach ($Object in $Output[$Key]) { foreach ($Sid in $Object.SIDHistory) { if ($Sid -like "$Key-*") { $Entries++ } } }
        $SidDomainRows.Add([ordered] @{
                name      = if ($Known) { $Known.Domain } else { [string] $Key }
                type      = if (-not $Known) { 'Unknown' } elseif ($Known.Type -eq 'Domain') { 'Internal' } elseif ($Known.Type -eq 'Trust') { 'External' } else { [string] $Known.Type }
                objects   = @($Output[$Key]).Count
                entries   = $Entries
                domainSid = [string] $Key
            })
    }

    $HistoryRows = [System.Collections.Generic.List[object]]::new()
    $HistoryActions = [System.Collections.Generic.List[object]]::new()
    $HistoryKept = Select-RunPackageHistory -History $History
    foreach ($Record in $HistoryKept.Records) {
        $Row = & $NewActionRow $Record ([string] $Record.SID)
        $HistoryRows.Add($Row)
        $HistoryActions.Add([PSCustomObject] @{ Date = $Record.ActionDate; Key = 'entries-removed'; Done = $Row.result -in $DoneResults; Failed = $Row.result -in $FailedResults })
    }

    $Description = Get-RunPackagePage -Name 'SIDHistory'
    $Figures = @(
        @{ Key = 'to-remove'; Label = 'Entries to remove'; Kind = 'Count'; Value = $TargetedCount }
        @{ Key = 'failed'; Label = 'Failed actions'; Kind = 'Count'; Value = $FailedActions }
        @{ Key = 'entries-removed'; Label = 'Entries removed in this run'; Kind = 'Count'; Value = $Removed }
        @{ Key = 'objects-with-sid-history'; Label = 'Objects with SID history'; Kind = 'Count'; Value = $ObjectRows.Count }
        @{ Key = 'objects-to-clean'; Label = 'Objects to clean'; Kind = 'Count'; Value = $Targeted.Count }
        @{ Key = 'entries'; Label = 'SID history entries'; Kind = 'Count'; Value = $EntryCount }
        @{ Key = 'sid-domains'; Label = 'Source domains'; Kind = 'Count'; Value = $SidDomainRows.Count }
    )
    $ActionFilters = 'result', 'sidDomain', 'domain'
    # A table can name one kind of object only when all of its rows are that kind.
    $ObjectTypes = @($ObjectRows.objectType | Select-Object -Unique)
    $ObjectKind = if ($ObjectTypes.Count -eq 1 -and $ObjectTypes[0] -in 'user', 'computer', 'group') { $ObjectTypes[0].ToLowerInvariant() }
    $HistoryRows.Reverse()
    $ActionColumns = @(ConvertTo-RunPackageColumn -Tones @{ result = $Style.ResultTones } -Definition ([ordered] @{
                name = 'Text|Object'; sid = 'Text|SID history entry'; sidDomain = 'Text|Source domain'; result = 'Text|Result'; actionAt = 'DateTime|When'; error = 'Text|Error'
                domain = 'Text|Domain'; distinguishedName = 'Text|Distinguished name'; objectGuid = 'Text|Object GUID'
            }))
    @{
        ProviderId = $Description.ProviderId
        Title      = $Description.Title
        Page       = $Description.Page
        RunMode    = $RunMode
        Scope      = @($ForestInformation['Domains'])
        Gap        = $Gaps.ToArray()
        Verdict    = if ($RunMode -eq 'Applied') {
            "$($ObjectRows.Count) objects have SID history. $TargetedCount of $EntryCount entries match the cleanup rules, $Removed were removed in this run and $FailedActions had a problem."
        } else {
            "$($ObjectRows.Count) objects have SID history. $TargetedCount of $EntryCount entries match the cleanup rules. This run was not allowed to change anything."
        }
        Figure     = $Figures
        # Every entry has its own time, so entries less than an hour apart belong to one run.
        History    = @(Get-RunPackageTrend -Action $HistoryActions -Before $Started -Figure $Figures.Key -MaximumGap ([TimeSpan]::FromHours(1)))
        Finding    = @(
            if ($FailedObjects.Count) { @{ Id = 'sid-history-cleanup-failed'; Severity = 'High'; Area = 'Cleanup'; Title = 'SID history could not be removed'; Detail = 'The cleanup tried to remove entries from these objects and at least one is still there or could not be verified.'; Fix = 'Check the error of each object. Removing SID history needs permission to change the attribute on a writable domain controller.'; Objects = @($FailedObjects.Values) } }
            if ($Waiting.Count) { @{ Id = 'sid-history-to-remove'; Severity = 'Medium'; Area = 'SID history'; Title = 'SID history to remove'; Detail = 'These objects have SID history entries that match the cleanup rules and are still there. An entry gives its object the access of the old account.'; Fix = 'Check that no resource still depends on the old SIDs, and let the cleanup remove the entries.'; Objects = $Waiting.ToArray() } }
            if ($Unselected.Count) { @{ Id = 'sid-history-unknown-domain'; Severity = 'Low'; Area = 'SID history'; Title = 'SID history from unknown domains'; Detail = 'These entries come from domains that are neither in the forest nor trusted, and this run did not select them.'; Fix = 'Find out where the entries come from and include the type Unknown when they are no longer needed.'; Objects = $Unselected.ToArray() } }
        )
        Dataset    = @(Select-RunPackageDataset -Dataset @(
                @{
                    Key = 'actions'; ObjectKind = $ObjectKind; Title = 'Actions in this run'; Description = 'Each SID history entry this run removed or previewed, with the result and the error. Empty for a report-only run.'
                    Filters = $ActionFilters; Columns = $ActionColumns
                    Rows = ConvertTo-RunPackageOrder -Rows $ActionRows -Rank $Style.GetResultRank
                }
                @{
                    Key = 'objects'; ObjectKind = $ObjectKind; Title = 'Objects with SID history'; Description = 'Every object that carries SID history, with the decision and the reason.'
                    Filters = 'decision', 'objectType', 'domain'
                    Columns = @(ConvertTo-RunPackageColumn -Tones @{ decision = @{ 'Remove all' = 'Warning'; 'Remove some' = 'Warning' } } -Definition ([ordered] @{
                                name = 'Text|Object'; decision = 'Text|Decision'; reason = 'Text|Reason'; entries = 'Number|Entries'; entriesToRemove = 'Number|Entries to remove'; entriesRemoved = 'Number|Entries removed in this run'; sidDomains = 'Text|Source domains'; lastLogon = 'DateTime|Last logon'
                                objectType = 'Text|Type'; enabled = 'Boolean|Enabled'; internalEntries = 'Number|From this forest'; externalEntries = 'Number|From trusted domains'; unknownEntries = 'Number|From unknown domains'
                                passwordLastSet = 'DateTime|Password last set'; created = 'DateTime|Created'; changed = 'DateTime|Changed'; domain = 'Text|Domain'
                                samAccountName = 'Text|Account name'; userPrincipalName = 'Text|User principal name'; sidHistory = 'Text|SID history'; distinguishedName = 'Text|Distinguished name'; objectGuid = 'Text|Object GUID'
                            }))
                    Rows = ConvertTo-RunPackageOrder -Rows $ObjectRows -Rank {
                        param($Row)
                        if ($FailedObjects.Contains([string] $Row.distinguishedName)) { 0 } elseif ($Row.entriesToRemove -gt $Row.entriesRemoved) { 1 } elseif ($Row.unknownEntries) { 2 } else { 3 }
                    } -Weight { param($Row) 1000000 - $Row.entries }
                }
                @{
                    Key = 'sid-domains'; Title = 'Source domains'; Description = 'The domains the SID history entries come from.'; Filters = 'type'
                    Columns = @(ConvertTo-RunPackageColumn -Tones @{ type = @{ Unknown = 'Warning' } } -Definition ([ordered] @{ name = 'Text|Source domain'; type = 'Text|Type'; objects = 'Number|Objects'; entries = 'Number|Entries'; domainSid = 'Text|Domain SID' }))
                    Rows = ConvertTo-RunPackageOrder -Rows $SidDomainRows -Rank { param($Row) if ($Row.type -eq 'Unknown') { 0 } else { 1 } } -Weight { param($Row) 1000000 - $Row.entries }
                }
                @{ Key = 'history'; Title = 'History'; Description = "Every stored action of earlier runs and of this run, including previews, newest first.$($HistoryKept.Note)"; Filters = $ActionFilters; Columns = $ActionColumns; Rows = ConvertTo-RunPackageOrder -Rows $HistoryRows -Rank { 0 } -Weight $Style.GetNewestFirst }
            ))
    }
}
