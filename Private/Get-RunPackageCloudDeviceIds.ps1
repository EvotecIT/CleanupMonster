function Get-RunPackageCloudDeviceIds {
    param([PSObject] $Device)
    [ordered] @{
        entraObjectId     = ConvertTo-RunPackageText -Value $Device.EntraDeviceObjectId
        entraDeviceId     = ConvertTo-RunPackageText -Value $Device.DeviceId
        intuneDeviceId    = ConvertTo-RunPackageText -Value $Device.ManagedDeviceId
        autopilotDeviceId = ConvertTo-RunPackageText -Value $Device.AutopilotDeviceId
    }
}
