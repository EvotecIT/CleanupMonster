function Get-RunPackageCloudDeviceName {
    param([PSObject] $Device)
    $Name = foreach ($Value in $Device.Name, $Device.AutopilotSerialNumber, $Device.EntraDeviceObjectId, $Device.ManagedDeviceId, $Device.AutopilotDeviceId) {
        if (-not [string]::IsNullOrWhiteSpace([string] $Value)) { $Value; break }
    }
    ConvertTo-RunPackageText -Value $Name -MaximumLength 512
}
