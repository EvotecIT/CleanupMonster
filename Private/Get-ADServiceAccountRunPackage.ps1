function Get-ADServiceAccountRunPackage {
    <#
    .SYNOPSIS
    Collects the data of one service account cleanup run for its run package.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary] $Report,
        [AllowNull()][Array] $Selected,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Decisions,
        [AllowNull()][Array] $CurrentRun,
        [string] $RunMode,
        [bool] $Disable,
        [bool] $Delete
    )

    $Now = Get-Date
    $Style = Get-RunPackageStyle
    $Gaps = [System.Collections.Generic.List[string]]::new()
    $Domains = [System.Collections.Generic.List[string]]::new()
    foreach ($Domain in $Report.Keys) {
        $HasAccounts = @($Report[$Domain]['Accounts']).Count -gt 0
        if ($Report[$Domain]['QueryError']) {
            $Problem = if ($HasAccounts) { 'could only be read in part' } else { 'could not be read' }
            $Gaps.Add((ConvertTo-RunPackageText -Value "Domain $Domain $Problem. $($Report[$Domain]['QueryError'])"))
        }
        if ($HasAccounts -or -not $Report[$Domain]['QueryError']) { $Domains.Add($Domain) }
    }

    $AccountTypes = @{ 'msDS-GroupManagedServiceAccount' = 'Group managed'; 'msDS-ManagedServiceAccount' = 'Standalone managed'; 'msDS-DelegatedManagedServiceAccount' = 'Delegated managed' }
    $GetIdentity = {
        param([PSObject] $Account)
        $ObjectClass = [string] @($Account.ObjectClass)[-1]
        [ordered] @{
            name        = ConvertTo-RunPackageText -Value $(if ($Account.Name) { $Account.Name } else { ([string] $Account.SamAccountName).TrimEnd('$') }) -MaximumLength 512
            domain      = $Account.DomainName
            objectGuid  = $(if ($Account.ObjectGUID) { ([guid] $Account.ObjectGUID).ToString('D') })
            accountType = if ($AccountTypes.ContainsKey($ObjectClass)) { $AccountTypes[$ObjectClass] } else { $ObjectClass }
        }
    }

    # A report-only run returns the accounts it would have handled. Those are decisions, not actions.
    $ActionRows = [System.Collections.Generic.List[object]]::new()
    $FailedObjects = [System.Collections.Generic.List[object]]::new()
    $Results = @{}
    $Completed = @{ Disable = 0; Delete = 0 }
    foreach ($Record in $CurrentRun) {
        if ($null -eq $Record -or [string] $Record.ActionStatus -eq 'ReportOnly') { continue }
        $HasError = -not [string]::IsNullOrWhiteSpace([string] $Record.ActionComment)
        $Result = switch ([string] $Record.ActionStatus) {
            'True' { 'Completed' }
            'False' { 'Failed' }
            'WhatIf' { if ($HasError) { 'WhatIf error' } else { 'WhatIf preview' } }
            'Skipped' { 'Skipped' }
            default { 'Unknown result' }
        }
        $Row = & $GetIdentity $Record
        $Row['action'] = [string] $Record.Action
        $Row['result'] = $Result
        $Row['error'] = ConvertTo-RunPackageText -Value $Record.ActionComment
        $Row['actionAt'] = $Record.ActionDate
        $Row['reason'] = ConvertTo-RunPackageText -Value (ConvertTo-RunPackageReason -Value $Record.SelectionReason)
        $Row['distinguishedName'] = ConvertTo-RunPackageText -Value $Record.DistinguishedName
        $ActionRows.Add($Row)
        $Results[[string] $Record.DistinguishedName] = $Result
        if ($Result -eq 'Completed') { $Completed[[string] $Record.Action]++ }
        if ($Result -eq 'Failed') {
            $FailedObjects.Add(@{ Name = $Row.name; Kind = 'service account'; ObjectGuid = $Row.objectGuid; Domain = $Row.domain; Reason = "$($Row.action): $($Row.error)" })
        }
    }

    $SelectedByName = @{}
    foreach ($Account in $Selected) { if ($null -ne $Account) { $SelectedByName[[string] $Account.DistinguishedName] = $Account } }
    $Waiting = @{ Disable = [System.Collections.Generic.List[object]]::new(); Delete = [System.Collections.Generic.List[object]]::new() }
    $Totals = @{ Disable = 0; Delete = 0 }
    $AccountRows = [System.Collections.Generic.List[object]]::new()
    foreach ($Domain in $Domains) {
        foreach ($Account in $Report[$Domain]['Accounts']) {
            if ($null -eq $Account) { continue }
            $Key = [string] $Account.DistinguishedName
            $Choice = $SelectedByName[$Key]
            $Reason = if ($Choice) {
                ConvertTo-RunPackageReason -Value $Choice.SelectionReason
            } else {
                @(foreach ($Stage in 'Disable', 'Delete') { if ($Decisions[$Stage].Contains($Key)) { "${Stage}: $($Decisions[$Stage][$Key])" } }) -join ' '
            }
            $Row = & $GetIdentity $Account
            $Row['decision'] = if ($Choice) { [string] $Choice.Action } else { 'Keep' }
            $Row['reason'] = ConvertTo-RunPackageText -Value $Reason
            $Row['result'] = $Results[$Key]
            $Row['enabled'] = $Account.Enabled
            $Row['lastLogon'] = $Account.LastLogonDate
            if ($Account.LastLogonDate) { $Row['lastLogonDays'] = (New-TimeSpan -Start $Account.LastLogonDate -End $Now).Days }
            $Row['passwordLastSet'] = $Account.PasswordLastSet
            if ($Account.PasswordLastSet) { $Row['passwordAgeDays'] = (New-TimeSpan -Start $Account.PasswordLastSet -End $Now).Days }
            $Row['created'] = $Account.WhenCreated
            if ($Row['accountType'] -eq 'Group managed') { $Row['passwordReaders'] = $Account.PrincipalsAllowedToRetrieveManagedPasswordCount }
            $Row['samAccountName'] = ConvertTo-RunPackageText -Value $Account.SamAccountName
            $Row['distinguishedName'] = ConvertTo-RunPackageText -Value $Key
            $AccountRows.Add($Row)
            if ($Choice) {
                $Totals[[string] $Choice.Action]++
                if ($Row['result'] -ne 'Completed') {
                    $Waiting[[string] $Choice.Action].Add(@{ Name = $Row.name; Kind = 'service account'; ObjectGuid = $Row.objectGuid; Domain = $Row.domain; Reason = $Row.reason })
                }
            }
        }
    }

    $Description = Get-RunPackagePage -Name 'ServiceAccounts'
    $SelectedCount = $Totals.Disable + $Totals.Delete
    $Package = @{
        ProviderId = $Description.ProviderId
        Title      = $Description.Title
        Page       = $Description.Page
        RunMode    = $RunMode
        Scope      = $Domains.ToArray()
        Gap        = $Gaps.ToArray()
        Verdict    = if ($RunMode -eq 'Applied') {
            "$SelectedCount of $($AccountRows.Count) service accounts match the cleanup rules. $($Completed.Disable + $Completed.Delete) were handled in this run and $($FailedObjects.Count) failed."
        } else {
            "$SelectedCount of $($AccountRows.Count) service accounts match the cleanup rules. This run was not allowed to change anything."
        }
    }
    if ($Domains.Count -eq 0) {
        $Package['State'] = 'Failed'
        $Package['StateReason'] = 'No domain could be read.'
        $Package['Verdict'] = 'The run stopped before it had a result.'
    } else {
        $Package['Figure'] = @(
            if ($Disable) { @{ Key = 'to-disable'; Label = 'To disable'; Kind = 'Count'; Value = $Totals.Disable } }
            if ($Delete) { @{ Key = 'to-delete'; Label = 'To delete'; Kind = 'Count'; Value = $Totals.Delete } }
            @{ Key = 'failed'; Label = 'Failed actions'; Kind = 'Count'; Value = $FailedObjects.Count }
            if ($Disable) { @{ Key = 'disabled'; Label = 'Disabled in this run'; Kind = 'Count'; Value = $Completed.Disable } }
            if ($Delete) { @{ Key = 'deleted'; Label = 'Deleted in this run'; Kind = 'Count'; Value = $Completed.Delete } }
            @{ Key = 'accounts-read'; Label = 'Service accounts read'; Kind = 'Count'; Value = $AccountRows.Count }
        )
        $Package['Finding'] = @(
            if ($FailedObjects.Count) { @{ Id = 'service-account-cleanup-failed'; Severity = 'High'; Area = 'Cleanup'; Title = 'Cleanup actions failed'; Detail = 'The cleanup tried to change these service accounts and did not succeed.'; Fix = 'Check the error of each account and the permissions of the account that runs the cleanup.'; Objects = $FailedObjects.ToArray() } }
            if ($Waiting.Disable.Count) { @{ Id = 'service-accounts-to-disable'; Severity = 'Medium'; Area = 'Stale service accounts'; Title = 'Stale service accounts to disable'; Detail = 'These service accounts match the rules for disabling and are still waiting for it.'; Fix = 'Check that no service uses them, exclude those still needed, and let the cleanup disable the rest.'; Objects = $Waiting.Disable.ToArray() } }
            if ($Waiting.Delete.Count) { @{ Id = 'service-accounts-to-delete'; Severity = 'Medium'; Area = 'Stale service accounts'; Title = 'Stale service accounts to delete'; Detail = 'These service accounts match the rules for deletion and are still waiting for it.'; Fix = 'Check that no service uses them and let the cleanup delete them.'; Objects = $Waiting.Delete.ToArray() } }
        )
    }
    $DecisionRank = @{ Delete = 1; Disable = 2 }
    $Package['Dataset'] = @(Select-RunPackageDataset -Dataset @(
            @{
                Key = 'actions'; Title = 'Actions in this run'; Description = 'What this run did or previewed, with the result and the error. Empty for a report-only run.'; Filters = 'result', 'action', 'accountType', 'domain'
                Columns = @(ConvertTo-RunPackageColumn -Tones @{ result = $Style.ResultTones } -Definition ([ordered] @{
                            name = 'Text|Service account'; action = 'Text|Action'; result = 'Text|Result'; actionAt = 'DateTime|When'; error = 'Text|Error'; reason = 'Text|Why it was selected'
                            accountType = 'Text|Type'; domain = 'Text|Domain'; distinguishedName = 'Text|Distinguished name'; objectGuid = 'Text|Object GUID'
                        }))
                Rows = ConvertTo-RunPackageOrder -Rows $ActionRows -Rank $Style.GetResultRank
            }
            @{
                Key = 'service-accounts'; Title = 'Service accounts'; Description = 'Every managed service account the run read, with the values it was judged by, the decision and the reason.'; Filters = 'decision', 'result', 'accountType', 'domain'
                Columns = @(ConvertTo-RunPackageColumn -Tones @{ result = $Style.ResultTones; decision = @{ Disable = 'Warning'; Delete = 'Warning' } } -Definition ([ordered] @{
                            name = 'Text|Service account'; decision = 'Text|Decision'; reason = 'Text|Reason'; result = 'Text|Result in this run'
                            lastLogon = 'DateTime|Last logon'; lastLogonDays = 'Number|Days since last logon'; passwordLastSet = 'DateTime|Password last set'; passwordAgeDays = 'Number|Password age in days'; enabled = 'Boolean|Enabled'; accountType = 'Text|Type'
                            passwordReaders = 'Number|Principals that can retrieve the password'; created = 'DateTime|Created'; domain = 'Text|Domain'; samAccountName = 'Text|Account name'; distinguishedName = 'Text|Distinguished name'; objectGuid = 'Text|Object GUID'
                        }))
                Rows = ConvertTo-RunPackageOrder -Rows $AccountRows -Rank {
                    param($Row)
                    if ($Row['result'] -eq 'Failed') { 0 } elseif ($DecisionRank.ContainsKey([string] $Row.decision)) { $DecisionRank[[string] $Row.decision] } else { 3 }
                } -Weight {
                    param($Row)
                    if ($null -eq $Row['lastLogonDays']) { 0 } else { 1000000 - $Row['lastLogonDays'] }
                }
            }
        ))
    $Package
}
