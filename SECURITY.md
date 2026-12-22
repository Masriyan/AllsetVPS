# Security

**English** | [Bahasa Indonesia](SECURITY.id.md)

## Reporting a vulnerability

Use GitHub's private reporting: repository page, **Security**, **Report a vulnerability**. If that button is missing, open an issue that only asks for a private contact, without technical details. Include the version, distribution, steps to reproduce and impact. Only the latest version receives fixes.

## Design rules

- Input is validated before use. There is no `eval`, and the settings file is parsed, not sourced.
- Configuration is written atomically, checked with the service's own validator, and restored if the check or restart fails.
- SSH is reloaded, not restarted. SSH and firewall changes carry a rollback timer (180 seconds by default).
- Existing firewall rules are never flushed. With nftables, AllSet uses its own table `inet allset`.
- Freshly installed databases are bound to localhost. Remote access needs an active firewall and the phrase `EXPOSE <engine>`.
- SELinux and AppArmor are never disabled. AllSet may switch on one SELinux boolean for reverse proxies (`httpd_can_network_connect`).
- Vendor repositories are added with pinned key fingerprints. A mismatch stops the installation; signature checks are never switched off.
- Passwords are generated from the kernel random source and stored in `/var/lib/allset-vps/secrets` (mode 600). They are not logged.
- Dangerous actions need an exact phrase, also in scripts. `--yes` is not enough.

## What you should know

- The script runs as root. Read it before use and download it only from this repository.
- `/var/backups/allset-vps` contains copies of `/etc`, which includes secrets. Protect copies you move elsewhere.
- Rollback files are shell scripts executed as root. The directory is writable by root only; keep it so.
- Redaction is based on patterns. Check a report before you share it.
- Members of the `docker` group effectively have root rights. Ports published by Docker can bypass host firewall rules.
- NFS exports are not encrypted. Use them only inside a VPN or trusted network.
- An audit without findings does not prove that a server is clean. For a suspected compromise, isolate it and start incident response.
- Pinned keys can be rotated by vendors. AllSet then refuses the repository until the fingerprint is updated here.

Audit modules inspect only the local machine. Run connection tests only against systems you are allowed to test.
