<#
.SYNOPSIS
    Collects read-only network diagnostics and writes a timestamped report.

.DESCRIPTION
    Gathers IP configuration, DNS resolution, gateway reachability, ping,
    traceroute, and an optional TCP port test. The script does not change
    adapters, DNS servers, routes, or firewall rules.

    Designed for Windows PowerShell 5.1 and PowerShell 7 on Windows.
    Uses Get-NetIPConfiguration when available and falls back to ipconfig.

.PARAMETER TargetHost
    Host name or IP address used for ping, traceroute, and the optional port
    test. Default: 1.1.1.1

.PARAMETER DnsName
    Name to resolve with DNS. Default: the value of TargetHost when it is not
    an IP address; otherwise microsoft.com.

.PARAMETER Port
    TCP port to test on TargetHost. Use 0 to skip the port test. Default: 443.

.PARAMETER PingCount
    Number of ping echo requests. Default: 4. Range: 1-10.

.PARAMETER TraceHops
    Maximum traceroute hops. Default: 15. Range: 1-30.

.PARAMETER OutputDirectory
    Folder for the timestamped report. Created if it does not exist.
    Default: .\Reports under the current working directory.

.PARAMETER SkipTraceRoute
    Skip traceroute. Useful when the path is slow or ICMP is filtered.

.PARAMETER Help
    Show this help text and exit.

.EXAMPLE
    .\Get-NetworkDiagnostics.ps1

.EXAMPLE
    .\Get-NetworkDiagnostics.ps1 -TargetHost outlook.office365.com -Port 443

.EXAMPLE
    .\Get-NetworkDiagnostics.ps1 -Help

.NOTES
    Read-only. Safe to run as a standard user. Some adapter details may be
    limited without elevation.
    Personal portfolio project. Not an official employer tool.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [ValidateLength(1, 253)]
    [string]$TargetHost = '1.1.1.1',

    [Parameter()]
    [ValidateLength(0, 253)]
    [string]$DnsName = '',

    [Parameter()]
    [ValidateRange(0, 65535)]
    [int]$Port = 443,

    [Parameter()]
    [ValidateRange(1, 10)]
    [int]$PingCount = 4,

    [Parameter()]
    [ValidateRange(1, 30)]
    [int]$TraceHops = 15,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$OutputDirectory = (Join-Path -Path (Get-Location).Path -ChildPath 'Reports'),

    [Parameter()]
    [switch]$SkipTraceRoute,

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

function Test-IsIpAddress {
    param([string]$Value)
    $parsed = $null
    return [System.Net.IPAddress]::TryParse($Value, [ref]$parsed)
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

function Invoke-NativeCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter()]
        [string[]]$ArgumentList = @()
    )

    $command = Get-Command -Name $FilePath -ErrorAction SilentlyContinue
    if ($null -eq $command) {
        return [pscustomobject]@{
            Succeeded = $false
            ExitCode  = $null
            Output    = "Command not found: $FilePath"
        }
    }

    try {
        $output = & $command.Source @ArgumentList 2>&1 | ForEach-Object { $_.ToString() }
        $exitCode = $LASTEXITCODE
        if ($null -eq $exitCode) {
            $exitCode = 0
        }
        return [pscustomobject]@{
            Succeeded = ($exitCode -eq 0)
            ExitCode  = $exitCode
            Output    = ($output -join [Environment]::NewLine)
        }
    }
    catch {
        return [pscustomobject]@{
            Succeeded = $false
            ExitCode  = 1
            Output    = $_.Exception.Message
        }
    }
}

if ($Help) {
    Show-ScriptHelp
    exit 0
}

if (-not (Test-IsWindowsHost)) {
    Write-Error 'Get-NetworkDiagnostics.ps1 is intended for Windows. Use scripts/linux/network-diagnostics.sh on Linux.'
    exit 1
}

if ([string]::IsNullOrWhiteSpace($DnsName)) {
    if (Test-IsIpAddress -Value $TargetHost) {
        $DnsName = 'microsoft.com'
    }
    else {
        $DnsName = $TargetHost
    }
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

$reportPath = Join-Path -Path $OutputDirectory -ChildPath "NetworkDiagnostics-$computerName-$timeStamp.txt"

Write-ReportLine 'IT Troubleshooting Toolkit - Network Diagnostics'
Write-ReportLine "Computer     : $computerName"
Write-ReportLine "User         : $env:USERNAME"
Write-ReportLine "Started      : $($startedAt.ToString('yyyy-MM-dd HH:mm:ss K'))"
Write-ReportLine "Target host  : $TargetHost"
Write-ReportLine "DNS name     : $DnsName"
Write-ReportLine "TCP port     : $(if ($Port -eq 0) { 'skipped' } else { $Port })"
Write-ReportLine 'Mode         : read-only'

Write-ReportSection 'IP configuration'
try {
    $netIpConfig = Get-Command -Name Get-NetIPConfiguration -ErrorAction SilentlyContinue
    if ($null -ne $netIpConfig) {
        $configs = @(Get-NetIPConfiguration | Where-Object { $null -ne $_.NetAdapter -and $_.NetAdapter.Status -eq 'Up' })
        if ($configs.Count -eq 0) {
            Write-ReportLine 'No adapters reported Status Up. Dumping all Get-NetIPConfiguration results.'
            $configs = @(Get-NetIPConfiguration)
        }

        foreach ($config in $configs) {
            $alias = $config.InterfaceAlias
            $ipv4 = @($config.IPv4Address | ForEach-Object { $_.IPAddress }) -join ', '
            $ipv6 = @($config.IPv6Address | ForEach-Object { $_.IPAddress }) -join ', '
            $gateway = @($config.IPv4DefaultGateway | ForEach-Object { $_.NextHop }) -join ', '
            $dnsServers = @($config.DNSServer | ForEach-Object { $_.ServerAddresses }) -join ', '
            Write-ReportLine "Interface    : $alias"
            Write-ReportLine "  IPv4       : $ipv4"
            Write-ReportLine "  IPv6       : $ipv6"
            Write-ReportLine "  Gateway    : $gateway"
            Write-ReportLine "  DNS        : $dnsServers"
        }
    }
    else {
        Write-ReportLine 'Get-NetIPConfiguration is not available. Falling back to ipconfig /all.'
        $ipconfig = Invoke-NativeCommand -FilePath 'ipconfig.exe' -ArgumentList @('/all')
        Write-ReportLine $ipconfig.Output
    }
}
catch {
    Write-ReportLine "IP configuration lookup failed: $($_.Exception.Message)"
    $ipconfig = Invoke-NativeCommand -FilePath 'ipconfig.exe' -ArgumentList @('/all')
    Write-ReportLine $ipconfig.Output
}

Write-ReportSection 'Default gateway reachability'
$gateways = @()
try {
    $routeCmd = Get-Command -Name Get-NetRoute -ErrorAction SilentlyContinue
    if ($null -ne $routeCmd) {
        $gateways = @(
            Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
                Where-Object { $_.NextHop -and $_.NextHop -ne '0.0.0.0' } |
                Select-Object -ExpandProperty NextHop -Unique
        )
    }
}
catch {
    Write-ReportLine "Unable to read default routes: $($_.Exception.Message)"
}

if ($gateways.Count -eq 0) {
    Write-ReportLine 'No IPv4 default gateway was found.'
}
else {
    foreach ($gateway in $gateways) {
        Write-ReportLine "Pinging gateway $gateway ..."
        $gatewayPing = Invoke-NativeCommand -FilePath 'ping.exe' -ArgumentList @('-n', '2', '-w', '2000', $gateway)
        Write-ReportLine $gatewayPing.Output
    }
}

Write-ReportSection "DNS resolution for $DnsName"
try {
    $resolved = @(Resolve-DnsName -Name $DnsName -ErrorAction Stop)
    foreach ($record in $resolved) {
        $address = $null
        if ($record.PSObject.Properties.Name -contains 'IPAddress') {
            $address = $record.IPAddress
        }
        elseif ($record.PSObject.Properties.Name -contains 'NameHost') {
            $address = $record.NameHost
        }
        Write-ReportLine ("{0,-8} {1} {2}" -f $record.Type, $record.Name, $address)
    }
}
catch {
    Write-ReportLine "Resolve-DnsName failed: $($_.Exception.Message)"
    $nslookup = Invoke-NativeCommand -FilePath 'nslookup.exe' -ArgumentList @($DnsName)
    Write-ReportLine $nslookup.Output
}

Write-ReportSection "Ping $TargetHost"
$pingResult = Invoke-NativeCommand -FilePath 'ping.exe' -ArgumentList @('-n', "$PingCount", '-w', '2000', $TargetHost)
Write-ReportLine $pingResult.Output
if (-not $pingResult.Succeeded) {
    Write-ReportLine "Ping did not succeed (exit code $($pingResult.ExitCode)). ICMP may be blocked even when TCP works."
}

if ($SkipTraceRoute) {
    Write-ReportSection 'Traceroute'
    Write-ReportLine 'Skipped by -SkipTraceRoute.'
}
else {
    Write-ReportSection "Traceroute to $TargetHost"
    $trace = Invoke-NativeCommand -FilePath 'tracert.exe' -ArgumentList @('-d', '-h', "$TraceHops", '-w', '2000', $TargetHost)
    Write-ReportLine $trace.Output
}

Write-ReportSection 'TCP port test'
if ($Port -eq 0) {
    Write-ReportLine 'Skipped because -Port is 0.'
}
else {
    $tnc = Get-Command -Name Test-NetConnection -ErrorAction SilentlyContinue
    if ($null -ne $tnc) {
        try {
            $portResult = Test-NetConnection -ComputerName $TargetHost -Port $Port -WarningAction SilentlyContinue
            Write-ReportLine "ComputerName     : $($portResult.ComputerName)"
            Write-ReportLine "RemoteAddress    : $($portResult.RemoteAddress)"
            Write-ReportLine "RemotePort       : $($portResult.RemotePort)"
            Write-ReportLine "TcpTestSucceeded : $($portResult.TcpTestSucceeded)"
        }
        catch {
            Write-ReportLine "Test-NetConnection failed: $($_.Exception.Message)"
        }
    }
    else {
        Write-ReportLine 'Test-NetConnection is not available. Falling back to TcpClient.'
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $async = $client.BeginConnect($TargetHost, $Port, $null, $null)
            $connected = $async.AsyncWaitHandle.WaitOne(3000, $false)
            if ($connected -and $client.Connected) {
                $client.EndConnect($async)
                Write-ReportLine "TCP $TargetHost`:$Port succeeded."
            }
            else {
                Write-ReportLine "TCP $TargetHost`:$Port failed or timed out."
            }
        }
        catch {
            Write-ReportLine "TCP $TargetHost`:$Port failed: $($_.Exception.Message)"
        }
        finally {
            $client.Close()
        }
    }
}

$finishedAt = Get-Date
Write-ReportSection 'Summary'
Write-ReportLine "Finished     : $($finishedAt.ToString('yyyy-MM-dd HH:mm:ss K'))"
Write-ReportLine ("Duration     : {0:N1} seconds" -f ($finishedAt - $startedAt).TotalSeconds)
Write-ReportLine "Report       : $reportPath"
Write-ReportLine 'This script did not change network configuration.'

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
