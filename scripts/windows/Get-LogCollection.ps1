<#
.SYNOPSIS
    Collects a read-only Windows log bundle and zips it for a ticket.

.DESCRIPTION
    Exports System and Application event logs, systeminfo, installed software,
    IP configuration, and a short health snapshot into a timestamped folder,
    then compresses that folder to a zip file. The script does not clear logs
    or change system configuration.

.PARAMETER EventHours
    How far back to export event log entries. Default: 48. Range: 1-168.

.PARAMETER OutputDirectory
    Folder for the collection folder and zip file. Created if it does not exist.
    Default: .\Reports under the current working directory.

.PARAMETER Help
    Show this help text and exit.

.EXAMPLE
    .\Get-LogCollection.ps1

.EXAMPLE
    .\Get-LogCollection.ps1 -EventHours 72 -OutputDirectory C:\Temp\TicketLogs

.EXAMPLE
    .\Get-LogCollection.ps1 -Help

.NOTES
    Read-only collection. Event log export can require elevation.
    Review the zip before attaching it to a ticket; it can contain host names,
    user names, installed software, and event messages.
    Personal portfolio project. Not an official employer tool.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [ValidateRange(1, 168)]
    [int]$EventHours = 48,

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

function Write-Status {
    param([string]$Message)
    Write-Output $Message
}

function Invoke-NativeCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter()]
        [string[]]$ArgumentList = @()
    )

    $command = Get-Command -Name $FilePath -ErrorAction SilentlyContinue
    if ($null -eq $command) {
        return "Command not found: $FilePath"
    }

    try {
        $output = & $command.Source @ArgumentList 2>&1 | ForEach-Object { $_.ToString() }
        return ($output -join [Environment]::NewLine)
    }
    catch {
        return $_.Exception.Message
    }
}

function Export-EventLogText {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LogName,

        [Parameter(Mandatory = $true)]
        [datetime]$StartTime,

        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    try {
        $events = @(
            Get-WinEvent -FilterHashtable @{
                LogName   = $LogName
                StartTime = $StartTime
            } -ErrorAction Stop
        )
        $lines = foreach ($logEvent in $events) {
            $message = $logEvent.Message
            if ([string]::IsNullOrWhiteSpace($message)) {
                $message = ''
            }
            else {
                $message = ($message -replace '\s+', ' ').Trim()
            }
            '{0} | {1} | Id={2} | {3} | {4}' -f $logEvent.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'), $logEvent.LevelDisplayName, $logEvent.Id, $logEvent.ProviderName, $message
        }
        if ($null -eq $lines) {
            $lines = @("No events found in $LogName since $($StartTime.ToString('yyyy-MM-dd HH:mm:ss')).")
        }
        $lines | Set-Content -LiteralPath $Path -Encoding UTF8
        return $true
    }
    catch {
        if ($_.Exception.Message -match 'No events were found') {
            "No events found in $LogName since $($StartTime.ToString('yyyy-MM-dd HH:mm:ss'))." |
                Set-Content -LiteralPath $Path -Encoding UTF8
            return $true
        }
        "Failed to export $LogName : $($_.Exception.Message)" | Set-Content -LiteralPath $Path -Encoding UTF8
        return $false
    }
}

function Get-InstalledSoftware {
    $paths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    $items = foreach ($path in $paths) {
        Get-ItemProperty -Path $path -ErrorAction SilentlyContinue |
            Where-Object { $_.PSObject.Properties.Name -contains 'DisplayName' -and -not [string]::IsNullOrWhiteSpace($_.DisplayName) } |
            Select-Object -Property DisplayName, DisplayVersion, Publisher, InstallDate
    }

    return @($items | Sort-Object -Property DisplayName -Unique)
}

if ($Help) {
    Show-ScriptHelp
    exit 0
}

if (-not (Test-IsWindowsHost)) {
    Write-Error 'Get-LogCollection.ps1 is intended for Windows. Use scripts/linux/collect-logs.sh on Linux.'
    exit 1
}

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

$bundleName = "LogBundle-$computerName-$timeStamp"
$bundlePath = Join-Path -Path $OutputDirectory -ChildPath $bundleName
$zipPath = Join-Path -Path $OutputDirectory -ChildPath "$bundleName.zip"

try {
    New-Item -ItemType Directory -Path $bundlePath -Force | Out-Null
}
catch {
    Write-Error "Unable to create bundle folder '$bundlePath': $($_.Exception.Message)"
    exit 1
}

Write-Status "Collecting read-only logs into $bundlePath"
$startTime = $startedAt.AddHours(-1 * $EventHours)
$manifest = New-Object System.Collections.Generic.List[string]
$manifest.Add('IT Troubleshooting Toolkit - Log Collection') | Out-Null
$manifest.Add("Computer     : $computerName") | Out-Null
$manifest.Add("User         : $env:USERNAME") | Out-Null
$manifest.Add("Started      : $($startedAt.ToString('yyyy-MM-dd HH:mm:ss K'))") | Out-Null
$manifest.Add("Event window : last $EventHours hour(s)") | Out-Null
$manifest.Add('Mode         : read-only') | Out-Null
$manifest.Add('') | Out-Null

Write-Status 'Exporting System event log...'
$systemOk = Export-EventLogText -LogName 'System' -StartTime $startTime -Path (Join-Path -Path $bundlePath -ChildPath 'System-Events.txt')
$manifest.Add("System events     : $(if ($systemOk) { 'exported' } else { 'failed - see System-Events.txt' })") | Out-Null

Write-Status 'Exporting Application event log...'
$appOk = Export-EventLogText -LogName 'Application' -StartTime $startTime -Path (Join-Path -Path $bundlePath -ChildPath 'Application-Events.txt')
$manifest.Add("Application events: $(if ($appOk) { 'exported' } else { 'failed - see Application-Events.txt' })") | Out-Null

Write-Status 'Collecting systeminfo...'
try {
    $sysInfo = Invoke-NativeCommand -FilePath 'systeminfo.exe'
    $sysInfo | Set-Content -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'systeminfo.txt') -Encoding UTF8
    $manifest.Add('systeminfo        : exported') | Out-Null
}
catch {
    "systeminfo failed: $($_.Exception.Message)" | Set-Content -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'systeminfo.txt') -Encoding UTF8
    $manifest.Add('systeminfo        : failed') | Out-Null
}

Write-Status 'Collecting installed software...'
try {
    $software = Get-InstalledSoftware
    $software |
        Select-Object -Property DisplayName, DisplayVersion, Publisher, InstallDate |
        Export-Csv -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'InstalledSoftware.csv') -NoTypeInformation -Encoding UTF8
    $manifest.Add("Installed software: $($software.Count) entries") | Out-Null
}
catch {
    "Installed software inventory failed: $($_.Exception.Message)" |
        Set-Content -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'InstalledSoftware.csv') -Encoding UTF8
    $manifest.Add('Installed software: failed') | Out-Null
}

Write-Status 'Collecting ipconfig /all...'
$ipconfig = Invoke-NativeCommand -FilePath 'ipconfig.exe' -ArgumentList @('/all')
$ipconfig | Set-Content -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'ipconfig-all.txt') -Encoding UTF8
$manifest.Add('ipconfig /all     : exported') | Out-Null

Write-Status 'Collecting a short service snapshot...'
try {
    Get-CimInstance -ClassName Win32_Service |
        Select-Object -Property Name, DisplayName, State, StartMode, StartName |
        Sort-Object -Property Name |
        Export-Csv -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'Services.csv') -NoTypeInformation -Encoding UTF8
    $manifest.Add('Services          : exported') | Out-Null
}
catch {
    "Service snapshot failed: $($_.Exception.Message)" |
        Set-Content -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'Services.csv') -Encoding UTF8
    $manifest.Add('Services          : failed') | Out-Null
}

$manifest.Add('') | Out-Null
$manifest.Add('Review this bundle before attaching it to a ticket.') | Out-Null
$manifest.Add('It can contain host names, user names, software inventory, and event messages.') | Out-Null
$manifest | Set-Content -LiteralPath (Join-Path -Path $bundlePath -ChildPath 'MANIFEST.txt') -Encoding UTF8

Write-Status 'Compressing bundle...'
try {
    if (Test-Path -LiteralPath $zipPath) {
        Remove-Item -LiteralPath $zipPath -Force
    }
    Compress-Archive -Path (Join-Path -Path $bundlePath -ChildPath '*') -DestinationPath $zipPath -Force
}
catch {
    Write-Error "Failed to create zip '$zipPath': $($_.Exception.Message)"
    exit 1
}

Write-Status ''
Write-Status "Bundle folder : $bundlePath"
Write-Status "Zip for ticket: $zipPath"
Write-Status 'This script did not clear logs or change system configuration.'
exit 0
