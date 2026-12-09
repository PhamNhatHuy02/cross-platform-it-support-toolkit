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
    $processors = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue |
        Where-Object { $null -ne $_.LoadPercentage })
    $cpuUsage = if ($processors.Count -gt 0) {
        [math]::Round((($processors | Measure-Object -Property LoadPercentage -Average).Average), 1)
    } else {
        "N/A"
    }
    $batteries = @(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue)
    $batteryCharge = if ($batteries.Count -gt 0 -and $null -ne $batteries[0].EstimatedChargeRemaining) {
        $batteries[0].EstimatedChargeRemaining
    } else {
        "N/A"
    }
    $batteryStatus = if ($batteries.Count -gt 0 -and $null -ne $batteries[0].BatteryStatus) {
        $batteries[0].BatteryStatus
    } else {
        "N/A"
    }
    $thermalZones = @(Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction SilentlyContinue |
        Where-Object { $null -ne $_.CurrentTemperature })
    $temperatureC = if ($thermalZones.Count -gt 0) {
        $temperatures = @($thermalZones | ForEach-Object {
            [math]::Round(($_.CurrentTemperature / 10) - 273.15, 1)
        })
        [math]::Round((($temperatures | Measure-Object -Average).Average), 1)
    } else {
        "N/A"
    }

    [pscustomobject]@{
        ComputerName  = $env:COMPUTERNAME
        SerialNumber  = $bios.SerialNumber
        OperatingSystem = $os.Caption
        OSVersion     = $os.Version
        Build         = $os.BuildNumber
        LastBoot      = $os.LastBootUpTime
        Uptime        = "{0}d {1}h {2}m" -f $uptime.Days, $uptime.Hours, $uptime.Minutes
        CPUUsagePercent = $cpuUsage
        TotalRAMGB    = [math]::Round($computer.TotalPhysicalMemory / 1GB, 2)
        FreeRAMGB     = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
        CDriveFreeGB  = [math]::Round($systemDrive.FreeSpace / 1GB, 2)
        CDriveSizeGB  = [math]::Round($systemDrive.Size / 1GB, 2)
        BatteryChargePercent = $batteryCharge
        BatteryStatus = $batteryStatus
        TemperatureC  = $temperatureC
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

function Export-InventoryHtmlReport {
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $path = Join-Path $OutputDirectory "windows-inventory-$timestamp.html"
    $health = Get-SystemHealth
    $style = @"
<style>
body { font-family: Segoe UI, Arial, sans-serif; margin: 2rem; color: #202124; }
h1 { color: #1f4e79; }
table { border-collapse: collapse; min-width: 720px; }
th, td { border: 1px solid #c8c8c8; padding: 0.45rem 0.65rem; text-align: left; }
th { background: #eaf2f8; }
</style>
"@
    $table = $health | ConvertTo-Html -Property ComputerName, SerialNumber, OperatingSystem, OSVersion, Build, LastBoot, Uptime, CPUUsagePercent, TotalRAMGB, FreeRAMGB, CDriveFreeGB, CDriveSizeGB, BatteryChargePercent, BatteryStatus, TemperatureC, IPv4Addresses, CollectedAt -Fragment
    $html = ConvertTo-Html -Title "Windows Inventory Report" -Head $style -Body "<h1>Windows Inventory Report</h1><p>Generated: $($health.CollectedAt)</p>$table"
    Set-Content -LiteralPath $path -Value $html -Encoding UTF8
    Write-Host "HTML report written to: $path" -ForegroundColor Green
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

function Repair-Network {
    if (-not (Test-IsAdministrator)) {
        Write-Warning "Network repair requires an elevated PowerShell window."
        return
    }

    Write-Host "`nNetwork repair actions:" -ForegroundColor Cyan
    Write-Host "- ipconfig /flushdns"
    Write-Host "- netsh winsock reset"
    Write-Warning "Winsock reset can interrupt network applications and may require a restart."

    if (-not (Confirm-Action -Message "Run these network repair commands?")) {
        Write-Host "Network repair cancelled." -ForegroundColor Yellow
        return
    }

    $flushOutput = @(& ipconfig.exe /flushdns 2>&1)
    $flushCode = $LASTEXITCODE
    $winsockOutput = @(& netsh.exe winsock reset 2>&1)
    $winsockCode = $LASTEXITCODE

    Write-Host "`nipconfig /flushdns (exit code $flushCode)"
    $flushOutput | ForEach-Object { Write-Host $_ }
    Write-Host "`nnetsh winsock reset (exit code $winsockCode)"
    $winsockOutput | ForEach-Object { Write-Host $_ }
    Write-Host "`nRun option 3 again to verify connectivity. Restart Windows if the Winsock command requests it." -ForegroundColor Yellow
}

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Confirm-Action {
    param([Parameter(Mandatory = $true)][string]$Message)

    $answer = Read-Host "$Message Type YES to continue"
    return ($answer -ceq "YES")
}

function Clear-UserTemp {
    $tempPath = [IO.Path]::GetFullPath($env:TEMP)
    $profilePath = [IO.Path]::GetFullPath($env:USERPROFILE).TrimEnd("\")

    if ($tempPath -notlike "$profilePath\*") {
        throw "Refusing to clean an unexpected TEMP path: $tempPath"
    }

    $items = @(Get-ChildItem -LiteralPath $tempPath -Force -ErrorAction Stop)
    if ($items.Count -eq 0) {
        Write-Host "TEMP is already empty: $tempPath" -ForegroundColor Green
        return
    }

    Write-Host "`nTEMP cleanup preview" -ForegroundColor Cyan
    Write-Host "Target: $tempPath"
    Write-Host "Items found: $($items.Count)"

    if (-not (Confirm-Action -Message "Delete these items from the current user's TEMP folder?")) {
        Write-Host "Cleanup cancelled." -ForegroundColor Yellow
        return
    }

    $removed = 0
    $failed = 0
    foreach ($item in $items) {
        try {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
            $removed++
        } catch {
            $failed++
            Write-Warning "Skipped $($item.Name): $($_.Exception.Message)"
        }
    }

    Write-Host "Cleanup complete. Removed: $removed; skipped: $failed" -ForegroundColor Green
}

function Restart-PrintSpooler {
    if (-not (Test-IsAdministrator)) {
        Write-Warning "Restarting Print Spooler requires an elevated PowerShell window."
        return
    }

    $service = Get-Service -Name Spooler -ErrorAction Stop
    Write-Host "`nPrint Spooler status: $($service.Status)"

    if (-not (Confirm-Action -Message "Restart the Print Spooler service?")) {
        Write-Host "Print Spooler restart cancelled." -ForegroundColor Yellow
        return
    }

    if ($service.Status -eq "Stopped") {
        Start-Service -Name Spooler -ErrorAction Stop
    } else {
        Restart-Service -Name Spooler -Force -ErrorAction Stop
    }

    Start-Sleep -Seconds 1
    $newStatus = (Get-Service -Name Spooler -ErrorAction Stop).Status
    Write-Host "Print Spooler status after operation: $newStatus" -ForegroundColor Green
}

function Show-Menu {
    while ($true) {
        Write-Host "`nIT Helpdesk Toolkit" -ForegroundColor Cyan
        Write-Host "1. Show system health"
        Write-Host "2. Export inventory CSV"
        Write-Host "3. Run network diagnostics (read-only)"
        Write-Host "4. Clean current user's TEMP folder (confirmation)"
        Write-Host "5. Restart Print Spooler (admin + confirmation)"
        Write-Host "6. Export inventory HTML"
        Write-Host "7. Repair network (admin + confirmation)"
        Write-Host "0. Exit"
        $choice = Read-Host "Choose an option"

        switch ($choice) {
            "1" { Show-SystemHealth }
            "2" { Export-InventoryReport }
            "3" { Show-NetworkDiagnostics }
            "4" { Clear-UserTemp }
            "5" { Restart-PrintSpooler }
            "6" { Export-InventoryHtmlReport }
            "7" { Repair-Network }
            "0" { return }
            default { Write-Warning "Unknown option." }
        }
    }
}

Show-Menu
