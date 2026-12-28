function Get-ServiceAccountPrincipalCount {
    [CmdletBinding()]
    param(
        [parameter(Mandatory)][object] $Account
    )

    $Property = $Account.PSObject.Properties['PrincipalsAllowedToRetrieveManagedPassword']
    if ($null -eq $Property) {
        return $null
    }
    if ($null -eq $Property.Value) {
        return 0
    }
    if ($Property.Value -is [string]) {
        if ([string]::IsNullOrWhiteSpace($Property.Value)) {
            return 0
        }
        return 1
    }
    if ($Property.Value -is [System.Collections.IEnumerable]) {
        return @($Property.Value).Count
    }
    1
}

function Get-InitialADServiceAccounts {
    [CmdletBinding()]
    param(
        [System.Collections.IDictionary] $ForestInformation,
        [string[]] $IncludeAccounts,
        [string[]] $ExcludeAccounts
    )
    $Report = [ordered]@{}
    foreach ($Domain in $ForestInformation.Domains) {
        # A failed query must not leave the accounts or the server of the previous domain in these variables.
        $Server = $null
        $Accounts = @()
        $QueryError = $null
        try {
            $Server = $ForestInformation['QueryServers'][$Domain].HostName[0]
            Write-Color -Text "[i] ", "Getting service accounts for domain ", $Domain, " from ", $Server -Color Yellow, Magenta, Yellow, Magenta
            $ReadErrors = $null
            $Accounts = Get-ADServiceAccount -Filter * -Server $Server -ErrorVariable ReadErrors -Properties SamAccountName,Enabled,LastLogonDate,PasswordLastSet,WhenCreated,DistinguishedName,ObjectClass,PrincipalsAllowedToRetrieveManagedPassword |
                Select-Object *, @{Name='PrincipalsAllowedToRetrieveManagedPasswordCount';Expression={ Get-ServiceAccountPrincipalCount -Account $_ }}, @{Name='DomainName';Expression={$Domain}}, @{Name='Server';Expression={$Server}}
            # The query can report an error and still return accounts. They are handled as before, and the error is kept.
            if ($ReadErrors) { $QueryError = [string] @($ReadErrors)[0] }
        } catch {
            $Accounts = @()
            $QueryError = $_.Exception.Message
            Write-Color -Text "[e] ", "Couldn't read service accounts of domain ", $Domain, ". Skipping this domain. Error: ", $QueryError -Color Yellow, Red, Yellow, Red
            Write-Error -ErrorRecord $_
        }
        if ($IncludeAccounts) {
            $IncludePattern = [string]::Join('|', ($IncludeAccounts | ForEach-Object { [regex]::Escape($_).Replace('\*','.*') }))
            $Accounts = $Accounts | Where-Object { $_.SamAccountName -match "^($IncludePattern)$" }
        }
        if ($ExcludeAccounts) {
            $ExcludePattern = [string]::Join('|', ($ExcludeAccounts | ForEach-Object { [regex]::Escape($_).Replace('\*','.*') }))
            $Accounts = $Accounts | Where-Object { $_.SamAccountName -notmatch "^($ExcludePattern)$" }
        }
        $Report[$Domain] = [ordered]@{ Server = $Server; Accounts = @($Accounts); QueryError = $QueryError }
    }
    $Report
}
