# Kontribusi

[English](CONTRIBUTING.md) | **Bahasa Indonesia**

## Aturan

- Semuanya tetap dalam satu file: `allset-vps.sh`. Minimum Bash 4.4.
- Komentar dwibahasa: baris `# EN:` dan baris `# ID:`. Dokumen butuh `X.md` dan `X.id.md`.
- Tanpa placeholder. Modul melakukan apa yang tertulis di judulnya, atau modul itu tidak ada.
- Tanpa `eval`, tanpa `curl | bash`, tanpa rahasia, tanpa mematikan verifikasi signature.

## Menambah modul

1. Tulis fungsi `act_<area>_<nama>`. Urutan: discover, assess, plan, backup, execute, verify, report.
2. Bertanya lewat `ask`, `choose`, `confirm_action`, atau `confirm_danger`. Fungsi ini juga menyediakan `--set`, `--yes`, dan `--confirm`.
3. Ubah file hanya di dalam transaksi: `txn_begin`, lalu `put_file` atau `backup_file`, `txn_undo` untuk langkah lain, lalu `txn_commit`. Pakai `run` untuk perintah agar dry-run berfungsi.
4. Validasi sebelum restart. Untuk perubahan yang bisa memutus akses remote, pakai `txn_arm` dan `txn_keep`.
5. Daftarkan di `register_actions`: `act <id> ro|rw <fungsi> "<judul>"`.
6. Tambahkan test, lalu buat ulang matriks dengan `bash validation/gen-matrix.sh`.

## Pengujian

```bash
shellcheck -S warning allset-vps.sh
bash validation/unit.sh                                   # tanpa root, tanpa perubahan
validation/matrix.sh -j 4 all debian-13                   # container
validation/services-run.sh debian-13 mail dns php         # service nyata, setelah matrix.sh membuat image
validation/vm.sh debian-13 debian-13-generic-amd64.qcow2  # butuh /dev/kvm
```

Suite mengubah mesin tempatnya berjalan. Runner hanya menjalankannya di container dan VM sekali pakai. `vm.sh` butuh image lokal `localhost/allset-qemu` berisi QEMU, xorriso, dan SSH client:

```bash
printf 'FROM docker.io/library/alpine\nRUN apk add qemu-system-x86_64 qemu-img openssh-client xorriso bash\n' | podman build -t localhost/allset-qemu -
```

Sebuah distribusi baru boleh disebut fully supported bila test lolos di sana. Catat hasilnya di [SUPPORTED-PLATFORMS.id.md](SUPPORTED-PLATFORMS.id.md).

## Laporan bug

Sertakan output `--version`, distribusi, perintah, dan baris log terkait. Periksa dulu apakah ada data pribadi. Laporkan kerentanan sesuai [SECURITY.id.md](SECURITY.id.md).
