<p align="center">
  <img src="Images/banner.png" alt="AllSet - VPS" width="100%">
</p>

<p align="center">
  <a href="CHANGELOG.id.md"><img alt="Versi 1.0.0" src="https://img.shields.io/badge/versi-1.0.0-E01E26?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="#kebutuhan"><img alt="Bash 4.4+" src="https://img.shields.io/badge/bash-4.4%2B-E01E26?style=for-the-badge&labelColor=0D0F12&logo=gnubash&logoColor=white"></a>
  <a href="LICENSE"><img alt="Lisensi MIT" src="https://img.shields.io/badge/lisensi-MIT-E01E26?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="CONTRIBUTING.id.md"><img alt="ShellCheck" src="https://img.shields.io/badge/shellcheck-0%20warnings-E01E26?style=for-the-badge&labelColor=0D0F12"></a>
</p>
<p align="center">
  <a href="FEATURE-MATRIX.id.md"><img alt="Modul 273" src="https://img.shields.io/badge/modul-273-2B2F36?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="SUPPORTED-PLATFORMS.id.md"><img alt="Distribusi teruji" src="https://img.shields.io/badge/diuji%20di-20%2B%20rilis%20distro-2B2F36?style=for-the-badge&labelColor=0D0F12&logo=linux&logoColor=white"></a>
  <a href="README.md"><img alt="Dokumen EN | ID" src="https://img.shields.io/badge/dokumen-EN%20%7C%20ID-2B2F36?style=for-the-badge&labelColor=0D0F12"></a>
  <a href="https://github.com/Masriyan"><img alt="Pembuat sudo3rs" src="https://img.shields.io/badge/coded%20by-sudo3rs-2B2F36?style=for-the-badge&labelColor=0D0F12"></a>
</p>

# AllSet - VPS

[English](README.md) | **Bahasa Indonesia**

**One Script. Everything Set.** Toolkit Bash mandiri untuk menyiapkan, mendiagnosis, mengamankan, dan merawat server Linux.

Coded by **sudo3rs** · lisensi MIT · versi 1.0.0

- Satu file, tanpa framework, tanpa telemetri. 30 menu, 273 modul.
- Setiap perubahan menampilkan rencana, mem-backup file yang disentuh, dan bisa di-rollback.
- Perubahan SSH dan firewall kembali sendiri kecuali Anda mengonfirmasinya dari sesi baru.
- Setiap pemeriksaan menampilkan buktinya. Yang tidak bisa diperiksa dilaporkan `UNKNOWN`, bukan lolos.

## Kebutuhan

- Linux dengan Bash 4.4 atau lebih baru, `awk`, `sed`, dan `grep`. Alpine: `apk add bash`.
- Root untuk melakukan perubahan. Tanpa root, sebagian besar modul read-only tetap bisa dipakai.
- Distribusi yang sudah diuji ada di [SUPPORTED-PLATFORMS.id.md](SUPPORTED-PLATFORMS.id.md).

## Instalasi

Unduh filenya, baca, lalu jalankan. Jangan mengalirkannya langsung dari jaringan ke shell.

```bash
curl -fsSLO https://raw.githubusercontent.com/Masriyan/AllsetVPS/main/allset-vps.sh
less allset-vps.sh
sudo bash allset-vps.sh
```

Untuk memasangnya sebagai perintah, pakai menu 30, "Install as system command". Script disalin ke `/usr/local/sbin/allset-vps`.

**Langkah pertama di VPS baru**

1. Biarkan sesi SSH saat ini terbuka dan pastikan console provider berfungsi.
2. Jalankan `sudo bash allset-vps.sh --health-check`.
3. Menu 02: persiapan dasar. Menu 20: buat user admin, tambahkan public key, dan beri password untuk sudo.
4. Login sebagai user itu di terminal kedua, lalu perkuat SSH lewat menu 10.
5. Menu 09: aktifkan firewall. Menu 15: jadwalkan backup dan salin ke mesin lain.

## Pemakaian

Tanpa opsi, menu interaktif terbuka. Masukkan angka; `0` untuk kembali.

```bash
# Laporan read-only
sudo bash allset-vps.sh --diagnose
sudo bash allset-vps.sh --audit --format json --output audit.json
sudo bash allset-vps.sh --health-check --format html --output health.html

# Semua ID modul
bash allset-vps.sh --list-modules

# Lihat rencana perubahan, lalu terapkan
sudo bash allset-vps.sh --dry-run --non-interactive --yes --module web.install --set software=nginx
sudo bash allset-vps.sh --non-interactive --yes --module web.install --set software=nginx

# Aksi berbahaya butuh frasa yang tepat
sudo bash allset-vps.sh --non-interactive --yes --module pkg.remove --set packages=tree --confirm 'REMOVE tree'

# Batalkan operasi yang tercatat
sudo bash allset-vps.sh --rollback 20261222-165958-0
```

| Opsi | Arti |
|---|---|
| `--diagnose`, `--audit`, `--health-check` | Laporan read-only, tidak pernah bertanya |
| `--module ID` | Jalankan satu modul |
| `--set KEY=VALUE` | Jawaban untuk prompt, bisa diulang. Jawaban yang kurang disebut di pesan error |
| `--non-interactive` | Tidak pernah bertanya |
| `--yes` | Setujui konfirmasi biasa pada mode non-interaktif |
| `--confirm 'FRASA'` | Izinkan satu aksi berbahaya pada mode non-interaktif |
| `--dry-run` | Tampilkan perubahan tanpa menerapkannya |
| `--rollback ID`, `--commit ID` | Batalkan operasi, atau pertahankan operasi yang timernya berjalan |
| `--format text\|json\|html`, `--output FILE` | Format dan tujuan laporan |
| `--log-file FILE`, `--verbose`, `--no-color` | Pengaturan output |

Kode keluar: `0` sukses, `1` gagal atau ada temuan critical, `2` salah pemakaian, `3` masalah lingkungan, `4` ditolak atau tidak diizinkan, `130` dibatalkan.

Untuk modul relay Postfix, berikan password lewat environment variable `ALLSET_RELAY_PASSWORD`, bukan di command line.

## Modul

| Menu | Isi |
|---|---|
| 01-02 | Discovery, persiapan dasar |
| 03-05 | Web server, database, runtime pemrograman |
| 06-08 | Container, pemeriksaan Kubernetes, mail, DNS, VPN |
| 09-10 | Firewall, hardening |
| 11-14 | Konektivitas, misconfiguration, audit keamanan, monitoring |
| 15-18 | Backup, performa, sertifikat, reverse proxy |
| 19-23 | Storage, file server, user, service, cron, maintenance |
| 24-26 | Troubleshooting, role server, aplikasi, paket |
| 27-30 | Rollback, skor, laporan, pengaturan |

Daftar lengkap beserta status pengujian ada di [FEATURE-MATRIX.id.md](FEATURE-MATRIX.id.md).

### Diagnostik konektivitas (menu 11)

Pengujian berjalan per lapisan: interface, gateway, routing, DNS, TCP, TLS, HTTP. Jenis error dibedakan: refused, timeout, no route, gagal DNS, masalah sertifikat. Endpoint bisa diatur di menu 30. Tes ini menghubungi endpoint publik seperti `1.1.1.1` dan `example.com`, serta menanyakan IP Anda ke layanan publik; isi `public_ip_lookup=no` untuk menghentikan yang terakhir.

### Deteksi misconfiguration (menu 12)

Setiap temuan memiliki ID, status, severity, bukti, dan rekomendasi. Terima penyimpangan yang memang disengaja dengan `mis.except`; temuan itu lalu ditandai skipped. Daftarnya disimpan di `/etc/allset-vps/exceptions`.

### Profil hardening (menu 10)

| Profil | Menambahkan | Kemungkinan dampak |
|---|---|---|
| basic | Batas SSH, nilai sysctl aman | Tidak ada yang diketahui |
| standard | SSH hanya dengan key bila ada key admin, firewall default-deny, fail2ban | Port publik yang tidak didaftarkan tertutup |
| advanced | Tanpa root SSH, tanpa agent forwarding, batas BPF, audit rules, kebijakan password | Sebagian debugger dan agent butuh pengecualian |
| strict | Tanpa TCP forwarding SSH, kexec mati | SSH tunnel dan remote IDE tidak berfungsi |

Login password hanya dimatikan bila ada akun admin yang memiliki authorized key.

### Backup dan rollback

- File yang diubah disimpan di `/var/backups/allset-vps/ops/<ID>/` bersama `rollback.sh` yang bisa jalan tanpa script utama: `bash /var/backups/allset-vps/ops/<ID>/rollback.sh`.
- Rollback memulihkan file konfigurasi dan menjalankan langkah undo yang tercatat. Rollback **tidak** menghapus paket, membatalkan upgrade, atau mengembalikan data yang sudah dihapus.
- Backup data (menu 15) diverifikasi dengan checksum dan pembacaan penuh. Restore selalu ke direktori baru.

### Skor

`100 - penalti` per domain: critical 40, high 20, medium 8, low 3. Satu ID temuan dihitung paling banyak dua kali. Pemeriksaan unknown menurunkan coverage, bukan skor. Skor tinggi bukan bukti server aman.

## Contoh sesi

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

## File

| Path | Isi |
|---|---|
| `/etc/allset-vps/allset.conf` | Pengaturan, di-parsing dan tidak pernah dieksekusi |
| `/var/log/allset-vps/allset.log` | Log dengan rahasia disamarkan |
| `/var/backups/allset-vps/` | Operasi, backup file dan database |
| `/var/lib/allset-vps/` | Laporan dan kredensial yang dibuat (`secrets/`, hanya root) |

## Keterbatasan

- Firewall provider dan security group tidak terlihat dari dalam server.
- Tes UDP tidak bisa membuktikan port tertutup atau terbuka kecuali service menjawab.
- Mail server yang berjalan tidak menjamin email sampai. Reputasi IP, PTR, dan isi dinilai oleh penerima.
- Backup lewat rsync tidak dienkripsi. Pakai Restic untuk storage yang tidak Anda percaya.
- Aplikasi Compose hanya terikat ke `127.0.0.1`; Anda mempublikasikannya lewat menu 18. Volume-nya tidak termasuk backup menu 15.
- Kubernetes: hanya pemeriksaan dan persiapan node. Tidak ada cluster yang dibuat.
- Antarmuka berbahasa Inggris. Komentar kode dan dokumen tersedia dalam bahasa Inggris dan Indonesia.
- Hal yang belum diuji tercantum di [SUPPORTED-PLATFORMS.id.md](SUPPORTED-PLATFORMS.id.md).

## Dokumen

[Platform](SUPPORTED-PLATFORMS.id.md) · [Matriks fitur](FEATURE-MATRIX.id.md) · [Troubleshooting](TROUBLESHOOTING.id.md) · [Keamanan](SECURITY.id.md) · [Kontribusi](CONTRIBUTING.id.md) · [Changelog](CHANGELOG.id.md) · [Lisensi](LICENSE)

---

<p align="center">
  <img src="Images/icon-small.png" alt="Ikon AllSet - VPS" width="140"><br>
  <b>AllSet - VPS</b> · Coded by <b>sudo3rs</b>
</p>
