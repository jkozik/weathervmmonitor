
#Requires -Version 3.0

$MonitorLog     = "C:\Logs\CumulusMonitor.log"
$WatchdogLog    = "C:\Logs\CumulusWatchdog.log"
$ScriptPath     = "C:\Users\jackk\Scripts\MonitorCumulusDataFreshness.ps1"
$MaxAgeMinutes  = 10

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$timestamp  $Message" | Add-Content -Path $WatchdogLog -Encoding UTF8
}

$LogDir = Split-Path $WatchdogLog
if (-not (Test-Path $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}

if (-not (Test-Path $MonitorLog)) {
    Write-Log "WARNING: Monitor log not found at $MonitorLog - starting monitor fresh."
} else {
    $ageMinutes = (New-TimeSpan -Start (Get-Item $MonitorLog).LastWriteTime -End (Get-Date)).TotalMinutes
    $ageRounded = [math]::Round($ageMinutes, 1)

    if ($ageMinutes -le $MaxAgeMinutes) {
        Write-Log "OK: Monitor log is $ageRounded minutes old. Monitor is healthy."
        exit 0
    }

    Write-Log "STALE: Monitor log is $ageRounded minutes old (threshold: $MaxAgeMinutes min). Restarting monitor."

    Get-Process -Name "powershell" | ForEach-Object {
        try {
            $wmi = Get-WmiObject Win32_Process -Filter "ProcessId=$($_.Id)"
            if ($wmi.CommandLine -like "*MonitorCumulusDataFreshness*") {
                Write-Log "Killing hung monitor process (PID: $($_.Id))"
                $_.Kill()
            }
        } catch {
            Write-Log "ERROR checking process $($_.Id): $_"
        }
    }

    Start-Sleep -Seconds 2
}

if (Test-Path $ScriptPath) {
    try {
        Start-Process "powershell.exe" -ArgumentList "-WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`"" -WindowStyle Hidden
        Write-Log "Monitor started successfully."
    } catch {
        Write-Log "ERROR starting monitor: $_"
    }
} else {
    Write-Log "ERROR: Monitor script not found at $ScriptPath"
}
