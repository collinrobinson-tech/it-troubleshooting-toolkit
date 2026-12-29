# Major incident communication template

Use this template when a high-impact outage needs coordinated updates. Fill in the blanks. Send updates on the cadence your incident process requires, even if the status has not changed.

This is a personal portfolio template. It is not an official employer incident process.

## When to use it

- A site, store, or critical service is down
- Many users cannot work
- Customer-facing operations are stopped or degraded
- Leadership needs a single source of truth

If only one user is affected, use a normal ticket instead.

## Roles

| Role | Responsibility |
| --- | --- |
| Incident lead | Owns priority, timeline, and the next update |
| Technical lead | Coordinates diagnosis and restore |
| Communications | Sends stakeholder updates from this template |
| Service desk | Logs related tickets, watches for new symptoms, avoids duplicate outreach |

## Initial notice

```text
Subject: [P1] <service or site> - <short symptom> - investigating

We are investigating an incident affecting <service / site / user group>.

Start time: <YYYY-MM-DD HH:MM TZ>
Impact: <who cannot do what>
Current status: Investigating
Workaround: <none / describe>
Next update: <time>
Incident lead: <name>
Bridge / channel: <link or number>

Please do not open duplicate tickets unless you have a new symptom.
Related ticket: <INC number>
```

## Update notice

```text
Subject: [P1] <service or site> - <short symptom> - <investigating / identified / monitoring>

Update <n> at <YYYY-MM-DD HH:MM TZ>

Impact: <current impact>
What we know: <facts only>
What we are doing: <current action>
Workaround: <none / describe>
Next update: <time>
```

## Resolution notice

```text
Subject: [P1] <service or site> - resolved

The incident affecting <service / site> was resolved at <YYYY-MM-DD HH:MM TZ>.

Cause: <known cause or "under review">
Restore action: <what restored service>
User action: <none / reconnect VPN / retry print / etc.>
Follow-up: A review will be scheduled. Related ticket: <INC number>

Thank you for your patience.
```

## Cadence

- P1: first notice as soon as impact is confirmed; updates every 30 minutes unless the process says otherwise
- P2 with broad impact: updates every 60 minutes
- If the restore is delayed, send the update anyway and say what is still unknown

## Writing rules

- Use facts. Do not guess a root cause in a stakeholder update.
- Say what users should do, or say that no action is needed.
- Keep customer or employee personal data out of the blast message.
- Record each notice on the incident ticket with the send time.
- After restore, keep monitoring before you close.

## Internal bridge notes

```text
Timeline:
- <time> first report
- <time> incident declared
- <time> suspected component
- <time> workaround offered
- <time> service restored

Open questions:
- <question> - owner <name>
```
