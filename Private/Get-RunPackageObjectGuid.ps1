function Get-RunPackageObjectGuid {
    param([string] $DistinguishedName, $Guids)
    $Guid = $null
    if ($DistinguishedName -and $Guids.TryGetValue($DistinguishedName, [ref] $Guid)) { $Guid }
}
