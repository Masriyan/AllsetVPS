#!/usr/bin/env bash
# AllSet - VPS unit tests (coded by sudo3rs)
# EN: Loads the functions without running main. Needs no root, changes nothing.
# ID: Memuat fungsi tanpa menjalankan main. Tidak perlu root, tidak mengubah apa pun.
D=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed '$d' "$D/allset-vps.sh" >"$T/lib.sh"; tail -n 1 "$D/allset-vps.sh" | grep -qx 'main "\$@"' || { echo "last line is not main"; exit 1; }
export XDG_CONFIG_HOME=$T XDG_STATE_HOME=$T HOME=$T
# shellcheck disable=SC1091
source "$T/lib.sh"; trap - ERR; trap 'rm -rf "$T"' EXIT; set +eEu +o pipefail
P=0 F=0; y() { if "$@" >/dev/null 2>&1; then P=$((P + 1)); else F=$((F + 1)); echo "FAIL should accept: $*"; fi; }; n() { if "$@" >/dev/null 2>&1; then F=$((F + 1)); echo "FAIL should reject: $*"; else P=$((P + 1)); fi; }
eq() { if [[ $1 == "$2" ]]; then P=$((P + 1)); else F=$((F + 1)); echo "FAIL $3: got '$1' want '$2'"; fi; }
y v_url https://example.com; y v_url 'http://[::1]:80/a?b=c&d'; n v_url 'javascript:1'; n v_url 'http://a b'
y v_domain example.com; y v_domain xn--bcher-kva.example; n v_domain localhost; n v_domain 'a.com;id'; n v_domain -a.com; n v_domain $'a.com\nb'
y v_ipv4 1.2.3.4; n v_ipv4 256.1.1.1; n v_ipv4 1.2.3; y v_ipv6 ::1; y v_ipv6 2001:db8::1; n v_ipv6 12345::; y v_cidr 10.0.0.0/8; n v_cidr 10.0.0.0/33; y v_cidr 2001:db8::/32
y v_port 1; y v_port 65535; n v_port 0; n v_port 65536; n v_port 22x; y v_port 0080
y v_user alice; n v_user Alice; n v_user '-rf'; n v_user 'a b'; y v_path /etc/x; n v_path ../x; n v_path '/a/../b'; n v_path '/a b'; n v_path '/a;id'
n v_dirsafe /; n v_dirsafe /etc; n v_dirsafe /usr/bin; y v_dirsafe /var/www/site; y v_email a.b+c@example.com; n v_email 'a@b'; y v_size 512M; n v_size 5T
y v_time 03:30; n v_time 24:00; y v_hostport 1.2.3.4:80; y v_hostport app.local:3000; n v_hostport 1.2.3.4; y v_backends '127.0.0.1:1 127.0.0.1:2'; n v_backends '127.0.0.1:1;x'
y v_pkgs 'curl wget'; n v_pkgs 'curl;id'; n v_pkgs '--force'; y v_ident shop_1; n v_ident "a'b"
y v_sshkey 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGlTqEYvbQ2VVMnlxkPYbpHXQzqGmZDTGMJ8Bfrr0Wsx a@b'; n v_sshkey 'command="x" ssh-rsa AAAA'
for k in $CFG_KEYS; do y cfg_valid "$k" "${CFG[$k]}"; done
eq "$(redact <<<'password=hunter2 x')" "$(redact <<<'password=hunter3 x')" "redact hides passwords"; [[ $(redact <<<'token: abcdef123456') != *abcdef* ]]; eq $? 0 "redact token"
[[ $(printf -- '-----BEGIN PRIVATE KEY-----\nMIIsecret\n-----END PRIVATE KEY-----\nafter\n' | redact) != *MIIsecret* ]]; eq $? 0 "redact private key"
register_actions; eq "${#MENU_ORDER[@]}" 30 "30 menus"; for i in "${A_ORDER[@]}"; do y declare -F "${A_FN[$i]}"; done
eq "$(printf '%s\n' "${A_ORDER[@]}" | sort | uniq -d | wc -l)" 0 "unique module ids"; for m in "${MENU_ORDER[@]}"; do c=0; for i in "${A_ORDER[@]}"; do [[ ${A_PARENT[$i]} == "$m" ]] && c=1; done; eq $c 1 "menu $m has actions"; done
for r in $(cut -d'|' -f1 <<<"$ROLES"); do for s in $(awk -F'|' -v r="$r" '$1==r{print $3}' <<<"$ROLES"); do cat_get "$s" || v_name "$s" || { F=$((F + 1)); echo "FAIL role $r: unknown software $s"; }; done; done
IS_ROOT=0; for a in $(cut -d'|' -f1 <<<"$APPS"); do app_get "$a"; app_render "$a" x.example.com >"$T/$a.yaml"; if python3 -c 'import yaml' 2>/dev/null; then y python3 -c 'import sys,yaml; d=yaml.safe_load(open(sys.argv[1])); assert d["services"]["app"]["ports"][0].startswith("127.0.0.1:")' "$T/$a.yaml"; fi; done
eq "$(json_str $'a"b\\c\n\t' 2>/dev/null | python3 -c 'import sys,json; print(repr(json.loads(sys.stdin.read())))' 2>/dev/null)" "'a\"b\\\\c\\n\\t'" "json escaping"
# EN: Operating system fixtures. / ID: Fixture sistem operasi.
fx() { printf '%s\n' "$1" >"$T/osr"; ALLSET_OS_RELEASE=$T/osr; export ALLSET_OS_RELEASE; detect_os >/dev/null 2>&1; detect_immutable; }
for o in nixos talos bottlerocket flatcar ubuntu-core opensuse-microos; do fx "ID=$o"; eq $IMMUTABLE 1 "$o is read-only"; done
fx $'ID=fedora\nVERSION_ID=43\nVARIANT_ID=silverblue'; eq $IMMUTABLE 1 "silverblue is read-only"
for o in debian:debian ubuntu:debian linuxmint:debian rocky:rhel rhel:rhel ol:rhel fedora:fedora arch:arch alpine:alpine void:void; do fx "ID=${o%:*}"; eq "$FAMILY" "${o#*:}" "family of $o"; done
fx $'ID=somethingnew\nID_LIKE="ubuntu debian"'; eq "$FAMILY" debian "ID_LIKE fallback"; unset ALLSET_OS_RELEASE
# EN: Regression: files written through a pipe need separate backup slots.
# ID: Regresi: file yang ditulis lewat pipe butuh slot backup terpisah.
CFG[backup_dir]=$T/bk; READ_ONLY=0 DRY_RUN=0; echo A >"$T/f1"; echo B >"$T/f2"; txn_begin unit >/dev/null; echo A2 | put_file "$T/f1" >/dev/null; echo B2 | put_file "$T/f2" >/dev/null; echo N | put_file "$T/f3" >/dev/null; y txn_dirty; txn_abort >/dev/null 2>&1
eq "$(cat "$T/f1")$(cat "$T/f2")" AB "abort restores each file"; n test -e "$T/f3"
echo S >"$T/f4"; txn_begin late >/dev/null; backup_file "$T/f1"; txn_seal; echo S2 | put_file "$T/f4" >/dev/null; txn_undo touch "$T/undone"; txn_abort >/dev/null 2>&1; eq "$(cat "$T/f4")" S "file recorded after sealing is restored"; y test -e "$T/undone"
SSHD_T=$(printf 'MaxAuthTries 4\npasswordauthentication no\n' | awk '{k=$1; sub(/^[^ ]+/, tolower(k)); print}'); eq "$(sshd_val maxauthtries)" 4 "sshd keyword case"
echo "UNIT pass=$P fail=$F"; ((F == 0))
