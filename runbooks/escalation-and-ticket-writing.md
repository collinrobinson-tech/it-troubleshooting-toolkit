# Escalation and ticket-writing guide

Good tickets shorten restore time. This guide covers triage, a simple priority matrix, and notes that the next technician can use without calling the user again.

This is a personal portfolio guide. Use the priority definitions and escalation paths of the organization you support.

## Triage

Capture these facts before troubleshooting:

1. **Who** - user, callback, site, and whether they are a VIP or a shared account
2. **What** - the exact symptom and error text
3. **When** - start time and whether it is constant or intermittent
4. **Where** - device name, OS, network (office, home, VPN), and application
5. **Impact** - one user, a team, or a site; workaround available or not
6. **Changes** - updates, password change, new hardware, office move

Then decide: resolve on the service desk, escalate to a specialist, or declare a major incident.

## Priority matrix

| Priority | Impact | Urgency | Examples | Target response |
| --- | --- | --- | --- | --- |
| P1 | Site or critical service down | Immediate | Store cannot take payments; email down for the company | Start major incident process now |
| P2 | Team blocked or high-visibility user down | High | Sales team cannot reach CRM; executive laptop dead before a customer meeting | Escalate quickly; keep the user updated |
| P3 | One user blocked, workaround limited | Medium | Cannot print shipping labels; Outlook will not open | Standard queue; troubleshoot with the runbooks |
| P4 | Inconvenience or request | Low | Software install; how-to; new monitor | Schedule; do not treat as an outage |

Raise priority when the business impact grows. Lower it only with evidence, and tell the user if you do.

## Good ticket notes

Write notes a stranger can follow.

Include:

- Symptom in the user's words, plus the exact error
- Scope and business impact
- Device name, OS, and network
- Checks you ran and the result, including report file names
- What you changed, if anything
- Current status and the next action
- Who owns the next action

Avoid:

- "Fixed" with no evidence
- "User error" as a diagnosis
- Passwords, MFA codes, or full payment data
- Blame

## Example

Weak:

```text
Internet broken. Reset stuff. Escalated.
```

Strong:

```text
User reports "No internet" on Wi-Fi SSID CORP at 09:14 local. Laptop LT-2041, Windows 11.
Scope: only this user; coworker on the same SSID is fine.
Report: NetworkDiagnostics-LT-2041-20260312-0918.txt
Findings: associated to CORP, IP 169.254.18.22, no default gateway. Ping to 1.1.1.1 failed. TCP 443 failed.
Action: user toggled Wi-Fi and received 10.20.30.44 / gateway 10.20.30.1. HTTPS restored.
User confirmed browsing at 09:27. No further action.
```

## When to escalate

Escalate with the ticket, not a hallway conversation alone, when:

- The issue is outside service desk permissions
- A runbook step failed and the next step needs a specialist
- Hardware replacement is required
- Security, privacy, or safety is involved
- The user has been waiting past the priority target

## Escalation note template

```text
Escalating to: <queue>
Priority: <P1-P4>
Impact: <who / what is blocked>
Already tried: <checks and results>
Evidence: <report or log bundle name>
Ask: <the specific action needed>
User contact: <name and callback>
```

## Handoff

If you leave the ticket open at shift end:

1. Update status and next action.
2. Note any promised callback time.
3. Attach reports or the log zip after reviewing them for sensitive data.
4. Do not leave a P1/P2 only in chat.
