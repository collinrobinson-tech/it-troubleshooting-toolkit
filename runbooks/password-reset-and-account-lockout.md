# Password reset and account lockout

Use this runbook when a user cannot sign in because of a forgotten password, expired password, or locked account. Confirm identity before discussing account state or making any change.

This is a personal portfolio runbook. Follow the identity-proofing and privileged-access rules of the organization you support.

## Scope

- Forgotten or expired passwords
- Account lockouts after failed sign-in attempts
- Distinguishing a lockout from a disabled account, MFA prompt, or device issue

Out of scope: mailbox permission changes, privileged account recovery, and suspected compromise. Escalate those.

## Before you start

1. Open or update the ticket. Record the user's name, callback number, device, and the exact error they see.
2. Verify identity with the approved method (manager callback, employee ID plus known attributes, or the current identity-proofing standard). Do not use caller ID alone.
3. Ask whether they recently changed their password, enrolled a new phone, or traveled.
4. Check whether this is a single user or several users. Multiple lockouts can indicate a stale saved password, a mapped drive, a mobile device, or an attack.

## Triage questions

- What system are you trying to access: Windows sign-in, VPN, email, Microsoft 365, or a line-of-business app?
- What is the exact error message?
- Are you on the corporate network, VPN, or home Wi-Fi?
- Did this start after a password change?
- Is anyone else on the team affected?

## Read-only checks

On a domain-joined admin workstation, or with Microsoft Graph read access:

```powershell
.\scripts\windows\Get-M365AdUserStatus.ps1 -Identity alex.lee
```

Review:

- Enabled / disabled
- LockedOut
- PasswordExpired
- PasswordLastSet
- LastLogonDate
- Group membership that could explain a sudden access failure

Do not unlock or reset from that script. It is lookup-only.

## Decision path

| Finding | Action |
| --- | --- |
| Identity not verified | Stop. Do not disclose lockout or password state. |
| Account disabled | Do not enable it from the service desk unless policy allows. Escalate to the account owner or IAM. |
| Account locked, identity verified | Unlock using the approved admin tool. Ask the user to wait 1-2 minutes, then sign in. |
| Password expired or forgotten, identity verified | Reset with a temporary password using the approved tool. Require change at next sign-in. |
| MFA loop or lost authenticator | Follow the MFA recovery runbook for your tenant. Do not bypass MFA. |
| Repeated lockouts | Find the source: phone mail profile, old laptop, mapped drive, scheduled task, or RDP session. |
| Suspected compromise | Do not reset and walk away. Escalate to security. Preserve logs. |

## After a reset or unlock

1. Have the user sign in while you stay on the call or chat.
2. Confirm they can reach email and the app they originally needed.
3. Remind them to update saved passwords on phones and other devices.
4. Document: verification method, what you checked, what you changed, and the user's confirmation.

## Ticket notes template

```text
User: <name>
Verified by: <method>
Symptom: <error text>
Directory check: enabled=<yes/no> locked=<yes/no> expired=<yes/no>
Action: <unlock / reset / escalate>
User confirmed access: <yes/no>
Follow-up: <update saved passwords on mobile / none>
```

## Escalate when

- You cannot verify identity
- The account is privileged, shared, or a service account
- Lockouts continue after the user updates saved passwords
- There are signs of password spray or unfamiliar sign-in locations
- The user needs access restored outside policy
