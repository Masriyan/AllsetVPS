# Matriks fitur

[English](FEATURE-MATRIX.md) | **Bahasa Indonesia**

Dibuat dari script oleh `validation/gen-matrix.sh`. Pakai ID modul dengan `--module`.

- **Mode:** `ro` hanya membaca, `rw` dapat mengubah sistem. Modul troubleshooting (`fix.*`) bertanda `rw` karena bisa menawarkan perbaikan.
- **Diuji:** test suite menjalankan modul dan memeriksa hasilnya pada minimal satu distribusi.
- **Smoke:** modul dijalankan sekali di Debian 13 tanpa error internal (modul pengubah dalam dry-run). Hasil akhirnya tidak diperiksa, sering kali karena butuh domain publik, hardware khusus, atau software yang belum terpasang.

## 01 System Information & Discovery

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `sys.dashboard` | ro | Dashboard | Diuji |
| `sys.hardware` | ro | Hardware discovery | Diuji |
| `sys.software` | ro | Software and service inventory | Diuji |
| `sys.packages` | ro | Installed packages | Smoke |
| `sys.network` | ro | Network discovery | Diuji |
| `sys.cloud` | ro | Cloud / VPS provider diagnostics | Diuji |
| `sys.compat` | ro | Compatibility matrix | Diuji |

## 02 Initial VPS Preparation

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `prep.full` | rw | Guided base preparation | Smoke |
| `prep.status` | ro | Update, kernel and reboot status | Diuji |
| `prep.refresh` | rw | Refresh package index | Smoke |
| `prep.upgrade` | rw | Upgrade all packages | Diuji |
| `prep.essentials` | rw | Install essential utilities | Smoke |
| `prep.hostname` | rw | Hostname and FQDN | Smoke |
| `prep.timezone` | rw | Timezone | Smoke |
| `prep.locale` | rw | Locale | Smoke |
| `prep.ntp` | rw | Time synchronization | Smoke |
| `prep.dns` | rw | DNS resolver | Smoke |
| `prep.ca` | rw | CA certificates | Smoke |
| `prep.autoupdate` | rw | Automatic security updates | Smoke |

## 03 Web Server Installation & Configuration

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `web.status` | ro | Web server status | Smoke |
| `web.install` | rw | Install a web server | Diuji |
| `web.site` | rw | Create or regenerate a site (virtual host) | Diuji |
| `web.tls` | rw | Enable HTTPS for a site | Diuji |
| `web.sites` | ro | List sites | Diuji |
| `web.unsite` | rw | Disable a site | Diuji |
| `web.harden` | rw | Global hardening (version, signature) | Diuji |
| `web.perms` | ro | Web root permission review | Smoke |
| `web.logs` | ro | Site logs | Smoke |
| `web.audit` | ro | Audit web configuration | Diuji |
| `web.ctl` | rw | Start, stop, reload, validate | Smoke |
| `web.remove` | rw | Remove a web server | Smoke |

## 04 Database Server Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `db.status` | ro | Status and health | Smoke |
| `db.install` | rw | Install a database or cache | Diuji |
| `db.create` | rw | Create database and user | Diuji |
| `db.bind` | rw | Bind address, port, connection limit | Diuji |
| `db.secure` | rw | Remove anonymous and remote root accounts (MySQL/MariaDB) | Smoke |
| `db.redispw` | rw | Set Redis password | Diuji |
| `db.backup` | rw | Back up databases | Diuji |
| `db.restore` | rw | Restore a dump | Diuji |
| `db.sqlite` | rw | SQLite integrity check and backup | Smoke |
| `db.tune` | ro | Tuning advice | Smoke |
| `db.audit` | ro | Audit database configuration | Diuji |
| `db.ctl` | rw | Service control and logs | Smoke |
| `db.remove` | rw | Remove a database server | Smoke |

## 05 Programming Runtime & Development Tools

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `rt.status` | ro | Installed versions | Diuji |
| `rt.install` | rw | Install a runtime or tool | Diuji |
| `rt.php-check` | ro | PHP configuration review | Diuji |
| `rt.php-tune` | rw | PHP production settings | Diuji |
| `rt.php-pool` | rw | Create PHP-FPM pool | Diuji |
| `rt.node-tools` | rw | pnpm, Yarn, PM2, Corepack | Smoke |
| `rt.py-tools` | rw | uv, Poetry, Gunicorn, Uvicorn | Smoke |
| `rt.py-venv` | rw | Create Python virtual environment | Diuji |
| `rt.app-service` | rw | Run an application as a sandboxed service | Diuji |

## 06 Container & Virtualization Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `ctr.status` | ro | Status, images, networks, volumes | Smoke |
| `ctr.install` | rw | Install runtime or orchestration tools | Diuji |
| `ctr.logs` | ro | Container logs | Smoke |
| `ctr.health` | ro | Container health and usage | Smoke |
| `ctr.ctl` | rw | Start, stop, restart a container | Smoke |
| `ctr.limits` | rw | Resource limits and restart policy | Diuji |
| `ctr.logrotate` | rw | Docker log rotation | Diuji |
| `ctr.clean` | rw | Clean up images and containers | Smoke |
| `ctr.net` | ro | Container network and DNS diagnostics | Diuji |
| `ctr.audit` | ro | Container security audit | Diuji |
| `virt.status` | ro | KVM, libvirt, LXC, Incus, Proxmox status | Smoke |
| `k8s.check` | ro | Kubernetes prerequisites and cluster state | Smoke |
| `k8s.prep` | rw | Prepare node for Kubernetes | Diuji |

## 07 Mail & SMTP Infrastructure

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `mail.status` | ro | Mail service status | Diuji |
| `mail.install` | rw | Install mail software | Diuji |
| `mail.postfix` | rw | Configure Postfix (local, relay, server) | Diuji |
| `mail.dkim` | rw | Generate DKIM key and signing | Diuji |
| `mail.dns` | ro | Check MX, SPF, DKIM, DMARC, PTR | Smoke |
| `mail.template` | ro | DNS record template | Smoke |
| `mail.diag` | ro | SMTP connectivity, banner, relay test | Smoke |
| `mail.queue` | ro | Queue and mail log | Diuji |
| `mail.send` | rw | Send a test message | Smoke |
| `mail.mailcow` | ro | mailcow readiness check | Smoke |

## 08 DNS & Network Services

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `dns.status` | ro | DNS service status and audit | Smoke |
| `dns.install` | rw | Install a DNS server | Diuji |
| `dns.unbound` | rw | Unbound local validating resolver | Diuji |
| `dns.dnsmasq` | rw | dnsmasq local forwarder | Diuji |
| `dns.zone` | rw | Create authoritative BIND zone | Diuji |
| `dns.lookup` | ro | Record lookup and resolver comparison | Smoke |
| `dns.ctl` | rw | Service control and logs | Smoke |
| `vpn.status` | ro | VPN status | Smoke |
| `vpn.install` | rw | Install VPN software | Diuji |
| `vpn.wg-server` | rw | Create WireGuard server | Diuji |
| `vpn.wg-peer` | rw | Add WireGuard peer | Diuji |
| `vpn.wg-unpeer` | rw | Revoke WireGuard peer | Diuji |

## 09 Firewall & Network Protection

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `fw.status` | ro | Status and rules | Diuji |
| `fw.enable` | rw | Enable firewall (default-deny inbound) | Diuji |
| `fw.preset` | rw | Enable with a service preset | Smoke |
| `fw.allow` | rw | Allow a port | Diuji |
| `fw.limit` | rw | Rate-limit a port | Smoke |
| `fw.deny` | rw | Deny a port | Smoke |
| `fw.remove` | rw | Remove an allow rule | Diuji |
| `fw.conflicts` | ro | Conflict detection | Smoke |
| `fw.audit` | ro | Audit firewall | Smoke |
| `fw.export` | rw | Export current rules | Smoke |

## 10 Security Hardening

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `hard.profile` | rw | Apply a hardening profile | Diuji |
| `hard.ssh` | rw | Harden SSH (with rollback timer) | Diuji |
| `hard.allowusers` | rw | Restrict SSH to named users | Diuji |
| `hard.kernel` | rw | Kernel sysctl hardening | Diuji |
| `hard.accounts` | rw | Password and umask policy | Diuji |
| `hard.mac` | rw | SELinux / AppArmor status | Smoke |
| `hard.fail2ban` | rw | Fail2ban jail for SSH | Smoke |
| `hard.auditd` | rw | auditd rules | Diuji |
| `hard.aide` | rw | AIDE baseline or check | Diuji |
| `hard.install` | rw | Install security tools | Smoke |
| `hard.logins` | ro | Login and brute-force review | Smoke |

## 11 Connectivity & Network Diagnostics

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `net.full` | ro | Full connectivity report | Smoke |
| `net.dns` | ro | DNS diagnostics | Smoke |
| `net.tcp` | ro | TCP port test | Smoke |
| `net.udp` | ro | UDP, NTP, SNMP diagnostics | Smoke |
| `net.http` | ro | HTTP / HTTPS diagnostics | Smoke |
| `net.tls` | ro | TLS diagnostics | Smoke |
| `net.route` | ro | Routing and path | Smoke |
| `net.mtu` | ro | Path MTU | Smoke |
| `net.services` | ro | Local service connectivity | Smoke |
| `net.firewall` | ro | Firewall correlation | Smoke |

## 12 Misconfiguration Detection & Assessment

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `mis.full` | ro | Full assessment | Smoke |
| `mis.ssh` | ro | SSH | Smoke |
| `mis.firewall` | ro | Firewall | Smoke |
| `mis.web` | ro | Web server | Smoke |
| `mis.db` | ro | Database | Smoke |
| `mis.fs` | ro | Filesystem | Smoke |
| `mis.accounts` | ro | Accounts | Smoke |
| `mis.systemd` | ro | systemd services | Smoke |
| `mis.dns` | ro | DNS service | Diuji |
| `mis.domain` | ro | Public domain records | Smoke |
| `mis.tls` | ro | TLS | Smoke |
| `mis.containers` | ro | Containers | Smoke |
| `mis.cloud` | ro | Cloud and VPS | Smoke |
| `mis.kernel` | ro | Kernel and MAC | Smoke |
| `mis.except` | rw | Accept a finding as exception | Smoke |

## 13 Vulnerability & Security Audit

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `sec.audit` | ro | Security audit | Smoke |
| `sec.updates` | ro | Patch and end-of-life status | Smoke |
| `sec.exposed` | ro | Exposed services | Smoke |
| `sec.integrity` | ro | Installed file integrity | Smoke |
| `sec.processes` | ro | Process anomalies | Smoke |
| `sec.scanner` | rw | Run Lynis, Trivy, OpenSCAP, ClamAV and others | Smoke |

## 14 Monitoring, Logging & Observability

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `mon.status` | ro | Monitoring status | Diuji |
| `mon.install` | rw | Install monitoring (bound to localhost) | Diuji |
| `mon.thresholds` | ro | Threshold check | Smoke |
| `mon.top` | ro | Top processes | Smoke |
| `mon.journal` | ro | System log by priority | Smoke |
| `mon.logins` | ro | Failed login monitoring | Smoke |
| `mon.web` | ro | Web access summary | Smoke |
| `mon.logrotate` | ro | Log rotation check | Smoke |
| `mon.retention` | rw | Journal retention | Smoke |

## 15 Backup & Disaster Recovery

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `backup.run` | rw | Run full backup now (config, web, databases) | Diuji |
| `backup.config` | rw | Back up configuration | Diuji |
| `backup.dir` | rw | Back up a directory | Smoke |
| `backup.db` | rw | Back up databases | Smoke |
| `backup.list` | ro | List backups | Diuji |
| `backup.verify` | ro | Verify all backups | Diuji |
| `backup.restore` | rw | Restore archive to a new directory | Diuji |
| `backup.schedule` | rw | Schedule backups | Diuji |
| `backup.remote` | rw | Remote copy with rsync over SSH | Smoke |
| `backup.restic` | rw | Encrypted backup with Restic | Diuji |
| `backup.plan` | rw | Write recovery document | Diuji |

## 16 Performance & Resource Optimization

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `perf.analyze` | ro | Analyze resources | Smoke |
| `perf.sysctl` | rw | Kernel and TCP profile | Diuji |
| `perf.swap` | rw | Create swap file | Smoke |
| `perf.zram` | rw | Enable zram | Smoke |
| `perf.limits` | rw | File descriptor limits | Diuji |
| `perf.service` | rw | Limit a systemd service | Smoke |
| `perf.nginx` | rw | Nginx worker tuning | Diuji |
| `perf.db` | ro | Database tuning advice | Smoke |
| `perf.journal` | rw | Journal size limit | Smoke |

## 17 SSL/TLS & Certificate Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `tls.inventory` | ro | Certificate inventory and expiry | Smoke |
| `tls.inspect` | ro | Inspect a certificate file and key match | Smoke |
| `tls.remote` | ro | Test a TLS endpoint | Smoke |
| `tls.issue` | rw | Issue certificate for a site | Smoke |
| `tls.autorenew` | rw | Automatic renewal and reload hook | Smoke |
| `tls.renewtest` | rw | Test renewal (staging) | Smoke |
| `tls.selfsigned` | rw | Create self-signed certificate | Diuji |
| `tls.audit` | ro | Audit TLS | Smoke |

## 18 Reverse Proxy & Load Balancer

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `proxy.site` | rw | Reverse proxy / load balancer site (nginx, Apache, Caddy) | Diuji |
| `proxy.haproxy` | rw | HAProxy frontend and backend | Diuji |
| `proxy.check` | ro | Upstream health | Diuji |
| `proxy.tls` | rw | Enable HTTPS | Smoke |
| `proxy.trouble` | ro | Diagnose 502 / 503 / 504 | Smoke |

## 19 Storage & Filesystem Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `sto.overview` | ro | Disks, usage, inodes, swap | Diuji |
| `sto.usage` | ro | Find large directories and files | Smoke |
| `sto.mounts` | ro | fstab and mount validation | Diuji |
| `sto.smart` | rw | SMART health | Smoke |
| `sto.io` | ro | Disk I/O | Smoke |
| `sto.audit` | ro | Permission audit | Smoke |
| `sto.swap` | rw | Create swap file | Diuji |
| `file.status` | ro | File server status | Smoke |
| `file.install` | rw | Install file server | Diuji |
| `file.samba` | rw | Create Samba share | Diuji |
| `file.nfs` | rw | Create NFS export | Diuji |
| `file.sftp` | rw | Create SFTP-only account | Diuji |

## 20 User, Group & Access Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `user.list` | ro | Users, groups, logins | Diuji |
| `user.create` | rw | Create user | Diuji |
| `user.addkey` | rw | Authorize SSH key | Diuji |
| `user.keys` | ro | Authorized key audit | Smoke |
| `user.group` | rw | Group membership and sudo | Smoke |
| `user.shell` | rw | Change shell | Smoke |
| `user.expire` | rw | Account expiry | Smoke |
| `user.lock` | rw | Lock or unlock password | Smoke |
| `user.delete` | rw | Delete user | Diuji |

## 21 Service & Process Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `svc.list` | ro | Running services | Diuji |
| `svc.status` | ro | Service status and unit | Smoke |
| `svc.ctl` | rw | Start, stop, restart, enable, disable | Smoke |
| `svc.logs` | ro | Service logs | Smoke |
| `svc.failed` | ro | Failed units | Diuji |
| `proc.top` | ro | Top processes | Diuji |
| `proc.tree` | ro | Process tree | Smoke |
| `proc.inspect` | ro | Inspect a process | Smoke |
| `proc.suspicious` | ro | Process anomalies | Smoke |
| `proc.signal` | rw | Send a signal | Smoke |

## 22 Cron & Scheduled Task Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `cron.list` | ro | List cron jobs, timers, at jobs | Diuji |
| `cron.audit` | ro | Review for errors and suspicious jobs | Smoke |
| `cron.backup` | rw | Back up crontabs | Smoke |
| `cron.schedule` | rw | Schedule certificate check, report or cleanup | Diuji |
| `cron.backupjob` | rw | Schedule backups | Smoke |

## 23 System Maintenance & Cleanup

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `maint.estimate` | ro | Reclaimable space | Diuji |
| `maint.cache` | rw | Clean package cache | Smoke |
| `maint.orphans` | rw | Remove unneeded packages | Smoke |
| `maint.journal` | rw | Vacuum journal | Smoke |
| `maint.tmp` | rw | Clean old temporary files | Smoke |
| `maint.logrotate` | ro | Log rotation check | Smoke |
| `maint.containers` | rw | Clean up containers | Smoke |
| `maint.reboot` | rw | Reboot (explicit phrase) | Smoke |

## 24 Troubleshooting & Automated Remediation

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `fix.web` | rw | Website unavailable | Diuji |
| `fix.http5xx` | rw | HTTP 502 / 503 / 504 | Diuji |
| `fix.tls` | rw | SSL certificate error | Smoke |
| `fix.ssh` | rw | SSH connection failure | Diuji |
| `fix.dns` | rw | DNS resolution failure | Diuji |
| `fix.smtp` | rw | SMTP delivery failure | Smoke |
| `fix.db` | rw | Database connection failure | Smoke |
| `fix.docker` | rw | Docker connectivity | Diuji |
| `fix.firewall` | rw | Port or firewall issue | Smoke |
| `fix.cpu` | rw | High CPU | Diuji |
| `fix.memory` | rw | High memory | Diuji |
| `fix.disk` | rw | Disk full | Diuji |
| `fix.service` | rw | Service crash or failed start | Smoke |
| `fix.loss` | rw | Packet loss | Smoke |
| `fix.route` | rw | Routing and IPv6 | Diuji |
| `fix.package` | rw | Package installation failure | Diuji |

## 25 Server Role Presets

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `role.apply` | rw | Apply a server role | Diuji |
| `app.deploy` | rw | Deploy an application (Compose) | Diuji |
| `app.php` | rw | Create Laravel or Symfony project | Smoke |
| `app.status` | ro | Application status | Diuji |

## 26 Package & Repository Management

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `pkg.search` | ro | Search packages | Diuji |
| `pkg.info` | ro | Package information | Smoke |
| `pkg.install` | rw | Install packages | Diuji |
| `pkg.remove` | rw | Remove packages | Diuji |
| `pkg.upgrade` | rw | Upgrade all | Smoke |
| `pkg.catalog` | ro | Software catalog | Smoke |
| `pkg.catalog-install` | rw | Install from the catalog | Smoke |
| `pkg.repos` | ro | List repositories | Diuji |
| `pkg.vendor` | rw | Add vendor repository (pinned key) | Diuji |
| `pkg.health` | ro | Repository and signature health | Diuji |
| `pkg.verify` | ro | Verify installed files | Smoke |
| `pkg.repair` | rw | Repair packages | Smoke |
| `pkg.clean` | rw | Clean cache | Smoke |

## 27 Configuration Backup & Rollback

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `rb.list` | ro | Operation history | Diuji |
| `rb.show` | ro | Inspect and compare | Smoke |
| `rb.last` | rw | Roll back the last operation | Diuji |
| `rb.undo` | rw | Roll back a chosen operation | Smoke |
| `rb.commit` | rw | Keep a pending operation | Smoke |
| `rb.export` | rw | Export an operation | Smoke |
| `rb.prune` | rw | Apply retention | Smoke |

## 28 AllSet Security & Health Score

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `score.run` | ro | Run assessment and show scores | Smoke |

## 29 Generate Infrastructure Report

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `report.create` | ro | Create report (text, JSON, HTML) | Diuji |

## 30 AllSet Settings & Preferences

| Modul | Mode | Fungsi | Status |
|---|---|---|---|
| `set.show` | ro | Show settings | Diuji |
| `set.change` | rw | Change a setting | Diuji |
| `set.edit` | rw | Open in editor | Smoke |
| `set.dryrun` | ro | Toggle dry-run for this session | Smoke |
| `set.install` | rw | Install as system command | Smoke |

## Total

273 modul: 118 diuji, 155 smoke.
