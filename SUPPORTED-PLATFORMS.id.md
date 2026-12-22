# Platform yang didukung

[English](SUPPORTED-PLATFORMS.md) | **Bahasa Indonesia**

Diuji Desember 2026 dengan versi 1.0.0 pada x86_64. Script menampilkan tingkat ini di dashboard.

## Arti pengujian

- **Dasar:** image asli vendor: deteksi, laporan, JSON, semua menu, paket, rollback, user.
- **Service:** container dengan init system: nginx, HTTPS, reverse proxy, MariaDB dan restore, backup, jadwal, firewall, SSH dan timer rollback.
- **VM:** mesin KVM dengan kernel sendiri: sysctl, swap, auditd, WireGuard, NFS, Docker, WordPress, login SSH dari luar, reboot.

## FULL SUPPORT

| Distribusi | Dasar | Service | VM |
|---|---|---|---|
| Debian 13 | ya | ya | KVM |
| Debian 12 | ya | ya | - |
| Ubuntu 26.04 | ya | ya | - |
| Ubuntu 24.04 | ya | ya | KVM |
| Ubuntu 22.04 | ya | ya | - |
| Rocky Linux 10 | ya | ya | - |
| Rocky Linux 9 | ya | ya | KVM |
| Rocky Linux 8 | ya | ya | - |
| AlmaLinux 10 / 9 / 8 | ya | ya | - |

Tambahan mail, PHP, PostgreSQL, Redis, dan hardening diuji di Debian 13, Ubuntu 24.04, dan Rocky 9. Uji kernel pada baris tanpa KVM belum dilakukan.

## PARTIAL SUPPORT

| Distribusi | Dasar | Service | Catatan |
|---|---|---|---|
| Fedora 43 | ya | ya | Modul service lebih sedikit diuji |
| Oracle Linux 9 | ya | ya | Modul service lebih sedikit diuji |
| Amazon Linux 2023 | ya | ya | Modul service lebih sedikit diuji |
| openSUSE Leap 16.0 | ya | ya | Modul service lebih sedikit diuji |
| openSUSE Tumbleweed, Arch Linux | ya | ya | Rolling release, image Desember 2026 |
| Alpine 3.22 dan 3.25 | ya | ya | OpenRC; modul khusus systemd tidak tersedia |
| Ubuntu 20.04 | ya | ya | Lewat masa dukungan standar |
| Debian 11 | ya | tidak | Lewat masa dukungan; image tes service gagal dibuat |
| Void Linux | ya | tidak | Kontrol service runit belum diuji |
| RHEL, CentOS Stream | tidak | tidak | Tidak diuji langsung; Rocky dan AlmaLinux diuji |

Selalu PARTIAL: arsitektur selain x86_64, container, WSL, dan Proxmox VE (perubahan network, firewall, dan virtualisasi diblokir).

## READ-ONLY SUPPORT

NixOS, Talos, Bottlerocket, Flatcar, Fedora CoreOS, Silverblue dan sistem OSTree lain, openSUSE MicroOS, SLE Micro, Ubuntu Core. Script menolak mengubahnya dan menyebut alat yang tepat. Deteksinya diuji dengan file `os-release` tiruan, bukan sistem asli.

## EXPERIMENTAL

Distribusi dan rilis lain, misalnya Linux Mint, Kali, Gentoo, dan openSUSE Leap 15. Script memilih keluarga lewat `ID_LIKE` dan package manager. Lihat dulu dengan `--dry-run`.

## UNSUPPORTED

Sistem dengan Bash di bawah 4.4 (Amazon Linux 2, CentOS 7), serta sistem non-Linux. Script berhenti dengan pesan.

## Belum diuji

- Arsitektur ARM dan lainnya; server fisik; SMART; zram.
- Penerbitan sertifikat Let's Encrypt (butuh domain publik) dan pengiriman email ke server luar.
- Provider cloud sungguhan; Proxmox VE; cluster Kubernetes; WSL.
- MongoDB, Incus, Mailcow, OpenVPN, strongSwan, ZeroTier, dan sebagian besar entri katalog lain: nama paket disiapkan, instalasinya tidak diuji satu per satu.
- Aplikasi selain Uptime Kuma dan WordPress: hanya susunan file Compose-nya yang diperiksa.
- Status tiap modul ada di [FEATURE-MATRIX.id.md](FEATURE-MATRIX.id.md).
