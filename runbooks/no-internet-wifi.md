# No internet / Wi-Fi

Use this runbook when a user reports no internet, limited connectivity, or Wi-Fi that will not connect. Start with scope: one device, one room, or a whole site.

This is a personal portfolio runbook. Do not change production network gear unless you are authorized to do so.

## Scope questions

1. Is this one user, several users on the same SSID, or the whole office?
2. Are they on Wi-Fi, Ethernet, VPN, or a hotspot?
3. Can they reach internal resources, external sites, or neither?
4. Did anything change: password, laptop swap, office move, ISP work?

If multiple users or a site is down, skip device-level tweaks and start the major incident path.

## First response

1. Confirm the device has Wi-Fi turned on and airplane mode off.
2. Confirm they are on the intended SSID, not a guest or neighbor network.
3. Ask them to try a known site and a known internal resource.
4. Check whether other devices on the same network work.

## Read-only diagnostics

Windows:

```powershell
.\scripts\windows\Get-NetworkDiagnostics.ps1 -TargetHost 1.1.1.1 -DnsName microsoft.com -Port 443
```

Linux:

```bash
./scripts/linux/network-diagnostics.sh --target 1.1.1.1 --dns-name microsoft.com --port 443
```

Review the report in this order:

1. **IP address** - APIPA `169.254.x.x` usually means DHCP failed.
2. **Default gateway** - if the gateway does not ping, the local LAN or Wi-Fi association is the problem.
3. **DNS** - if ping by IP works and name resolution fails, it is DNS.
4. **TCP 443** - if ping fails but HTTPS works, ICMP is filtered. Do not treat that as a full outage.
5. **Traceroute** - shows where the path stops. Useful for ISP vs local issues.

## Common causes and actions

| Observation | Likely cause | Next step |
| --- | --- | --- |
| No SSID visible | Radio off, driver, or AP down | Check adapter status; ask if others see the SSID |
| Connected, no IP / 169.254 | DHCP | Renew is a change; if policy allows, have the user reconnect first. Escalate DHCP if several users fail. |
| IP present, gateway fails | Wi-Fi auth, VLAN, or local switch | Forget/rejoin only if approved; otherwise escalate to network |
| Gateway works, DNS fails | DNS server or suffix | Compare DNS servers with a working peer; escalate if they are wrong for everyone |
| DNS works, one site fails | Proxy, firewall, or the site | Test another site; check proxy settings |
| Works on Ethernet, fails on Wi-Fi | Wireless profile, signal, or AP | Move closer to the AP; check signal; escalate wireless |
| Works off VPN, fails on VPN | VPN client, split tunnel, or MFA | Collect VPN client logs and escalate to network/IAM |
| Whole site down | ISP, firewall, or core switch | Open a major incident; do not keep troubleshooting one laptop |

## What not to do

- Do not reset the corporate firewall, DHCP scope, or wireless controller from the service desk.
- Do not disable the firewall or antivirus to "see if it works" unless a documented exception exists.
- Do not ask the user to install random Wi-Fi tools.

## Ticket notes template

```text
Scope: <one user / floor / site>
Connection: <Wi-Fi SSID / Ethernet / VPN>
IP / gateway / DNS: <from report>
Ping gateway: <pass/fail>
DNS lookup: <pass/fail>
TCP 443: <pass/fail>
Other users affected: <yes/no>
Action / escalation: <...>
```

## Escalate when

- More than one user is affected
- DHCP, DNS, or the default gateway fails for a known-good device
- The issue follows the network, not the laptop
- A site has no internet and business operations are stopped
