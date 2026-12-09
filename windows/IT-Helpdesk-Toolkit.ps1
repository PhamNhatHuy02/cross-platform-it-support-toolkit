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

function Test-PingTarget {
    param([Parameter(Mandatory = $true)][string]$Target)

    $reachable = Test-Connection -ComputerName $Target -Count 2 -Quiet -ErrorAction SilentlyContinue
    $result = if ($reachable) { "PASS" } else { "FAIL" }

    [pscustomobject]@{
        Check   = "Ping"
        Target  = $Target
        Result  = $result
        Details = if ($reachable) { "Reply received" } else { "No reply" }
    }
}

function Get-NetworkDiagnostics {
    $results = New-Object 'System.Collections.Generic.List[object]'
    $adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue |
        Where-Object { $_.Status -eq "Up" })

    if ($adapters.Count -eq 0) {
        $results.Add([pscustomobject]@{
            Check   = "Adapter"
            Target  = "All"
            Result  = "FAIL"
            Details = "No active network adapter found"
        })
        return $results
    }

    foreach ($adapter in $adapters) {
        $config = Get-NetIPConfiguration -InterfaceIndex $adapter.ifIndex -ErrorAction SilentlyContinue
        $ipv4 = @($config.IPv4Address | ForEach-Object { $_.IPAddress }) -join "; "
        $gatewayRoutes = @()
        if (Get-Command Get-NetRoute -ErrorAction SilentlyContinue) {
            $gatewayRoutes = @(Get-NetRoute -InterfaceIndex $adapter.ifIndex -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_.NextHop) -and $_.NextHop -ne "0.0.0.0" } |
                Select-Object -ExpandProperty NextHop -Unique)
        }
        $gateway = $gatewayRoutes -join "; "
        $dns = @($config.DnsServer.ServerAddresses) -join "; "

        $results.Add([pscustomobject]@{
            Check   = "Adapter"
            Target  = $adapter.Name
            Result  = $adapter.Status
            Details = "IPv4=$ipv4; Gateway=$gateway; DNS=$dns; Link=$($adapter.LinkSpeed)"
        })

        foreach ($target in $gatewayRoutes) {
            if (-not [string]::IsNullOrWhiteSpace($target)) {
                $results.Add((Test-PingTarget -Target $target))
            }
        }
    }

    foreach ($target in @("1.1.1.1", "8.8.8.8")) {
        $results.Add((Test-PingTarget -Target $target))
    }

    try {
        if (-not (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue)) {
            throw "Resolve-DnsName is unavailable"
        }

        $resolved = @(Resolve-DnsName -Name "www.microsoft.com" -Type A -ErrorAction Stop |
            Where-Object { $_.Type -eq "A" } |
            Select-Object -ExpandProperty IPAddress)

        $results.Add([pscustomobject]@{
            Check   = "DNS"
            Target  = "www.microsoft.com"
            Result  = "PASS"
            Details = "Resolved to: $($resolved -join ', ')"
        })
    } catch {
        $results.Add([pscustomobject]@{
            Check   = "DNS"
            Target  = "www.microsoft.com"
            Result  = "FAIL"
            Details = $_.Exception.Message
        })
    }

    return $results
}

function Show-NetworkDiagnostics {
    Write-Host "`nNetwork diagnostics (read-only)`n" -ForegroundColor Cyan
    $results = @(Get-NetworkDiagnostics)
    $results | Format-Table -AutoSize

    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $path = Join-Path $OutputDirectory "windows-network-$timestamp.csv"
    $results | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
    Write-Host "Network report written to: $path" -ForegroundColor Green
}

function Show-Menu {
    while ($true) {
        Write-Host "`nIT Helpdesk Toolkit" -ForegroundColor Cyan
        Write-Host "1. Show system health"
        Write-Host "2. Export inventory CSV"
        Write-Host "3. Run network diagnostics (read-only)"
        Write-Host "0. Exit"
        $choice = Read-Host "Choose an option"

        switch ($choice) {
            "1" { Show-SystemHealth }
            "2" { Export-InventoryReport }
            "3" { Show-NetworkDiagnostics }
            "0" { return }
            default { Write-Warning "Unknown option." }
        }
    }
}

Show-Menu
