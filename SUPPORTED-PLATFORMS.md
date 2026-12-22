# Supported platforms

**English** | [Bahasa Indonesia](SUPPORTED-PLATFORMS.id.md)

Tested in December 2026 with version 1.0.0 on x86_64. The script shows this level on its dashboard.

## What the tests mean

- **Core:** untouched vendor image: detection, reports, JSON, every menu, packages, rollback, users.
- **Service:** container with a running init system: nginx, HTTPS, reverse proxy, MariaDB with restore, backup, schedule, firewall, SSH and its rollback timer.
- **VM:** KVM machine with its own kernel: sysctl, swap, auditd, WireGuard, NFS, Docker, WordPress, SSH logins from outside, reboot.

## FULL SUPPORT

| Distribution | Core | Service | VM |
|---|---|---|---|
| Debian 13 | yes | yes | KVM |
| Debian 12 | yes | yes | - |
| Ubuntu 26.04 | yes | yes | - |
| Ubuntu 24.04 | yes | yes | KVM |
| Ubuntu 22.04 | yes | yes | - |
| Rocky Linux 10 | yes | yes | - |
| Rocky Linux 9 | yes | yes | KVM |
| Rocky Linux 8 | yes | yes | - |
| AlmaLinux 10 / 9 / 8 | yes | yes | - |

Mail, PHP, PostgreSQL, Redis and hardening were additionally tested on Debian 13, Ubuntu 24.04 and Rocky 9. Rows without KVM have no kernel-level tests.

## PARTIAL SUPPORT

| Distribution | Core | Service | Note |
|---|---|---|---|
| Fedora 43 | yes | yes | Service modules tested less |
| Oracle Linux 9 | yes | yes | Service modules tested less |
| Amazon Linux 2023 | yes | yes | Service modules tested less |
| openSUSE Leap 16.0 | yes | yes | Service modules tested less |
| openSUSE Tumbleweed, Arch Linux | yes | yes | Rolling release, image of December 2026 |
| Alpine 3.22 and 3.25 | yes | yes | OpenRC; systemd-only modules are unavailable |
| Ubuntu 20.04 | yes | yes | Past standard support |
| Debian 11 | yes | no | Past support; service tests could not be built |
| Void Linux | yes | no | runit service control untested |
| RHEL, CentOS Stream | no | no | Not tested directly; Rocky and AlmaLinux were |

Always PARTIAL: architectures other than x86_64, containers, WSL, and Proxmox VE (network, firewall and virtualization changes are blocked).

## READ-ONLY SUPPORT

NixOS, Talos, Bottlerocket, Flatcar, Fedora CoreOS, Silverblue and other OSTree systems, openSUSE MicroOS, SLE Micro, Ubuntu Core. The script refuses changes and names the right tool. Detection was tested with sample `os-release` files, not on real systems.

## EXPERIMENTAL

Other distributions and releases, for example Linux Mint, Kali, Gentoo and openSUSE Leap 15. The script picks a family from `ID_LIKE` and the package manager. Preview with `--dry-run` first.

## UNSUPPORTED

Systems with Bash older than 4.4 (Amazon Linux 2, CentOS 7) and non-Linux systems. The script stops with a message.

## Not tested

- ARM and other architectures; physical servers; SMART; zram.
- Issuing Let's Encrypt certificates (needs a public domain) and delivering mail to outside servers.
- Real cloud providers; Proxmox VE; Kubernetes clusters; WSL.
- MongoDB, Incus, Mailcow, OpenVPN, strongSwan, ZeroTier and most other catalog entries: package names are prepared, the installations were not tested one by one.
- Applications other than Uptime Kuma and WordPress: only their Compose file structure was checked.
- The status of each module is in [FEATURE-MATRIX.md](FEATURE-MATRIX.md).
