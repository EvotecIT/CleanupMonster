function Get-ADComputersToProcess {
    [CmdletBinding()]
    param(
        [parameter(Mandatory)][ValidateSet('Disable', 'Move', 'Delete')][string] $Type,
        [Array] $Computers,
        [alias('DeleteOnlyIf', 'DisableOnlyIf', 'MoveOnlyIf')][System.Collections.IDictionary] $ActionIf,
        [Array] $Exclusions,
        [System.Collections.IDictionary] $DomainInformation,
        [System.Collections.IDictionary] $ProcessedComputers,
        [System.Collections.IDictionary] $PendingStateRollback,
        [System.Collections.IDictionary] $AzureInformationCache,
        [System.Collections.IDictionary] $JamfInformationCache,
        [switch] $IncludeAzureAD,
        [switch] $IncludeIntune,
        [switch] $IncludeJamf,
        [System.Collections.IDictionary] $Decisions
    )

    # Records why a computer was not selected. It never changes the selection.
    function Add-ADComputerDecision {
        param([PSObject] $Computer, [string] $Reason)
        if ($null -eq $Decisions) { return }
        $Key = "$($Computer.SamAccountName)@$($Computer.DomainName)"
        if (-not $Decisions.Contains($Key)) { $Decisions[$Key] = [ordered] @{} }
        $Decisions[$Key][$Type] = $Reason
    }

    Write-Color -Text "[i] ", "Applying following rules to $Type action: " -Color Yellow, Cyan, Green
    foreach ($Key in $ActionIf.Keys) {
        if ($null -eq $ActionIf[$Key] -or $ActionIf[$Key].Count -eq 0) {
            Write-Color -Text "   [>] ", $($Key), " is ", 'Not Set' -Color Yellow, Cyan, Yellow
        } else {
            if ($Key -in 'LastLogonDateMoreThan', 'LastLogonDateOlderThan') {
                Write-Color -Text "   [>] ", $($Key), " is ", $($ActionIf[$Key]), " or ", "Never logged on" -Color Yellow, Cyan, Green
            } elseif ($Key -in 'PasswordLastSetMoreThan', 'PasswordLastSetOlderThan') {
                Write-Color -Text "   [>] ", $($Key), " is ", $($ActionIf[$Key]), " or ", "Never changed" -Color Yellow, Cyan, Green
            } elseif ($Key -in 'LastSeenAzureMoreThan', 'LastSeenIntuneMoreThan', 'LastSyncAzureMoreThan', 'LastContactJamfMoreThan') {
                Write-Color -Text "   [>] ", $($Key), " is ", $($ActionIf[$Key]), " or ", "Never synced/seen" -Color Yellow, Cyan, Green
            } else {
                Write-Color -Text "   [>] ", $($Key), " is ", $($ActionIf[$Key]) -Color Yellow, Cyan, Green
            }
        }
    }
    $Count = 0
    $Today = Get-Date

    # Let's cache the destination move, if we have them
    $CachedDestinationMove = @{}
    $ConfiguredMoveTarget = if ($null -ne $ActionIf.MoveTargetOrganizationalUnit) {
        $ActionIf.MoveTargetOrganizationalUnit
    } else {
        $ActionIf.TargetOrganizationalUnit
    }

    if ($ConfiguredMoveTarget -is [string]) {
        $Domain = ConvertFrom-DistinguishedName -DistinguishedName $ConfiguredMoveTarget -ToDomainCN
        $CachedDestinationMove[$ConfiguredMoveTarget] = $Domain
    } elseif ($ConfiguredMoveTarget -is [System.Collections.IDictionary]) {
        foreach ($Domain in $ConfiguredMoveTarget.Keys) {
            $OU = $ConfiguredMoveTarget[$Domain]
            $CachedDestinationMove[$OU] = $Domain
        }
    }

    Write-Color -Text "[i] ", "Looking for computers to $Type" -Color Yellow, Cyan, Green
    :SkipComputer foreach ($Computer in $Computers) {
        if ($Type -in 'Delete', 'Move') {
            # actions to happen only if we are deleting or moving computers from the pending list
            if ($null -ne $ActionIf.ListProcessedMoreThan) {
                # if more then 0 this means computer has to be on list of disabled computers for that number of days.
                if ($ProcessedComputers.Count -gt 0) {
                    $FullComputerName = "$($Computer.SamAccountName)@$($Computer.DomainName)"
                    $FoundComputer = $ProcessedComputers[$FullComputerName]
                    if ($FoundComputer) {
                        $ProcessedActionSucceeded = $FoundComputer.ActionStatus -is [bool] -and $FoundComputer.ActionStatus
                        if (-not $ProcessedActionSucceeded) {
                            $ProcessedActionSucceeded = [string] $FoundComputer.ActionStatus -eq 'True'
                        }
                        if (-not $ProcessedActionSucceeded) {
                            Add-ADComputerDecision -Computer $Computer -Reason 'The previous action on the pending list did not succeed.'
                            continue SkipComputer
                        }
                        if ($FoundComputer.ActionDate -is [DateTime]) {
                            $TimeSpan = New-TimeSpan -Start $FoundComputer.ActionDate -End $Today
                            # Lets calculate how many days it's been on the list
                            if ($null -ne $PendingStateRollback) {
                                Save-ADComputerPendingStateEntry -Rollback $PendingStateRollback -Key $FullComputerName -Value $FoundComputer
                            }
                            $ProcessedComputers[$FullComputerName].TimeToLeavePendingList = $ActionIf.ListProcessedMoreThan - $TimeSpan.Days
                            if ($TimeSpan.Days -gt $ActionIf.ListProcessedMoreThan) {

                            } else {
                                Add-ADComputerDecision -Computer $Computer -Reason "On the pending list for $($TimeSpan.Days) days; requires more than $($ActionIf.ListProcessedMoreThan)."
                                continue SkipComputer
                            }
                        } else {
                            Add-ADComputerDecision -Computer $Computer -Reason 'The date it was added to the pending list is not known.'
                            continue SkipComputer
                        }
                    } else {
                        Add-ADComputerDecision -Computer $Computer -Reason 'It is not on the pending list yet.'
                        continue SkipComputer
                    }
                } else {
                    # ListProcessed doesn't have members, and it's part of requirement
                    if ($null -ne $Decisions) {
                        $Reason = if ($null -eq $ProcessedComputers) { 'A report-only run does not use the pending list, which this stage requires.' } else { 'It is not on the pending list yet.' }
                        foreach ($SkippedComputer in $Computers) {
                            Add-ADComputerDecision -Computer $SkippedComputer -Reason $Reason
                        }
                    }
                    break
                }
            }
        }
        if ($Type -eq 'Disable') {
            # actions to happen only if we are disabling computers
            if ($ProcessedComputers.Count -gt 0) {
                $FullComputerName = "$($Computer.SamAccountName)@$($Computer.DomainName)"
                $FoundComputer = $ProcessedComputers[$FullComputerName]
                if ($FoundComputer) {
                    if ($Computer.Enabled -eq $true) {
                        # We checked and it seems the computer has been enabled since it was added to list, we remove it from the list and reprocess
                        Write-Color -Text "[*] Removing computer from pending list (computer is enabled) ", $FoundComputer.SamAccountName, " ($($FoundComputer.DistinguishedName))" -Color DarkYellow, Green, DarkYellow
                        if ($null -ne $PendingStateRollback) {
                            Save-ADComputerPendingStateEntry -Rollback $PendingStateRollback -Key $FullComputerName -Value $FoundComputer
                        }
                        $ProcessedComputers.Remove($FullComputerName)
                    } elseif ($ActionIf.DisableAndMove -and $Computer.Enabled -eq $false) {
                        if ($ConfiguredMoveTarget) {
                            if (-not $CachedDestinationMove[$Computer.OrganizationalUnit]) {
                                # We checked and it seems the computer has been moved since it was added to list, we remove it from the list and reprocess
                                Write-Color -Text "[*] Removing computer from pending list (computer is moved out of pending deletion OU) ", $FoundComputer.SamAccountName, " ($($FoundComputer.DistinguishedName))" -Color DarkYellow, Green, DarkYellow
                                if ($null -ne $PendingStateRollback) {
                                    Save-ADComputerPendingStateEntry -Rollback $PendingStateRollback -Key $FullComputerName -Value $FoundComputer
                                }
                                $ProcessedComputers.Remove($FullComputerName)
                            } else {
                                # We checked and it seems the computer is in place where it's supposed to, we skip to next computer
                                Add-ADComputerDecision -Computer $Computer -Reason 'Already disabled, moved and on the pending list.'
                                continue SkipComputer
                            }
                        } else {
                            # We checked and it seems the computer is in place where it's supposed to, we skip to next computer
                            Add-ADComputerDecision -Computer $Computer -Reason 'Already disabled and on the pending list.'
                            continue SkipComputer
                        }
                    } else {
                        # we skip adding to disabled because it's already on the list for removing
                        Add-ADComputerDecision -Computer $Computer -Reason 'Already disabled and on the pending list.'
                        continue SkipComputer
                    }
                }
            }
        }

        # rest of actions are same for all types
        foreach ($PartialExclusion in $Exclusions) {
            if ($Computer.DistinguishedName -like "$PartialExclusion") {
                $Computer.'Action' = 'ExcludedByFilter'
                Add-ADComputerDecision -Computer $Computer -Reason 'Excluded by the configured exclusions.'
                continue SkipComputer
            }
            if ($Computer.SamAccountName -like "$PartialExclusion") {
                $Computer.'Action' = 'ExcludedByFilter'
                Add-ADComputerDecision -Computer $Computer -Reason 'Excluded by the configured exclusions.'
                continue SkipComputer
            }
            if ($Computer.DNSHostName -like "$PartialExclusion") {
                $Computer.'Action' = 'ExcludedByFilter'
                Add-ADComputerDecision -Computer $Computer -Reason 'Excluded by the configured exclusions.'
                continue SkipComputer
            }
        }
        if ($ActionIf.IncludeSystems.Count -gt 0) {
            $FoundInclude = $false
            foreach ($Include in $ActionIf.IncludeSystems) {
                if ($Computer.OperatingSystem -like $Include) {
                    $FoundInclude = $true
                    break
                }
            }
            # If not found in includes we need to skip the computer
            if (-not $FoundInclude) {
                $Computer.'Action' = 'ExcludedBySetting'
                Add-ADComputerDecision -Computer $Computer -Reason 'The operating system is not on the include list.'
                continue SkipComputer
            }
        }
        if ($ActionIf.ExcludeServicePrincipalName.Count -gt 0) {
            foreach ($ExcludeSPN in $ActionIf.ExcludeServicePrincipalName) {
                if ($Computer.servicePrincipalName -like "$ExcludeSPN") {
                    $Computer.'Action' = 'ExcludedBySetting'
                    Add-ADComputerDecision -Computer $Computer -Reason "Excluded by the service principal name filter $ExcludeSPN."
                    continue SkipComputer
                }
            }
        }
        if ($ActionIf.IncludeServicePrincipalName.Count -gt 0) {
            $FoundInclude = $false
            foreach ($IncludeSPN in $ActionIf.IncludeServicePrincipalName) {
                if ($Computer.servicePrincipalName -like "$IncludeSPN") {
                    $FoundInclude = $true
                    break
                }
            }
            # If not found in includes we need to skip the computer
            if (-not $FoundInclude) {
                $Computer.'Action' = 'ExcludedBySetting'
                Add-ADComputerDecision -Computer $Computer -Reason 'No service principal name matches the include list.'
                continue SkipComputer
            }
        }
        if ($ActionIf.ExcludeSystems.Count -gt 0) {
            foreach ($Exclude in $ActionIf.ExcludeSystems) {
                if ($Computer.OperatingSystem -like $Exclude) {
                    $Computer.'Action' = 'ExcludedBySetting'
                    Add-ADComputerDecision -Computer $Computer -Reason "Excluded by the operating system filter $Exclude."
                    continue SkipComputer
                }
            }
        }
        if ($ActionIf.NoServicePrincipalName -eq $true) {
            # action computer only if it has no service principal names defined
            if ($Computer.servicePrincipalName.Count -gt 0) {
                $Computer.'Action' = 'ExcludedBySetting'
                Add-ADComputerDecision -Computer $Computer -Reason 'It has service principal names, and only computers without them are included.'
                continue SkipComputer
            }
        } elseif ($ActionIf.NoServicePrincipalName -eq $false) {
            # action computer only if it has service principal names defined
            if ($Computer.servicePrincipalName.Count -eq 0) {
                $Computer.'Action' = 'ExcludedBySetting'
                Add-ADComputerDecision -Computer $Computer -Reason 'It has no service principal names, and only computers with them are included.'
                continue SkipComputer
            }
        }
        if ($ActionIf.RequireWhenCreatedMoreThan) {
            # This runs only if more than 0
            if ($Computer.WhenCreated) {
                # We ignore empty

                $TimeToCompare = ($Computer.WhenCreated).AddDays($ActionIf.RequireWhenCreatedMoreThan)
                if ($TimeToCompare -gt $Today) {
                    Add-ADComputerDecision -Computer $Computer -Reason "Created on $(([datetime] $Computer.WhenCreated).ToString('yyyy-MM-dd')); must be older than $($ActionIf.RequireWhenCreatedMoreThan) days."
                    continue SkipComputer
                }
            }
        }
        if ($ActionIf.IsEnabled -eq $true) {
            # action computer only if it's Enabled
            if ($Computer.Enabled -eq $false) {
                Add-ADComputerDecision -Computer $Computer -Reason 'It is disabled, and only enabled computers are included.'
                continue SkipComputer
            }
        } elseif ($ActionIf.IsEnabled -eq $false) {
            # action computer only if it's Disabled
            if ($Computer.Enabled -eq $true) {
                Add-ADComputerDecision -Computer $Computer -Reason 'It is enabled, and only disabled computers are included.'
                continue SkipComputer
            }
        }

        if ($ActionIf.LastLogonDateMoreThan) {
            # This runs only if more than 0
            if ($Computer.LastLogonDate) {
                # We ignore empty

                $TimeToCompare = ($Computer.LastLogonDate).AddDays($ActionIf.LastLogonDateMoreThan)
                if ($TimeToCompare -gt $Today) {
                    Add-ADComputerDecision -Computer $Computer -Reason "Last logon was $($Computer.LastLogonDays) days ago; requires more than $($ActionIf.LastLogonDateMoreThan)."
                    continue SkipComputer
                }
            }
        }
        if ($ActionIf.PasswordLastSetMoreThan) {
            # This runs only if more than 0
            if ($Computer.PasswordLastSet) {
                # We ignore empty

                $TimeToCompare = ($Computer.PasswordLastSet).AddDays($ActionIf.PasswordLastSetMoreThan)
                if ($TimeToCompare -gt $Today) {
                    Add-ADComputerDecision -Computer $Computer -Reason "The password was set $($Computer.PasswordLastChangedDays) days ago; requires more than $($ActionIf.PasswordLastSetMoreThan)."
                    continue SkipComputer
                }
            }
        }

        if ($ActionIf.PasswordLastSetOlderThan) {
            # This runs only if not null
            if ($Computer.PasswordLastSet) {
                # We ignore empty

                if ($ActionIf.PasswordLastSetOlderThan -le $Computer.PasswordLastSet) {
                    Add-ADComputerDecision -Computer $Computer -Reason "The password was set on or after $(([datetime] $ActionIf.PasswordLastSetOlderThan).ToString('yyyy-MM-dd'))."
                    continue SkipComputer
                }
            }
        }
        if ($ActionIf.LastLogonDateOlderThan) {
            # This runs only if not null
            if ($Computer.LastLogonDate) {
                # We ignore empty

                if ($ActionIf.LastLogonDateOlderThan -le $Computer.LastLogonDate) {
                    Add-ADComputerDecision -Computer $Computer -Reason "Last logon was on or after $(([datetime] $ActionIf.LastLogonDateOlderThan).ToString('yyyy-MM-dd'))."
                    continue SkipComputer
                }
            }
        }
        if ($IncludeAzureAD) {
            if ($null -ne $ActionIf.LastSeenAzureMoreThan -and $null -ne $Computer.AzureLastSeenDays) {
                if ($Computer.AzureLastSeenDays -le $ActionIf.LastSeenAzureMoreThan) {
                    Add-ADComputerDecision -Computer $Computer -Reason "Last seen in Entra ID $($Computer.AzureLastSeenDays) days ago; requires more than $($ActionIf.LastSeenAzureMoreThan)."
                    continue SkipComputer
                }

            }
            if ($null -ne $ActionIf.LastSyncAzureMoreThan -and $null -ne $Computer.AzureLastSyncDays) {
                if ($Computer.AzureLastSyncDays -le $ActionIf.LastSyncAzureMoreThan) {
                    Add-ADComputerDecision -Computer $Computer -Reason "Last synchronized to Entra ID $($Computer.AzureLastSyncDays) days ago; requires more than $($ActionIf.LastSyncAzureMoreThan)."
                    continue SkipComputer
                }
            }
        }
        if ($IncludeIntune) {
            if ($null -ne $ActionIf.LastSeenIntuneMoreThan -and $null -ne $Computer.IntuneLastSeenDays) {
                if ($Computer.IntuneLastSeenDays -le $ActionIf.LastSeenIntuneMoreThan) {
                    Add-ADComputerDecision -Computer $Computer -Reason "Last seen in Intune $($Computer.IntuneLastSeenDays) days ago; requires more than $($ActionIf.LastSeenIntuneMoreThan)."
                    continue SkipComputer
                }
            }
        }
        if ($IncludeJamf) {
            if ($null -ne $ActionIf.LastContactJamfMoreThan -and $null -ne $Computer.JamfLastContactTimeDays) {
                if ($Computer.JamfLastContactTimeDays -le $ActionIf.LastContactJamfMoreThan) {
                    Add-ADComputerDecision -Computer $Computer -Reason "Last contact with Jamf was $($Computer.JamfLastContactTimeDays) days ago; requires more than $($ActionIf.LastContactJamfMoreThan)."
                    continue SkipComputer
                }
            }
        }
        $processedKey = "$($Computer.SamAccountName)@$($Computer.DomainName)"
        # A report-only run has no pending list.
        $pendingComputer = if ($null -ne $ProcessedComputers) { $ProcessedComputers[$processedKey] }
        $reason = Get-ADComputerSelectionReason -Computer $Computer -ActionIf $ActionIf -ProcessedComputer $pendingComputer -IncludeAzureAD:$IncludeAzureAD -IncludeIntune:$IncludeIntune -IncludeJamf:$IncludeJamf -Today $Today
        Add-Member -InputObject $Computer -MemberType NoteProperty -Name 'SelectionReason' -Value $reason -Force
        $Computer.'Action' = $Type
        $Count++
    }
    $Count
}
