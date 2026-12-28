function Save-CleanupRunPackage {
    <#
    .SYNOPSIS
    Writes the run package of one cleanup run and reports a failure without stopping the cleanup.

    .DESCRIPTION
    Content returns the parameters for Export-RunPackage that describe the run. Everything, including collecting that
    content, happens inside one try block. The result says where the package is, or why it could not be written.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $Path,
        [Parameter(Mandatory)][DateTime] $Started,
        [string] $ProductVersion,
        # Set when the run did its work but could not save the data store.
        [string] $DataStoreError,
        [Parameter(Mandatory)][scriptblock] $Content
    )

    try {
        $ErrorActionPreference = 'Stop'
        $PackageSplat = & $Content
        if ($DataStoreError) {
            $PackageSplat['Gap'] = @($PackageSplat['Gap'] | Where-Object { $_ }) + (ConvertTo-RunPackageText -Value "The data store could not be saved, so the next run will not know the pending objects and history of this run. $DataStoreError")
        }
        if ($ProductVersion -and $ProductVersion -ne '0.0') { $PackageSplat['ProductVersion'] = $ProductVersion }
        # The importer sets the size it accepts, so a large package is written and reported instead of lost.
        $Package = Export-RunPackage -Path $Path -Started $Started -MaximumSizeMB 2048 @PackageSplat
        Write-Color -Text '[i] ', 'Run package saved to ', $Package.Path -Color Yellow, White, Green
        if ($Package.SizeBytes -gt 100MB) {
            Write-Color -Text '[w] ', "The run package has $([Math]::Ceiling($Package.SizeBytes / 1MB)) MB. Raise the size limit of the import job, which is 100 MB by default." -Color Yellow, DarkYellow
        }
        [PSCustomObject] @{ Path = $Package.Path; State = $Package.State; Error = $null }
    } catch {
        $Message = $_.Exception.Message
        try {
            Write-Color -Text '[e] ', "The run package could not be saved to $Path. The cleanup itself is not affected. Error: $Message" -Color Yellow, Red
        } catch {
            Write-Verbose "The run package failure could not be logged: $($_.Exception.Message)"
        }
        [PSCustomObject] @{ Path = $null; State = $null; Error = $Message }
    }
}
