function Get-ADServiceAccountsToProcess {
    [CmdletBinding()]
    param(
        [parameter(Mandatory)][ValidateSet('Disable','Delete')][string] $Type,
        [Array] $Accounts,
        [alias('DeleteOnlyIf','DisableOnlyIf')][System.Collections.IDictionary] $ActionIf,
        [Array] $Exclusions,
        [System.Collections.IDictionary] $Decisions
    )
    Write-Color -Text "[i] ", "Applying following rules to $Type action: " -Color Yellow, Cyan, Green
    foreach ($Key in $ActionIf.Keys) {
        if ($null -eq $ActionIf[$Key]) {
            Write-Color -Text "   [>] ", $Key, " is ", 'Not Set' -Color Yellow, Cyan, Yellow
        } else {
            Write-Color -Text "   [>] ", $Key, " is ", $ActionIf[$Key] -Color Yellow, Cyan, Green
        }
    }
    Write-Color -Text "[i] ", "Looking for service accounts to $Type" -Color Yellow, Cyan, Green
    $Today = Get-Date
    [Array] $Output = foreach ($Account in $Accounts) {
        $LastLogonDays = $null
        $PasswordDays = $null
        $CreatedDays = $null
        # Explains the decision for the run data. It never changes the selection.
        $SkipReasons = [System.Collections.Generic.List[string]]::new()
        foreach ($Exclude in $Exclusions) {
            if ($Account.DistinguishedName -like $Exclude -or $Account.Name -like $Exclude) {
                if ($null -ne $Decisions) { $Decisions[[string] $Account.DistinguishedName] = 'Excluded by the configured exclusions.' }
                continue 2
            }
        }
        $Include = $true
        if ($ActionIf.LastLogonDateMoreThan) {
            if ($Account.LastLogonDate) {
                $LastLogonDays = (New-TimeSpan -Start $Account.LastLogonDate -End $Today).Days
                if ($LastLogonDays -le $ActionIf.LastLogonDateMoreThan) {
                    $Include = $false
                    $SkipReasons.Add("Last logon was $LastLogonDays days ago; requires more than $($ActionIf.LastLogonDateMoreThan)")
                }
            } elseif (-not $ActionIf.TreatMissingLastLogonDateAsStale) {
                $Include = $false
                $SkipReasons.Add('The last logon is not known')
            }
        }
        if ($ActionIf.PasswordLastSetMoreThan) {
            if ($Account.PasswordLastSet) {
                $PasswordDays = (New-TimeSpan -Start $Account.PasswordLastSet -End $Today).Days
                if ($PasswordDays -le $ActionIf.PasswordLastSetMoreThan) {
                    $Include = $false
                    $SkipReasons.Add("The password was set $PasswordDays days ago; requires more than $($ActionIf.PasswordLastSetMoreThan)")
                }
            } elseif (-not $ActionIf.TreatMissingPasswordLastSetAsStale) {
                $Include = $false
                $SkipReasons.Add('The date of the last password change is not known')
            }
        }
        if ($ActionIf.WhenCreatedMoreThan) {
            if ($Account.WhenCreated) {
                $CreatedDays = (New-TimeSpan -Start $Account.WhenCreated -End $Today).Days
                if ($CreatedDays -le $ActionIf.WhenCreatedMoreThan) {
                    $Include = $false
                    $SkipReasons.Add("Created $CreatedDays days ago; requires more than $($ActionIf.WhenCreatedMoreThan)")
                }
            } elseif (-not $ActionIf.TreatMissingWhenCreatedAsStale) {
                $Include = $false
                $SkipReasons.Add('The creation date is not known')
            }
        }
        if ($ActionIf.NoPrincipalsAllowedToRetrieveManagedPassword) {
            $ObjectClass = @($Account.ObjectClass)[-1]
            if ($ObjectClass -ne 'msDS-GroupManagedServiceAccount') {
                $Include = $false
                $SkipReasons.Add('It is not a group managed service account')
            } else {
                if ($null -ne $Account.PSObject.Properties['PrincipalsAllowedToRetrieveManagedPasswordCount']) {
                    $PrincipalCount = $Account.PrincipalsAllowedToRetrieveManagedPasswordCount
                } else {
                    $PrincipalCount = Get-ServiceAccountPrincipalCount -Account $Account
                }
                if ($null -eq $PrincipalCount -or $PrincipalCount -gt 0) {
                    $Include = $false
                    $SkipReasons.Add('Principals can still retrieve its password, or they could not be read')
                }
            }
        }
        if ($Include) {
            $AccountData = [ordered] @{}
            foreach ($Property in $Account.PSObject.Properties) {
                $AccountData[$Property.Name] = $Property.Value
            }
            if ($null -ne $LastLogonDays) {
                $AccountData['LastLogonDays'] = $LastLogonDays
            }
            if ($null -ne $PasswordDays) {
                $AccountData['PasswordLastChangedDays'] = $PasswordDays
            }
            if ($null -ne $CreatedDays) {
                $AccountData['WhenCreatedDays'] = $CreatedDays
            }
            $AccountData['Action'] = $Type
            $AccountData['ActionStatus'] = $null
            $AccountData['ActionDate'] = $null
            $AccountData['ActionComment'] = $null
            $AccountData['SelectionReason'] = Get-ServiceAccountSelectionReason -Account ([pscustomobject] $AccountData) -ActionIf $ActionIf
            [PSCustomObject] $AccountData
        } elseif ($null -ne $Decisions) {
            $Decisions[[string] $Account.DistinguishedName] = ($SkipReasons -join '; ') + '.'
        }
    }
    foreach ($selectedAccount in $Output) { $selectedAccount }
}
