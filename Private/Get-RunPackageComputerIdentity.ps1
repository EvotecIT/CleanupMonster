function Get-RunPackageComputerIdentity {
    param([PSObject] $Computer)
    $Name = if ($Computer.SamAccountName) { ([string] $Computer.SamAccountName).TrimEnd('$') } else { $Computer.DNSHostName }
    [ordered] @{
        name       = ConvertTo-RunPackageText -Value $Name -MaximumLength 512
        domain     = $Computer.DomainName
        objectGuid = if ($Computer.ObjectGuid) { ([guid] $Computer.ObjectGuid).ToString('D') }
    }
}
