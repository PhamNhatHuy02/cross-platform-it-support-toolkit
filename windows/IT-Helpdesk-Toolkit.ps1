[CmdletBinding()]
param(
    [string]$OutputDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $OutputDirectory = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\docs\sample-reports"))
}

function Get-SystemHealth {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem
    $bios = Get-CimInstance -ClassName Win32_BIOS
    $systemDrive = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'"
    $uptime = (Get-Date) - $os.LastBootUpTime

    [pscustomobject]@{
        ComputerName  = $env:COMPUTERNAME
        SerialNumber  = $bios.SerialNumber
        OperatingSystem = $os.Caption
        OSVersion     = $os.Version
        Build         = $os.BuildNumber
        LastBoot      = $os.LastBootUpTime
        Uptime        = "{0}d {1}h {2}m" -f $uptime.Days, $uptime.Hours, $uptime.Minutes
        TotalRAMGB    = [math]::Round($computer.TotalPhysicalMemory / 1GB, 2)
        FreeRAMGB     = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
        CDriveFreeGB  = [math]::Round($systemDrive.FreeSpace / 1GB, 2)
        CDriveSizeGB  = [math]::Round($systemDrive.Size / 1GB, 2)
        IPv4Addresses = ((Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                    Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -ne "0.0.0.0" } |
                    Select-Object -ExpandProperty IPAddress) -join "; ")
        CollectedAt   = Get-Date
    }
}

function Show-SystemHealth {
    Write-Host "`nSystem health`n" -ForegroundColor Cyan
    Get-SystemHealth | Format-List
}

function Export-InventoryReport {
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $path = Join-Path $OutputDirectory "windows-inventory-$timestamp.csv"
    Get-SystemHealth | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
    Write-Host "Report written to: $path" -ForegroundColor Green
}

function Show-Menu {
    while ($true) {
        Write-Host "`nIT Helpdesk Toolkit" -ForegroundColor Cyan
        Write-Host "1. Show system health"
        Write-Host "2. Export inventory CSV"
        Write-Host "0. Exit"
        $choice = Read-Host "Choose an option"

        switch ($choice) {
            "1" { Show-SystemHealth }
            "2" { Export-InventoryReport }
            "0" { return }
            default { Write-Warning "Unknown option." }
        }
    }
}

Show-Menu
