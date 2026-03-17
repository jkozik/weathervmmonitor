# Monitor Cumulus running on Windows 10 VM
The weather software Cumulus sometimes hangs. I blame the weather station having a variable and sometimes too slow response time.  I will be fine for days at a time then get stuck.  Since the retry mechanism is limited, it just sits there with an Error dialog box, waiting for someone to clear.  

There's a couple of scripts here that make sure that the Cumulus software is not stuck.  It looks at the log file and if it gets older than 10 minutes, it assumes that Cumulus is stuck.   A powerscript detects this condition and clears the task and restarts it.

Indeed, some times the monitor script gets stuck (don't know why), so I have a watch dog script that makes sure the monitor does not get stuck.

And, in the spirit of monitoring, I have a couple of Zabbix items and triggers that tracks all of this.

## Basic setup
On the Windows 10 VM, I setup a directory with the two scripts:
```powershell
PS C:\users\jackk\scripts> dir


    Directory: C:\users\jackk\scripts


Mode                 LastWriteTime         Length Name
----                 -------------         ------ ----
-a----          2/4/2026   4:34 PM           7408 MonitorCumulusDatafreshness.ps1
-a----         3/15/2026   9:59 AM           1982 WatchdogCumulusMonitor.ps1


PS C:\users\jackk\scripts>

```
And I setup a log file directory.  Two log files will get created here.
```powershell
PS C:\Logs> ls


    Directory: C:\Logs


Mode                 LastWriteTime         Length Name
----                 -------------         ------ ----
-a----         3/17/2026   8:44 AM        2667461 CumulusMonitor.log
-a----         3/17/2026   8:42 AM          19421 CumulusWatchdog.log

PS C:\Logs>
```

## Schedule Tasks
The windows task scheduler has a robust GUI, but it is hard to write a document that describes how to provision a task, thus it is best to write script to setup tasks.
```powershell
# Re-register both tasks to run as SYSTEM regardless of login state
Unregister-ScheduledTask -TaskName "Monitor Cumulus Data Freshness" -Confirm:$false
Unregister-ScheduledTask -TaskName "Watchdog Cumulus Monitor" -Confirm:$false

$monitorScript = "C:\Users\jackk\Scripts\MonitorCumulusDataFreshness.ps1"
$watchdogScript = "C:\Users\jackk\Scripts\WatchdogCumulusMonitor.ps1"

$monitorAction = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File `"$monitorScript`""

$watchdogAction = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File `"$watchdogScript`""

$monitorTriggers = @(
    (New-ScheduledTaskTrigger -AtStartup),
    (New-ScheduledTaskTrigger -AtLogon)
)

$watchdogTrigger = New-ScheduledTaskTrigger `
    -RepetitionInterval (New-TimeSpan -Minutes 5) `
    -Once -At (Get-Date)

$monitorSettings = New-ScheduledTaskSettingsSet `
    -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -RestartCount 3 `
    -RestartInterval (New-TimeSpan -Minutes 1) `
    -MultipleInstances IgnoreNew

$watchdogSettings = New-ScheduledTaskSettingsSet `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 2) `
    -RestartCount 3 `
    -RestartInterval (New-TimeSpan -Minutes 1) `
    -MultipleInstances IgnoreNew

Register-ScheduledTask `
    -TaskName "Monitor Cumulus Data Freshness" `
    -Action $monitorAction `
    -Trigger $monitorTriggers `
    -Settings $monitorSettings `
    -RunLevel Highest `
    -User "SYSTEM"

Register-ScheduledTask `
    -TaskName "Watchdog Cumulus Monitor" `
    -Action $watchdogAction `
    -Trigger $watchdogTrigger `
    -Settings $watchdogSettings `
    -RunLevel Highest `
    -User "SYSTEM"


```

## Verify setup
After running the above, run a quick manual check:

```powershell
Start-ScheduledTask -TaskName "Watchdog Cumulus Monitor"
Start-Sleep -Seconds 10
Get-Content C:\Logs\CumulusWatchdog.log -Tail 5
```

It returns as follows:
```powershell
PS C:\WINDOWS\system32> Start-ScheduledTask -TaskName "Watchdog Cumulus Monitor"
>> Start-Sleep -Seconds 10
>> Get-Content C:\Logs\CumulusWatchdog.log -Tail 5
2026-03-17 06:41:58  OK: Monitor log is 0.2 minutes old. Monitor is healthy.
2026-03-17 06:46:58  OK: Monitor log is 0.2 minutes old. Monitor is healthy.
2026-03-17 06:51:58  OK: Monitor log is 0.2 minutes old. Monitor is healthy.
2026-03-17 06:56:58  OK: Monitor log is 0.2 minutes old. Monitor is healthy.
2026-03-17 06:59:01  OK: Monitor log is 0.2 minutes old. Monitor is healthy.
PS C:\WINDOWS\system32>
```

## Ongoing verification
Just to make sure everything is running ok.
```powershell
Get-ScheduledTask | Where-Object { $_.TaskName -like "*Cumulus*" } | Get-ScheduledTaskInfo | Select-Object TaskName, LastRunTime, LastTaskResult
Get-Process -Name "powershell" | Select-Object Id, StartTime, CPU
Get-Content C:\Logs\CumulusMonitor.log -Tail 5
Get-Content C:\Logs\CumulusWatchdog.log -Tail 5
```

Here's an example of how it returns:
```
PS C:\> Get-ScheduledTask | Where-Object { $_.TaskName -like "*Cumulus*" } | Get-ScheduledTaskInfo | Select-Object TaskName, LastRunTime, LastTaskResult

TaskName                                                  LastRunTime            LastTaskResult
--------                                                  -----------            --------------
Cumulus                                                   3/17/2026 6:05:05 AM           267009
Monitor Cumulus Data Freshness                            11/30/1999 12:00:00 AM         267011
Watchdog Cumulus Monitor                                  3/17/2026 8:52:52 AM                0
SyncBackPro Dad Weather Cumulus Folder to Synology to zip 3/17/2026 4:00:00 AM                0


PS C:\>
PS C:\> Get-Process -Name "powershell" | Select-Object Id, StartTime, CPU

  Id StartTime                 CPU
  -- ---------                 ---
3864 3/17/2026 6:37:43 AM  4.03125
7400 3/17/2026 6:38:33 AM 7.546875


PS C:\> Get-Content C:\Logs\CumulusMonitor.log -Tail 5
>> Get-Content C:\Logs\CumulusWatchdog.log -Tail 5
2026-03-17 08:50:02  Cumulus runtime: 164.7 min | realtime.txt age: 0.3 min
2026-03-17 08:51:02  Cumulus runtime: 165.7 min | realtime.txt age: 0.3 min
2026-03-17 08:52:02  Cumulus runtime: 166.7 min | realtime.txt age: 0.3 min
2026-03-17 08:53:02  Cumulus runtime: 167.7 min | realtime.txt age: 0.3 min
2026-03-17 08:54:02  Cumulus runtime: 168.7 min | realtime.txt age: 0.3 min
2026-03-17 08:32:46  OK: Monitor log is 0.8 minutes old. Monitor is healthy.
2026-03-17 08:37:46  OK: Monitor log is 0.8 minutes old. Monitor is healthy.
2026-03-17 08:42:48  OK: Monitor log is 0.8 minutes old. Monitor is healthy.
2026-03-17 08:47:45  OK: Monitor log is 0.7 minutes old. Monitor is healthy.
2026-03-17 08:52:47  OK: Monitor log is 0.7 minutes old. Monitor is healthy.
PS C:\>
```

## Troubleshooting Codes
- 267009 — task stopped/killed externally
- 267011 — task failed to start (wrong path, permissions)
- 267014 — execution time limit exceeded
- 2147946720 — task already running (hung process blocking new instance)
- 4294967295 — still running / unknown state (often means session problem)

## What is supposed to happen
If Cumulus gets stuck, the script will remove the Cumulus task, wait a little, then recreate it. This should not happen that often.

The VM that runs Cumulus is scheduled to reboot at 6am and 6pm everyday. This is by design to clear some unknown memory leak that freezed the program.  

The Watch Dog script is to verify the monitor script.  Again, this should not run very often

And finally, there are a couple of Zabbix items/riggers monitoring all of this.

Reminder of key objective:  key the weather data fresh.  The website has proven to be very robust; the weak point is the data source.  These scripts address data source freezes. 
