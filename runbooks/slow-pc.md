# Slow PC

Use this runbook when a user reports a computer that is slow to boot, slow to open apps, or generally unresponsive. Separate "this one app is slow" from "the whole machine is slow."

This is a personal portfolio runbook. Collect evidence before recommending a reboot or cleanup.

## First questions

- When did it start, and is it constant or intermittent?
- Is the slowness at sign-in, after sign-in, or only in one application?
- Any recent changes: updates, new software, password change, full disk, docking station?
- Is the device on VPN, Wi-Fi, or Ethernet?
- How full is the disk, and how old is the hardware?

## Read-only checks

Windows:

```powershell
.\scripts\windows\Get-SystemHealth.ps1
.\scripts\windows\Get-LogCollection.ps1
```

Linux:

```bash
./scripts/linux/health-check.sh
./scripts/linux/collect-logs.sh
```

Look for:

- CPU pegged or load average well above core count
- Memory at or above 90%
- System disk at or above 90% used
- Pending reboot after updates
- Automatic services that failed
- Disk, storage, or bugcheck events
- Uptime measured in weeks, which can matter after patching

## Decision path

| Finding | What it usually means | Service desk action |
| --- | --- | --- |
| Disk nearly full | Updates, profiles, and temp files stall | Identify large folders with the user; follow approved cleanup policy |
| Memory exhausted | Too many apps, browser tabs, or a leak | Identify the process with the user; reboot only if they can save work |
| High CPU from one process | Hung app, scan, or update | Note the process name; do not kill business apps without consent |
| Pending reboot | Updates waiting | Schedule a reboot with the user |
| Failing disk events | Hardware risk | Escalate; back up if possible; do not keep "tuning" |
| Slow only in one SaaS app | Network, browser, or the service | Switch to the no-internet runbook or check the vendor status page |
| Slow only on VPN | Tunnel or DNS | Collect network diagnostics on and off VPN |
| Healthy resources, still slow | Profile, startup items, or hardware age | Collect logs and escalate to deskside or endpoint engineering |

## Safe user-side steps

These are reasonable to ask a user to try:

1. Save work and reboot if the device has been up for a long time or a reboot is pending.
2. Close unused browser tabs and apps.
3. Pause large downloads or cloud sync if the disk or network is saturated.
4. Try the same task on another device or another network to isolate the fault.

Avoid registry cleaners, driver "updater" utilities, and unapproved cleanup tools.

## Ticket notes template

```text
Symptom: <boot / login / one app / whole OS>
Started: <when>
CPU / memory / disk: <from health report>
Pending reboot: <yes/no>
Recent errors: <event IDs or "none">
User tried reboot: <yes/no>
Action / escalation: <...>
```

## Escalate when

- Disk or memory errors keep returning after a reboot
- The device shows storage failure, overheating shutdowns, or repeated bugchecks
- The issue started after a managed software push and affects multiple users
- The user cannot work and the cause is not identified after the health check
