# Troubleshooting

**English** | [Bahasa Indonesia](TROUBLESHOOTING.id.md)

## The script itself

| Message or problem | Solution |
|---|---|
| `requires bash` | Run it with `bash`, not `sh`. Alpine: `apk add bash` |
| `requires bash 4.4 or newer` | The system is too old (for example Amazon Linux 2). Use a newer release |
| `'awk' is required` | Install `gawk` with your package manager |
| `This action needs root` | Use `sudo bash allset-vps.sh` |
| `Missing required argument: --set x=...` | Add that option; the message lists allowed values |
| Exit code 4 | The action was refused, or needs `--yes` or `--confirm 'PHRASE'` |
| `No terminal` | The menu needs a terminal. In scripts use `--module` or a report mode |
| `The pacman database was never synchronized` | Arch: run module `prep.upgrade` first |
| Key fingerprint mismatch | Do not bypass it. The vendor may have rotated the key: compare with the vendor's site and open an issue |

Details are in `/var/log/allset-vps/allset.log`. Add `--verbose` to see commands.

## Undoing a change

```bash
sudo bash allset-vps.sh --non-interactive --module rb.list
sudo bash allset-vps.sh --rollback OPERATION_ID
# without the main script, for example from the provider console:
sudo bash /var/backups/allset-vps/ops/OPERATION_ID/rollback.sh
```

A failed step restores its files automatically. Status `rollback-errors` means that at least one undo step failed: read `rollback.sh` and `manifest.tsv` in that directory.

## Locked out of SSH

1. Wait for the rollback timer (180 seconds by default). Unconfirmed SSH and firewall changes revert by themselves.
2. Otherwise open the provider console and run the rollback script shown above.
3. Then run module `fix.ssh`.

## Server problems

Menu 24 collects evidence, ranks causes and offers a fix only when it is safe. You always confirm first.

| Problem | Module |
|---|---|
| Website down, 502/503/504, certificate | `fix.web`, `fix.http5xx`, `fix.tls` |
| SSH, DNS, routing, packet loss | `fix.ssh`, `fix.dns`, `fix.route`, `fix.loss` |
| Port not reachable | `fix.firewall`, and check the provider firewall |
| Mail is not delivered | `fix.smtp`, `mail.dns` |
| Database, Docker, crashed service | `fix.db`, `fix.docker`, `fix.service` |
| CPU, memory, disk, packages | `fix.cpu`, `fix.memory`, `fix.disk`, `fix.package` |

## Frequent questions

**A port is open in the firewall but unreachable.** The provider firewall is separate. Test from outside with `nc -vz IP PORT`.

**HTTPS certificate request fails.** The domain must point to this server and port 80 must be reachable from the internet. Test with method `letsencrypt-staging` first.

**Traffic from WireGuard clients does not reach the internet.** `ufw` blocks forwarding by default: `ufw route allow in on wg0 out on eth0` (use your interface name).

**A backup failed with "Not enough space".** Change `backup_dir` in menu 30, or reduce `backup_retention`.
