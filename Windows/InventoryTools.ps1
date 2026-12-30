function ConvertTo-GiB($Bytes) {
    if ($null -ne $Bytes) { [math]::Round($Bytes / 1GB, 2) }
}

function Get-InventoryReport {
    [CmdletBinding()]
    param([switch]$IncludeSoftware)

    $issues = [Collections.Generic.List[string]]::new()
    $data = @{}
    foreach ($class in 'ComputerSystem','OperatingSystem','Processor','VideoController','LogicalDisk') {
        try {
            $data[$class] = @(Get-CimInstance -ClassName "Win32_$class" -ErrorAction Stop)
            if (!$data[$class].Count) { $issues.Add("No records for $class") }
        } catch {
            $issues.Add("Cannot read $class ($($_.Exception.GetType().Name))")
            $data[$class] = @()
        }
    }
    $system = $data.ComputerSystem[0]
    $os = $data.OperatingSystem[0]
    $programs = if ($IncludeSoftware) {
        $suffix = 'Microsoft\Windows\CurrentVersion\Uninstall\*'
        $roots = [ordered]@{
            Machine = "HKLM:\SOFTWARE\$suffix"
            Machine32 = "HKLM:\SOFTWARE\WOW6432Node\$suffix"
            User = "HKCU:\SOFTWARE\$suffix"
        }
        foreach ($scope in $roots.Keys) {
            try {
                Get-ItemProperty -Path $roots[$scope] -ErrorAction Stop |
                    Where-Object { $_.DisplayName -and $_.SystemComponent -ne 1 } |
                    Select-Object @{n='Name';e={$_.DisplayName}}, @{n='Version';e={$_.DisplayVersion}},
                        Publisher, @{n='Scope';e={$scope}}
            } catch {
                $issues.Add("Cannot read $scope software ($($_.Exception.GetType().Name))")
            }
        }
    }
    [pscustomobject]@{
        CapturedUtc = [datetime]::UtcNow.ToString('o')
        Manufacturer = $system.Manufacturer
        Model = $system.Model
        OS = $os.Caption
        Version = $os.Version
        Build = $os.BuildNumber
        Architecture = $os.OSArchitecture
        LastBoot = $os.LastBootUpTime
        MemoryGiB = ConvertTo-GiB $system.TotalPhysicalMemory
        Processors = @($data.Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors)
        Graphics = @($data.VideoController | Select-Object Name, DriverVersion)
        Volumes = @(
            foreach ($disk in $data.LogicalDisk) {
                if ($disk.DriveType -ne 3) { continue }
                [pscustomobject]@{
                    Drive = $disk.DeviceID
                    FileSystem = $disk.FileSystem
                    SizeGiB = ConvertTo-GiB $disk.Size
                    FreeGiB = ConvertTo-GiB $disk.FreeSpace
                    FreePercent = if ($disk.Size -gt 0 -and $null -ne $disk.FreeSpace) {
                        [math]::Round(100.0 * $disk.FreeSpace / $disk.Size, 1)
                    }
                }
            }
        )
        SoftwareRequested = $IncludeSoftware.IsPresent
        Software = @($programs | Sort-Object Name, Version, Publisher, Scope -Unique)
        Issues = $issues.ToArray()
    }
}
