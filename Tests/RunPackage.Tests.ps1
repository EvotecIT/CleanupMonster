BeforeAll {
    . "$PSScriptRoot\TestHelpers.ps1"
    foreach ($Folder in 'Private', 'Public') {
        foreach ($File in Get-ChildItem -Path (Get-CleanupMonsterPath $Folder) -Filter '*.ps1') { . $File.FullName }
    }

    # Everything that would reach a directory, a tenant, the event log or a browser is replaced.
    function Write-Color { param([Parameter(Position = 0)] $Text, $Color, $LogFile, $StartSpaces) $script:LogLines += , (@($Text) -join '') }
    function Set-LoggingCapabilities {}
    function Set-ReportingCapabilities {}
    function Get-GitHubVersion { '0.0.0' }
    function Write-EVXEvent {}
    function Assert-InitialSettings { $true }
    function Assert-CloudDeviceCleanupSettings { $true }
    function Remove-EmptyValue { param($Hashtable) foreach ($Key in @($Hashtable.Keys)) { if ($null -eq $Hashtable[$Key]) { $Hashtable.Remove($Key) } } }
    function ConvertFrom-DistinguishedName {
        param($DistinguishedName, [switch] $ToDomainCN, [switch] $ToOrganizationalUnit)
        if ($ToDomainCN) { (($DistinguishedName -split ',' | Where-Object { $_ -like 'DC=*' }) -replace 'DC=', '') -join '.' } else { ($DistinguishedName -split ',', 2)[1] }
    }
    function ConvertTo-OperatingSystem { param($OperatingSystem, $OperatingSystemVersion) $OperatingSystem }
    function Get-WinADForestDetails {
        @{
            Domains         = @('contoso.com', 'emea.contoso.com')
            QueryServers    = @{ 'contoso.com' = @{ HostName = @('dc1.contoso.com') }; 'emea.contoso.com' = @{ HostName = @('dc1.emea.contoso.com') } }
            DomainsExtended = @{ 'contoso.com' = @{ DistinguishedName = 'DC=contoso,DC=com' }; 'emea.contoso.com' = @{ DistinguishedName = 'DC=emea,DC=contoso,DC=com' } }
        }
    }
    function New-HTMLProcessedComputers {}
    function Export-ADComputerReportData { @{} }
    function New-HTMLProcessedServiceAccounts {}
    function New-HTMLProcessedSIDHistory {}
    function New-HTMLProcessedCloudDevices {}
    function New-EmailBodyComputers {}
    function New-EmailBodyServiceAccounts {}
    function New-EmailBodySIDHistory {}
    function New-EmailBodyCloudDevices {}
    function Disable-ADAccount { [CmdletBinding()] param($Identity, $Server, [switch] $WhatIf) if (-not $WhatIf) { $script:Disabled += $Identity } }
    function Remove-ADObject { [CmdletBinding()] param($Identity, [switch] $Recursive, [switch] $WhatIf, $Server, [switch] $Confirm) if (-not $WhatIf) { $script:Deleted += $Identity } }
    function Set-ADObject { [CmdletBinding()] param($Identity, $Remove, $Server) }
    function Get-ADObject { [CmdletBinding()] param($Identity, $LDAPFilter, $Properties, $Server) }
    function Get-ADServiceAccount { [CmdletBinding()] param($Filter, $Server, $Properties) }
    function Get-WinADSIDHistory { [CmdletBinding()] param($Forest, $IncludeDomains, $ExcludeDomains, [switch] $All) }
    function Disable-MyDevice { param($InputObject, [switch] $Confirm, [switch] $WhatIf) [PSCustomObject] @{ Success = $true; Message = 'Disabled' } }

    # The writer belongs to PSSharedGoods and is tested there. Here it records what it is asked to write, and refuses a
    # value or filter without a column, which the real one does too.
    function Export-RunPackage {
        [CmdletBinding()]
        param($Path, $ProviderId, $ProductVersion, $Started, $MaximumSizeMB, $Title, $Page, $RunMode, $Scope, $Gap, $State = 'Completed', $StateReason, $Verdict, $Figure, $Finding, $History, $Dataset)
        foreach ($Table in $Dataset) {
            foreach ($Name in $Table.Filters) { if ($Name -cnotin $Table.Columns.Key) { throw "$($Table.Key) has no column $Name." } }
            foreach ($Row in $Table.Rows) { foreach ($Name in $Row.Keys) { if ($Name -cnotin $Table.Columns.Key) { throw "$($Table.Key) has no column $Name." } } }
        }
        $script:Package = @{ Figures = @{}; Rows = @{}; Findings = @{}; State = $State }
        foreach ($Name in $PSBoundParameters.Keys) { $script:Package[$Name] = $PSBoundParameters[$Name] }
        foreach ($Item in $Figure) { $script:Package.Figures[$Item.Key] = $Item.Value }
        foreach ($Item in $Finding) { $script:Package.Findings[$Item.Id] = @($Item.Objects.Name) }
        foreach ($Table in $Dataset) { $script:Package.Rows[$Table.Key] = @($Table.Rows) }
        [PSCustomObject] @{ Path = "$Path\$ProviderId"; State = $State; SizeBytes = 1 }
    }

    $script:ComputerGuid = [guid] '6a1f2f0e-0d5c-4a64-9a77-0a7b1f0c1a01'
    function New-TestComputer {
        param([string] $Name, [int] $Days, [bool] $Enabled = $true, [string] $Domain = 'contoso.com', [string] $Description)
        $DomainDN = 'DC=' + ($Domain -replace '\.', ',DC=')
        [PSCustomObject] @{
            Name = $Name; SamAccountName = "$Name$"; DNSHostName = "$Name.$Domain"; Enabled = $Enabled; OperatingSystem = 'Windows 11'; OperatingSystemVersion = '10.0'
            LastLogonDate = (Get-Date).AddDays(-$Days); PasswordLastSet = (Get-Date).AddDays(-$Days); WhenCreated = (Get-Date).AddDays(-900); WhenChanged = (Get-Date)
            DistinguishedName = "CN=$Name,OU=Computers,$DomainDN"; Description = $Description; ProtectedFromAccidentalDeletion = $false; ObjectGuid = $script:ComputerGuid
        }
    }
    function Invoke-ADComputerInventoryQuery {
        param($Domain, $Servers, $QueryParameters, $AzureInformationCache, $JamfInformationCache, [switch] $IncludeAzureAD, [switch] $IncludeIntune, [switch] $IncludeJamf, $MaxAttemptsPerServer, $RetryDelaySeconds, $ConnectionTimeoutSeconds, $IdleTimeoutSeconds, $PageSize)
        $script:QueriedProperties = $QueryParameters.Properties
        $Attempts = @([PSCustomObject] @{ Server = $Servers[0] })
        if ($Domain -in $script:FailedDomains) { return [PSCustomObject] @{ Succeeded = $false; Server = $null; Computers = @(); Attempts = $Attempts; Error = 'The server is not operational.' } }
        $Computers = foreach ($Computer in $script:Inventory) {
            if ($Computer.DistinguishedName -notlike "*OU=Computers,DC=$($Domain -replace '\.', ',DC=')") { continue }
            $Copy = $Computer.PSObject.Copy()
            if ('ObjectGUID' -notin $QueryParameters.Properties) { $Copy.PSObject.Properties.Remove('ObjectGuid') }
            ConvertTo-PreparedComputer -Computers $Copy
        }
        [PSCustomObject] @{ Succeeded = $true; Server = $Servers[0]; Computers = @($Computers); Attempts = $Attempts; Error = $null }
    }
}

Describe 'Run packages of the cleanup commands' {
    BeforeEach {
        $script:Package = $null
        $script:LogLines = @()
        $script:Disabled = @()
        $script:Deleted = @()
        $script:FailedDomains = @()
        $Store = Join-Path $TestDrive "$([guid]::NewGuid()).xml"
    }

    Context 'Invoke-ADComputersCleanup' {
        BeforeEach {
            $script:Inventory = @(
                New-TestComputer -Name 'STALE' -Days 200 -Description 'Asset 0123456789abcdef0123456789abcdef'
                New-TestComputer -Name 'ACTIVE' -Days 5
                New-TestComputer -Name 'PENDING' -Days 300 -Enabled $false
                New-TestComputer -Name 'REMOTE' -Days 250 -Domain 'emea.contoso.com'
            )
            $PendingSince = (Get-Date).AddDays(-10)
            $OldRun = [DateTime]::new(2026, 1, 5, 3, 0, 0)
            $NewRecord = {
                param($Name, $Action, $Status, $Date, $ErrorText)
                [PSCustomObject] @{ SamAccountName = "$Name$"; DomainName = 'contoso.com'; Action = $Action; ActionStatus = $Status; ActionDate = $Date; ActionComment = $ErrorText; DistinguishedName = "CN=$Name,OU=Computers,DC=contoso,DC=com" }
            }
            @{
                PendingDeletion = [ordered] @{ 'PENDING$@contoso.com' = & $NewRecord 'PENDING' 'Disable' $true $PendingSince }
                History         = [System.Collections.ArrayList] @(
                    & $NewRecord 'OLD0' 'Disable' $true $OldRun.AddDays(7)
                    & $NewRecord 'OLD1' 'Disable' $true $OldRun
                    & $NewRecord 'OLD2' 'Disable' $false $OldRun 'Access is denied.'
                    & $NewRecord 'OLD3' 'Delete' 'WhatIf' $OldRun
                )
            } | Export-Clixml -LiteralPath $Store
            $Cleanup = @{ Disable = $true; DisableLastLogonDateMoreThan = 90; Delete = $true; DeleteListProcessedMoreThan = 30; DataStorePath = $Store }
        }

        It 'exports inventory, decisions, pending computers and history of a report-only run without touching the data store' {
            $Before = (Get-FileHash -LiteralPath $Store).Hash

            $Result = Invoke-ADComputersCleanup @Cleanup -ReportOnly -RunPackagePath 'TestDrive:\Packages'

            $Result.RunPackage.Path | Should -Be 'TestDrive:\Packages\cleanupmonster-computers'
            (Get-FileHash -LiteralPath $Store).Hash | Should -Be $Before
            $Package.RunMode | Should -Be 'PlanAndReport'
            $Rows = @{}
            foreach ($Row in $Package.Rows['computers']) { $Rows[$Row.name] = $Row }
            $Rows.Count | Should -Be 4
            $Rows['STALE'].decision | Should -Be 'Disable'
            $Rows['STALE'].reason | Should -Match '^Last logon was 200 days ago; the limit is 90\. '
            $Rows['STALE'].objectGuid | Should -Be $ComputerGuid.ToString('D')
            $Rows['STALE'].description | Should -Not -Match '[0-9a-f]{32}'
            $Rows['PENDING'].decision | Should -Be 'Already disabled'
            $Rows['ACTIVE'].decision | Should -Be 'Keep'
            $Rows['ACTIVE'].reason | Should -Match 'Last logon was 5 days ago; requires more than 90'
            $Package.Rows['actions'] | Should -HaveCount 0

            $Pending = $Package.Rows['pending-computers'][0]
            $Pending.nextAction | Should -Be 'Delete'
            # The rule needs more than 30 whole days on the list.
            $Pending.dueAt | Should -Be $PendingSince.AddDays(31)
            $Pending.isDue | Should -BeFalse
            $Pending.objectGuid | Should -Be $ComputerGuid.ToString('D')

            # Newest first, and what to act on opens first.
            $Package.Rows['history'].name | Should -Be @('OLD0', 'OLD3', 'OLD2', 'OLD1')
            $Package.Rows['history'].result | Should -Be @('Completed', 'WhatIf preview', 'Failed', 'Completed')
            $Package.Rows['computers'].name | Should -Be @('REMOTE', 'STALE', 'PENDING', 'ACTIVE')
            $Package.Dataset.Key | Should -Be @('pending-computers', 'computers', 'history', 'domains', 'actions')
            $Package.History | Should -HaveCount 2
            $Package.History[0].Ended | Should -Be $OldRun
            $Package.History[0].Values['disabled'] | Should -Be 1
            $Package.History[0].Values['deleted'] | Should -Be 0
            $Package.History[0].Values['failed'] | Should -Be 1
            $Package.Figures['to-disable'] | Should -Be 2
            $Package.Findings['computers-to-disable'] | Should -Be @('STALE', 'REMOTE')
        }

        It 'exports the result of a live run and leaves handled computers out of the findings' {
            Mock Disable-ADAccount { throw 'Access is denied.' } -ParameterFilter { $Identity -like 'CN=REMOTE*' }

            $null = Invoke-ADComputersCleanup @Cleanup -DisableLimit 0 -RunPackagePath 'TestDrive:\Packages'

            $Package.RunMode | Should -Be 'Applied'
            $Package.Figures['disabled'] | Should -Be 1
            $Package.Figures['failed'] | Should -Be 1
            $Package.Rows['actions'].name | Should -Be @('REMOTE', 'STALE')
            $Package.Rows['actions'][0].error | Should -Be 'Access is denied.'
            $Package.Findings['computer-cleanup-failed'] | Should -Be @('REMOTE')
            $Package.Findings['computers-to-disable'] | Should -Be @('REMOTE')
        }

        It 'does not call a disable and move complete when the domain has no target for the move' {
            $null = Invoke-ADComputersCleanup @Cleanup -DisableAndMove -DisableMoveTargetOrganizationalUnit @{ 'contoso.com' = 'OU=Computers,DC=contoso,DC=com' } -DisableLimit 0 -RunPackagePath 'TestDrive:\Packages'

            $Row = $Package.Rows['actions'] | Where-Object { $_.name -eq 'REMOTE' }
            $Row.action | Should -Be 'Disable and move'
            $Row.result | Should -Be 'Partially completed'
            $Row.error | Should -Be 'It was disabled but not moved.'
            ($Package.Rows['history'] | Where-Object { $_.name -eq 'REMOTE' }).result | Should -Be 'Partially completed'
            $Package.Findings['computer-cleanup-failed'] | Should -Contain 'REMOTE'
            $Package.Findings['computers-to-disable'] | Should -Contain 'REMOTE'
        }

        It 'does not count a preview as a change' {
            $null = Invoke-ADComputersCleanup @Cleanup -DisableLimit 0 -WhatIfDisable -WhatIfDelete -RunPackagePath 'TestDrive:\Packages'

            $Disabled | Should -HaveCount 0
            $Package.RunMode | Should -Be 'PlanAndReport'
            $Package.Figures['disabled'] | Should -Be 0
            $Package.Rows['actions'].result | Select-Object -Unique | Should -Be 'WhatIf preview'
        }

        It 'makes the same changes and only reports the problem when the package cannot be written' {
            Mock Export-RunPackage { throw 'The disk is full.' }

            $Result = Invoke-ADComputersCleanup @Cleanup -DisableLimit 0 -RunPackagePath 'TestDrive:\Packages'

            $Disabled | Should -HaveCount 2
            $Result.CurrentRun | Should -HaveCount 2
            (Import-Clixml -LiteralPath $Store).PendingDeletion.Count | Should -Be 3
            $Result.RunPackage.Error | Should -Be 'The disk is full.'
            @($LogLines | Where-Object { $_ -match 'could not be saved.*The disk is full' }) | Should -HaveCount 1
        }

        It 'stays completed and names the problem when the data store cannot be saved' {
            Set-ItemProperty -LiteralPath $Store -Name IsReadOnly -Value $true

            $null = Invoke-ADComputersCleanup @Cleanup -RunPackagePath 'TestDrive:\Packages'

            $Package.State | Should -Be 'Completed'
            $Package.Gap | Should -Match 'data store could not be saved'
        }

        It 'asks for nothing more and returns nothing more without the parameter' {
            $Result = Invoke-ADComputersCleanup @Cleanup -ReportOnly

            $QueriedProperties | Should -Not -Contain 'ObjectGUID'
            $Result.Contains('RunPackage') | Should -BeFalse
            $Result.CurrentRun[0].PSObject.Properties.Name | Should -Not -Contain 'ObjectGuid'
            $Package | Should -BeNullOrEmpty
        }

        It 'explains the selection in a report-only run' {
            $Result = Invoke-ADComputersCleanup @Cleanup -ReportOnly -ErrorVariable CleanupErrors

            $CleanupErrors | Should -HaveCount 0
            foreach ($Computer in $Result.CurrentRun) { $Computer.SelectionReason | Should -Match 'LastLogonDays=' }
        }

        It 'names a domain that could not be read and reports a run without any domain as failed' {
            $script:FailedDomains = @('emea.contoso.com')
            $null = Invoke-ADComputersCleanup @Cleanup -RunPackagePath 'TestDrive:\Packages'
            $Disabled | Should -HaveCount 0
            $Package.State | Should -Be 'Completed'
            $Package.Scope | Should -Be @('contoso.com')
            $Package.Gap | Should -Match 'emea.contoso.com could not be read. The server is not operational'

            $script:FailedDomains = @('contoso.com', 'emea.contoso.com')
            $null = Invoke-ADComputersCleanup @Cleanup -RunPackagePath 'TestDrive:\Packages'
            $Package.State | Should -Be 'Failed'
            $Package.Figures.Count | Should -Be 0
        }

        It 'reports a run below the safety limit as rejected' {
            $null = Invoke-ADComputersCleanup @Cleanup -SafetyADLimit 100 -RunPackagePath 'TestDrive:\Packages'

            $Disabled | Should -HaveCount 0
            $Package.State | Should -Be 'Rejected'
            $Package.StateReason | Should -Match 'safety limit of 100'
        }

        It 'leaves a failed package when the data store cannot be read' {
            Set-Content -LiteralPath $Store -Value 'not xml'

            $null = Invoke-ADComputersCleanup @Cleanup -RunPackagePath 'TestDrive:\Packages'

            $Package.State | Should -Be 'Failed'
            $Package.StateReason | Should -Match 'processed computers could not be read'
        }
    }

    Context 'Invoke-ADServiceAccountsCleanup' {
        BeforeEach {
            Mock Get-ADServiceAccount {
                if ($Server -in $script:FailedDomains) { throw 'The server is not operational.' }
                foreach ($Entry in @{ Name = 'gmsa-old'; Days = 200 }, @{ Name = 'gmsa-web'; Days = 3 }) {
                    [PSCustomObject] @{ Name = $Entry.Name; SamAccountName = "$($Entry.Name)$"; DistinguishedName = "CN=$($Entry.Name),DC=$Server"; Enabled = $true; ObjectClass = 'msDS-GroupManagedServiceAccount'; LastLogonDate = (Get-Date).AddDays(-$Entry.Days); PasswordLastSet = $null; WhenCreated = $null; ObjectGUID = [guid]::NewGuid(); PrincipalsAllowedToRetrieveManagedPassword = $null }
                }
            }
            $Cleanup = @{ Disable = $true; DisableLastLogonDateMoreThan = 90; DisableLimit = 0; RunPackagePath = 'TestDrive:\Packages' }
        }

        It 'exports every account with its decision and the actions of the run' {
            $null = Invoke-ADServiceAccountsCleanup @Cleanup

            $Package.ProviderId | Should -Be 'cleanupmonster-service-accounts'
            $Package.Rows['service-accounts'] | Should -HaveCount 4
            $Kept = @($Package.Rows['service-accounts'] | Where-Object { $_.name -eq 'gmsa-web' })[0]
            $Kept.decision | Should -Be 'Keep'
            $Kept.reason | Should -Match 'Last logon was 3 days ago; requires more than 90'
            $Package.Figures['disabled'] | Should -Be 2
            $Package.Findings.Count | Should -Be 0
        }

        It 'does not process the accounts of the previous domain again when a domain cannot be read' {
            $script:FailedDomains = @('dc1.emea.contoso.com')

            $null = Invoke-ADServiceAccountsCleanup @Cleanup -ErrorAction SilentlyContinue

            $Disabled | Should -Be @('CN=gmsa-old,DC=dc1.contoso.com')
            $Package.Scope | Should -Be @('contoso.com')
            $Package.Gap | Should -Match 'emea.contoso.com could not be read'
        }

        It 'handles the accounts it got and names the problem when a query <Case>' -ForEach @(
            @{ Case = 'returns only a part'; Returned = 1; Gap = 'could only be read in part' }
            @{ Case = 'returns nothing but an error'; Returned = 0; Gap = 'could not be read' }
        ) {
            Mock Get-ADServiceAccount {
                if ($Returned) { [PSCustomObject] @{ Name = 'gmsa-part'; SamAccountName = 'gmsa-part$'; DistinguishedName = 'CN=gmsa-part,DC=emea'; Enabled = $true; ObjectClass = 'msDS-GroupManagedServiceAccount'; LastLogonDate = (Get-Date).AddDays(-200) } }
                Write-Error 'The size limit was exceeded.'
            } -ParameterFilter { $Server -eq 'dc1.emea.contoso.com' }

            $null = Invoke-ADServiceAccountsCleanup @Cleanup -ErrorAction SilentlyContinue

            $Disabled | Should -HaveCount (1 + $Returned)
            $Package.Rows['service-accounts'] | Should -HaveCount (2 + $Returned)
            $Package.Gap | Should -Match "emea.contoso.com $Gap.*The size limit was exceeded"
        }
    }

    Context 'Invoke-ADSIDHistoryCleanup' {
        BeforeEach {
            $Known = 'S-1-5-21-1111111111-222222222-333333333'
            $Unknown = 'S-1-5-21-999999999-888888888-777777777'
            Mock Get-WinADSIDHistory {
                $Objects = foreach ($Number in 1, 2) {
                    [PSCustomObject] @{ Name = "User$Number"; SamAccountName = "user$Number"; Domain = 'contoso.com'; ObjectClass = 'user'; Enabled = $true; Count = 2; SIDHistory = [string[]] @("$Known-100$Number", "$Unknown-200$Number"); DomainsExpanded = @('fabrikam.com', $Unknown); Internal = @(); External = @("$Known-100$Number"); Unknown = @("$Unknown-200$Number"); DistinguishedName = "CN=User$Number,DC=contoso,DC=com" }
                }
                [ordered] @{ All = $Objects; DomainSIDs = @{ $Known = [PSCustomObject] @{ Domain = 'fabrikam.com'; Type = 'Trust' } }; $Known = $Objects; $Unknown = $Objects }
            }
            # An object that lost SID history is not found by this query anymore.
            $script:Cleaned = $false
            Mock Set-ADObject { $script:Cleaned = $true }
            Mock Get-ADObject { if (-not $script:Cleaned) { [PSCustomObject] @{ DistinguishedName = 'CN=User1,DC=contoso,DC=com'; ObjectGUID = $ComputerGuid } } } -ParameterFilter { $LDAPFilter }
            Mock Get-ADObject { [PSCustomObject] @{ SIDHistory = $null } } -ParameterFilter { $Identity }
            $Cleanup = @{ IncludeType = 'External'; DataStorePath = $Store; ReportPath = 'TestDrive:\Report.html'; RunPackagePath = 'TestDrive:\Packages' }
        }

        It 'exports objects with the reason for each source domain and the removed entries' {
            Mock Set-ADObject { throw 'Access is denied.' } -ParameterFilter { $Identity -like 'CN=User2*' }
            Mock Get-ADObject { [PSCustomObject] @{ SIDHistory = @("$Known-1002") } } -ParameterFilter { $Identity -like 'CN=User2*' }

            $null = Invoke-ADSIDHistoryCleanup @Cleanup -RemoveLimitSID 10 -RemoveLimitObject 10

            $User1 = @($Package.Rows['objects'] | Where-Object { $_.name -eq 'User1' })[0]
            $User1.decision | Should -Be 'Remove some'
            $User1.reason | Should -Match '1 of 2 entries match.*SID domain type Unknown is not included'
            $User1.objectGuid | Should -Be $ComputerGuid.ToString('D')
            $Package.Figures['entries-removed'] | Should -Be 1
            $Package.Figures['to-remove'] | Should -Be 2
            $Package.Findings['sid-history-to-remove'] | Should -Be @('User2')
            # Its entry from an unknown domain was not selected, so it is still there.
            $Package.Findings['sid-history-unknown-domain'] | Should -Be @('User1')
            $Package.Rows['actions'].result | Should -Be @('Failed', 'Completed')
            $Package.Rows['sid-domains'].type | Should -Contain 'External'
        }

        It 'stays completed and names the problem when the data store cannot be saved' {
            @{ History = @() } | Export-Clixml -LiteralPath $Store
            Set-ItemProperty -LiteralPath $Store -Name IsReadOnly -Value $true

            $null = Invoke-ADSIDHistoryCleanup @Cleanup

            $Package.State | Should -Be 'Completed'
            $Package.Gap | Should -Match 'data store could not be saved'
        }

        It 'does not count an entry that is still present after the removal' {
            Mock Get-ADObject { [PSCustomObject] @{ SIDHistory = @("$Known-1001") } } -ParameterFilter { $Identity -like 'CN=User1*' }

            $null = Invoke-ADSIDHistoryCleanup @Cleanup -RemoveLimitSID 10 -RemoveLimitObject 10

            $Package.Figures['entries-removed'] | Should -Be 1
            $Package.Figures['failed'] | Should -Be 1
            $Package.Findings['sid-history-to-remove'] | Should -Be @('User1')
        }

        It 'says when the inventory was incomplete' {
            Mock Get-WinADSIDHistory {
                $PSCmdlet.WriteError([System.Management.Automation.ErrorRecord]::new([Exception]::new('Unable to contact the server.'), 'Unreachable', 'ConnectionError', $null))
                [ordered] @{ All = @(); DomainSIDs = @{} }
            }

            $null = Invoke-ADSIDHistoryCleanup @Cleanup -ReportOnly -ErrorAction SilentlyContinue

            $Package.Gap | Should -Match 'Unable to contact the server'
            $Package.Figures['objects-with-sid-history'] | Should -Be 0
        }
    }

    Context 'Invoke-CloudDevicesCleanup' {
        BeforeEach {
            Mock Get-InitialCloudDevices {
                foreach ($Entry in @{ Name = 'PHONE-OLD'; Days = 200 }, @{ Name = 'PHONE-NEW'; Days = 5 }) {
                    [PSCustomObject] @{ Name = $Entry.Name; EntraDeviceObjectId = "object-$($Entry.Name)"; DeviceId = "device-$($Entry.Name)"; ManagedDeviceId = $null; HasEntraRecord = $true; HasIntuneRecord = $false; RecordState = 'EntraOnly'; Enabled = $true; OperatingSystem = 'iOS'; EntraLastSeen = [DateTimeOffset]::Now.AddDays(-$Entry.Days); EntraLastSeenDays = $Entry.Days; SelectionReason = $null }
                }
            }
            $PendingSince = (Get-Date).AddDays(-40)
            @{
                PendingActions = [ordered] @{ 'entra:object-GONE' = [PSCustomObject] @{ Name = 'PHONE-GONE'; EntraDeviceObjectId = 'object-GONE'; Action = 'Disable'; ActionStatus = 'True'; ActionDate = $PendingSince } }
                History        = @([PSCustomObject] @{ Name = 'PHONE-GONE'; EntraDeviceObjectId = 'object-GONE'; Action = 'Disable'; ActionStatus = 'True'; ActionDate = $PendingSince })
            } | Export-Clixml -LiteralPath $Store
            $Cleanup = @{ Disable = $true; DisableLastSeenEntraMoreThan = 180; DisableIncludeEntraOnly = $true; DisableListProcessedMoreThan = $null; Delete = $true; DeleteLastSeenEntraMoreThan = 180; DeleteListProcessedMoreThan = 30; DataStorePath = $Store; ReportPath = 'TestDrive:\Report.html'; RunPackagePath = 'TestDrive:\Packages' }
        }

        It 'exports devices, pending devices and stored history of a report-only run' {
            $null = Invoke-CloudDevicesCleanup @Cleanup -ReportOnly

            $Rows = @{}
            foreach ($Row in $Package.Rows['devices']) { $Rows[$Row.name] = $Row }
            $Rows['PHONE-OLD'].decision | Should -Be 'Disable'
            $Rows['PHONE-OLD'].entraObjectId | Should -Be 'object-PHONE-OLD'
            $Rows['PHONE-NEW'].decision | Should -Be 'Not required'
            $Package.Rows['actions'] | Should -HaveCount 0
            $Package.Rows['pending-devices'][0].isDue | Should -BeTrue
            $Package.Rows['pending-devices'][0].dueAt | Should -Be $PendingSince.AddDays(30)
            $Package.History[0].Values['disabled'] | Should -Be 1
            $Package.Findings['cloud-devices-to-disable'] | Should -Be @('PHONE-OLD')
        }

        It 'stays completed and names the problem when the data store cannot be saved' {
            Set-ItemProperty -LiteralPath $Store -Name IsReadOnly -Value $true

            $null = Invoke-CloudDevicesCleanup @Cleanup -Confirm:$false

            $Package.State | Should -Be 'Completed'
            $Package.Gap | Should -Match 'data store could not be saved'
        }

        It 'names the next step a pending <State> device can take after <Action>' -ForEach @(
            @{ State = 'IntuneOnly'; Action = 'Retire'; Enabled = $null; Next = 'Delete'; Days = 30 }
            @{ State = 'Matched'; Action = 'Retire'; Enabled = $true; Next = 'Disable'; Days = 10 }
            @{ State = 'Matched'; Action = 'Retire'; Enabled = $false; Next = 'Delete'; Days = 30 }
            @{ State = 'EntraOnly'; Action = 'Disable'; Enabled = $true; Next = $null }
        ) {
            @{ PendingActions = [ordered] @{ 'entra:object-GONE' = [PSCustomObject] @{ Name = 'PHONE-GONE'; EntraDeviceObjectId = 'object-GONE'; RecordState = $State; Enabled = $Enabled; Action = $Action; ActionStatus = 'True'; ActionDate = $PendingSince } }; History = @() } | Export-Clixml -LiteralPath $Store
            $Cleanup.DisableListProcessedMoreThan = 10

            $null = Invoke-CloudDevicesCleanup @Cleanup -DeleteIncludeIntuneOnly -ReportOnly

            $Pending = $Package.Rows['pending-devices'][0]
            $Pending.nextAction | Should -Be $Next
            $Pending.dueAt | Should -Be $(if ($Next) { $PendingSince.AddDays($Days) })
        }

        It 'exports the result of a live run' {
            Mock Disable-MyDevice { [PSCustomObject] @{ Success = $false; Message = 'Insufficient privileges.' } }

            $null = Invoke-CloudDevicesCleanup @Cleanup -Confirm:$false

            $Package.RunMode | Should -Be 'Applied'
            $Package.Rows['actions'][0].details | Should -Be 'Insufficient privileges.'
            $Package.Figures['failed'] | Should -Be 1
            $Package.Findings['cloud-device-cleanup-failed'] | Should -Be @('PHONE-OLD')
        }
    }
}

Describe 'Get-RunPackageTrend' {
    It 'joins actions of one run and leaves out figures the run did not record' {
        $Start = [DateTime]::new(2026, 3, 1, 8, 0, 0)
        $Actions = @(
            [PSCustomObject] @{ Date = $Start.AddDays(7); Key = 'deleted'; Done = $true; Failed = $false }
            [PSCustomObject] @{ Date = $Start.AddMinutes(20); Key = 'disabled'; Done = $false; Failed = $true }
            [PSCustomObject] @{ Date = $Start; Key = 'disabled'; Done = $true; Failed = $false }
            [PSCustomObject] @{ Date = $Start.AddDays(20); Key = 'disabled'; Done = $true; Failed = $false }
        )

        $Trend = @(Get-RunPackageTrend -Action $Actions -Before $Start.AddDays(14) -Figure 'disabled', 'deleted', 'failed' -MaximumGap ([TimeSpan]::FromHours(1)))

        $Trend | Should -HaveCount 2
        $Trend[0].Ended | Should -Be $Start.AddMinutes(20)
        $Trend[0].Values['disabled'] | Should -Be 1
        $Trend[0].Values['failed'] | Should -Be 1
        $Trend[0].Values.ContainsKey('deleted') | Should -BeFalse
        $Trend[1].Values['deleted'] | Should -Be 1
    }
}

Describe 'ConvertTo-RunPackageReason' {
    It 'reads <Value>' -ForEach @(
        @{ Value = 'LastLogonDays=549 (LastLogonDateMoreThan=90); CreatedDays=Unknown allowed (RequireWhenCreatedMoreThan=90)'; Expected = 'Last logon was 549 days ago; the limit is 90. The creation date is not known, and the rules allow that.' }
        @{ Value = 'LastLogonDate=2026-01-05 (LastLogonDateOlderThan=02/01/2026 00:00:00)'; Expected = 'Last logon was on 2026-01-05; the limit is 2026-02-01.' }
        @{ Value = 'Enabled=False (IsEnabled=False); ServicePrincipalNameCount=0 (NoServicePrincipalName=True)'; Expected = 'It is disabled. It has no service principal names.' }
        @{ Value = 'OperatingSystem=Windows 10 (19045) (IncludeSystems=Windows 10*,Windows 11*)'; Expected = 'The operating system Windows 10 (19045) is on the include list.' }
        @{ Value = 'LastLogonDays=unknown (TreatMissingLastLogonDateAsStale=True)'; Expected = 'The last logon is not known, and the rules allow that.' }
        @{ Value = 'Selected by account scope; no age criterion configured'; Expected = 'It is in scope, and no age rule is set.' }
        @{ Value = 'RecordState=Matched; IntuneLastSeenDays=288 > 180 (recent Intune activity protection); PendingDays=30 >= 30; PreviousAction=StageDelete'; Expected = 'Last seen in Intune 288 days ago; the limit is 180. On the pending list for 30 days; the limit is 30. Found in Entra ID and Intune. The previous action was stage delete.' }
        @{ Value = 'IncludeAutopilotGroupTag=Kiosk,Lab; OwnerState=WithoutOwner'; Expected = 'The rules include the Autopilot group tag Kiosk, Lab. The rules require the owner state WithoutOwner.' }
        @{ Value = 'A reason from another version'; Expected = 'A reason from another version.' }
    ) {
        ConvertTo-RunPackageReason -Value $Value | Should -BeExactly $Expected
    }
}

Describe 'Select-RunPackageHistory' {
    It 'keeps the newest entries and says how many there are' {
        $Selected = Select-RunPackageHistory -History (1..5) -Maximum 2

        $Selected.Records | Should -Be @(4, 5)
        $Selected.Note | Should -Match 'newest 2 of 5'
    }
}
