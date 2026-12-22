# Feature matrix

**English** | [Bahasa Indonesia](FEATURE-MATRIX.id.md)

Generated from the script by `validation/gen-matrix.sh`. Use the module ID with `--module`.

- **Mode:** `ro` reads only, `rw` can change the system. Troubleshooting modules (`fix.*`) are `rw` because they can offer a fix.
- **Tested:** a test suite runs the module and checks the outcome on at least one distribution.
- **Smoke:** the module was started once on Debian 13 without an internal error (changing modules in dry-run). The outcome itself was not checked, often because it needs a public domain, special hardware or missing software.

## 01 System Information & Discovery

| Module | Mode | Function | Status |
|---|---|---|---|
| `sys.dashboard` | ro | Dashboard | Tested |
| `sys.hardware` | ro | Hardware discovery | Tested |
| `sys.software` | ro | Software and service inventory | Tested |
| `sys.packages` | ro | Installed packages | Smoke |
| `sys.network` | ro | Network discovery | Tested |
| `sys.cloud` | ro | Cloud / VPS provider diagnostics | Tested |
| `sys.compat` | ro | Compatibility matrix | Tested |

## 02 Initial VPS Preparation

| Module | Mode | Function | Status |
|---|---|---|---|
| `prep.full` | rw | Guided base preparation | Smoke |
| `prep.status` | ro | Update, kernel and reboot status | Tested |
| `prep.refresh` | rw | Refresh package index | Smoke |
| `prep.upgrade` | rw | Upgrade all packages | Tested |
| `prep.essentials` | rw | Install essential utilities | Smoke |
| `prep.hostname` | rw | Hostname and FQDN | Smoke |
| `prep.timezone` | rw | Timezone | Smoke |
| `prep.locale` | rw | Locale | Smoke |
| `prep.ntp` | rw | Time synchronization | Smoke |
| `prep.dns` | rw | DNS resolver | Smoke |
| `prep.ca` | rw | CA certificates | Smoke |
| `prep.autoupdate` | rw | Automatic security updates | Smoke |

## 03 Web Server Installation & Configuration

| Module | Mode | Function | Status |
|---|---|---|---|
| `web.status` | ro | Web server status | Smoke |
| `web.install` | rw | Install a web server | Tested |
| `web.site` | rw | Create or regenerate a site (virtual host) | Tested |
| `web.tls` | rw | Enable HTTPS for a site | Tested |
| `web.sites` | ro | List sites | Tested |
| `web.unsite` | rw | Disable a site | Tested |
| `web.harden` | rw | Global hardening (version, signature) | Tested |
| `web.perms` | ro | Web root permission review | Smoke |
| `web.logs` | ro | Site logs | Smoke |
| `web.audit` | ro | Audit web configuration | Tested |
| `web.ctl` | rw | Start, stop, reload, validate | Smoke |
| `web.remove` | rw | Remove a web server | Smoke |

## 04 Database Server Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `db.status` | ro | Status and health | Smoke |
| `db.install` | rw | Install a database or cache | Tested |
| `db.create` | rw | Create database and user | Tested |
| `db.bind` | rw | Bind address, port, connection limit | Tested |
| `db.secure` | rw | Remove anonymous and remote root accounts (MySQL/MariaDB) | Smoke |
| `db.redispw` | rw | Set Redis password | Tested |
| `db.backup` | rw | Back up databases | Tested |
| `db.restore` | rw | Restore a dump | Tested |
| `db.sqlite` | rw | SQLite integrity check and backup | Smoke |
| `db.tune` | ro | Tuning advice | Smoke |
| `db.audit` | ro | Audit database configuration | Tested |
| `db.ctl` | rw | Service control and logs | Smoke |
| `db.remove` | rw | Remove a database server | Smoke |

## 05 Programming Runtime & Development Tools

| Module | Mode | Function | Status |
|---|---|---|---|
| `rt.status` | ro | Installed versions | Tested |
| `rt.install` | rw | Install a runtime or tool | Tested |
| `rt.php-check` | ro | PHP configuration review | Tested |
| `rt.php-tune` | rw | PHP production settings | Tested |
| `rt.php-pool` | rw | Create PHP-FPM pool | Tested |
| `rt.node-tools` | rw | pnpm, Yarn, PM2, Corepack | Smoke |
| `rt.py-tools` | rw | uv, Poetry, Gunicorn, Uvicorn | Smoke |
| `rt.py-venv` | rw | Create Python virtual environment | Tested |
| `rt.app-service` | rw | Run an application as a sandboxed service | Tested |

## 06 Container & Virtualization Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `ctr.status` | ro | Status, images, networks, volumes | Smoke |
| `ctr.install` | rw | Install runtime or orchestration tools | Tested |
| `ctr.logs` | ro | Container logs | Smoke |
| `ctr.health` | ro | Container health and usage | Smoke |
| `ctr.ctl` | rw | Start, stop, restart a container | Smoke |
| `ctr.limits` | rw | Resource limits and restart policy | Tested |
| `ctr.logrotate` | rw | Docker log rotation | Tested |
| `ctr.clean` | rw | Clean up images and containers | Smoke |
| `ctr.net` | ro | Container network and DNS diagnostics | Tested |
| `ctr.audit` | ro | Container security audit | Tested |
| `virt.status` | ro | KVM, libvirt, LXC, Incus, Proxmox status | Smoke |
| `k8s.check` | ro | Kubernetes prerequisites and cluster state | Smoke |
| `k8s.prep` | rw | Prepare node for Kubernetes | Tested |

## 07 Mail & SMTP Infrastructure

| Module | Mode | Function | Status |
|---|---|---|---|
| `mail.status` | ro | Mail service status | Tested |
| `mail.install` | rw | Install mail software | Tested |
| `mail.postfix` | rw | Configure Postfix (local, relay, server) | Tested |
| `mail.dkim` | rw | Generate DKIM key and signing | Tested |
| `mail.dns` | ro | Check MX, SPF, DKIM, DMARC, PTR | Smoke |
| `mail.template` | ro | DNS record template | Smoke |
| `mail.diag` | ro | SMTP connectivity, banner, relay test | Smoke |
| `mail.queue` | ro | Queue and mail log | Tested |
| `mail.send` | rw | Send a test message | Smoke |
| `mail.mailcow` | ro | mailcow readiness check | Smoke |

## 08 DNS & Network Services

| Module | Mode | Function | Status |
|---|---|---|---|
| `dns.status` | ro | DNS service status and audit | Smoke |
| `dns.install` | rw | Install a DNS server | Tested |
| `dns.unbound` | rw | Unbound local validating resolver | Tested |
| `dns.dnsmasq` | rw | dnsmasq local forwarder | Tested |
| `dns.zone` | rw | Create authoritative BIND zone | Tested |
| `dns.lookup` | ro | Record lookup and resolver comparison | Smoke |
| `dns.ctl` | rw | Service control and logs | Smoke |
| `vpn.status` | ro | VPN status | Smoke |
| `vpn.install` | rw | Install VPN software | Tested |
| `vpn.wg-server` | rw | Create WireGuard server | Tested |
| `vpn.wg-peer` | rw | Add WireGuard peer | Tested |
| `vpn.wg-unpeer` | rw | Revoke WireGuard peer | Tested |

## 09 Firewall & Network Protection

| Module | Mode | Function | Status |
|---|---|---|---|
| `fw.status` | ro | Status and rules | Tested |
| `fw.enable` | rw | Enable firewall (default-deny inbound) | Tested |
| `fw.preset` | rw | Enable with a service preset | Smoke |
| `fw.allow` | rw | Allow a port | Tested |
| `fw.limit` | rw | Rate-limit a port | Smoke |
| `fw.deny` | rw | Deny a port | Smoke |
| `fw.remove` | rw | Remove an allow rule | Tested |
| `fw.conflicts` | ro | Conflict detection | Smoke |
| `fw.audit` | ro | Audit firewall | Smoke |
| `fw.export` | rw | Export current rules | Smoke |

## 10 Security Hardening

| Module | Mode | Function | Status |
|---|---|---|---|
| `hard.profile` | rw | Apply a hardening profile | Tested |
| `hard.ssh` | rw | Harden SSH (with rollback timer) | Tested |
| `hard.allowusers` | rw | Restrict SSH to named users | Tested |
| `hard.kernel` | rw | Kernel sysctl hardening | Tested |
| `hard.accounts` | rw | Password and umask policy | Tested |
| `hard.mac` | rw | SELinux / AppArmor status | Smoke |
| `hard.fail2ban` | rw | Fail2ban jail for SSH | Smoke |
| `hard.auditd` | rw | auditd rules | Tested |
| `hard.aide` | rw | AIDE baseline or check | Tested |
| `hard.install` | rw | Install security tools | Smoke |
| `hard.logins` | ro | Login and brute-force review | Smoke |

## 11 Connectivity & Network Diagnostics

| Module | Mode | Function | Status |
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

| Module | Mode | Function | Status |
|---|---|---|---|
| `mis.full` | ro | Full assessment | Smoke |
| `mis.ssh` | ro | SSH | Smoke |
| `mis.firewall` | ro | Firewall | Smoke |
| `mis.web` | ro | Web server | Smoke |
| `mis.db` | ro | Database | Smoke |
| `mis.fs` | ro | Filesystem | Smoke |
| `mis.accounts` | ro | Accounts | Smoke |
| `mis.systemd` | ro | systemd services | Smoke |
| `mis.dns` | ro | DNS service | Tested |
| `mis.domain` | ro | Public domain records | Smoke |
| `mis.tls` | ro | TLS | Smoke |
| `mis.containers` | ro | Containers | Smoke |
| `mis.cloud` | ro | Cloud and VPS | Smoke |
| `mis.kernel` | ro | Kernel and MAC | Smoke |
| `mis.except` | rw | Accept a finding as exception | Smoke |

## 13 Vulnerability & Security Audit

| Module | Mode | Function | Status |
|---|---|---|---|
| `sec.audit` | ro | Security audit | Smoke |
| `sec.updates` | ro | Patch and end-of-life status | Smoke |
| `sec.exposed` | ro | Exposed services | Smoke |
| `sec.integrity` | ro | Installed file integrity | Smoke |
| `sec.processes` | ro | Process anomalies | Smoke |
| `sec.scanner` | rw | Run Lynis, Trivy, OpenSCAP, ClamAV and others | Smoke |

## 14 Monitoring, Logging & Observability

| Module | Mode | Function | Status |
|---|---|---|---|
| `mon.status` | ro | Monitoring status | Tested |
| `mon.install` | rw | Install monitoring (bound to localhost) | Tested |
| `mon.thresholds` | ro | Threshold check | Smoke |
| `mon.top` | ro | Top processes | Smoke |
| `mon.journal` | ro | System log by priority | Smoke |
| `mon.logins` | ro | Failed login monitoring | Smoke |
| `mon.web` | ro | Web access summary | Smoke |
| `mon.logrotate` | ro | Log rotation check | Smoke |
| `mon.retention` | rw | Journal retention | Smoke |

## 15 Backup & Disaster Recovery

| Module | Mode | Function | Status |
|---|---|---|---|
| `backup.run` | rw | Run full backup now (config, web, databases) | Tested |
| `backup.config` | rw | Back up configuration | Tested |
| `backup.dir` | rw | Back up a directory | Smoke |
| `backup.db` | rw | Back up databases | Smoke |
| `backup.list` | ro | List backups | Tested |
| `backup.verify` | ro | Verify all backups | Tested |
| `backup.restore` | rw | Restore archive to a new directory | Tested |
| `backup.schedule` | rw | Schedule backups | Tested |
| `backup.remote` | rw | Remote copy with rsync over SSH | Smoke |
| `backup.restic` | rw | Encrypted backup with Restic | Tested |
| `backup.plan` | rw | Write recovery document | Tested |

## 16 Performance & Resource Optimization

| Module | Mode | Function | Status |
|---|---|---|---|
| `perf.analyze` | ro | Analyze resources | Smoke |
| `perf.sysctl` | rw | Kernel and TCP profile | Tested |
| `perf.swap` | rw | Create swap file | Smoke |
| `perf.zram` | rw | Enable zram | Smoke |
| `perf.limits` | rw | File descriptor limits | Tested |
| `perf.service` | rw | Limit a systemd service | Smoke |
| `perf.nginx` | rw | Nginx worker tuning | Tested |
| `perf.db` | ro | Database tuning advice | Smoke |
| `perf.journal` | rw | Journal size limit | Smoke |

## 17 SSL/TLS & Certificate Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `tls.inventory` | ro | Certificate inventory and expiry | Smoke |
| `tls.inspect` | ro | Inspect a certificate file and key match | Smoke |
| `tls.remote` | ro | Test a TLS endpoint | Smoke |
| `tls.issue` | rw | Issue certificate for a site | Smoke |
| `tls.autorenew` | rw | Automatic renewal and reload hook | Smoke |
| `tls.renewtest` | rw | Test renewal (staging) | Smoke |
| `tls.selfsigned` | rw | Create self-signed certificate | Tested |
| `tls.audit` | ro | Audit TLS | Smoke |

## 18 Reverse Proxy & Load Balancer

| Module | Mode | Function | Status |
|---|---|---|---|
| `proxy.site` | rw | Reverse proxy / load balancer site (nginx, Apache, Caddy) | Tested |
| `proxy.haproxy` | rw | HAProxy frontend and backend | Tested |
| `proxy.check` | ro | Upstream health | Tested |
| `proxy.tls` | rw | Enable HTTPS | Smoke |
| `proxy.trouble` | ro | Diagnose 502 / 503 / 504 | Smoke |

## 19 Storage & Filesystem Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `sto.overview` | ro | Disks, usage, inodes, swap | Tested |
| `sto.usage` | ro | Find large directories and files | Smoke |
| `sto.mounts` | ro | fstab and mount validation | Tested |
| `sto.smart` | rw | SMART health | Smoke |
| `sto.io` | ro | Disk I/O | Smoke |
| `sto.audit` | ro | Permission audit | Smoke |
| `sto.swap` | rw | Create swap file | Tested |
| `file.status` | ro | File server status | Smoke |
| `file.install` | rw | Install file server | Tested |
| `file.samba` | rw | Create Samba share | Tested |
| `file.nfs` | rw | Create NFS export | Tested |
| `file.sftp` | rw | Create SFTP-only account | Tested |

## 20 User, Group & Access Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `user.list` | ro | Users, groups, logins | Tested |
| `user.create` | rw | Create user | Tested |
| `user.addkey` | rw | Authorize SSH key | Tested |
| `user.keys` | ro | Authorized key audit | Smoke |
| `user.group` | rw | Group membership and sudo | Smoke |
| `user.shell` | rw | Change shell | Smoke |
| `user.expire` | rw | Account expiry | Smoke |
| `user.lock` | rw | Lock or unlock password | Smoke |
| `user.delete` | rw | Delete user | Tested |

## 21 Service & Process Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `svc.list` | ro | Running services | Tested |
| `svc.status` | ro | Service status and unit | Smoke |
| `svc.ctl` | rw | Start, stop, restart, enable, disable | Smoke |
| `svc.logs` | ro | Service logs | Smoke |
| `svc.failed` | ro | Failed units | Tested |
| `proc.top` | ro | Top processes | Tested |
| `proc.tree` | ro | Process tree | Smoke |
| `proc.inspect` | ro | Inspect a process | Smoke |
| `proc.suspicious` | ro | Process anomalies | Smoke |
| `proc.signal` | rw | Send a signal | Smoke |

## 22 Cron & Scheduled Task Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `cron.list` | ro | List cron jobs, timers, at jobs | Tested |
| `cron.audit` | ro | Review for errors and suspicious jobs | Smoke |
| `cron.backup` | rw | Back up crontabs | Smoke |
| `cron.schedule` | rw | Schedule certificate check, report or cleanup | Tested |
| `cron.backupjob` | rw | Schedule backups | Smoke |

## 23 System Maintenance & Cleanup

| Module | Mode | Function | Status |
|---|---|---|---|
| `maint.estimate` | ro | Reclaimable space | Tested |
| `maint.cache` | rw | Clean package cache | Smoke |
| `maint.orphans` | rw | Remove unneeded packages | Smoke |
| `maint.journal` | rw | Vacuum journal | Smoke |
| `maint.tmp` | rw | Clean old temporary files | Smoke |
| `maint.logrotate` | ro | Log rotation check | Smoke |
| `maint.containers` | rw | Clean up containers | Smoke |
| `maint.reboot` | rw | Reboot (explicit phrase) | Smoke |

## 24 Troubleshooting & Automated Remediation

| Module | Mode | Function | Status |
|---|---|---|---|
| `fix.web` | rw | Website unavailable | Tested |
| `fix.http5xx` | rw | HTTP 502 / 503 / 504 | Tested |
| `fix.tls` | rw | SSL certificate error | Smoke |
| `fix.ssh` | rw | SSH connection failure | Tested |
| `fix.dns` | rw | DNS resolution failure | Tested |
| `fix.smtp` | rw | SMTP delivery failure | Smoke |
| `fix.db` | rw | Database connection failure | Smoke |
| `fix.docker` | rw | Docker connectivity | Tested |
| `fix.firewall` | rw | Port or firewall issue | Smoke |
| `fix.cpu` | rw | High CPU | Tested |
| `fix.memory` | rw | High memory | Tested |
| `fix.disk` | rw | Disk full | Tested |
| `fix.service` | rw | Service crash or failed start | Smoke |
| `fix.loss` | rw | Packet loss | Smoke |
| `fix.route` | rw | Routing and IPv6 | Tested |
| `fix.package` | rw | Package installation failure | Tested |

## 25 Server Role Presets

| Module | Mode | Function | Status |
|---|---|---|---|
| `role.apply` | rw | Apply a server role | Tested |
| `app.deploy` | rw | Deploy an application (Compose) | Tested |
| `app.php` | rw | Create Laravel or Symfony project | Smoke |
| `app.status` | ro | Application status | Tested |

## 26 Package & Repository Management

| Module | Mode | Function | Status |
|---|---|---|---|
| `pkg.search` | ro | Search packages | Tested |
| `pkg.info` | ro | Package information | Smoke |
| `pkg.install` | rw | Install packages | Tested |
| `pkg.remove` | rw | Remove packages | Tested |
| `pkg.upgrade` | rw | Upgrade all | Smoke |
| `pkg.catalog` | ro | Software catalog | Smoke |
| `pkg.catalog-install` | rw | Install from the catalog | Smoke |
| `pkg.repos` | ro | List repositories | Tested |
| `pkg.vendor` | rw | Add vendor repository (pinned key) | Tested |
| `pkg.health` | ro | Repository and signature health | Tested |
| `pkg.verify` | ro | Verify installed files | Smoke |
| `pkg.repair` | rw | Repair packages | Smoke |
| `pkg.clean` | rw | Clean cache | Smoke |

## 27 Configuration Backup & Rollback

| Module | Mode | Function | Status |
|---|---|---|---|
| `rb.list` | ro | Operation history | Tested |
| `rb.show` | ro | Inspect and compare | Smoke |
| `rb.last` | rw | Roll back the last operation | Tested |
| `rb.undo` | rw | Roll back a chosen operation | Smoke |
| `rb.commit` | rw | Keep a pending operation | Smoke |
| `rb.export` | rw | Export an operation | Smoke |
| `rb.prune` | rw | Apply retention | Smoke |

## 28 AllSet Security & Health Score

| Module | Mode | Function | Status |
|---|---|---|---|
| `score.run` | ro | Run assessment and show scores | Smoke |

## 29 Generate Infrastructure Report

| Module | Mode | Function | Status |
|---|---|---|---|
| `report.create` | ro | Create report (text, JSON, HTML) | Tested |

## 30 AllSet Settings & Preferences

| Module | Mode | Function | Status |
|---|---|---|---|
| `set.show` | ro | Show settings | Tested |
| `set.change` | rw | Change a setting | Tested |
| `set.edit` | rw | Open in editor | Smoke |
| `set.dryrun` | ro | Toggle dry-run for this session | Smoke |
| `set.install` | rw | Install as system command | Smoke |

## Totals

273 modules: 118 tested, 155 smoke.
