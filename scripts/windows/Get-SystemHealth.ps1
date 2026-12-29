<#
.SYNOPSIS
    Collects a read-only Windows system health snapshot.

.DESCRIPTION
    Reports CPU, memory, disk, uptime, pending reboot indicators, automatic
    services that are not running, and recent Critical/Error events from the
    System log. The script does not stop services, clear logs, or change
    configuration.

.PARAMETER EventHours
    How far back to look for Critical and Error System events. Default: 24.
    Range: 1-168.

.PARAMETER MaxEvents
    Maximum number of events to include. Default: 25. Range: 1-200.

.PARAMETER DiskWarningPercent
    Flag volumes at or above this used-space percentage. Default: 90.

.PARAMETER OutputDirectory
    Folder for the timestamped report. Created if it does not exist.
    Default: .\Reports under the current working directory.

.PARAMETER Help
    Show this help text and exit.

.EXAMPLE
    .\Get-SystemHealth.ps1

.EXAMPLE
    .\Get-SystemHealth.ps1 -EventHours 48 -DiskWarningPercent 85

.EXAMPLE
    .\Get-SystemHealth.ps1 -Help

.NOTES
    Read-only. Event log queries can require elevation on some systems.
    Personal portfolio project. Not an official employer tool.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [ValidateRange(1, 168)]
    [int]$EventHours = 24,

    [Parameter()]
    [ValidateRange(1, 200)]
    [int]$MaxEvents = 25,

    [Parameter()]
    [ValidateRange(50, 99)]
    [int]$DiskWarningPercent = 90,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$OutputDirectory = (Join-Path -Path (Get-Location).Path -ChildPath 'Reports'),

    [Parameter()]
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Show-ScriptHelp {
    Get-Help -Name $PSCommandPath -Full | Out-String | Write-Output
}

function Test-IsWindowsHost {
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        return [bool]$IsWindows
    }
    return $true
}

function Write-ReportLine {
    param(
        [AllowEmptyString()]
        [string]$Message = ''
    )
    $script:ReportLines.Add($Message) | Out-Null
    Write-Output $Message
}

function Write-ReportSection {
    param([string]$Title)
    Write-ReportLine ''
    Write-ReportLine ('=' * 72)
    Write-ReportLine $Title
    Write-ReportLine ('=' * 72)
}

function Get-PendingRebootStatus {
    $reasons = New-Object System.Collections.Generic.List[string]

    $cbs = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    if (Test-Path -LiteralPath $cbs) {
        $reasons.Add('Component Based Servicing reports a pending reboot.') | Out-Null
    }

    $wu = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    if (Test-Path -LiteralPath $wu) {
        $reasons.Add('Windows Update reports a required reboot.') | Out-Null
    }

    try {
        $sessionManager = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction Stop
        if ($sessionManager.PSObject.Properties.Name -contains 'PendingFileRenameOperations') {
            $pending = $sessionManager.PendingFileRenameOperations
            if ($null -ne $pending -and @($pending).Count -gt 0) {
                $reasons.Add('PendingFileRenameOperations is populated.') | Out-Null
            }
        }
    }
    catch {
        $reasons.Add("Could not read Session Manager pending rename value: $($_.Exception.Message)") | Out-Null
    }

    return $reasons
}

if ($Help) {
    Show-ScriptHelp
    exit 0
}

if (-not (Test-IsWindowsHost)) {
    Write-Error 'Get-SystemHealth.ps1 is intended for Windows. Use scripts/linux/health-check.sh on Linux.'
    exit 1
}

$script:ReportLines = New-Object System.Collections.Generic.List[string]
$startedAt = Get-Date
$timeStamp = $startedAt.ToString('yyyyMMdd-HHmmss')
$computerName = $env:COMPUTERNAME
if ([string]::IsNullOrWhiteSpace($computerName)) {
    $computerName = [System.Net.Dns]::GetHostName()
}

try {
    if (-not (Test-Path -LiteralPath $OutputDirectory)) {
        New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    }
}
catch {
    Write-Error "Unable to create output directory '$OutputDirectory': $($_.Exception.Message)"
    exit 1
}

$reportPath = Join-Path -Path $OutputDirectory -ChildPath "SystemHealth-$computerName-$timeStamp.txt"

Write-ReportLine 'IT Troubleshooting Toolkit - System Health Check'
Write-ReportLine "Computer     : $computerName"
Write-ReportLine "User         : $env:USERNAME"
Write-ReportLine "Started      : $($startedAt.ToString('yyyy-MM-dd HH:mm:ss K'))"
Write-ReportLine 'Mode         : read-only'

Write-ReportSection 'Operating system and uptime'
try {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $lastBoot = $os.LastBootUpTime
    $uptime = (Get-Date) - $lastBoot
    Write-ReportLine "Caption      : $($os.Caption)"
    Write-ReportLine "Version      : $($os.Version) (Build $($os.BuildNumber))"
    Write-ReportLine "Last boot    : $($lastBoot.ToString('yyyy-MM-dd HH:mm:ss'))"
    Write-ReportLine ("Uptime       : {0}d {1}h {2}m" -f $uptime.Days, $uptime.Hours, $uptime.Minutes)
}
catch {
    Write-ReportLine "Unable to read Win32_OperatingSystem: $($_.Exception.Message)"
}

Write-ReportSection 'CPU'
try {
    $processors = @(Get-CimInstance -ClassName Win32_Processor)
    foreach ($cpu in $processors) {
        Write-ReportLine "Name         : $($cpu.Name)"
        Write-ReportLine "Cores/LP     : $($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"
        Write-ReportLine "Load         : $($cpu.LoadPercentage)%"
    }

    $cpuSample = Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue
    if ($null -ne $cpuSample) {
        Write-ReportLine "Total CPU    : $($cpuSample.PercentProcessorTime)% (current sample)"
    }
}
catch {
    Write-ReportLine "Unable to read CPU information: $($_.Exception.Message)"
}

Write-ReportSection 'Memory'
try {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $totalMb = [math]::Round($os.TotalVisibleMemorySize / 1024, 0)
    $freeMb = [math]::Round($os.FreePhysicalMemory / 1024, 0)
    $usedMb = $totalMb - $freeMb
    $usedPct = 0
    if ($totalMb -gt 0) {
        $usedPct = [math]::Round(($usedMb / $totalMb) * 100, 1)
    }
    Write-ReportLine "Total RAM    : $totalMb MB"
    Write-ReportLine "Free RAM     : $freeMb MB"
    Write-ReportLine "Used RAM     : $usedMb MB ($usedPct%)"
    if ($usedPct -ge 90) {
        Write-ReportLine 'WARNING      : Memory usage is at or above 90%.'
    }
}
catch {
    Write-ReportLine "Unable to read memory information: $($_.Exception.Message)"
}

Write-ReportSection 'Disk'
try {
    $disks = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3')
    if ($disks.Count -eq 0) {
        Write-ReportLine 'No local fixed disks were returned.'
    }
    foreach ($disk in $disks) {
        $sizeGb = 0
        $freeGb = 0
        $usedPct = 0
        if ($disk.Size -gt 0) {
            $sizeGb = [math]::Round($disk.Size / 1GB, 1)
            $freeGb = [math]::Round($disk.FreeSpace / 1GB, 1)
            $usedPct = [math]::Round((($disk.Size - $disk.FreeSpace) / $disk.Size) * 100, 1)
        }
        $flag = ''
        if ($usedPct -ge $DiskWarningPercent) {
            $flag = "  WARNING: at or above $DiskWarningPercent% used"
        }
        Write-ReportLine ("{0}  Size {1} GB  Free {2} GB  Used {3}%{4}" -f $disk.DeviceID, $sizeGb, $freeGb, $usedPct, $flag)
    }
}
catch {
    Write-ReportLine "Unable to read disk information: $($_.Exception.Message)"
}

Write-ReportSection 'Pending reboot'
$rebootReasons = @(Get-PendingRebootStatus)
if ($rebootReasons.Count -eq 0) {
    Write-ReportLine 'No common pending-reboot indicators were found.'
}
else {
    Write-ReportLine 'Pending reboot indicators:'
    foreach ($reason in $rebootReasons) {
        Write-ReportLine " - $reason"
    }
}

Write-ReportSection 'Automatic services that are not running'
try {
    $stoppedAuto = @(
        Get-CimInstance -ClassName Win32_Service |
            Where-Object { $_.StartMode -eq 'Auto' -and $_.State -ne 'Running' } |
            Sort-Object -Property Name
    )
    if ($stoppedAuto.Count -eq 0) {
        Write-ReportLine 'All automatic services are running.'
    }
    else {
        Write-ReportLine ("{0,-40} {1,-12} {2}" -f 'Name', 'State', 'DisplayName')
        foreach ($service in $stoppedAuto) {
            Write-ReportLine ("{0,-40} {1,-12} {2}" -f $service.Name, $service.State, $service.DisplayName)
        }
        Write-ReportLine ''
        Write-ReportLine 'Note: some automatic services are delayed-start or trigger-start and may be stopped normally.'
    }
}
catch {
    Write-ReportLine "Unable to enumerate services: $($_.Exception.Message)"
}

Write-ReportSection "System log Critical/Error events (last $EventHours hour(s))"
try {
    $startTime = (Get-Date).AddHours(-1 * $EventHours)
    $events = @(
        Get-WinEvent -FilterHashtable @{
            LogName   = 'System'
            Level     = 1, 2
            StartTime = $startTime
        } -MaxEvents $MaxEvents -ErrorAction Stop
    )
    if ($events.Count -eq 0) {
        Write-ReportLine 'No Critical or Error events were found in the selected window.'
    }
    else {
        foreach ($logEvent in $events) {
            $message = $logEvent.Message
            if ([string]::IsNullOrWhiteSpace($message)) {
                $message = '(no message)'
            }
            else {
                $message = ($message -replace '\s+', ' ').Trim()
                if ($message.Length -gt 240) {
                    $message = $message.Substring(0, 240) + '...'
                }
            }
            Write-ReportLine ("{0}  Id={1}  {2}  {3}" -f $logEvent.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'), $logEvent.Id, $logEvent.ProviderName, $logEvent.LevelDisplayName)
            Write-ReportLine "    $message"
        }
    }
}
catch {
    if ($_.Exception.Message -match 'No events were found') {
        Write-ReportLine 'No Critical or Error events were found in the selected window.'
    }
    else {
        Write-ReportLine "Unable to read the System event log: $($_.Exception.Message)"
        Write-ReportLine 'Try an elevated PowerShell session if access is denied.'
    }
}

$finishedAt = Get-Date
Write-ReportSection 'Summary'
Write-ReportLine "Finished     : $($finishedAt.ToString('yyyy-MM-dd HH:mm:ss K'))"
Write-ReportLine ("Duration     : {0:N1} seconds" -f ($finishedAt - $startedAt).TotalSeconds)
Write-ReportLine "Report       : $reportPath"
Write-ReportLine 'This script did not change system configuration.'

try {
    $script:ReportLines | Set-Content -LiteralPath $reportPath -Encoding UTF8
}
catch {
    Write-Error "Failed to write report '$reportPath': $($_.Exception.Message)"
    exit 1
}

Write-Output ''
Write-Output "Wrote report: $reportPath"
exit 0
