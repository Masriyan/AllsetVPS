#!/usr/bin/env bash
# EN: Builds FEATURE-MATRIX.md and FEATURE-MATRIX.id.md from the registry.
#     "Tested" means that a test suite calls the module and checks its result.
# ID: Membuat FEATURE-MATRIX.md dan FEATURE-MATRIX.id.md dari registry.
#     "Diuji" berarti ada test suite yang memanggil modul dan memeriksa hasilnya.
set -euo pipefail
cd "$(dirname "$0")/.."
T=" $(cat validation/suite.sh validation/services.sh validation/vm-suite.sh validation/vm.sh | grep -oE '(M|--module|for m in|for x in)( [a-z0-9]+\.[a-z0-9-]+)+' | grep -oE '[a-z0-9]+\.[a-z0-9-]+' | sort -u | tr '\n' ' ') "
gen() { # lang
  local id mode rest cat last="" n=0 k=0 m st
  if [[ $1 == en ]]; then cat <<'X'
# Feature matrix

**English** | [Bahasa Indonesia](FEATURE-MATRIX.id.md)

Generated from the script by `validation/gen-matrix.sh`. Use the module ID with `--module`.

- **Mode:** `ro` reads only, `rw` can change the system. Troubleshooting modules (`fix.*`) are `rw` because they can offer a fix.
- **Tested:** a test suite runs the module and checks the outcome on at least one distribution.
- **Smoke:** the module was started once on Debian 13 without an internal error (changing modules in dry-run). The outcome itself was not checked, often because it needs a public domain, special hardware or missing software.
X
  else cat <<'X'
# Matriks fitur

[English](FEATURE-MATRIX.md) | **Bahasa Indonesia**

Dibuat dari script oleh `validation/gen-matrix.sh`. Pakai ID modul dengan `--module`.

- **Mode:** `ro` hanya membaca, `rw` dapat mengubah sistem. Modul troubleshooting (`fix.*`) bertanda `rw` karena bisa menawarkan perbaikan.
- **Diuji:** test suite menjalankan modul dan memeriksa hasilnya pada minimal satu distribusi.
- **Smoke:** modul dijalankan sekali di Debian 13 tanpa error internal (modul pengubah dalam dry-run). Hasil akhirnya tidak diperiksa, sering kali karena butuh domain publik, hardware khusus, atau software yang belum terpasang.
X
  fi
  while IFS= read -r l; do id=$(awk '{print $1}' <<<"$l"); mode=$(awk '{print $2}' <<<"$l"); rest=${l:26}; cat=$(sed 's/ *$//' <<<"${rest:0:46}"); rest=${rest:47}
    if [[ $cat != "$last" ]]; then last=$cat; m=$((${m:-0} + 1)); printf '\n## %02d %s\n\n| %s | Mode | %s | Status |\n|---|---|---|---|\n' "$m" "$cat" "$([[ $1 == en ]] && echo Module || echo Modul)" "$([[ $1 == en ]] && echo Function || echo Fungsi)"; fi
    n=$((n + 1)); if [[ $T == *" $id "* ]]; then k=$((k + 1)); st=$([[ $1 == en ]] && echo Tested || echo Diuji); else st=Smoke; fi; printf '| `%s` | %s | %s | %s |\n' "$id" "$mode" "$rest" "$st"; done < <(bash allset-vps.sh --list-modules | tail -n +2)
  if [[ $1 == en ]]; then printf '\n## Totals\n\n%s modules: %s tested, %s smoke.\n' $n $k $((n - k)); else printf '\n## Total\n\n%s modul: %s diuji, %s smoke.\n' $n $k $((n - k)); fi
}
gen en >FEATURE-MATRIX.md; gen id >FEATURE-MATRIX.id.md; tail -n 1 FEATURE-MATRIX.md
