# IT Troubleshooting Toolkit

Personal portfolio project by Collin Robinson.

This repository is a service-desk toolkit: read-only diagnostic scripts for Windows and Linux, plus Markdown runbooks for common support work. It is a personal project for learning and demonstration. It is not an official tool from any employer, and it is not claimed to be used by any employer.

## Purpose

Give a technician a consistent first-response kit:

- Collect facts without changing the system
- Write a timestamped report or zip that can be attached to a ticket
- Follow a short runbook for the common user-facing issues
- Escalate with notes the next person can use

## Structure

```text
.
├── .github/workflows/lint.yml
├── LICENSE
├── PSScriptAnalyzerSettings.psd1
├── README.md
├── runbooks/
│   ├── password-reset-and-account-lockout.md
│   ├── no-internet-wifi.md
│   ├── slow-pc.md
│   ├── printer-issues.md
│   ├── new-hire-onboarding-checklist.md
│   ├── escalation-and-ticket-writing.md
│   └── major-incident-communication-template.md
├── samples/
│   ├── linux-health-check.txt
│   └── linux-network-diagnostics.txt
└── scripts/
    ├── linux/
    │   ├── network-diagnostics.sh
    │   ├── health-check.sh
    │   └── collect-logs.sh
    └── windows/
        ├── Get-NetworkDiagnostics.ps1
        ├── Get-SystemHealth.ps1
        ├── Get-LogCollection.ps1
        └── Get-M365AdUserStatus.ps1
```

## Safety

Every script is read-only by default:

- No password resets, unlocks, or group changes
- No adapter, DNS, route, or firewall changes
- No service stops, log clearing, or disk cleanup
- Reports and zip files are written only under the chosen output folder

Review reports and log bundles before attaching them to a ticket. They can contain host names, user names, software inventory, and event messages.

Run scripts from a normal support session first. Some Windows event-log and Linux journal queries return more detail when the session is elevated.

## How to run the Windows scripts

Open Windows PowerShell 5.1 or PowerShell 7. From the repository root:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

That change lasts only for the current process. Then use `-Help` on any script.

### Network diagnostics

```powershell
.\scripts\windows\Get-NetworkDiagnostics.ps1 -Help
.\scripts\windows\Get-NetworkDiagnostics.ps1
.\scripts\windows\Get-NetworkDiagnostics.ps1 -TargetHost outlook.office365.com -Port 443
```

Collects IP configuration, DNS resolution, gateway ping, target ping, traceroute, and an optional TCP port test. Writes `Reports\NetworkDiagnostics-<computer>-<timestamp>.txt`.

### System health check

```powershell
.\scripts\windows\Get-SystemHealth.ps1 -Help
.\scripts\windows\Get-SystemHealth.ps1
.\scripts\windows\Get-SystemHealth.ps1 -EventHours 48 -DiskWarningPercent 85
```

Reports CPU, memory, disk, uptime, pending reboot indicators, automatic services that are not running, and recent System log Critical/Error events.

### Log collection bundle

```powershell
.\scripts\windows\Get-LogCollection.ps1 -Help
.\scripts\windows\Get-LogCollection.ps1
```

Exports System and Application events, `systeminfo`, installed software, `ipconfig /all`, and a service snapshot, then zips the folder for a ticket.

### Microsoft 365 / Active Directory lookup

```powershell
.\scripts\windows\Get-M365AdUserStatus.ps1 -Help
.\scripts\windows\Get-M365AdUserStatus.ps1 -Identity alex.lee
.\scripts\windows\Get-M365AdUserStatus.ps1 -Identity alex.lee@contoso.com -Source MicrosoftGraph
```

Read-only account lookup: enabled state, lockout, password expiry, last logon when available, and group membership.

Prerequisites:

- **Active Directory:** RSAT `ActiveDirectory` module, domain connectivity, and an account that can read user and group objects. Optional `-Server` for a specific domain controller.
- **Microsoft Graph:** `Microsoft.Graph.Users` and `Microsoft.Graph.Groups`, plus an existing `Connect-MgGraph` session with `User.Read.All` and `GroupMember.Read.All`. The script does not prompt for credentials.
- **Auto** tries Active Directory first, then Microsoft Graph.

The script never unlocks an account or resets a password. Use the password-reset runbook for approved remediation.

## How to run the Linux scripts

```bash
chmod +x scripts/linux/*.sh
./scripts/linux/network-diagnostics.sh --help
./scripts/linux/health-check.sh --help
./scripts/linux/collect-logs.sh --help
```

### Network diagnostics

```bash
./scripts/linux/network-diagnostics.sh
./scripts/linux/network-diagnostics.sh --target outlook.office365.com --port 443
```

Uses `ip`, `ping`, `dig`/`nslookup`, `traceroute`/`tracepath`, and a TCP connect test. Writes `Reports/NetworkDiagnostics-<host>-<timestamp>.txt`.

### Health check

```bash
./scripts/linux/health-check.sh
./scripts/linux/health-check.sh --disk-warn 85 --event-lines 40
```

Reports CPU, memory, disk, uptime, pending reboot files, failed systemd units, and recent journal errors.

### Log collection

```bash
./scripts/linux/collect-logs.sh
./scripts/linux/collect-logs.sh --hours 72 --output-dir /tmp/ticket-logs
```

Collects system info, network configuration, package inventory, and journal excerpts, then creates a zip (or a `.tar.gz` if `zip` is missing).

## Sample output

Linux health check, shortened from a lab run:

```text
IT Troubleshooting Toolkit - System Health Check
Host         : cursor
User         : ubuntu
Mode         : read-only

========================================================================
Memory
========================================================================
Used memory  : 68.7%

========================================================================
Disk
========================================================================
/dev/vdc       ext4  254G  7.7G  246G   4% /

========================================================================
Pending reboot
========================================================================
No common pending-reboot indicators were found.
```

Linux network diagnostics from the same lab, shortened:

```text
DNS resolution for microsoft.com
198.18.128.5

Ping 1.1.1.1
2 packets transmitted, 0 received, 100% packet loss
Ping did not succeed. ICMP may be blocked even when TCP works.

TCP 1.1.1.1:443 succeeded.
```

That pattern is useful on a ticket: name resolution and HTTPS can work even when ping fails.

Full samples:

- [`samples/linux-health-check.txt`](samples/linux-health-check.txt)
- [`samples/linux-network-diagnostics.txt`](samples/linux-network-diagnostics.txt)

Windows scripts write the same style of timestamped text report. Typical sections are IP configuration, DNS, ping, traceroute, TCP test, CPU, memory, disk, pending reboot, stopped automatic services, and recent critical events.

## Runbooks

| Runbook | Use when |
| --- | --- |
| [Password reset and account lockout](runbooks/password-reset-and-account-lockout.md) | Sign-in failures, lockouts, expired passwords |
| [No internet / Wi-Fi](runbooks/no-internet-wifi.md) | Connectivity complaints |
| [Slow PC](runbooks/slow-pc.md) | Performance complaints |
| [Printer issues](runbooks/printer-issues.md) | Print failures and queues |
| [New-hire onboarding checklist](runbooks/new-hire-onboarding-checklist.md) | Account and device prep |
| [Escalation and ticket-writing guide](runbooks/escalation-and-ticket-writing.md) | Triage, priority, and notes |
| [Major incident communication template](runbooks/major-incident-communication-template.md) | High-impact outage updates |

## Lint

GitHub Actions runs ShellCheck on the Bash scripts and PSScriptAnalyzer on the PowerShell scripts.

```bash
shellcheck -x scripts/linux/*.sh
pwsh -NoProfile -Command "Invoke-ScriptAnalyzer -Path ./scripts/windows -Recurse -Settings ./PSScriptAnalyzerSettings.psd1"
```

## License

MIT License. Copyright (c) 2026 Collin Robinson. See [LICENSE](LICENSE).
