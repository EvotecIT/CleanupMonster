function Invoke-ADServiceAccountsCleanup {
    <#
    .SYNOPSIS
    Cleans up stale Active Directory service accounts.

    .DESCRIPTION
    Enumerates managed service accounts in Active Directory and disables or deletes
    accounts based on inactivity or age criteria.
    Disable and delete selections are staged so the same account is not actioned twice in one run.
    The cmdlet also defaults to single-object safety limits unless you explicitly raise or remove them.

    .PARAMETER Forest
    Forest to use when connecting to Active Directory.

    .PARAMETER IncludeDomains
    List of domains to include in the process.

    .PARAMETER ExcludeDomains
    List of domains to exclude from the process.

    .PARAMETER IncludeAccounts
    Include only service accounts that match these names (supports wildcards).

    .PARAMETER ExcludeAccounts
    Exclude service accounts that match these names (supports wildcards).

    .PARAMETER Disable
    Enable disabling of matching service accounts.

    .PARAMETER Delete
    Enable deletion of matching service accounts.

    .PARAMETER DisableLastLogonDateMoreThan
    Disable accounts that have not logged on for the specified number of days.

    .PARAMETER DisablePasswordLastSetMoreThan
    Disable accounts where password has not been changed for the specified number of days.

    .PARAMETER DisableWhenCreatedMoreThan
    Disable accounts created more than the specified number of days ago.

    .PARAMETER DisableTreatMissingLastLogonDateAsStale
    Treat accounts with missing LastLogonDate as matching DisableLastLogonDateMoreThan.

    .PARAMETER DisableTreatMissingPasswordLastSetAsStale
    Treat accounts with missing PasswordLastSet as matching DisablePasswordLastSetMoreThan.

    .PARAMETER DisableTreatMissingWhenCreatedAsStale
    Treat accounts with missing WhenCreated as matching DisableWhenCreatedMoreThan.

    .PARAMETER DisableNoPrincipalsAllowedToRetrieveManagedPassword
    Disable only gMSA accounts with no principals allowed to retrieve the managed password.

    .PARAMETER DeleteLastLogonDateMoreThan
    Delete accounts that have not logged on for the specified number of days.

    .PARAMETER DeletePasswordLastSetMoreThan
    Delete accounts where password has not been changed for the specified number of days.

    .PARAMETER DeleteWhenCreatedMoreThan
    Delete accounts created more than the specified number of days ago.

    .PARAMETER DeleteTreatMissingLastLogonDateAsStale
    Treat accounts with missing LastLogonDate as matching DeleteLastLogonDateMoreThan.

    .PARAMETER DeleteTreatMissingPasswordLastSetAsStale
    Treat accounts with missing PasswordLastSet as matching DeletePasswordLastSetMoreThan.

    .PARAMETER DeleteTreatMissingWhenCreatedAsStale
    Treat accounts with missing WhenCreated as matching DeleteWhenCreatedMoreThan.

    .PARAMETER DeleteNoPrincipalsAllowedToRetrieveManagedPassword
    Delete only gMSA accounts with no principals allowed to retrieve the managed password.

    .PARAMETER DisableLimit
    Limit the number of service accounts that will be disabled. 0 = unlimited. Default is 1.

    .PARAMETER DeleteLimit
    Limit the number of service accounts that will be deleted. 0 = unlimited. Default is 1.

    .PARAMETER SafetyADLimit
    Stops processing if the number of discovered service accounts is less than the specified limit.

    .PARAMETER ReportOnly
    Only report accounts that would be processed.

    .PARAMETER ReportPath
    Path to save optional HTML report.

    .PARAMETER ShowHTML
    Show HTML report in a browser.

    .PARAMETER Online
    Use online resources (CDN) for HTML report.

    .PARAMETER WhatIfDisable
    Shows what would happen if accounts were disabled.

    .PARAMETER WhatIfDelete
    Shows what would happen if accounts were deleted.

    .PARAMETER DontWriteToEventLog
    Prevents writing cleanup events to the Windows event log.

    .PARAMETER Suppress
    Suppresses returning the export object to the pipeline.

    .PARAMETER LogPath
    Path to a log file. When omitted, file logging is not enabled.

    .PARAMETER LogMaximum
    Maximum number of rotated log files to keep. Default is 5.

    .PARAMETER LogShowTime
    Includes timestamps in log output.

    .PARAMETER LogTimeFormat
    Date/time format used when LogShowTime is enabled.

    .PARAMETER RunPackagePath
    Folder for run packages. When set, the data behind the report is written there as a run package, which TestimoX Service
    can import. It is also written for report-only and WhatIf runs, and without ReportPath.
    All cleanup commands can use the same folder. A failed export is reported and never changes the cleanup.
    By default no package is written.

    .EXAMPLE
    Invoke-ADServiceAccountsCleanup -Disable -DisableLastLogonDateMoreThan 90 -ReportOnly -RunPackagePath 'C:\RunPackages' -Suppress

    Changes nothing, and saves the data of the run for TestimoX Service.

    .EXAMPLE
    Invoke-ADServiceAccountsCleanup -Disable -DisableLastLogonDateMoreThan 90 -ReportOnly

    Reports service accounts that would be disabled because they have not logged on for more than 90 days.

    .EXAMPLE
    Invoke-ADServiceAccountsCleanup -Delete -DeleteLastLogonDateMoreThan 180 -WhatIfDelete

    Previews deletion of service accounts that have not logged on for more than 180 days.

    .EXAMPLE
    Invoke-ADServiceAccountsCleanup -Disable -Delete -DisableLastLogonDateMoreThan 90 -DeleteLastLogonDateMoreThan 180 -DisableLimit 2 -DeleteLimit 1 -SafetyADLimit 10 -WhatIfDisable -WhatIfDelete

    Previews a staged disable/delete cleanup while limiting the number of accounts per action and requiring a minimum AD inventory count.

    .EXAMPLE
    $serviceAccounts = Invoke-ADServiceAccountsCleanup -Forest contoso.com -IncludeAccounts 'svc-*' -Disable -DisablePasswordLastSetMoreThan 120 -DisableLimit 5 -ReportPath C:\Reports\ServiceAccounts.html -ShowHTML
    $serviceAccounts.CurrentRun | Format-Table SamAccountName, Action, ActionStatus

    Disables up to five matching service accounts with old passwords, writes an HTML report, and returns the current run for review.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string] $Forest,
        [alias('Domain')][string[]] $IncludeDomains,
        [string[]] $ExcludeDomains,
        [string[]] $IncludeAccounts,
        [string[]] $ExcludeAccounts,
        [switch] $Disable,
        [switch] $Delete,
        [int] $DisableLastLogonDateMoreThan,
        [int] $DisablePasswordLastSetMoreThan,
        [int] $DisableWhenCreatedMoreThan,
        [switch] $DisableTreatMissingLastLogonDateAsStale,
        [switch] $DisableTreatMissingPasswordLastSetAsStale,
        [switch] $DisableTreatMissingWhenCreatedAsStale,
        [switch] $DisableNoPrincipalsAllowedToRetrieveManagedPassword,
        [int] $DisableLimit = 1,
        [int] $DeleteLastLogonDateMoreThan,
        [int] $DeletePasswordLastSetMoreThan,
        [int] $DeleteWhenCreatedMoreThan,
        [switch] $DeleteTreatMissingLastLogonDateAsStale,
        [switch] $DeleteTreatMissingPasswordLastSetAsStale,
        [switch] $DeleteTreatMissingWhenCreatedAsStale,
        [switch] $DeleteNoPrincipalsAllowedToRetrieveManagedPassword,
        [int] $DeleteLimit = 1,
        [nullable[int]] $SafetyADLimit,
        [switch] $ReportOnly,
        [string] $ReportPath,
        [switch] $ShowHTML,
        [switch] $Online,
        [switch] $WhatIfDisable,
        [switch] $WhatIfDelete,
        [switch] $DontWriteToEventLog,
        [switch] $Suppress,
        [string] $LogPath,
        [int] $LogMaximum = 5,
        [switch] $LogShowTime,
        [string] $LogTimeFormat,
        [string] $RunPackagePath
    )

    $RunStarted = Get-Date

    Set-LoggingCapabilities -LogPath $LogPath -LogMaximum $LogMaximum -ShowTime:$LogShowTime -TimeFormat $LogTimeFormat -ScriptPath $MyInvocation.ScriptName

    $Export = [ordered]@{
        Date    = Get-Date
        Version = Get-GitHubVersion -Cmdlet 'Invoke-ADServiceAccountsCleanup' -RepositoryOwner 'evotecit' -RepositoryName 'CleanupMonster'
        CurrentRun = @()
        History = @()
    }

    Write-Color -Text "[i] ", "Started process of cleaning up service accounts" -Color Yellow, White
    Write-Color -Text "[i] ", "Executed by: ", $Env:USERNAME, ' from domain ', $Env:USERDNSDOMAIN -Color Yellow, White, Green, White

    if ($WhatIfPreference) {
        if (-not $PSBoundParameters.ContainsKey('WhatIfDisable')) {
            $WhatIfDisable = $true
        }
        if (-not $PSBoundParameters.ContainsKey('WhatIfDelete')) {
            $WhatIfDelete = $true
        }
    }

    $RunPackageMode = if (-not $ReportOnly -and -not $WhatIfPreference -and (($Disable -and -not $WhatIfDisable) -or ($Delete -and -not $WhatIfDelete))) { 'Applied' } else { 'PlanAndReport' }
    $RunPackageSplat = @{
        Path           = $RunPackagePath
        Started        = $RunStarted
        ProductVersion = $MyInvocation.MyCommand.Version
    }
    $RunPackageFailureSplat = @{
        RunMode = $RunPackageMode
        Scope   = $IncludeDomains
        Page    = 'ServiceAccounts'
    }

    try {
        $ForestInformation = Get-WinADForestDetails -PreferWritable -Forest $Forest -IncludeDomains $IncludeDomains -ExcludeDomains $ExcludeDomains
    } catch {
        $ForestError = $_
        Write-Color -Text "[i] ", "Couldn't get forest. Terminating. Error: $($_.Exception.Message)." -Color Yellow, Red
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason "The forest could not be read. $($ForestError.Exception.Message)" } }
        return
    }

    if (-not $Disable -and -not $Delete) {
        Write-Color -Text "[i] ", "No action can be taken. Enable Disable and/or Delete." -Color Yellow, Red
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'No cleanup action was enabled.' } }
        return
    }

    $DisableHasSelectionCriteria = $DisableLastLogonDateMoreThan -gt 0 -or
        $DisablePasswordLastSetMoreThan -gt 0 -or
        $DisableWhenCreatedMoreThan -gt 0 -or
        $DisableNoPrincipalsAllowedToRetrieveManagedPassword.IsPresent -or
        $IncludeAccounts.Count -gt 0
    $DeleteHasSelectionCriteria = $DeleteLastLogonDateMoreThan -gt 0 -or
        $DeletePasswordLastSetMoreThan -gt 0 -or
        $DeleteWhenCreatedMoreThan -gt 0 -or
        $DeleteNoPrincipalsAllowedToRetrieveManagedPassword.IsPresent -or
        $IncludeAccounts.Count -gt 0
    $DisablePreviewOnly = $ReportOnly -or $WhatIfPreference -or $WhatIfDisable.IsPresent
    $DeletePreviewOnly = $ReportOnly -or $WhatIfPreference -or $WhatIfDelete.IsPresent

    if ($Disable -and -not $DisableHasSelectionCriteria -and -not $DisablePreviewOnly) {
        Write-Color -Text "[e] ", "Disable requires explicit selection criteria. Provide at least one disable filter or IncludeAccounts." -Color Yellow, Red
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'Disable was enabled without any selection rule.' } }
        return
    }
    if ($Delete -and -not $DeleteHasSelectionCriteria -and -not $DeletePreviewOnly) {
        Write-Color -Text "[e] ", "Delete requires explicit selection criteria. Provide at least one delete filter or IncludeAccounts." -Color Yellow, Red
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason 'Delete was enabled without any selection rule.' } }
        return
    }

    $Report = Get-InitialADServiceAccounts -ForestInformation $ForestInformation -IncludeAccounts $IncludeAccounts -ExcludeAccounts $ExcludeAccounts

    [Array] $AllAccounts = foreach ($Domain in $Report.Keys) {
        $Report[$Domain]['Accounts']
    }
    if ($null -ne $SafetyADLimit -and $AllAccounts.Count -lt $SafetyADLimit) {
        Write-Color -Text "[e] ", "Only ", $AllAccounts.Count, " service account(s) found in AD, this is less than the safety limit of ", $SafetyADLimit, ". Terminating!" -Color Yellow, Cyan, Red, Cyan, Red
        if ($RunPackagePath) { $null = Save-CleanupRunPackage @RunPackageSplat -Content { Get-FailedRunPackage @RunPackageFailureSplat -Reason "Only $($AllAccounts.Count) service accounts were found, which is below the safety limit of $SafetyADLimit." -State 'Rejected' } }
        return
    }

    $Today = Get-Date
    [Array]$Processed = @()
    $ScheduledForDisableByDomain = @{}
    $RunPackageSelected = [System.Collections.Generic.List[object]]::new()
    $RunPackageDecisions = if ($RunPackagePath) { @{ Disable = @{}; Delete = @{} } }
    $emailStages = [System.Collections.Generic.List[object]]::new()
    foreach ($Domain in $Report.Keys) {
        $Accounts = $Report[$Domain]['Accounts']
        $excludedForDisable = 0
        if ($Disable) {
            $DisableOnlyIf = @{
                LastLogonDateMoreThan             = $DisableLastLogonDateMoreThan
                PasswordLastSetMoreThan           = $DisablePasswordLastSetMoreThan
                WhenCreatedMoreThan               = $DisableWhenCreatedMoreThan
                TreatMissingLastLogonDateAsStale  = $DisableTreatMissingLastLogonDateAsStale.IsPresent
                TreatMissingPasswordLastSetAsStale = $DisableTreatMissingPasswordLastSetAsStale.IsPresent
                TreatMissingWhenCreatedAsStale    = $DisableTreatMissingWhenCreatedAsStale.IsPresent
                NoPrincipalsAllowedToRetrieveManagedPassword = $DisableNoPrincipalsAllowedToRetrieveManagedPassword.IsPresent
            }
            $ToDisable = @(Get-ADServiceAccountsToProcess -Type 'Disable' -Accounts $Accounts -ActionIf $DisableOnlyIf -Exclusions $ExcludeAccounts -Decisions $RunPackageDecisions.Disable)
            $ScheduledForDisableByDomain[$Domain] = @($ToDisable | ForEach-Object { $_.DistinguishedName })
            $Report[$Domain]['AccountsToBeDisabled'] = $ToDisable.Count
            foreach ($account in $ToDisable) { $RunPackageSelected.Add($account) }
            $disableResults = @(Request-ADServiceAccountsDisable -Accounts $ToDisable -ReportOnly:$ReportOnly -WhatIfDisable:$WhatIfDisable -DisableLimit $DisableLimit -Today $Today -DontWriteToEventLog:$DontWriteToEventLog)
            foreach ($account in $disableResults) { Add-Member -InputObject $account -NotePropertyName DomainName -NotePropertyValue $Domain -Force }
            $Processed += $disableResults
            Write-ServiceAccountActionLog -Results $disableResults -LogPath $LogPath
            $emailStages.Add([pscustomobject] @{ Action='Disable'; Name="Disable ($Domain; per-domain limit)"; Domain=$Domain; Candidates=@($ToDisable).Count; Limit=$DisableLimit; Mode=if ($ReportOnly) {'Report only'} elseif ($WhatIfDisable -or $WhatIfPreference) {'WhatIf'} else {'Live'} })
        }
        if ($Delete) {
            $DeleteOnlyIf = @{
                LastLogonDateMoreThan             = $DeleteLastLogonDateMoreThan
                PasswordLastSetMoreThan           = $DeletePasswordLastSetMoreThan
                WhenCreatedMoreThan               = $DeleteWhenCreatedMoreThan
                TreatMissingLastLogonDateAsStale  = $DeleteTreatMissingLastLogonDateAsStale.IsPresent
                TreatMissingPasswordLastSetAsStale = $DeleteTreatMissingPasswordLastSetAsStale.IsPresent
                TreatMissingWhenCreatedAsStale    = $DeleteTreatMissingWhenCreatedAsStale.IsPresent
                NoPrincipalsAllowedToRetrieveManagedPassword = $DeleteNoPrincipalsAllowedToRetrieveManagedPassword.IsPresent
            }
            $ToDelete = @(Get-ADServiceAccountsToProcess -Type 'Delete' -Accounts $Accounts -ActionIf $DeleteOnlyIf -Exclusions $ExcludeAccounts -Decisions $RunPackageDecisions.Delete)
            if ($ScheduledForDisableByDomain[$Domain].Count -gt 0) {
                $AccountsScheduledForDisable = $ScheduledForDisableByDomain[$Domain]
                [Array] $SkippedDeleteBecauseDisabled = @($ToDelete | Where-Object { $_.DistinguishedName -in $AccountsScheduledForDisable })
                $ToDelete = @($ToDelete | Where-Object { $_.DistinguishedName -notin $AccountsScheduledForDisable })
                if ($SkippedDeleteBecauseDisabled.Count -gt 0) {
                    $excludedForDisable = $SkippedDeleteBecauseDisabled.Count
                    Write-Color -Text "[i] ", "Skipping delete for ", $SkippedDeleteBecauseDisabled.Count, " service account(s) in domain ", $Domain, " because they are already scheduled for disable in this run." -Color Yellow, Cyan, Green, Cyan, Green, Cyan
                }
            }
            $Report[$Domain]['AccountsToBeDeleted'] = $ToDelete.Count
            foreach ($account in $ToDelete) { $RunPackageSelected.Add($account) }
            $deleteResults = @(Request-ADServiceAccountsDelete -Accounts $ToDelete -ReportOnly:$ReportOnly -WhatIfDelete:$WhatIfDelete -DeleteLimit $DeleteLimit -Today $Today -DontWriteToEventLog:$DontWriteToEventLog)
            foreach ($account in $deleteResults) { Add-Member -InputObject $account -NotePropertyName DomainName -NotePropertyValue $Domain -Force }
            $Processed += $deleteResults
            Write-ServiceAccountActionLog -Results $deleteResults -LogPath $LogPath
            $emailStages.Add([pscustomobject] @{ Action='Delete'; Name="Delete ($Domain; per-domain limit)"; Domain=$Domain; Candidates=@($ToDelete).Count; Limit=$DeleteLimit; ExcludedForDisable=$excludedForDisable; Mode=if ($ReportOnly) {'Report only'} elseif ($WhatIfDelete -or $WhatIfPreference) {'WhatIf'} else {'Live'} })
        }
    }

    $Export.CurrentRun = $Processed
    $Export.History    = $Processed

    foreach ($Domain in $Report.Keys) {
        if ($Disable) {
            $DisableLimitText = if ($DisableLimit -eq 0) { 'Unlimited' } else { $DisableLimit }
            Write-Color -Text "[i] ", "Accounts to be disabled for domain $Domain`: ", $Report[$Domain]['AccountsToBeDisabled'], ". Current disable limit: ", $DisableLimitText -Color Yellow, Cyan, Green, Cyan, Yellow
        }
        if ($Delete) {
            $DeleteLimitText = if ($DeleteLimit -eq 0) { 'Unlimited' } else { $DeleteLimit }
            Write-Color -Text "[i] ", "Accounts to be deleted for domain $Domain`: ", $Report[$Domain]['AccountsToBeDeleted'], ". Current delete limit: ", $DeleteLimitText -Color Yellow, Cyan, Green, Cyan, Yellow
        }
    }

    if ($RunPackagePath) {
        # Written before the HTML report, so a problem with the report can't lose the data of the run.
        $AccountRunPackageSplat = @{
            Report     = $Report
            Selected   = $RunPackageSelected.ToArray()
            Decisions  = $RunPackageDecisions
            CurrentRun = $Export.CurrentRun
            RunMode    = $RunPackageMode
            Disable    = $Disable.IsPresent
            Delete     = $Delete.IsPresent
        }
        $RunPackageResult = Save-CleanupRunPackage @RunPackageSplat -Content { Get-ADServiceAccountRunPackage @AccountRunPackageSplat }
    }

    if ($Export -and $ReportPath) {
        [Array] $AccountsToProcess = foreach ($Domain in $Report.Keys) { $Report[$Domain]['Accounts'] }
        $newHTMLProcessedServiceAccountsSplat = @{
            Export            = $Export
            FilePath          = $ReportPath
            Online            = $Online.IsPresent
            ShowHTML          = $ShowHTML.IsPresent
            LogFile           = $LogPath
            AccountsToProcess = $AccountsToProcess
            DisableOnlyIf     = $DisableOnlyIf
            DeleteOnlyIf      = $DeleteOnlyIf
            Disable           = $Disable
            Delete            = $Delete
            ReportOnly        = $ReportOnly
        }
        Write-Color -Text "[i] ", "Generating HTML report ($ReportPath)" -Color Yellow, Magenta
        New-HTMLProcessedServiceAccounts @newHTMLProcessedServiceAccountsSplat
    }

    Write-Color -Text "[i] Finished process of cleaning up service accounts" -Color Green
    if (-not $Suppress) {
        if ($RunPackagePath) { $Export['RunPackage'] = $RunPackageResult }
        $Export['EmailBody'] = New-EmailBodyServiceAccounts -CurrentRun $Export.CurrentRun -StageConfiguration $emailStages.ToArray()
        $Export
    }
}
