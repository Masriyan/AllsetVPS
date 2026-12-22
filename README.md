<p align="center">
  <img src="Images/banner.png" alt="AllSet - VPS" width="100%">
</p>

<p align="center">
  <a href="CHANGELOG.md"><img alt="Version 1.0.0" src="https://img.shields.io/badge/version-1.0.0-E01E26?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="#requirements"><img alt="Bash 4.4+" src="https://img.shields.io/badge/bash-4.4%2B-E01E26?style=for-the-badge&labelColor=0D0F12&logo=gnubash&logoColor=white"></a>
  <a href="LICENSE"><img alt="License MIT" src="https://img.shields.io/badge/license-MIT-E01E26?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="CONTRIBUTING.md"><img alt="ShellCheck" src="https://img.shields.io/badge/shellcheck-0%20warnings-E01E26?style=for-the-badge&labelColor=0D0F12"></a>
</p>
<p align="center">
  <a href="FEATURE-MATRIX.md"><img alt="Modules 273" src="https://img.shields.io/badge/modules-273-2B2F36?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="SUPPORTED-PLATFORMS.md"><img alt="Tested distributions" src="https://img.shields.io/badge/tested%20on-20%2B%20distro%20releases-2B2F36?style=for-the-badge&labelColor=0D0F12&logo=linux&logoColor=white"></a>
  <a href="README.id.md"><img alt="Documents EN | ID" src="https://img.shields.io/badge/docs-EN%20%7C%20ID-2B2F36?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="https://github.com/Masriyan"><img alt="Author sudo3rs" src="https://img.shields.io/badge/coded%20by-sudo3rs-2B2F36?style=for-the-badge&labelColor=0D0F12"></a>
</p>

# AllSet - VPS

**English** | [Bahasa Indonesia](README.id.md)

**One Script. Everything Set.** A standalone Bash toolkit to set up, diagnose, harden and maintain Linux servers.

Coded by **sudo3rs** · MIT license · version 1.0.0

- One file, no framework, no telemetry. 30 menus, 273 modules.
- Every change shows a plan, backs up the files it touches and can be rolled back.
- SSH and firewall changes revert by themselves unless you confirm them from a new session.
- Checks show the evidence they are based on. What could not be checked is reported as `UNKNOWN`, not as passed.

## Requirements

- Linux with Bash 4.4 or newer, `awk`, `sed` and `grep`. Alpine: `apk add bash`.
- Root for changes. Without root you can still run most read-only modules.
- See [SUPPORTED-PLATFORMS.md](SUPPORTED-PLATFORMS.md) for tested distributions.

## Installation

Download the file, read it, then run it. Do not pipe it from the network into a shell.

```bash
curl -fsSLO https://raw.githubusercontent.com/Masriyan/AllsetVPS/main/allset-vps.sh
less allset-vps.sh
sudo bash allset-vps.sh
```

To install it as a command, use menu 30, "Install as system command". It is copied to `/usr/local/sbin/allset-vps`.

**First steps on a new VPS**

1. Keep your current SSH session open and make sure the provider console works.
2. Run `sudo bash allset-vps.sh --health-check`.
3. Menu 02: base preparation. Menu 20: create an admin user, add your public key and set a password for sudo.
4. Log in as that user in a second terminal, then use menu 10 to harden SSH.
5. Menu 09: enable the firewall. Menu 15: schedule backups and copy them to another machine.

## Usage

Without options the interactive menu starts. Enter a number; `0` goes back.

```bash
# Read-only reports
sudo bash allset-vps.sh --diagnose
sudo bash allset-vps.sh --audit --format json --output audit.json
sudo bash allset-vps.sh --health-check --format html --output health.html

# All module IDs
bash allset-vps.sh --list-modules

# Preview a change, then apply it
sudo bash allset-vps.sh --dry-run --non-interactive --yes --module web.install --set software=nginx
sudo bash allset-vps.sh --non-interactive --yes --module web.install --set software=nginx

# A dangerous action needs its exact phrase
sudo bash allset-vps.sh --non-interactive --yes --module pkg.remove --set packages=tree --confirm 'REMOVE tree'

# Undo a recorded operation
sudo bash allset-vps.sh --rollback 20261222-165958-0
```

| Option | Meaning |
|---|---|
| `--diagnose`, `--audit`, `--health-check` | Read-only reports, never prompt |
| `--module ID` | Run one module |
| `--set KEY=VALUE` | Answer a prompt, repeatable. A missing answer is named in the error message |
| `--non-interactive` | Never prompt |
| `--yes` | Accept normal confirmations in non-interactive mode |
| `--confirm 'PHRASE'` | Authorize one dangerous action in non-interactive mode |
| `--dry-run` | Show changes without applying them |
| `--rollback ID`, `--commit ID` | Undo an operation, or keep one whose timer is running |
| `--format text\|json\|html`, `--output FILE` | Report format and target |
| `--log-file FILE`, `--verbose`, `--no-color` | Output control |

Exit codes: `0` success, `1` failed or critical findings, `2` usage error, `3` environment, `4` refused or not authorized, `130` cancelled.

For the Postfix relay module, pass the password in the environment variable `ALLSET_RELAY_PASSWORD`, not on the command line.

## Modules

| Menu | Content |
|---|---|
| 01-02 | Discovery, base preparation |
| 03-05 | Web servers, databases, programming runtimes |
| 06-08 | Containers, Kubernetes checks, mail, DNS, VPN |
| 09-10 | Firewall, hardening |
| 11-14 | Connectivity, misconfiguration, security audit, monitoring |
| 15-18 | Backup, performance, certificates, reverse proxy |
| 19-23 | Storage, file servers, users, services, cron, maintenance |
| 24-26 | Troubleshooting, server roles, applications, packages |
| 27-30 | Rollback, scores, reports, settings |

The full list with test status is in [FEATURE-MATRIX.md](FEATURE-MATRIX.md).

### Connectivity diagnostics (menu 11)

Tests run layer by layer: interface, gateway, routing, DNS, TCP, TLS, HTTP. Errors are told apart: refused, timed out, no route, DNS failure, certificate problem. Endpoints are configurable in menu 30. The test contacts public endpoints such as `1.1.1.1` and `example.com`, and asks a public service for your IP address; set `public_ip_lookup=no` to stop the latter.

### Misconfiguration detection (menu 12)

Each finding has an ID, status, severity, evidence and recommendation. Accept a known deviation with `mis.except`; it is then shown as skipped. Findings are saved in `/etc/allset-vps/exceptions`.

### Hardening profiles (menu 10)

| Profile | Adds | Possible impact |
|---|---|---|
| basic | SSH limits, safe sysctl values | None known |
| standard | Key-only SSH when an admin key exists, default-deny firewall, fail2ban | Unlisted public ports are closed |
| advanced | No root SSH, no agent forwarding, BPF limits, audit rules, password policy | Some debuggers and agents need exceptions |
| strict | No SSH TCP forwarding, kexec disabled | Breaks SSH tunnels and remote IDEs |

Password login is only disabled when an admin account has an authorized key.

### Backup and rollback

- Changed files are stored in `/var/backups/allset-vps/ops/<ID>/` with a `rollback.sh` that works without the main script: `bash /var/backups/allset-vps/ops/<ID>/rollback.sh`.
- Rollback restores configuration files and runs recorded undo steps. It does **not** uninstall packages, undo upgrades, or bring back deleted data.
- Data backups (menu 15) are verified by checksum and a full read. Restores go to a new directory.

### Scores

`100 - penalties` per domain: critical 40, high 20, medium 8, low 3. One finding ID counts at most twice. Unknown checks lower the coverage, not the score. A high score is not proof of security.

## Example sessions

```text
$ sudo bash allset-vps.sh --dry-run --non-interactive --module hard.ssh --set level=standard
[!] No admin account has an authorized key: password login stays enabled to avoid a lockout.

Planned SSH settings
  MaxAuthTries=4                     now: 6
  LoginGraceTime=30                  now: 120
  X11Forwarding=no                   now: yes
  ...
Plan: SSH hardening (standard)
   Benefit:   stops password guessing and direct root logins
   Risk:      clients without a key lose access
   Rollback:  automatic after 180s

[dry-run] write /etc/ssh/sshd_config.d/00-allset.conf
  [dry-run] would run sshd -t, arm the rollback timer and reload sshd
```

```text
$ sudo bash allset-vps.sh --non-interactive --yes --module fix.db --set engine=redis
Troubleshooting: redis connection failure
  FAIL     redis                      not installed
  WARN     Port 6379                  not listening; socket only?
  PASS     Disk /                     28% used

ROOT CAUSE (most probable):
  redis is not installed.
RECOMMENDATION:
  Install it from the matching menu.
```

```text
$ sudo bash allset-vps.sh --non-interactive --module score.run
Scores
  DOMAIN                   SCORE    COVERAGE   PENALTY POINTS
  Security Posture         29       98%        71
  Connectivity Health      100      88%        0
  System Health            100      100%       0
  Configuration Quality    100      100%       0
  Operational Readiness    89       100%       11

Most important findings
  high      FW-001     No active host firewall
            Enable a host firewall (menu 09), or record an exception if the provider firewall is your control.
```

## Files

| Path | Content |
|---|---|
| `/etc/allset-vps/allset.conf` | Settings, parsed and never executed |
| `/var/log/allset-vps/allset.log` | Log with secrets redacted |
| `/var/backups/allset-vps/` | Operations, file and database backups |
| `/var/lib/allset-vps/` | Reports and generated credentials (`secrets/`, root only) |

## Known limitations

- Provider firewalls and security groups are not visible from the server.
- UDP tests cannot prove that a port is closed or open unless the service answers.
- A working mail server does not guarantee delivery. IP reputation, PTR and content are judged by the receiver.
- Backups made with rsync are not encrypted. Use Restic for storage you do not trust.
- Compose applications are bound to `127.0.0.1`; you publish them through menu 18. Their volumes are not part of menu 15.
- Kubernetes: checks and node preparation only. No cluster is created.
- The interface is in English. Code comments and documents are in English and Indonesian.
- See [SUPPORTED-PLATFORMS.md](SUPPORTED-PLATFORMS.md) for what was not tested.

## Documents

[Supported platforms](SUPPORTED-PLATFORMS.md) · [Feature matrix](FEATURE-MATRIX.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [License](LICENSE)

---

<p align="center">
  <img src="Images/icon-small.png" alt="AllSet - VPS icon" width="140"><br>
  <b>AllSet - VPS</b> · Coded by <b>sudo3rs</b>
</p>
