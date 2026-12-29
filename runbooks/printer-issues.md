# Printer issues

Use this runbook when a user cannot print, print jobs stall, or output is wrong (blank pages, wrong tray, garbled text). Confirm whether the problem is one user, one printer, or a whole queue.

This is a personal portfolio runbook. Do not delete print queues or restart print servers unless you are authorized.

## First questions

- Which printer name or location?
- One user or everyone who uses that printer?
- USB, Wi-Fi, or a follow-me / badge-release queue?
- Did they print successfully before, and what changed?
- Any error on the printer panel: jam, toner, offline, paper size?

## Isolate the fault

1. Ask the user to print a test page from another application, or from Notepad.
2. Ask a nearby coworker to print to the same device if that is easy and appropriate.
3. Check whether the printer shows Ready, Offline, or an error.
4. If the printer is asleep, have the user wake it and retry once.

| Scope | Meaning |
| --- | --- |
| One user, one printer | Driver, queue, or client spooler |
| Several users, one printer | Device, network path, or server queue |
| One user, every printer | Client spooler, profile, or permissions |
| Everyone, every printer | Print server or network outage |

## Read-only checks

On the user's Windows PC:

```powershell
Get-Printer | Format-Table Name, PrinterStatus, JobCount, DriverName
Get-PrintJob -PrinterName "<printer name>"
.\scripts\windows\Get-NetworkDiagnostics.ps1 -TargetHost <printer-ip> -Port 9100 -SkipTraceRoute
```

On the printer or a known-good PC, confirm the device IP matches the queue.

Linux clients:

```bash
lpstat -p -d
lpstat -o
./scripts/linux/network-diagnostics.sh --target <printer-ip> --port 9100 --skip-traceroute
```

## Common causes

| Symptom | Likely cause | Next step |
| --- | --- | --- |
| Printer offline | Power, sleep, Wi-Fi, or wrong IP | Check panel and ping the printer IP |
| Jobs stuck in queue | Spooler or a bad job | Note job owner and document ID; clear only with approval |
| Access denied | Permissions or follow-me release | Confirm the user is printing to the right queue |
| Garbled output | Wrong driver | Compare driver with a working PC; escalate driver package |
| Wrong paper / tray | Tray or finishing options | Check printer defaults and the job ticket |
| Prints blank pages | Toner, driver, or application | Test page from the panel, then from another app |
| Works on Ethernet, fails on Wi-Fi | Client network path | Use the no-internet / Wi-Fi runbook |

## What not to do

- Do not factory-reset a shared printer.
- Do not install a random driver from a search result.
- Do not delete other users' jobs without approval.
- Do not power-cycle a print server from the service desk.

## Ticket notes template

```text
Printer: <name / location / IP>
Scope: <one user / several users>
Panel status: <ready / jam / toner / offline>
Client queue: <name>
Test page from panel: <pass/fail/not tried>
Ping / TCP 9100: <pass/fail>
Action / escalation: <...>
```

## Escalate when

- The printer has a hardware fault the user cannot clear
- Multiple users fail to the same queue
- The print server or follow-me service is down
- A driver package needs to be published
