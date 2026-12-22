# Keamanan

[English](SECURITY.md) | **Bahasa Indonesia**

## Melaporkan kerentanan

Pakai pelaporan privat GitHub: halaman repository, **Security**, **Report a vulnerability**. Jika tombol itu tidak ada, buka issue yang hanya meminta kontak privat, tanpa detail teknis. Sertakan versi, distribusi, langkah reproduksi, dan dampaknya. Hanya versi terbaru yang mendapat perbaikan.

## Aturan desain

- Input divalidasi sebelum dipakai. Tidak ada `eval`, dan file pengaturan di-parsing, bukan di-source.
- Konfigurasi ditulis secara atomik, diperiksa dengan validator service itu sendiri, dan dipulihkan bila pemeriksaan atau restart gagal.
- SSH di-reload, bukan di-restart. Perubahan SSH dan firewall memiliki timer rollback (default 180 detik).
- Rule firewall yang sudah ada tidak pernah di-flush. Pada nftables, AllSet memakai table sendiri `inet allset`.
- Database yang baru dipasang diikat ke localhost. Akses remote butuh firewall aktif dan frasa `EXPOSE <engine>`.
- SELinux dan AppArmor tidak pernah dimatikan. AllSet dapat menyalakan satu boolean SELinux untuk reverse proxy (`httpd_can_network_connect`).
- Repository vendor ditambahkan dengan fingerprint key yang di-pin. Ketidakcocokan menghentikan instalasi; verifikasi signature tidak pernah dimatikan.
- Password dibuat dari sumber acak kernel dan disimpan di `/var/lib/allset-vps/secrets` (mode 600). Password tidak masuk log.
- Aksi berbahaya butuh frasa yang tepat, termasuk di dalam script. `--yes` saja tidak cukup.

## Yang perlu Anda ketahui

- Script berjalan sebagai root. Baca sebelum dipakai dan unduh hanya dari repository ini.
- `/var/backups/allset-vps` berisi salinan `/etc`, termasuk rahasia. Lindungi salinan yang Anda pindahkan ke tempat lain.
- File rollback adalah shell script yang dijalankan sebagai root. Direktorinya hanya bisa ditulis root; pertahankan demikian.
- Penyamaran rahasia berbasis pola. Periksa laporan sebelum membagikannya.
- Anggota grup `docker` pada praktiknya memiliki hak root. Port yang dipublikasikan Docker bisa melewati rule firewall host.
- Export NFS tidak dienkripsi. Pakai hanya di dalam VPN atau jaringan tepercaya.
- Audit tanpa temuan tidak membuktikan server bersih. Bila ada dugaan kompromi, isolasi server dan mulai incident response.
- Key yang di-pin bisa dirotasi vendor. AllSet akan menolak repository itu sampai fingerprint diperbarui di sini.

Modul audit hanya memeriksa mesin lokal. Jalankan tes koneksi hanya ke sistem yang boleh Anda uji.
