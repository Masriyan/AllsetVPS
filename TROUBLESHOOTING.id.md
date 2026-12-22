# Troubleshooting

[English](TROUBLESHOOTING.md) | **Bahasa Indonesia**

## Script itu sendiri

| Pesan atau masalah | Solusi |
|---|---|
| `requires bash` | Jalankan dengan `bash`, bukan `sh`. Alpine: `apk add bash` |
| `requires bash 4.4 or newer` | Sistem terlalu lama (misalnya Amazon Linux 2). Pakai rilis yang lebih baru |
| `'awk' is required` | Pasang `gawk` dengan package manager Anda |
| `This action needs root` | Pakai `sudo bash allset-vps.sh` |
| `Missing required argument: --set x=...` | Tambahkan opsi itu; pesannya memuat nilai yang diizinkan |
| Kode keluar 4 | Aksi ditolak, atau butuh `--yes` atau `--confirm 'FRASA'` |
| `No terminal` | Menu butuh terminal. Di dalam script pakai `--module` atau mode laporan |
| `The pacman database was never synchronized` | Arch: jalankan modul `prep.upgrade` dulu |
| Fingerprint key tidak cocok | Jangan dilewati. Vendor mungkin merotasi key: bandingkan dengan situs vendor dan buka issue |

Detailnya ada di `/var/log/allset-vps/allset.log`. Tambahkan `--verbose` untuk melihat perintah yang dijalankan.

## Membatalkan perubahan

```bash
sudo bash allset-vps.sh --non-interactive --module rb.list
sudo bash allset-vps.sh --rollback ID_OPERASI
# tanpa script utama, misalnya dari console provider:
sudo bash /var/backups/allset-vps/ops/ID_OPERASI/rollback.sh
```

Langkah yang gagal memulihkan filenya secara otomatis. Status `rollback-errors` berarti sedikitnya satu langkah undo gagal: baca `rollback.sh` dan `manifest.tsv` di direktori itu.

## Terkunci dari SSH

1. Tunggu timer rollback (default 180 detik). Perubahan SSH dan firewall yang tidak dikonfirmasi kembali sendiri.
2. Jika tidak, buka console provider dan jalankan script rollback di atas.
3. Setelah itu jalankan modul `fix.ssh`.

## Masalah server

Menu 24 mengumpulkan bukti, memberi peringkat penyebab, dan menawarkan perbaikan hanya bila aman. Anda selalu mengonfirmasi dulu.

| Masalah | Modul |
|---|---|
| Website mati, 502/503/504, sertifikat | `fix.web`, `fix.http5xx`, `fix.tls` |
| SSH, DNS, routing, packet loss | `fix.ssh`, `fix.dns`, `fix.route`, `fix.loss` |
| Port tidak bisa dijangkau | `fix.firewall`, dan periksa firewall provider |
| Email tidak sampai | `fix.smtp`, `mail.dns` |
| Database, Docker, service crash | `fix.db`, `fix.docker`, `fix.service` |
| CPU, memori, disk, paket | `fix.cpu`, `fix.memory`, `fix.disk`, `fix.package` |

## Pertanyaan umum

**Port sudah dibuka di firewall tetapi tidak bisa dijangkau.** Firewall provider terpisah. Uji dari luar dengan `nc -vz IP PORT`.

**Permintaan sertifikat HTTPS gagal.** Domain harus mengarah ke server ini dan port 80 harus bisa dijangkau dari internet. Uji dulu dengan metode `letsencrypt-staging`.

**Trafik klien WireGuard tidak sampai ke internet.** `ufw` memblokir forwarding secara default: `ufw route allow in on wg0 out on eth0` (sesuaikan nama interface).

**Backup gagal dengan "Not enough space".** Ubah `backup_dir` di menu 30, atau kurangi `backup_retention`.
