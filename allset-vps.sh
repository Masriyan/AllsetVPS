#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2174,SC1010,SC2178,SC2128,SC2179,SC2207,SC2046,SC2155,SC2088,SC2043,SC2209,SC2100
# EN: Reviewed: indirect globals; "mkdir -p -m" on the leaf only is intended;
#     "ping -M do"; same local name used as array elsewhere; intended splitting.
# ID: Sudah ditinjau: global tidak langsung; "mkdir -p -m" hanya untuk folder
#     terakhir memang disengaja; "ping -M do"; nama lokal sama dipakai sebagai
#     array di tempat lain; word splitting yang disengaja.
#
#     _    _ _ ____       _       __     ______  ____
#    / \  | | / ___|  ___| |_     \ \   / /  _ \/ ___|
#   / _ \ | | \___ \ / _ \ __|_____\ \ / /| |_) \___ \
#  / ___ \| | |___) |  __/ ||_____| \ V / |  __/ ___) |
# /_/   \_\_|_|____/ \___|\__|       \_/  |_|   |____/
#
#  AllSet - VPS : One Script. Everything Set.
#  Coded by sudo3rs  -  https://github.com/Masriyan/AllsetVPS
#  License: MIT
#
# EN: Universal Linux server provisioning, diagnostics, hardening and
#     management toolkit in a single standalone Bash file.
# ID: Toolkit universal untuk provisioning, diagnostik, hardening, dan
#     manajemen server Linux dalam satu file Bash mandiri.
#
# EN: Comment convention: every section is documented in English (EN) and
#     Indonesian (ID).
# ID: Konvensi komentar: setiap bagian didokumentasikan dalam bahasa Inggris
#     (EN) dan Indonesia (ID).

# EN: Refuse to run under sh/dash, or under a Bash that lacks required features.
#     These lines must stay parsable by any POSIX shell.
# ID: Tolak dijalankan dengan sh/dash atau Bash yang terlalu lama.
#     Baris ini harus tetap bisa diparsing oleh semua shell POSIX.
if [ -z "${BASH_VERSION:-}" ]; then
  echo "AllSet - VPS requires bash. Run: bash allset-vps.sh (Alpine: apk add bash)" >&2
  exit 3
fi
if [ "${BASH_VERSINFO[0]}" -lt 4 ] || { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -lt 4 ]; }; then
  echo "AllSet - VPS requires bash 4.4 or newer (found $BASH_VERSION)." >&2
  exit 3
fi

set -Eeuo pipefail
shopt -s extglob nullglob
umask 022
export LC_ALL=C
PATH="$PATH:/usr/local/sbin:/usr/sbin:/sbin"
export PATH

###############################################################################
# SECTION 1. CONSTANTS AND GLOBAL STATE
# EN: Program constants, runtime flags, default settings.
# ID: Konstanta program, flag runtime, dan pengaturan bawaan.
###############################################################################
readonly APP_NAME="AllSet - VPS"
readonly APP_VERSION="1.0.0"
readonly APP_AUTHOR="sudo3rs"
readonly APP_URL="https://github.com/Masriyan/AllsetVPS"
readonly MARK_BEGIN="# >>> allset-vps managed >>>"
readonly MARK_END="# <<< allset-vps managed <<<"

# EN: Exit codes. / ID: Kode keluar.
readonly E_OK=0 E_FAIL=1 E_USAGE=2 E_ENV=3 E_DENIED=4 E_CANCEL=130

SELF_PATH=$(readlink -f -- "${BASH_SOURCE[0]}" 2>/dev/null || printf '%s' "$0")

DRY_RUN=0 VERBOSE=0 NON_INTERACTIVE=0 READ_ONLY=0 ASSUME_YES=0
FORMAT="text" OUTPUT_FILE="" CLI_LOG_FILE="" CLI_CONFIRM="" RUN_MODE="interactive"
CLI_MODULE=""
declare -A CLI_ARGS=()
BREADCRUMB="Main"
IS_ROOT=0
[[ $EUID -eq 0 ]] && IS_ROOT=1

if ((IS_ROOT)); then
  CONF_DIR="/etc/allset-vps" STATE_DIR="/var/lib/allset-vps"
  DEF_LOG_DIR="/var/log/allset-vps" DEF_BACKUP_DIR="/var/backups/allset-vps"
else
  CONF_DIR="${XDG_CONFIG_HOME:-${HOME:-/tmp}/.config}/allset-vps"
  STATE_DIR="${XDG_STATE_HOME:-${HOME:-/tmp}/.local/state}/allset-vps"
  DEF_LOG_DIR="$STATE_DIR/log" DEF_BACKUP_DIR="$STATE_DIR/backups"
fi
CONF_FILE="$CONF_DIR/allset.conf"

# EN: User-tunable settings. The config file is parsed, never sourced.
# ID: Pengaturan pengguna. File config di-parsing, tidak pernah di-source.
declare -A CFG=(
  [log_dir]="$DEF_LOG_DIR"
  [backup_dir]="$DEF_BACKUP_DIR"
  [report_dir]="$STATE_DIR/reports"
  [timeout]="5"
  [ip_endpoints]="https://icanhazip.com https://api64.ipify.org https://ifconfig.co/ip"
  [tcp_endpoints]="1.1.1.1:443 8.8.8.8:443 9.9.9.9:443"
  [tcp6_endpoints]="2606:4700:4700::1111:443 2001:4860:4860::8888:443"
  [dns_test_name]="example.com"
  [http_test_url]="https://example.com"
  [smtp_test_host]="gmail-smtp-in.l.google.com"
  [resolvers]="1.1.1.1 8.8.8.8 9.9.9.9"
  [public_ip_lookup]="yes"
  [firewall_manager]="auto"
  [editor]="${EDITOR:-nano}"
  [color]="auto"
  [verbose]="no"
  [dry_run]="no"
  [diagnostic_depth]="normal"
  [backup_retention]="14"
  [auto_updates]="security"
  [prefer_vendor_repo]="no"
  [rollback_seconds]="180"
  [disk_warn]="80"
  [disk_crit]="92"
  [mem_warn]="85"
  [cert_warn_days]="21"
)
readonly CFG_KEYS="log_dir backup_dir report_dir timeout ip_endpoints tcp_endpoints tcp6_endpoints dns_test_name http_test_url smtp_test_host resolvers public_ip_lookup firewall_manager editor color verbose dry_run diagnostic_depth backup_retention auto_updates prefer_vendor_repo rollback_seconds disk_warn disk_crit mem_warn cert_warn_days"

###############################################################################
# SECTION 2. TERMINAL OUTPUT, LOGGING, REDACTION
# EN: All output helpers. Secrets are redacted before reaching logs/reports.
# ID: Semua helper output. Rahasia disensor sebelum masuk log/laporan.
###############################################################################
C_R="" C_G="" C_Y="" C_B="" C_C="" C_D="" C_W="" C_0=""
init_colors() {
  local want=${CFG[color]}
  C_R="" C_G="" C_Y="" C_B="" C_C="" C_D="" C_W="" C_0=""
  [[ -n ${NO_COLOR:-} || $want == no || ${TERM:-dumb} == dumb ]] && return 0
  [[ $want == yes || -t 1 ]] || return 0
  C_R=$'\e[31m' C_G=$'\e[32m' C_Y=$'\e[33m' C_B=$'\e[34m' C_C=$'\e[36m'
  C_D=$'\e[2m' C_W=$'\e[1m' C_0=$'\e[0m'
}

LOG_PATH=""
# EN: Mask passwords, tokens, URL credentials and private keys.
# ID: Samarkan password, token, kredensial di URL, dan private key.
redact() {
  sed -E \
    -e 's#(^|[^/[:alnum:]])((pass(word|wd)?|secret|token|api[_-]?key|private[_-]?key|requirepass|masterauth)["'\'']?[[:space:]]*[=:][[:space:]]*)[^[:space:],;]+#\1\2[REDACTED]#Ig' \
    -e 's#://[^/@:[:space:]]+:[^/@[:space:]]+@#://[REDACTED]@#g' \
    -e 's#(requirepass|masterauth|PrivateKey|PresharedKey)([[:space:]]*=?[[:space:]]+)[^[:space:]]+#\1\2[REDACTED]#g' \
    -e '/-----BEGIN [A-Z ]*PRIVATE KEY-----/,/-----END [A-Z ]*PRIVATE KEY-----/s/.*/[REDACTED KEY]/'
}

logging_init() {
  LOG_PATH=""
  if [[ -n $CLI_LOG_FILE ]]; then
    LOG_PATH=$CLI_LOG_FILE
    [[ -L $LOG_PATH ]] && { LOG_PATH=""; warn "Refusing to log through a symlink: $CLI_LOG_FILE"; return 0; }
  elif ((READ_ONLY)); then
    # EN: Read-only modes leave no trace unless a log file is requested.
    # ID: Mode read-only tidak menulis apa pun kecuali diminta lewat --log-file.
    return 0
  else
    LOG_PATH="${CFG[log_dir]}/allset.log"
    mkdir -p -m 0750 -- "${CFG[log_dir]}" 2>/dev/null || { LOG_PATH=""; return 0; }
  fi
  if ! ( umask 077; : >>"$LOG_PATH" ) 2>/dev/null; then
    warn "Log file is not writable, logging disabled: $LOG_PATH"
    LOG_PATH=""
  fi
  return 0
}

log() {
  local level=$1; shift
  [[ -n $LOG_PATH ]] || return 0
  printf '%(%Y-%m-%dT%H:%M:%S%z)T [%s] [%s] %s\n' -1 "$level" "$$" "$*" | redact >>"$LOG_PATH" 2>/dev/null || true
}

say()   { printf '%s\n' "$*"; }
info()  { printf '%s[i]%s %s\n' "$C_C" "$C_0" "$*"; log INFO "$*"; }
ok()    { printf '%s[+]%s %s\n' "$C_G" "$C_0" "$*"; log OK "$*"; }
warn()  { printf '%s[!]%s %s\n' "$C_Y" "$C_0" "$*" >&2; log WARN "$*"; }
err()   { printf '%s[x]%s %s\n' "$C_R" "$C_0" "$*" >&2; log ERROR "$*"; }
debug() { log DEBUG "$*"; ((VERBOSE)) && printf '%s[d] %s%s\n' "$C_D" "$*" "$C_0" >&2; return 0; }
die()   { err "$1"; exit "${2:-$E_FAIL}"; }

hr()    { printf '%s%s%s\n' "$C_D" "-----------------------------------------------------------------------" "$C_0"; }
title() { printf '\n%s%s%s\n' "$C_W$C_C" "$*" "$C_0"; hr; }
kv()    { printf '  %-24s %s\n' "$1" "${2:-n/a}"; }
note()  { printf '  %s%s%s\n' "$C_D" "$*" "$C_0"; }

# EN: Lightweight step progress. / ID: Penanda progres sederhana.
progress_display() { printf '%s[%s/%s]%s %s\n' "$C_B" "$1" "$2" "$C_0" "$3"; log INFO "step $1/$2: $3"; }

###############################################################################
# SECTION 3. GENERIC HELPERS AND VALIDATION
# EN: Small pure helpers. All user input passes a validator before use.
# ID: Helper kecil. Semua input pengguna divalidasi sebelum dipakai.
###############################################################################
has() { command -v "$1" >/dev/null 2>&1; }
command_exists() { has "$1"; }
cap() { "$@" 2>/dev/null || true; }
trim() { local s=$1; s=${s##+([[:space:]])}; printf '%s' "${s%%+([[:space:]])}"; }
lower() { printf '%s' "${1,,}"; }
join_by() { local d=$1 out="" x; shift; for x in "$@"; do out+="${out:+$d}$x"; done; printf '%s' "$out"; }
in_list() { local n=$1 x; shift; for x in "$@"; do [[ $x == "$n" ]] && return 0; done; return 1; }
is_int() { [[ $1 =~ ^[0-9]{1,15}$ ]]; }
first_line() { awk 'NR==1'; }
limit_lines() { awk -v n="$1" 'NR<=n{print} END{if(NR>n) printf "  ... (%d more lines)\n", NR-n}'; }
file_mode() { stat -Lc '%a' -- "$1" 2>/dev/null || echo 000; }
file_owner() { stat -Lc '%U:%G' -- "$1" 2>/dev/null || echo '?:?'; }
sha256_of() { sha256sum -- "$1" 2>/dev/null | awk '{print $1}'; }
with_timeout() { local t=$1; shift; if has timeout; then timeout "$t" "$@"; else "$@"; fi; }

v_any()     { [[ -n $1 && $1 != *$'\n'* ]]; }
v_int()     { is_int "$1"; }
v_port()    { is_int "$1" && ((10#$1 >= 1 && 10#$1 <= 65535)); }
v_proto()   { [[ $1 == tcp || $1 == udp ]]; }
v_yesno()   { [[ $1 == yes || $1 == no ]]; }
v_domain()  { [[ ${#1} -le 253 && $1 =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]([A-Za-z0-9-]{0,61}[A-Za-z0-9])$ ]]; }
v_hostname(){ [[ ${#1} -le 253 && $1 =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$ ]]; }
v_ipv4()    { local a b c d r; IFS=. read -r a b c d r <<<"$1"; [[ -z ${r:-} && $1 =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] && ((10#$a<256 && 10#$b<256 && 10#$c<256 && 10#$d<256)); }
v_ipv6()    { [[ $1 == *:*:* && $1 =~ ^[0-9A-Fa-f:]{2,39}(\.[0-9.]+)?$ && $1 != *:::* && ! $1 =~ [0-9A-Fa-f]{5} ]]; }
v_ip()      { v_ipv4 "$1" || v_ipv6 "$1"; }
v_cidr()    { local ip=${1%/*} p=${1#*/}; [[ $1 == */* ]] || p=32; is_int "$p" || return 1; { v_ipv4 "$ip" && ((10#$p<=32)); } || { v_ipv6 "$ip" && ((10#$p<=128)); }; }
v_source()  { [[ $1 == any ]] || v_cidr "$1"; }
v_host()    { v_ip "$1" || v_hostname "$1"; }
v_hostport(){ v_host "${1%:*}" && v_port "${1##*:}"; }
v_user()    { [[ $1 =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; }
v_ident()   { [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]{0,31}$ ]]; }
v_name()    { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9_.@-]{0,127}$ ]]; }
v_pkgs()    { [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9+._:@\ -]*$ ]]; }
v_path()    { [[ $1 == /* && $1 != *$'\n'* && $1 != *..* && $1 =~ ^[A-Za-z0-9/._@+:-]+$ ]]; }
v_url()     { local re='^https?://[][A-Za-z0-9._~:/?#@!$&()*+,;=%-]+$'; [[ $1 =~ $re ]]; }
v_email()   { [[ $1 =~ ^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; }
v_size()    { [[ $1 =~ ^[0-9]{1,6}[KMG]?$ ]]; }
v_dirsafe() { v_path "$1" && [[ ! ${1%/} =~ ^(|/home|/run|/srv|/usr|/var|/opt|/tmp)$ && ! ${1%/} =~ ^(/bin|/boot|/dev|/etc|/lib|/lib64|/proc|/root|/sbin|/sys|/usr/(bin|sbin|lib|lib64|libexec|include))(/|$) ]]; }

# EN: Random alphanumeric secret from the kernel CSPRNG.
# ID: Rahasia alfanumerik acak dari CSPRNG kernel.
gen_secret() {
  local n=${1:-28} s=""
  while ((${#s} < n)); do
    s+=$(dd if=/dev/urandom bs=96 count=1 2>/dev/null | base64 | tr -dc 'A-Za-z0-9')
  done
  printf '%s' "${s:0:n}"
}

# EN: Convert Y/M/D to days since epoch without relying on GNU date.
# ID: Ubah Y/M/D ke jumlah hari sejak epoch tanpa GNU date.
days_from_civil() {
  local y=$1 m=$((10#$2)) d=$((10#$3)) era yoe doy
  ((m <= 2)) && y=$((y - 1))
  era=$((y / 400)); yoe=$((y - era * 400))
  doy=$(((153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1))
  echo $((era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468))
}
today_days() { local n; printf -v n '%(%s)T' -1; echo $((n / 86400)); }
days_until() { local y m d; IFS=- read -r y m d <<<"$1"; echo $(($(days_from_civil "$y" "$m" "$d") - $(today_days))); }
human_kb() { awk -v k="${1:-0}" 'BEGIN{split("KiB MiB GiB TiB",u," ");i=1;while(k>=1024&&i<4){k/=1024;i++}printf "%.1f %s",k,u[i]}'; }

# EN: Temporary workspace, private and removed on exit.
# ID: Ruang kerja sementara, privat, dan dihapus saat keluar.
TMP_DIR=""
tmp_dir() { [[ -n $TMP_DIR && -d $TMP_DIR ]] || TMP_DIR=$(umask 077; mktemp -d "${TMPDIR:-/tmp}/allset.XXXXXXXX"); }
tmp_file() { tmp_dir; TMP_OUT=$(mktemp "$TMP_DIR/f.XXXXXXXX"); }
TMP_OUT=""

cleanup() {
  local rc=$?
  trap - EXIT
  [[ -n ${TMP_DIR:-} && $TMP_DIR == */allset.* && -d $TMP_DIR ]] && rm -rf -- "$TMP_DIR"
  exit "$rc"
}
on_interrupt() {
  printf '\n' >&2
  warn "Interrupted."
  if [[ -n ${TXN_ID:-} && -n $(txn_dirty && echo 1) ]]; then
    warn "Operation $TXN_ID was incomplete. Undo it with: bash $SELF_PATH --rollback $TXN_ID"
  fi
  exit "$E_CANCEL"
}
error_handler() { log ERROR "unhandled error rc=$1 line=$2 cmd=$3"; ((VERBOSE)) && printf '[d] rc=%s line=%s: %s\n' "$1" "$2" "$3" >&2; return 0; }
trap cleanup EXIT
trap on_interrupt INT TERM HUP
trap 'error_handler "$?" "$LINENO" "$BASH_COMMAND"' ERR

###############################################################################
# SECTION 4. INPUT, CONFIRMATION, EXECUTION WRAPPERS
# EN: Every prompt has a key, so the same action works with --set key=value.
# ID: Setiap prompt punya key, sehingga aksi yang sama jalan via --set key=value.
###############################################################################

# ask VAR key "Prompt" default validator
# EN: Returns non-zero on cancel or when a non-interactive value is missing.
# ID: Mengembalikan non-zero bila dibatalkan atau nilai non-interactive kosong.
ask() {
  local _var=$1 _key=$2 _prompt=$3 _def=${4:-} _val=${5:-v_any} _in=""
  if [[ -n ${CLI_ARGS[$_key]+x} ]]; then
    _in=${CLI_ARGS[$_key]}
    if "$_val" "$_in"; then printf -v "$_var" '%s' "$_in"; return 0; fi
    err "Invalid value for '$_key': $_in"; return "$E_USAGE"
  fi
  if ((NON_INTERACTIVE)); then
    if [[ -n $_def ]]; then printf -v "$_var" '%s' "$_def"; debug "using default $_key=$_def"; return 0; fi
    err "Missing required argument: --set $_key=VALUE  ($_prompt)"; return "$E_USAGE"
  fi
  while :; do
    printf '%s%s%s%s (q=cancel): ' "$C_W" "$_prompt" "$C_0" "${_def:+ [$_def]}"
    IFS= read -r _in || { printf '\n'; return "$E_CANCEL"; }
    _in=$(trim "$_in")
    [[ $_in == q || $_in == Q ]] && { info "Cancelled."; return "$E_CANCEL"; }
    [[ -z $_in ]] && _in=$_def
    if [[ -n $_in ]] && "$_val" "$_in"; then printf -v "$_var" '%s' "$_in"; return 0; fi
    warn "Invalid input, please try again."
  done
}

# choose VAR key "Prompt" option...   (stores the option text)
choose() {
  local _var=$1 _key=$2 _prompt=$3 _i _in; shift 3
  local -a _opts=("$@")
  if [[ -n ${CLI_ARGS[$_key]+x} ]]; then
    if in_list "${CLI_ARGS[$_key]}" "${_opts[@]}"; then printf -v "$_var" '%s' "${CLI_ARGS[$_key]}"; return 0; fi
    err "Invalid value for '$_key': ${CLI_ARGS[$_key]} (allowed: ${_opts[*]})"; return "$E_USAGE"
  fi
  if ((NON_INTERACTIVE)); then err "Missing required argument: --set $_key=<$(join_by '|' "${_opts[@]}")>"; return "$E_USAGE"; fi
  for _i in "${!_opts[@]}"; do printf '   [%d] %s\n' "$((_i + 1))" "${_opts[$_i]}"; done
  while :; do
    printf '%s%s%s (0=cancel): ' "$C_W" "$_prompt" "$C_0"
    IFS= read -r _in || { printf '\n'; return "$E_CANCEL"; }
    [[ $_in == 0 || $_in == q ]] && { info "Cancelled."; return "$E_CANCEL"; }
    if is_int "$_in" && ((10#$_in >= 1 && 10#$_in <= ${#_opts[@]})); then printf -v "$_var" '%s' "${_opts[$((10#$_in - 1))]}"; return 0; fi
    warn "Invalid selection."
  done
}

# EN: Standard yes/no gate; default is always NO.
# ID: Gerbang yes/no standar; default selalu NO.
confirm_action() {
  local a
  ((DRY_RUN)) && { note "[dry-run] would ask: $1"; return 0; }
  if ((NON_INTERACTIVE)); then
    ((ASSUME_YES)) && { log INFO "auto-confirmed: $1"; return 0; }
    err "Confirmation required, re-run with --yes: $1"; return "$E_DENIED"
  fi
  printf '%s%s%s [y/N]: ' "$C_Y" "$1" "$C_0"
  IFS= read -r a || { printf '\n'; return "$E_CANCEL"; }
  [[ ${a,,} == y || ${a,,} == yes ]] && { log INFO "confirmed: $1"; return 0; }
  info "Cancelled, nothing changed."; return "$E_CANCEL"
}

# EN: Dangerous gate: the exact phrase must be typed, or passed via --confirm.
# ID: Gerbang berbahaya: frasa persis harus diketik, atau lewat --confirm.
confirm_danger() {
  local phrase=$1 msg=$2 a
  printf '%s%s DANGEROUS OPERATION %s %s\n' "$C_R" "$C_W" "$C_0" "$msg"
  ((DRY_RUN)) && { note "[dry-run] would require the phrase: $phrase"; return 0; }
  if ((NON_INTERACTIVE)); then
    [[ $CLI_CONFIRM == "$phrase" ]] && { log WARN "danger confirmed via CLI: $phrase"; return 0; }
    err "Explicit authorization required: --confirm '$phrase'"; return "$E_DENIED"
  fi
  printf 'Type %s%s%s to continue: ' "$C_W" "$phrase" "$C_0"
  IFS= read -r a || { printf '\n'; return "$E_CANCEL"; }
  [[ $a == "$phrase" ]] && { log WARN "danger confirmed: $phrase"; return 0; }
  info "Phrase did not match, nothing changed."; return "$E_CANCEL"
}

# plan "Title" "change|..." "risk|..." ...
# EN: Show the PLAN step of the discover-assess-plan-backup-execute lifecycle.
# ID: Tampilkan tahap PLAN dari siklus discover-assess-plan-backup-execute.
plan() {
  local l; printf '\n%sPlan: %s%s\n' "$C_W" "$1" "$C_0"; shift
  for l in "$@"; do printf '   %-10s %s\n' "${l%%|*}:" "${l#*|}"; done
  printf '\n'
}

# EN: Single choke point for commands that change the system.
# ID: Satu-satunya jalur untuk perintah yang mengubah sistem.
run() {
  local rc=0 q
  printf -v q '%q ' "$@"
  ((READ_ONLY)) && { err "Blocked in read-only mode: $q"; return "$E_DENIED"; }
  if ((DRY_RUN)); then printf '%s[dry-run]%s %s\n' "$C_Y" "$C_0" "$q"; log DRYRUN "$q"; return 0; fi
  debug "run: $q"
  "$@" || rc=$?
  log CMD "rc=$rc $q"
  ((rc == 0)) || debug "command failed rc=$rc: $q"
  return "$rc"
}
run_quiet() {
  local rc=0
  ((DRY_RUN || READ_ONLY)) && { run "$@"; return $?; }
  tmp_file; local out=$TMP_OUT
  run "$@" >"$out" 2>&1 || rc=$?
  ((rc == 0 && VERBOSE == 0)) || limit_lines 30 <"$out" >&2
  rm -f -- "$out"
  return "$rc"
}

pause() { ((NON_INTERACTIVE)) && return 0; printf '\n%sPress Enter to continue...%s' "$C_D" "$C_0"; IFS= read -r _ || true; printf '\n'; }

###############################################################################
# SECTION 5. SETTINGS FILE
# EN: Strict key=value parser with a whitelist; no shell evaluation.
# ID: Parser key=value ketat dengan whitelist; tanpa evaluasi shell.
###############################################################################
cfg_valid() {
  case $1 in
    log_dir | backup_dir | report_dir) v_path "$2" ;;
    timeout) is_int "$2" && ((10#$2 >= 1 && 10#$2 <= 60)) ;;
    backup_retention) is_int "$2" && ((10#$2 >= 1)) ;;
    rollback_seconds) is_int "$2" && ((10#$2 >= 60 && 10#$2 <= 3600)) ;;
    disk_warn | disk_crit | mem_warn) is_int "$2" && ((10#$2 >= 1 && 10#$2 <= 100)) ;;
    cert_warn_days) is_int "$2" ;;
    public_ip_lookup | verbose | dry_run | prefer_vendor_repo) v_yesno "$2" ;;
    color) [[ $2 =~ ^(auto|yes|no)$ ]] ;;
    firewall_manager) [[ $2 =~ ^(auto|ufw|firewalld|nftables|iptables)$ ]] ;;
    diagnostic_depth) [[ $2 =~ ^(quick|normal|deep)$ ]] ;;
    auto_updates) [[ $2 =~ ^(security|all|off)$ ]] ;;
    dns_test_name | smtp_test_host) v_hostname "$2" ;;
    http_test_url) v_url "$2" ;;
    editor) [[ $2 =~ ^[A-Za-z0-9/._-]+$ ]] ;;
    ip_endpoints) local u; for u in $2; do v_url "$u" || return 1; done ;;
    tcp_endpoints | tcp6_endpoints | resolvers) [[ $2 =~ ^[A-Za-z0-9.:\ -]+$ ]] ;;
    *) return 1 ;;
  esac
}
load_config() {
  local line k v own
  [[ -r $CONF_FILE ]] || return 0
  own=$(stat -c '%u' -- "$CONF_FILE" 2>/dev/null || echo x)
  if ((IS_ROOT)) && [[ $own != 0 ]]; then warn "Ignoring $CONF_FILE: not owned by root."; return 0; fi
  while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
    k=$(trim "${line%%=*}"); v=$(trim "${line#*=}")
    if cfg_valid "$k" "$v"; then CFG[$k]=$v; else warn "Ignoring invalid setting '$k' in $CONF_FILE"; fi
  done <"$CONF_FILE"
  [[ ${CFG[verbose]} == yes ]] && VERBOSE=1
  [[ ${CFG[dry_run]} == yes ]] && DRY_RUN=1
  return 0
}
save_config() {
  local k
  { echo "# AllSet - VPS settings (parsed, not sourced)"; for k in $CFG_KEYS; do echo "$k=${CFG[$k]}"; done; } | atomic_write "$CONF_FILE" 0600
}

###############################################################################
# SECTION 6. PLATFORM DETECTION
# EN: Distribution, package manager, init, virtualization, immutability.
# ID: Distribusi, package manager, init, virtualisasi, immutability.
###############################################################################
OS_ID="unknown" OS_LIKE="" OS_VERSION="" OS_MAJOR=0 OS_NAME="Unknown Linux" OS_CODENAME="" OS_VARIANT="" OS_SUPPORT_END=""
FAMILY="unknown" PM="none" INIT="unknown" ARCH="" KERNEL="" VIRT="unknown" CONTAINER="no"
IS_WSL=0 IMMUTABLE=0 IMMUTABLE_WHY="" IS_PROXMOX=0 TIER="UNSUPPORTED" TIER_NOTE="" CLOUD="none"

detect_os() {
  # EN: ALLSET_OS_RELEASE lets the test-suite feed fixture files.
  # ID: ALLSET_OS_RELEASE dipakai test-suite untuk memberi file contoh.
  local f=${ALLSET_OS_RELEASE:-/etc/os-release} line k v
  [[ -r $f ]] || f=/usr/lib/os-release
  if [[ -r $f ]]; then
    while IFS= read -r line || [[ -n $line ]]; do
      [[ $line =~ ^[A-Z_]+= ]] || continue
      k=${line%%=*}; v=${line#*=}; v=${v%\"}; v=${v#\"}; v=${v%\'}; v=${v#\'}
      case $k in
        ID) OS_ID=${v,,} ;;
        ID_LIKE) OS_LIKE=${v,,} ;;
        VERSION_ID) OS_VERSION=$v ;;
        PRETTY_NAME) OS_NAME=$v ;;
        VERSION_CODENAME) OS_CODENAME=$v ;;
        VARIANT_ID) OS_VARIANT=${v,,} ;;
        SUPPORT_END) OS_SUPPORT_END=$v ;;
      esac
    done <"$f"
  fi
  OS_MAJOR=${OS_VERSION%%.*}; is_int "$OS_MAJOR" || OS_MAJOR=0
  OS_MAJOR=$((10#$OS_MAJOR))
  case $OS_ID in
    debian | ubuntu | linuxmint | lmde | raspbian | kali | devuan | pop | proxmox) FAMILY=debian ;;
    rhel | centos | rocky | almalinux | ol | amzn | eurolinux | cloudlinux | virtuozzo) FAMILY=rhel ;;
    fedora) FAMILY=fedora ;;
    opensuse* | sles | sled | sle-micro | sl-micro | sle_hpc) FAMILY=suse ;;
    arch | archarm | manjaro | endeavouros | cachyos) FAMILY=arch ;;
    alpine) FAMILY=alpine ;;
    void) FAMILY=void ;;
    gentoo) FAMILY=gentoo ;;
    nixos) FAMILY=nixos ;;
    *)
      case " $OS_LIKE " in
        *" debian "* | *" ubuntu "*) FAMILY=debian ;;
        *" rhel "* | *" centos "*) FAMILY=rhel ;;
        *" fedora "*) FAMILY=fedora ;;
        *suse*) FAMILY=suse ;;
        *" arch "*) FAMILY=arch ;;
      esac ;;
  esac
  [[ -d /etc/pve ]] || has pveversion && IS_PROXMOX=1
  KERNEL=$(uname -r)
}

detect_architecture() {
  ARCH=$(uname -m)
  case $ARCH in amd64) ARCH=x86_64 ;; arm64) ARCH=aarch64 ;; armv7*) ARCH=armv7 ;; esac
}
# EN: Architecture name as used by deb / Go binaries.
# ID: Nama arsitektur versi deb / binary Go.
arch_deb() { case $ARCH in x86_64) echo amd64 ;; aarch64) echo arm64 ;; armv7) echo armhf ;; *) echo "$ARCH" ;; esac; }

detect_package_manager() {
  PM=none
  case $FAMILY in
    debian) has apt-get && PM=apt ;;
    rhel | fedora) if has dnf; then PM=dnf; elif has yum; then PM=yum; fi ;;
    suse) has zypper && PM=zypper ;;
    arch) has pacman && PM=pacman ;;
    alpine) has apk && PM=apk ;;
    void) has xbps-install && PM=xbps ;;
    gentoo) has emerge && PM=emerge ;;
  esac
  return 0
}

detect_init_system() {
  local p1=""
  p1=$(cap cat /proc/1/comm)
  if [[ -d /run/systemd/system ]]; then INIT=systemd
  elif [[ $p1 == dinit ]]; then INIT=dinit
  elif [[ $p1 == runit* ]]; then INIT=runit
  elif has rc-service && [[ -e /run/openrc/softlevel ]]; then INIT=openrc
  elif [[ $p1 == init ]] && [[ -f /etc/inittab || -d /etc/init.d ]] && ! has systemctl && has service; then INIT=sysvinit
  else INIT=none; fi
}

detect_virtualization() {
  local d="" rel=""
  if has systemd-detect-virt; then d=$(systemd-detect-virt --vm 2>/dev/null || true); fi
  if [[ -z $d || $d == none ]]; then
    d="$(cap cat /sys/class/dmi/id/sys_vendor) $(cap cat /sys/class/dmi/id/product_name)"
    case ${d,,} in
      *kvm* | *qemu*) d=kvm ;; *vmware*) d=vmware ;; *virtualbox*) d=virtualbox ;; *xen*) d=xen ;;
      *microsoft*virtual*) d=hyperv ;; *amazon*ec2*) d=amazon ;; *google*compute*) d=kvm ;;
      *) if grep -q '^flags.* hypervisor' /proc/cpuinfo 2>/dev/null; then d=unknown-hypervisor; else d=none; fi ;;
    esac
  fi
  VIRT=$d
  rel=$(cap cat /proc/sys/kernel/osrelease)
  if [[ ${rel,,} == *microsoft* ]]; then IS_WSL=1; VIRT=wsl; fi
}

detect_container() {
  local c=""
  CONTAINER=no
  if [[ -f /run/.containerenv ]]; then CONTAINER=podman
  elif [[ -f /.dockerenv ]]; then CONTAINER=docker
  elif [[ -d /proc/vz && ! -d /proc/bc ]]; then CONTAINER=openvz
  elif [[ -r /proc/1/environ ]] && c=$(tr '\0' '\n' </proc/1/environ 2>/dev/null | awk -F= '$1=="container"{print $2}') && [[ -n $c ]]; then CONTAINER=$c
  elif has systemd-detect-virt && c=$(systemd-detect-virt --container 2>/dev/null) && [[ $c != none && $c != wsl ]]; then CONTAINER=$c; fi
  return 0
}

detect_immutable() {
  IMMUTABLE=0 IMMUTABLE_WHY=""
  case $OS_ID in
    nixos) IMMUTABLE=1 IMMUTABLE_WHY="NixOS is declarative: change /etc/nixos/configuration.nix and run nixos-rebuild" ;;
    talos) IMMUTABLE=1 IMMUTABLE_WHY="Talos is managed only through talosctl and machine configs" ;;
    bottlerocket) IMMUTABLE=1 IMMUTABLE_WHY="Bottlerocket is managed through its API (apiclient)" ;;
    flatcar | coreos) IMMUTABLE=1 IMMUTABLE_WHY="Flatcar uses an immutable /usr; provision with Ignition/Butane" ;;
    ubuntu-core) IMMUTABLE=1 IMMUTABLE_WHY="Ubuntu Core is managed through snaps" ;;
    opensuse-microos | sle-micro | sl-micro | opensuse-leap-micro) IMMUTABLE=1 IMMUTABLE_WHY="Use transactional-update for package changes" ;;
  esac
  if [[ $OS_VARIANT =~ ^(coreos|silverblue|kinoite|iot|sericea|onyx)$ ]] || { [[ -z ${ALLSET_OS_RELEASE:-} ]] && [[ -e /run/ostree-booted ]]; }; then
    IMMUTABLE=1 IMMUTABLE_WHY="OSTree-based system: use rpm-ostree / bootc and Ignition"
  fi
}

detect_cloud() {
  # EN: Local evidence only (DMI, cloud-init); no metadata request is made here.
  # ID: Hanya bukti lokal (DMI, cloud-init); tidak ada request metadata di sini.
  local d; d="$(cap cat /sys/class/dmi/id/sys_vendor)|$(cap cat /sys/class/dmi/id/product_name)|$(cap cat /sys/class/dmi/id/chassis_asset_tag)|$(cap cat /sys/class/dmi/id/bios_vendor)"
  case ${d,,} in
    *amazon*) CLOUD="AWS EC2" ;; *google*) CLOUD="Google Compute Engine" ;;
    *7783-7084-3265-9085-8269-3286-77*) CLOUD="Azure" ;; *oraclecloud*) CLOUD="Oracle Cloud" ;;
    *digitalocean*) CLOUD="DigitalOcean" ;; *hetzner*) CLOUD="Hetzner Cloud" ;; *vultr*) CLOUD="Vultr" ;;
    *linode* | *akamai*) CLOUD="Linode/Akamai" ;; *ovh* | *openstack*) CLOUD="OpenStack-based (OVHcloud or similar)" ;;
    *contabo*) CLOUD="Contabo" ;; *) CLOUD=none ;;
  esac
  [[ $CLOUD == none && -d /var/lib/cloud/instance ]] && CLOUD="unidentified (cloud-init present)"
  return 0
}

# EN: Support tiers reflect the documented test results in SUPPORTED-PLATFORMS.md.
# ID: Tier dukungan mengikuti hasil uji terdokumentasi di SUPPORTED-PLATFORMS.id.md.
compatibility_check() {
  TIER=EXPERIMENTAL TIER_NOTE="not covered by the release test matrix"
  if ((IMMUTABLE)); then TIER="READ-ONLY SUPPORT" TIER_NOTE=$IMMUTABLE_WHY; return 0; fi
  case "$OS_ID:$OS_MAJOR" in
    # EN: Filled strictly from test results, see SUPPORTED-PLATFORMS.md.
    # ID: Diisi hanya dari hasil pengujian, lihat SUPPORTED-PLATFORMS.id.md.
    debian:12 | debian:13 | ubuntu:22 | ubuntu:24 | ubuntu:26 | rocky:8 | rocky:9 | rocky:10 | almalinux:8 | almalinux:9 | almalinux:10) TIER="FULL SUPPORT" TIER_NOTE="" ;;
    ubuntu:20 | debian:11) TIER="PARTIAL SUPPORT" TIER_NOTE="release is past standard support; plan an upgrade" ;;
    fedora:43 | amzn:2023 | ol:9 | opensuse-leap:16) TIER="PARTIAL SUPPORT" TIER_NOTE="core tests passed in containers; service modules tested less" ;;
    opensuse-tumbleweed:* | arch:*) TIER="PARTIAL SUPPORT" TIER_NOTE="rolling release: core tests passed on the December 2026 image" ;;
    alpine:*) TIER="PARTIAL SUPPORT" TIER_NOTE="OpenRC: core tests passed; systemd-only modules are unavailable" ;;
    void:*) TIER="PARTIAL SUPPORT" TIER_NOTE="runit service control is untested" ;;
    rhel:* | centos:*) TIER="PARTIAL SUPPORT" TIER_NOTE="not tested directly; compatible rebuilds (Rocky, AlmaLinux) were" ;;
  esac
  if [[ $PM == none ]]; then TIER="READ-ONLY SUPPORT" TIER_NOTE="no supported package manager found"; fi
  if [[ $TIER == "FULL SUPPORT" && $ARCH != x86_64 ]]; then TIER="PARTIAL SUPPORT" TIER_NOTE="release tests ran on x86_64 only"; fi
  if ((IS_PROXMOX)); then TIER="PARTIAL SUPPORT" TIER_NOTE="Proxmox VE: network, firewall and virtualization changes are blocked"; fi
  if ((IS_WSL)); then TIER="PARTIAL SUPPORT" TIER_NOTE="WSL: kernel, firewall and boot features depend on Windows"; fi
  if [[ $CONTAINER != no && $TIER == "FULL SUPPORT" ]]; then TIER="PARTIAL SUPPORT" TIER_NOTE="container ($CONTAINER): kernel and firewall belong to the host"; fi
  return 0
}

# EN: SSH detection survives sudo by walking the parent process chain.
# ID: Deteksi SSH tetap jalan di balik sudo dengan menelusuri parent process.
SSH_SESSION=0 SSH_CLIENT_IP="" SSH_SERVER_PORT=""
detect_ssh_session() {
  local pid=$$ comm ppid c n=0 stat
  SSH_SESSION=0
  if [[ -n ${SSH_CONNECTION:-} ]]; then
    SSH_SESSION=1; read -r SSH_CLIENT_IP _ _ SSH_SERVER_PORT <<<"$SSH_CONNECTION"; return 0
  fi
  while ((pid > 1 && n < 40)); do
    stat=$(cap cat "/proc/$pid/stat"); [[ -n $stat ]] || break
    comm=${stat#*(}; comm=${comm%)*}; ppid=${stat##*) }; read -r _ ppid _ <<<"$ppid"
    case $comm in
      sshd* | dropbear)
        SSH_SESSION=1
        c=$(tr '\0' '\n' <"/proc/$$/environ" 2>/dev/null | awk -F= '$1=="SSH_CONNECTION"{print $2}')
        [[ -n $c ]] && read -r SSH_CLIENT_IP _ _ SSH_SERVER_PORT <<<"$c"
        return 0 ;;
    esac
    pid=${ppid:-0}; n=$((n + 1))
  done
  return 0
}

initialize_environment() {
  detect_os; detect_architecture; detect_package_manager; detect_init_system
  detect_virtualization; detect_container; detect_immutable; detect_cloud
  compatibility_check; detect_ssh_session
}

# EN: End-of-life table (YYYY-MM-DD, last day of free vendor/LTS updates).
#     os-release SUPPORT_END wins when present.
# ID: Tabel end-of-life (hari terakhir update gratis vendor/LTS).
#     SUPPORT_END dari os-release diutamakan bila ada.
os_eol_date() {
  [[ $OS_SUPPORT_END =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && { echo "$OS_SUPPORT_END"; return; }
  case "$OS_ID:$OS_VERSION" in
    debian:10*) echo 2024-06-30 ;; debian:11*) echo 2026-08-31 ;; debian:12*) echo 2028-06-30 ;; debian:13*) echo 2030-06-30 ;;
    ubuntu:18.04) echo 2023-05-31 ;; ubuntu:20.04) echo 2025-05-31 ;; ubuntu:22.04) echo 2027-04-30 ;;
    ubuntu:24.04) echo 2029-04-30 ;; ubuntu:26.04) echo 2031-04-30 ;;
    rhel:7* | centos:7*) echo 2024-06-30 ;; centos:8*) echo 2024-05-31 ;; centos:9*) echo 2027-05-31 ;; centos:10*) echo 2030-01-01 ;;
    rhel:8* | rocky:8* | almalinux:8*) echo 2029-05-31 ;; rhel:9* | rocky:9* | almalinux:9*) echo 2032-05-31 ;;
    rhel:10* | rocky:10* | almalinux:10*) echo 2035-05-31 ;;
    ol:8*) echo 2029-07-31 ;; ol:9*) echo 2032-06-30 ;; ol:10*) echo 2035-06-30 ;;
    amzn:2) echo 2026-06-30 ;; amzn:2023) echo 2029-06-30 ;;
    opensuse-leap:15*) echo 2026-04-30 ;; opensuse-leap:16.0) echo 2027-10-31 ;;
    alpine:3.19*) echo 2025-11-01 ;; alpine:3.20*) echo 2026-04-01 ;; alpine:3.21*) echo 2026-11-01 ;;
    alpine:3.22*) echo 2027-05-01 ;; alpine:3.23*) echo 2027-11-01 ;;
    arch:* | opensuse-tumbleweed:* | void:* | gentoo:*) echo rolling ;;
    *) echo unknown ;;
  esac
}

###############################################################################
# SECTION 7. TRANSACTIONS: BACKUP, ATOMIC WRITE, ROLLBACK
# EN: Each change is recorded as an operation directory that contains the
#     original files, a manifest and a self-contained rollback.sh. The timer
#     used for risky SSH/firewall changes simply runs that same rollback.sh.
# ID: Setiap perubahan dicatat sebagai direktori operasi berisi file asli,
#     manifest, dan rollback.sh mandiri. Timer untuk perubahan SSH/firewall
#     yang berisiko menjalankan rollback.sh yang sama.
###############################################################################
TXN_ID="" TXN_DIR="" TXN_DESC=""

# EN: True when the open transaction recorded a file or an undo command.
# ID: True bila transaksi terbuka mencatat file atau perintah undo.
txn_dirty() { [[ -n $TXN_DIR ]] && [[ -s $TXN_DIR/manifest.tsv || -s $TXN_DIR/undo.sh ]]; }
txn_begin() {
  TXN_DESC=$1 TXN_ID="" TXN_DIR=""
  ((DRY_RUN)) && { note "[dry-run] transaction: $1"; return 0; }
  ((READ_ONLY)) && return "$E_DENIED"
  local stamp n=0
  printf -v stamp '%(%Y%m%d-%H%M%S)T' -1
  ( umask 077; mkdir -p -- "${CFG[backup_dir]}/ops" ) || { err "Cannot create backup directory ${CFG[backup_dir]}"; return 1; }
  # EN: mkdir without -p is atomic, so an existing backup is never reused.
  # ID: mkdir tanpa -p bersifat atomik, jadi backup lama tidak pernah ditimpa.
  while ! ( umask 077; mkdir -- "${CFG[backup_dir]}/ops/$stamp-$n" ) 2>/dev/null; do
    n=$((n + 1)); ((n < 100)) || { err "Cannot create operation directory"; return 1; }
  done
  TXN_ID="$stamp-$n" TXN_DIR="${CFG[backup_dir]}/ops/$TXN_ID"
  printf '%s\n' "$1" >"$TXN_DIR/description"
  printf 'open\n' >"$TXN_DIR/status"
  : >"$TXN_DIR/manifest.tsv"
  { printf '#!/usr/bin/env bash\n# AllSet - VPS rollback for %s\n' "$TXN_ID"
    printf 'D=%q\n' "$TXN_DIR"
    # shellcheck disable=SC2016
    printf '%s\n' 'if [ "${1:-}" = timer ] && [ -e "$D/committed" ]; then exit 0; fi' 'rc=0'
  } >"$TXN_DIR/rollback.body"
  : >"$TXN_DIR/undo.sh"
  log TXN "begin $TXN_ID: $1"
}

# EN: Snapshot a file (or remember that it did not exist) before changing it.
# ID: Simpan salinan file (atau catat bahwa file belum ada) sebelum diubah.
backup_file() {
  local p=$1 n
  ((DRY_RUN)) && { note "[dry-run] backup: $p"; return 0; }
  [[ -n $TXN_DIR ]] || { err "internal: backup_file outside a transaction"; return 1; }
  [[ -L $p ]] && p=$(readlink -f -- "$p")
  if awk -F'\t' -v p="$p" '$2==p{f=1} END{exit !f}' "$TXN_DIR/manifest.tsv"; then return 0; fi
  # EN: The index comes from the manifest on disk. "x | put_file" runs in a
  #     subshell, so a shell counter would be lost and backups would collide.
  # ID: Indeks diambil dari manifest di disk. "x | put_file" berjalan di
  #     subshell, sehingga counter shell hilang dan backup bisa bertabrakan.
  n=$(($(wc -l <"$TXN_DIR/manifest.tsv") + 1)); [[ ! -e $TXN_DIR/$n.orig ]] || { err "internal: backup slot $n is taken"; return 1; }
  if [[ -e $p ]]; then
    cp -a -- "$p" "$TXN_DIR/$n.orig" || { err "Backup failed: $p"; return 1; }
    printf 'file\t%s\t%s\t%s\t%s\t%s\n' "$p" "$(file_mode "$p")" "$(file_owner "$p")" "$(sha256_of "$p")" "$n.orig" >>"$TXN_DIR/manifest.tsv"
    printf 'cp -a -- "$D/%s" %q.allset-rb && mv -f -- %q.allset-rb %q || rc=1\n' "$n.orig" "$p" "$p" "$p" >>"$TXN_DIR/rollback.body"
  else
    printf 'new\t%s\t-\t-\t-\t-\n' "$p" >>"$TXN_DIR/manifest.tsv"
    printf 'rm -f -- %q || rc=1\n' "$p" >>"$TXN_DIR/rollback.body"
  fi
  txn_reseal; log TXN "$TXN_ID backup $p"
}

# EN: Commands to run after files are restored (reload services, ...).
# ID: Perintah yang dijalankan setelah file dipulihkan (reload service, ...).
txn_undo() {
  ((DRY_RUN)) && return 0
  local q; printf -v q '%q ' "$@"
  printf '%s || rc=1\n' "$q" >>"$TXN_DIR/undo.sh"; txn_reseal
}

# EN: Assemble rollback.sh = restore files, then undo commands.
# ID: Rakit rollback.sh = pulihkan file, lalu jalankan perintah undo.
# EN: Builds rollback.sh from the restore part and the undo part. Steps recorded
#     after sealing (timer already armed) rebuild it atomically.
# ID: Menyusun rollback.sh dari bagian restore dan bagian undo. Langkah yang
#     dicatat setelah sealing (timer sudah aktif) menyusunnya ulang secara atomik.
txn_seal() {
  ((DRY_RUN)) && return 0
  [[ -n $TXN_DIR && ! -e $TXN_DIR/sealed ]] || return 0
  # shellcheck disable=SC2016
  { cat "$TXN_DIR/rollback.body" "$TXN_DIR/undo.sh"; printf '%s\n' 'if [ $rc -eq 0 ]; then echo rolled-back; else echo rollback-errors; fi >"$D/status"' 'exit $rc'; } >"$TXN_DIR/rollback.new" || return 1
  chmod 0700 "$TXN_DIR/rollback.new"; mv -f -- "$TXN_DIR/rollback.new" "$TXN_DIR/rollback.sh"; : >"$TXN_DIR/sealed"
  txn_record_after
  return 0
}
txn_reseal() { [[ -e $TXN_DIR/sealed ]] || return 0; rm -f -- "$TXN_DIR/sealed"; txn_seal; }

# EN: Record resulting checksums so later drift can be detected.
# ID: Catat checksum hasil agar perubahan setelahnya bisa dideteksi.
txn_record_after() {
  local p; while IFS=$'\t' read -r _ p _; do [[ -f $p ]] && printf '%s\t%s\n' "$p" "$(sha256_of "$p")"; done <"$TXN_DIR/manifest.tsv" >"$TXN_DIR/after.tsv"
}

txn_commit() {
  ((DRY_RUN)) && { TXN_ID=""; return 0; }
  [[ -n $TXN_DIR ]] || return 0
  txn_seal; txn_record_after
  printf 'applied\n' >"$TXN_DIR/status"; : >"$TXN_DIR/committed"
  log TXN "commit $TXN_ID"
  ok "Recorded operation $TXN_ID (undo: menu 27 or --rollback $TXN_ID)"
  TXN_ID="" TXN_DIR=""
  prune_ops
}

txn_abort() {
  ((DRY_RUN)) && { TXN_ID=""; return 0; }
  [[ -n $TXN_DIR ]] || return 0
  if txn_dirty; then
    txn_seal
    warn "Change failed, restoring the previous state ($TXN_ID)..."
    if bash "$TXN_DIR/rollback.sh"; then ok "Previous state restored."; else err "Rollback reported errors, inspect $TXN_DIR"; fi
  else
    rm -rf -- "$TXN_DIR"
  fi
  log TXN "abort $TXN_ID"; TXN_ID="" TXN_DIR=""
}

# EN: Arm an automatic rollback that fires unless the operation is committed.
# ID: Aktifkan rollback otomatis yang jalan kecuali operasi di-commit.
txn_arm() {
  local s=${CFG[rollback_seconds]}
  ((DRY_RUN)) && { note "[dry-run] would arm automatic rollback in ${s}s"; return 0; }
  txn_seal
  if [[ $INIT == systemd ]] && has systemd-run && systemd-run --quiet --collect --unit="allset-rollback-$TXN_ID" --on-active="${s}s" --timer-property=AccuracySec=1s "$BASH" "$TXN_DIR/rollback.sh" timer 2>/dev/null; then :
  elif has setsid; then
    # shellcheck disable=SC2016
    setsid bash -c 'sleep "$1"; exec bash "$2" timer' _ "$s" "$TXN_DIR/rollback.sh" </dev/null >/dev/null 2>&1 &
  else err "Cannot arm a rollback timer on this system."; return 1; fi
  printf 'pending\n' >"$TXN_DIR/status"
  log TXN "armed $TXN_ID ${s}s"
  warn "Automatic rollback armed: changes revert in ${s}s unless you keep them."
}

# EN: Two-step commit: the admin must prove a NEW connection still works.
# ID: Commit dua langkah: admin harus membuktikan koneksi BARU masih bisa.
txn_keep() {
  local a="" s=${CFG[rollback_seconds]} id=$TXN_ID
  ((DRY_RUN)) && { TXN_ID=""; return 0; }
  if ((NON_INTERACTIVE)); then
    warn "Verify access from a NEW session, then run: bash $SELF_PATH --commit $id"
    TXN_ID="" TXN_DIR=""; return 0
  fi
  say "Open a NEW terminal now and verify that you can still log in."
  printf 'Type KEEP within %ss to make the change permanent: ' "$s"
  if IFS= read -r -t "$((s - 5))" a && [[ $a == KEEP && $(cat "$TXN_DIR/status") == pending ]]; then
    systemctl stop "allset-rollback-$id.timer" 2>/dev/null || true
    txn_commit; return 0
  fi
  printf '\n'; txn_abort; systemctl stop "allset-rollback-$id.timer" 2>/dev/null || true
  return "$E_CANCEL"
}

commit_op() {
  local d="${CFG[backup_dir]}/ops/$1"
  [[ $1 =~ ^[0-9]{8}-[0-9]{6}-[0-9]+$ && -d $d ]] || { err "Unknown operation: $1"; return 1; }
  [[ $(cat "$d/status") == pending ]] || { err "Operation $1 is not pending (status: $(cat "$d/status"))"; return 1; }
  : >"$d/committed"; printf 'applied\n' >"$d/status"
  systemctl stop "allset-rollback-$1.timer" 2>/dev/null || true
  ok "Operation $1 committed."
}

restore_file() { rollback "$@"; }
rollback() {
  local d="${CFG[backup_dir]}/ops/$1" p sum st
  [[ $1 =~ ^[0-9]{8}-[0-9]{6}-[0-9]+$ && -d $d ]] || { err "Unknown operation: $1"; return 1; }
  st=$(cat "$d/status")
  [[ $st == rolled-back ]] && { warn "Operation $1 was already rolled back."; return 1; }
  [[ -e $d/sealed ]] || { TXN_DIR=$d TXN_ID=$1; txn_seal; TXN_DIR="" TXN_ID=""; }
  title "Rollback $1: $(cat "$d/description")"
  awk -F'\t' '{print "   " ($1=="new"?"remove  ":"restore ") $2}' "$d/manifest.tsv"
  while IFS=$'\t' read -r p sum; do
    [[ -f $p && $(sha256_of "$p") != "$sum" ]] && warn "Changed again after this operation (those edits will be lost): $p"
  done <"$d/after.tsv"
  confirm_action "Roll back this operation?" || return $?
  run bash "$d/rollback.sh" || { err "Rollback finished with errors, see $d"; return 1; }
  ((DRY_RUN)) || ok "Rolled back $1."
}

# EN: Retention applies only to finished operations.
# ID: Retensi hanya berlaku untuk operasi yang sudah selesai.
prune_ops() {
  local d keep=$((10#${CFG[backup_retention]} * 86400)) now t
  printf -v now '%(%s)T' -1
  for d in "${CFG[backup_dir]}"/ops/[0-9]*/; do
    d=${d%/}; [[ $(cap cat "$d/status") =~ ^(applied|rolled-back)$ ]] || continue
    t=$(stat -c '%Y' -- "$d" 2>/dev/null || echo "$now")
    ((now - t > keep)) && { log INFO "pruned $d"; rm -rf -- "$d"; }
  done
  return 0
}

# atomic_write PATH [MODE] < content
# EN: Write to a temp file in the same directory, then rename over the target.
#     Existing mode/owner are preserved unless MODE is given.
# ID: Tulis ke file sementara di direktori yang sama, lalu rename ke target.
#     Mode/owner lama dipertahankan kecuali MODE diberikan.
atomic_write() {
  local p=$1 mode=${2:-} t dir own=""
  [[ -L $p ]] && p=$(readlink -f -- "$p")
  if ((READ_ONLY)); then cat >/dev/null; err "Blocked in read-only mode: write $p"; return "$E_DENIED"; fi
  if ((DRY_RUN)); then
    printf '%s[dry-run]%s write %s\n' "$C_Y" "$C_0" "$p"
    if [[ -f $p ]] && has diff; then { diff -u -- "$p" - || true; } | redact | sed 's/^/    | /'; else redact | sed 's/^/    | /'; fi
    return 0
  fi
  dir=$(dirname -- "$p"); mkdir -p -- "$dir" || return 1
  if [[ -e $p ]]; then own=$(file_owner "$p"); [[ -n $mode ]] || mode=$(file_mode "$p"); fi
  t=$(umask 077; mktemp "$dir/.allset.XXXXXXXX") || { err "Cannot write in $dir"; return 1; }
  if ! cat >"$t" || ! chmod "${mode:-0644}" "$t"; then rm -f -- "$t"; err "Write failed: $p"; return 1; fi
  [[ -n $own && $own != "?:?" ]] && { chown "$own" "$t" 2>/dev/null || true; }
  mv -f -- "$t" "$p" || { rm -f -- "$t"; return 1; }
  if has restorecon; then restorecon "$p" 2>/dev/null || true; fi
  log WRITE "$p"
}
# EN: Backup + atomic write inside the current transaction.
# ID: Backup + tulis atomik di dalam transaksi aktif.
put_file() { local tmp; tmp_file; tmp=$TMP_OUT; cat >"$tmp"; backup_file "$1" && atomic_write "$1" "${2:-}" <"$tmp"; }

# set_kv FILE key value [sep]  -- replace or append a "key<sep>value" directive
# EN: Literal key matching through awk; no blind sed on user data.
# ID: Pencocokan key literal lewat awk; tidak ada sed buta atas data pengguna.
set_kv() {
  local f=$1 k=$2 v=$3 sep=${4:-=}
  tmp_file; local t=$TMP_OUT
  [[ -f $f ]] && cat -- "$f" >"$t"
  K=$k V=$v S=$sep awk '
    BEGIN{k=ENVIRON["K"];v=ENVIRON["V"];s=ENVIRON["S"]}
    { l=$0; sub(/^[ \t]*[#;]?[ \t]*/,"",l); rest=substr(l,length(k)+1)
      active=($0 !~ /^[ \t]*[#;]/)
      if (index(l,k)==1 && rest ~ /^[ \t]*(=|[ \t]|$)/ && (active || (!done && rest ~ /^[ \t]*=/))) {
        if(!done){print k s v; done=1} else if(!active) print; next }
      print }
    END{if(!done) print k s v}' "$t" | put_file "$f"
}

# set_block FILE top|bottom < content  -- idempotent managed block
set_block() {
  local f=$1 where=$2 body; body=$(cat)
  tmp_file; local t=$TMP_OUT
  [[ -f $f ]] && awk -v b="$MARK_BEGIN" -v e="$MARK_END" '$0==b{s=1;next} $0==e{s=0;next} !s' "$f" >"$t"
  { if [[ $where == top && -n $body ]]; then printf '%s\n%s\n%s\n' "$MARK_BEGIN" "$body" "$MARK_END"; fi
    cat "$t"
    if [[ $where == bottom && -n $body ]]; then printf '%s\n%s\n%s\n' "$MARK_BEGIN" "$body" "$MARK_END"; fi
  } | put_file "$f"
}

# EN: Store generated credentials root-only; they are never printed or logged.
# ID: Simpan kredensial hanya untuk root; tidak pernah dicetak atau di-log.
save_secret() {
  local f="$STATE_DIR/secrets/$1"
  if ((DRY_RUN)); then cat >/dev/null; note "[dry-run] credentials would be stored in $f"; return 0; fi
  ( umask 077; mkdir -p -- "$STATE_DIR/secrets" ) && atomic_write "$f" 0600 && ok "Credentials stored (root only): $f"
}

###############################################################################
# SECTION 8. PACKAGE MANAGER ABSTRACTION
# EN: Logical names map to distribution packages. "a|b" = first available,
#     "-" = not offered by that family.
# ID: Nama logis dipetakan ke paket distro. "a|b" = yang pertama tersedia,
#     "-" = tidak disediakan keluarga distro tersebut.
###############################################################################
declare -A PKG=(
  [debian:dnsutils]="bind9-dnsutils|dnsutils" [rhel:dnsutils]="bind-utils" [suse:dnsutils]="bind-utils" [arch:dnsutils]="bind" [alpine:dnsutils]="bind-tools" [void:dnsutils]="bind-utils"
  [debian:netcat]="netcat-openbsd" [rhel:netcat]="nmap-ncat" [suse:netcat]="netcat-openbsd" [arch:netcat]="openbsd-netcat" [alpine:netcat]="netcat-openbsd" [void:netcat]="openbsd-netcat"
  [rhel:iproute2]="iproute" [rhel:cron]="cronie" [suse:cron]="cron|cronie" [arch:cron]="cronie" [alpine:cron]="-" [void:cron]="cronie"
  [rhel:gnupg]="gnupg2" [suse:gnupg]="gpg2" [rhel:procps]="procps-ng" [arch:procps]="procps-ng" [void:procps]="procps-ng" [alpine:procps]="procps-ng|procps"
  [debian:mtr]="mtr-tiny" [rhel:vim]="vim-enhanced" [suse:net-tools]="net-tools-deprecated|net-tools" [arch:locales]="-"
  [debian:apache]="apache2" [rhel:apache]="httpd mod_ssl" [suse:apache]="apache2" [arch:apache]="apache" [alpine:apache]="apache2 apache2-ssl apache2-proxy" [void:apache]="apache"
  [debian:mysql]="mysql-server" [rhel:mysql]="mysql-server|mysql8.4-server|mysql-community-server" [suse:mysql]="-" [arch:mysql]="-" [alpine:mysql]="-"
  [debian:mariadb]="mariadb-server" [rhel:mariadb]="mariadb-server|mariadb105-server|mariadb1011-server" [suse:mariadb]="mariadb mariadb-client" [arch:mariadb]="mariadb" [alpine:mariadb]="mariadb mariadb-client"
  [rhel:postgresql]="postgresql-server|postgresql16-server|postgresql15-server" [suse:postgresql]="postgresql-server postgresql" [alpine:postgresql]="postgresql18 postgresql18-client|postgresql17|postgresql"
  [debian:redis]="redis-server" [rhel:redis]="redis|valkey|redis6" [fedora:redis]="valkey|redis" [arch:redis]="valkey" [suse:redis]="redis|valkey" [alpine:redis]="valkey|redis"
  [debian:sqlite]="sqlite3" [suse:sqlite]="sqlite3" [*:mongodb]="mongodb-org"
  [debian:php]="php-cli php-fpm php-mysql php-xml php-mbstring php-curl php-zip php-gd php-intl" [rhel:php]="php-cli php-fpm php-mysqlnd php-xml php-mbstring php-gd php-intl php-opcache"
  [suse:php]="php8-cli php8-fpm php8-mysql php8-mbstring php8-curl php8-zip php8-gd php8-intl php8-opcache" [arch:php]="php php-fpm php-gd php-intl"
  [alpine:php]="php85|php84|php83 php85-fpm|php84-fpm|php83-fpm php85-mysqli|php84-mysqli|php83-mysqli php85-mbstring|php84-mbstring|php83-mbstring php85-curl|php84-curl|php83-curl php85-session|php84-session|php83-session"
  [suse:composer]="php-composer2" [*:nodejs]="nodejs npm" [suse:nodejs]="nodejs-default|nodejs22|nodejs20 npm-default|npm22|npm20" [rhel:nodejs]="nodejs npm|nodejs-npm"
  [debian:python]="python3 python3-pip python3-venv pipx" [rhel:python]="python3 python3-pip pipx" [suse:python]="python3 python3-pip python3-pipx" [arch:python]="python python-pip python-pipx" [alpine:python]="python3 py3-pip pipx"
  [debian:golang]="golang-go" [suse:golang]="go" [arch:golang]="go" [alpine:golang]="go" [void:golang]="go"
  [debian:rust]="rustc cargo" [*:rust]="rust cargo" [arch:rust]="rust"
  [debian:java]="default-jdk-headless" [rhel:java]="java-25-openjdk-headless|java-21-openjdk-headless|java-17-openjdk-headless|java-21-amazon-corretto-headless" [suse:java]="java-21-openjdk-headless|java-25-openjdk-headless|java-17-openjdk-headless" [arch:java]="jdk-openjdk" [alpine:java]="openjdk25|openjdk21"
  [debian:ruby]="ruby-full" [*:dotnet]="dotnet-sdk-10.0|dotnet-sdk-8.0" [arch:dotnet]="dotnet-sdk" [alpine:dotnet]="dotnet10-sdk|dotnet9-sdk|dotnet8-sdk"
  [debian:lua]="lua5.4" [suse:lua]="lua54" [alpine:lua]="lua5.4"
  [debian:buildtools]="build-essential" [rhel:buildtools]="gcc gcc-c++ make" [suse:buildtools]="gcc gcc-c++ make" [arch:buildtools]="base-devel" [alpine:buildtools]="build-base" [void:buildtools]="base-devel"
  [debian:ninja]="ninja-build" [rhel:ninja]="ninja-build" [alpine:ninja]="ninja-is-really-ninja|samurai" [debian:pkgconfig]="pkg-config|pkgconf" [rhel:pkgconfig]="pkgconf-pkg-config" [*:pkgconfig]="pkgconf|pkg-config" [arch:gh]="github-cli" [alpine:gh]="github-cli"
  [debian:docker]="docker.io docker-compose-v2|docker-compose" [rhel:docker]="docker-ce docker-ce-cli containerd.io docker-compose-plugin" [fedora:docker]="moby-engine docker-compose|docker-compose-switch" [suse:docker]="docker docker-compose" [arch:docker]="docker docker-compose" [alpine:docker]="docker docker-cli-compose"
  [*:docker-ce]="docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin" [rhel:containerd]="containerd|containerd.io"
  [debian:lxc]="lxc" [debian:libvirt]="libvirt-daemon-system qemu-system-x86|qemu-system qemu-utils virtinst" [rhel:libvirt]="libvirt qemu-kvm virt-install" [suse:libvirt]="libvirt qemu-kvm|qemu virt-install" [arch:libvirt]="libvirt qemu-base virt-install dnsmasq" [alpine:libvirt]="libvirt-daemon qemu-system-x86_64 qemu-img virt-install"
  [debian:unbound]="unbound dns-root-data" [debian:aide]="aide aide-common"
  [debian:exim]="exim4-daemon-light" [debian:dovecot]="dovecot-imapd dovecot-lmtpd" [debian:opendkim]="opendkim opendkim-tools" [rhel:opendkim]="opendkim opendkim-tools" [alpine:opendkim]="opendkim opendkim-utils"
  [debian:bind]="bind9 bind9-utils" [alpine:bind]="bind bind-tools" [suse:bind]="bind" [debian:powerdns]="pdns-server" [rhel:powerdns]="pdns" [suse:powerdns]="pdns" [alpine:powerdns]="pdns" [arch:powerdns]="powerdns" [debian:knot]="knot" [alpine:unbound]="unbound"
  [debian:fail2ban]="fail2ban python3-systemd" [rhel:fail2ban]="fail2ban-server fail2ban" [rhel:auditd]="audit" [suse:auditd]="audit" [arch:auditd]="audit" [alpine:auditd]="audit"
  [debian:clamav]="clamav clamav-freshclam" [rhel:clamav]="clamav clamav-freshclam" [debian:openscap]="openscap-scanner ssg-base|openscap-utils" [rhel:openscap]="openscap-scanner scap-security-guide" [suse:openscap]="openscap-utils"
  [debian:prometheus]="prometheus" [rhel:prometheus]="golang-github-prometheus|prometheus" [suse:prometheus]="golang-github-prometheus-prometheus"
  [debian:node_exporter]="prometheus-node-exporter" [rhel:node_exporter]="golang-github-prometheus-node-exporter|node-exporter" [suse:node_exporter]="golang-github-prometheus-node_exporter" [arch:node_exporter]="prometheus-node-exporter" [alpine:node_exporter]="prometheus-node-exporter"
  [debian:borg]="borgbackup" [rhel:borg]="borgbackup" [suse:borg]="borgbackup" [arch:borg]="borg" [alpine:borg]="borgbackup"
  [debian:wireguard]="wireguard-tools" [*:wireguard]="wireguard-tools" [alpine:wireguard]="wireguard-tools" [debian:openvpn]="openvpn easy-rsa" [rhel:openvpn]="openvpn easy-rsa" [alpine:openvpn]="openvpn easy-rsa"
  [debian:strongswan]="strongswan strongswan-swanctl" [debian:nfs]="nfs-kernel-server" [rhel:nfs]="nfs-utils" [suse:nfs]="nfs-kernel-server" [arch:nfs]="nfs-utils" [alpine:nfs]="nfs-utils"
  [suse:vsftpd]="vsftpd" [debian:chrony]="chrony" [debian:smart]="smartmontools" [*:smart]="smartmontools"
  [debian:rabbitmq]="rabbitmq-server" [rhel:rabbitmq]="rabbitmq-server" [suse:rabbitmq]="rabbitmq-server" [arch:rabbitmq]="rabbitmq" [alpine:rabbitmq]="rabbitmq-server"
  [*:tshelp]="" [debian:logwatch]="logwatch" [debian:sshd]="openssh-server" [rhel:sshd]="openssh-server" [suse:sshd]="openssh-server|openssh" [*:sshd]="openssh"
  [debian:certbot]="certbot" [suse:certbot]="certbot|python3-certbot|python313-certbot" [rhel:certbot]="certbot" [debian:zram]="zram-tools|systemd-zram-generator" [rhel:zram]="zram-generator" [suse:zram]="zram-generator|systemd-zram-service" [arch:zram]="zram-generator" [alpine:zram]="zram-init"
  [arch:snmp]="net-snmp" [debian:lynis]="lynis" [debian:kubeadm]="kubeadm kubelet kubectl" [*:kubeadm]="kubeadm kubelet kubectl" [*:headscale]="headscale" [debian:rspamd]="rspamd" [debian:minio]="-" [alpine:minio]="minio" [debian:webdav]="apache2-utils"
)

# EN: Resolve logical name -> package tokens for this distribution.
# ID: Ubah nama logis -> daftar paket untuk distro ini.
pkg_name() {
  local n=$1 f=$FAMILY
  if [[ -n ${PKG[$f:$n]+x} ]]; then echo "${PKG[$f:$n]}"
  elif [[ $f == fedora && -n ${PKG[rhel:$n]+x} ]]; then echo "${PKG[rhel:$n]}"
  elif [[ -n ${PKG[*:$n]+x} ]]; then echo "${PKG[*:$n]}"
  else echo "$n"; fi
}

pkg_installed() {
  case $PM in
    apt) [[ $(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null) == installed ]] ;;
    dnf | yum | zypper) rpm -q --whatprovides "$1" >/dev/null 2>&1 ;;
    pacman) pacman -Q "$1" >/dev/null 2>&1 || pacman -Qg "$1" >/dev/null 2>&1 ;;
    apk) apk info -e "$1" >/dev/null 2>&1 ;;
    xbps) xbps-query "$1" >/dev/null 2>&1 ;;
    emerge) compgen -G "/var/db/pkg/*/$1-[0-9]*" >/dev/null ;;
    *) return 1 ;;
  esac
}
pkg_available() {
  local o
  case $PM in
    apt) o=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/{print $2}'); [[ -n $o && $o != "(none)" ]] ;;
    dnf | yum) o=$("$PM" -q list --available "$1" 2>/dev/null || true); [[ -n $o ]] ;;
    zypper) o=$(zypper -n -q search --match-exact "$1" 2>/dev/null || true); [[ $o == *"| $1 "* ]] ;;
    pacman) pacman -Si "$1" >/dev/null 2>&1 || pacman -Sg "$1" >/dev/null 2>&1 ;;
    apk) o=$(apk search -x "$1" 2>/dev/null || true); [[ -n $o ]] ;;
    xbps) xbps-query -R "$1" >/dev/null 2>&1 ;;
    emerge) [[ -n $(cap emerge --search "%^$1\$" | awk '/^\*/') ]] ;;
    *) return 1 ;;
  esac
}

PKG_INDEX_FRESH=0
pkg_update_index() {
  ((PKG_INDEX_FRESH)) && return 0
  case $PM in
    apt) run apt-get update ;;
    dnf | yum) run "$PM" -y makecache ;;
    zypper) run zypper --non-interactive refresh ;;
    # EN: Refreshing alone would create partial upgrades on Arch.
    # ID: Refresh saja akan memicu partial upgrade di Arch.
    pacman) info "Arch: package index is refreshed together with a full upgrade." ;;
    apk) run apk update ;;
    xbps) run xbps-install -S ;;
    emerge) run emerge --sync ;;
    *) err "No supported package manager."; return 1 ;;
  esac || { err "Package index refresh failed (network, repository or lock problem)."; return 1; }
  PKG_INDEX_FRESH=1
}

# EN: Resolve alternatives and split into installed / to install / missing.
# ID: Pilih alternatif dan pisahkan: terpasang / akan dipasang / tidak ada.
PKG_TODO=() PKG_HAVE=() PKG_MISSING=()
pkg_resolve() {
  local logical tok alt found; local -a alts
  PKG_TODO=() PKG_HAVE=() PKG_MISSING=()
  for logical in "$@"; do
    for tok in $(pkg_name "$logical"); do
      [[ $tok == - ]] && { PKG_MISSING+=("$logical"); continue; }
      IFS='|' read -ra alts <<<"$tok"; found=0
      for alt in "${alts[@]}"; do pkg_installed "$alt" && { PKG_HAVE+=("$alt"); found=1; break; }; done
      ((found)) && continue
      for alt in "${alts[@]}"; do pkg_available "$alt" && { PKG_TODO+=("$alt"); found=1; break; }; done
      ((found)) || PKG_MISSING+=("$tok")
    done
  done
  return 0
}

pkg_raw_install() {
  case $PM in
    apt) run env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get install -y --no-install-recommends -o Dpkg::Options::=--force-confold "$@" ;;
    dnf | yum) run "$PM" install -y "$@" ;;
    zypper) run zypper --non-interactive install --no-recommends "$@" ;;
    pacman) run pacman -S --needed --noconfirm "$@" ;;
    apk) run apk add "$@" ;;
    xbps) run xbps-install -y "$@" ;;
    emerge) run emerge --ask=n --noreplace "$@" ;;
    *) err "No supported package manager."; return 1 ;;
  esac
}

# pkg_install LOGICAL...  (returns 1 when nothing usable could be installed)
pkg_install() {
  ((IMMUTABLE)) && { err "Package installation blocked: $IMMUTABLE_WHY"; return "$E_DENIED"; }
  pkg_update_index || return 1
  pkg_resolve "$@"
  ((${#PKG_HAVE[@]})) && info "Already installed: ${PKG_HAVE[*]}"
  ((${#PKG_MISSING[@]})) && warn "Not available in the enabled repositories: ${PKG_MISSING[*]}"
  if [[ $PM == pacman ]] && ((${#PKG_MISSING[@]})) && ! compgen -G '/var/lib/pacman/sync/*.db' >/dev/null; then err "The pacman database was never synchronized. Run menu 02, Upgrade all packages (a refresh without upgrade is unsupported on Arch)."; return 1; fi
  if ((${#PKG_TODO[@]} == 0)); then
    # EN: A dry run does not refresh the index, so "unavailable" may be stale.
    # ID: Dry-run tidak me-refresh index, jadi "tidak tersedia" bisa usang.
    ((DRY_RUN)) && { note "[dry-run] The package index was not refreshed; availability is decided at install time."; return 0; }
    ((${#PKG_HAVE[@]} > 0)); return $?
  fi
  info "Installing: ${PKG_TODO[*]}"
  pkg_raw_install "${PKG_TODO[@]}" || { err "Package installation failed."; return 1; }
  ((DRY_RUN)) && return 0
  local p bad=0; for p in "${PKG_TODO[@]}"; do pkg_installed "$p" || { err "Not installed after transaction: $p"; bad=1; }; done
  return "$bad"
}
# EN: Install tools needed by an action, silently skipping when present.
# ID: Pasang tool yang dibutuhkan aksi, dilewati bila sudah ada.
need_tool() { has "$1" && return 0; info "Required tool '$1' is missing."; confirm_action "Install package '${2:-$1}'?" || return $?; pkg_install "${2:-$1}" && { ((DRY_RUN)) || has "$1"; }; }

package_remove() {
  case $PM in
    apt) run env DEBIAN_FRONTEND=noninteractive apt-get remove -y "$@" ;;
    dnf | yum) run "$PM" remove -y "$@" ;;
    zypper) run zypper --non-interactive remove "$@" ;;
    pacman) run pacman -R --noconfirm "$@" ;;
    apk) run apk del "$@" ;;
    xbps) run xbps-remove -y "$@" ;;
    emerge) run emerge --ask=n --depclean "$@" ;;
    *) return 1 ;;
  esac
}
package_update() {
  case $PM in
    apt) run env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get upgrade -y --with-new-pkgs -o Dpkg::Options::=--force-confold ;;
    dnf | yum) run "$PM" upgrade -y ;;
    zypper) if [[ $OS_ID == opensuse-tumbleweed ]]; then run zypper --non-interactive dup; else run zypper --non-interactive update; fi ;;
    pacman) run pacman -Syu --noconfirm ;;
    apk) run apk upgrade ;;
    xbps) run xbps-install -Su -y ;;
    emerge) run emerge --ask=n --update --deep --newuse @world ;;
    *) err "No supported package manager."; return 1 ;;
  esac
}
pkg_list() {
  case $PM in
    apt) dpkg-query -W -f='${Package}\t${Version}\n' ;;
    dnf | yum | zypper) rpm -qa --qf '%{NAME}\t%{VERSION}-%{RELEASE}\n' | sort ;;
    pacman) pacman -Q | tr ' ' '\t' ;;
    apk) apk info -v 2>/dev/null | sort ;;
    xbps) xbps-query -l | awk '{print $2}' ;;
    emerge) for d in /var/db/pkg/*/*; do echo "${d#/var/db/pkg/}"; done ;;
  esac
}
pkg_search() {
  case $PM in
    apt) apt-cache search -- "$1" ;; dnf | yum) "$PM" -q search "$1" ;; zypper) zypper -n search "$1" ;;
    pacman) pacman -Ss "$1" ;; apk) apk search -v "*$1*" ;; xbps) xbps-query -Rs "$1" ;; emerge) emerge --search "$1" ;;
  esac
}
pkg_info() {
  case $PM in
    apt) apt-cache show -- "$1" ;; dnf | yum) "$PM" -q info "$1" ;; zypper) zypper -n info "$1" ;;
    pacman) pacman -Qi "$1" 2>/dev/null || pacman -Si "$1" ;; apk) apk info -a "$1" ;; xbps) xbps-query -R "$1" ;; emerge) emerge --search "$1" ;;
  esac
}
pkg_owner() {
  case $PM in
    apt) dpkg -S "$1" ;; dnf | yum | zypper) rpm -qf "$1" ;; pacman) pacman -Qoq "$1" ;;
    apk) apk info -W "$1" ;; xbps) xbps-query -o "$1" ;; *) return 1 ;;
  esac >/dev/null 2>&1
}
pkg_clean() {
  case $PM in
    apt) run apt-get clean ;; dnf | yum) run "$PM" clean packages ;; zypper) run zypper clean ;;
    pacman) run pacman -Sc --noconfirm ;; apk) run apk cache clean || true ;; xbps) run xbps-remove -O ;; emerge) if has eclean-dist; then run eclean-dist; fi ;;
  esac
}
repos_list() {
  case $PM in
    apt) grep -rhE '^(deb|URIs:|Suites:|Signed-By:)' /etc/apt/sources.list /etc/apt/sources.list.d 2>/dev/null ;;
    dnf | yum) "$PM" -q repolist ;; zypper) zypper -n lr -u ;; pacman) grep -E '^\[|^(SigLevel|Include|Server)' /etc/pacman.conf ;;
    apk) grep -v '^#' /etc/apk/repositories ;; xbps) xbps-query -L ;; emerge) cap cat /etc/portage/repos.conf/*.conf ;;
  esac || true
}

# EN: Count pending security updates. Prints "N|source"; N=? when unknowable.
# ID: Hitung security update tertunda. Mencetak "N|sumber"; N=? bila tak diketahui.
pending_security() {
  local o n
  case $PM in
    apt)
      o=$(apt-get -s -o Debug::NoLocking=1 upgrade 2>/dev/null) || { echo "?|apt simulation failed"; return; }
      n=$(awk '/^Inst/ && /[Ss]ecurity/{c++} END{print c+0}' <<<"$o"); echo "$n|apt simulation against the local package index" ;;
    dnf | yum)
      o=$(with_timeout 90 "$PM" -q updateinfo list --security 2>/dev/null) || { echo "?|updateinfo unavailable"; return; }
      n=$(awk 'NF>=3 && !/^(Last|Name|Updating)/{c++} END{print c+0}' <<<"$o"); echo "$n|$PM updateinfo advisories" ;;
    zypper)
      o=$(with_timeout 90 zypper -n -q list-patches --category security 2>/dev/null) || { echo "?|zypper list-patches unavailable"; return; }
      n=$(awk -F'|' '/security/{c++} END{print c+0}' <<<"$o"); echo "$n|zypper security patches" ;;
    pacman) if has arch-audit; then n=$(cap arch-audit -u -q | wc -l); echo "$n|arch-audit"; else echo "?|install arch-audit for security metadata"; fi ;;
    *) echo "?|this package manager publishes no security metadata" ;;
  esac
}
pending_updates() {
  local o
  case $PM in
    apt) cap apt-get -s -o Debug::NoLocking=1 upgrade | awk '/^Inst/{c++} END{print c+0}' ;;
    dnf | yum) o=$(with_timeout 90 "$PM" -q check-update 2>/dev/null || true); awk 'NF==3{c++} /^Obsoleting/{exit} END{print c+0}' <<<"$o" ;;
    zypper) cap with_timeout 90 zypper -n -q list-updates | awk -F'|' '/^v/{c++} END{print c+0}' ;;
    pacman) cap pacman -Qu | awk 'END{print NR}' ;;
    apk) cap apk version -l '<' | awk 'NR>1{c++} END{print c+0}' ;;
    *) echo "?" ;;
  esac
}

# EN: Enable EPEL on RHEL rebuilds, where many tools live.
# ID: Aktifkan EPEL pada turunan RHEL, tempat banyak tool berada.
ensure_epel() {
  [[ $FAMILY == rhel ]] || return 0
  pkg_installed epel-release && return 0
  case $OS_ID in
    rocky | almalinux | centos | eurolinux) confirm_action "This needs the EPEL repository. Enable it from the distribution's own epel-release package?" || return $?; pkg_update_index && pkg_raw_install epel-release || return 1; PKG_INDEX_FRESH=0 ;;
    ol) confirm_action "Enable Oracle's EPEL repository?" || return $?; pkg_raw_install "oracle-epel-release-el$OS_MAJOR" || return 1; PKG_INDEX_FRESH=0 ;;
    *) info "EPEL is not enabled automatically on $OS_ID; follow https://docs.fedoraproject.org/en-US/epel/" ;;
  esac
}

###############################################################################
# SECTION 9. VENDOR REPOSITORIES WITH PINNED SIGNING KEYS
# EN: The key is downloaded to a temp file and its fingerprint must match the
#     pinned value before the repository is added. Signature checks stay on.
# ID: Key diunduh ke file sementara dan fingerprint-nya wajib cocok dengan
#     nilai yang dikunci sebelum repo ditambahkan. Verifikasi tetap aktif.
# Format: deb url|suite|component|deb key|rpm baseurl|rpm key|fingerprints
###############################################################################
declare -A VREPO=(
  [docker]="https://download.docker.com/linux/@DDIST@|@CODENAME@|stable|https://download.docker.com/linux/@DDIST@/gpg|https://download.docker.com/linux/@RDIST@/@MAJ@/\$basearch/stable|https://download.docker.com/linux/@RDIST@/gpg|9DC858229FC7DD38854AE2D88D81803C0EBFCD88 060A61C51B558A7F742B77AAC52FEB6B621E9F35"
  [caddy]="https://dl.cloudsmith.io/public/caddy/stable/deb/debian|any-version|main|https://dl.cloudsmith.io/public/caddy/stable/gpg.key|||65760C51EDEA2017CEA2CA15155B6D79CA56EA34"
  [hashicorp]="https://apt.releases.hashicorp.com|@CODENAME@|main|https://apt.releases.hashicorp.com/gpg|https://rpm.releases.hashicorp.com/@HDIST@/@MAJ@/\$basearch/stable|https://rpm.releases.hashicorp.com/gpg|D55C0D1AC78A8D8126CB631CFC9CA96ACA026560"
  [grafana]="https://apt.grafana.com|stable|main|https://apt.grafana.com/gpg.key|https://rpm.grafana.com|https://rpm.grafana.com/gpg.key|B53AE77BADB630A683046005963FA27710458545"
  [tailscale]="https://pkgs.tailscale.com/stable/@DDIST@|@CODENAME@|main|https://pkgs.tailscale.com/stable/@DDIST@/@CODENAME@.noarmor.gpg|https://pkgs.tailscale.com/stable/@TDIST@/\$basearch|https://pkgs.tailscale.com/stable/fedora/repo.gpg|2596A99EAAB33821893C0A79458CA832957F5868"
  [nodesource]="https://deb.nodesource.com/node_26.x|nodistro|main|https://deb.nodesource.com/gpgkey/nodesource.gpg.key|https://rpm.nodesource.com/pub_26.x/nodistro/nodejs/\$basearch|https://rpm.nodesource.com/gpgkey/ns-operations-public.key|6F71F525282841EEDAF851B42F59B5F99B1BE0B4 242B813831AF09562B6C46F76B88DA4E3AF28A14"
  [github-cli]="https://cli.github.com/packages|stable|main|https://cli.github.com/packages/githubcli-archive-keyring.gpg|https://cli.github.com/packages/rpm|https://cli.github.com/packages/githubcli-archive-keyring.gpg|2C6106201985B60E6C7AC87323F3D4EA75716059 7F38BBB59D064DBCB3D84D725612B36462313325"
  [mongodb]="https://repo.mongodb.org/apt/@DDIST@|@CODENAME@/mongodb-org/8.0|@MONGOCOMP@|https://pgp.mongodb.com/server-8.0.asc|https://repo.mongodb.org/yum/redhat/@MAJ@/mongodb-org/8.0/\$basearch/|https://pgp.mongodb.com/server-8.0.asc|4B0752C1BCA238C0B4EE14DC41DE058A4E7DCA05"
  [kubernetes]="https://pkgs.k8s.io/core:/stable:/v1.38/deb/|/||https://pkgs.k8s.io/core:/stable:/v1.38/deb/Release.key|https://pkgs.k8s.io/core:/stable:/v1.38/rpm/|https://pkgs.k8s.io/core:/stable:/v1.38/rpm/repodata/repomd.xml.key|DE15B14486CD377B9E876E1A234654DA9A296436"
  [trivy]="https://aquasecurity.github.io/trivy-repo/deb|generic|main|https://aquasecurity.github.io/trivy-repo/deb/public.key|https://aquasecurity.github.io/trivy-repo/rpm/releases/\$basearch/|https://aquasecurity.github.io/trivy-repo/rpm/public.key|825AD9036F7C850E6A6FED4935B8ACA44FD9CA9F"
  [crowdsec]="https://packagecloud.io/crowdsec/crowdsec/any|any|main|https://packagecloud.io/crowdsec/crowdsec/gpgkey|https://packagecloud.io/crowdsec/crowdsec/rpm_any/rpm_any/\$basearch|https://packagecloud.io/crowdsec/crowdsec/gpgkey|6A89E3C2303A901A889971D3376ED5326E93CD0C"
)
vendor_repo_add() {
  local id=$1 url suite comp dkey rurl rkey fprs ddist rdist hdist tdist mcomp keyurl t got f bad=0 pkgmgr=deb
  [[ -n ${VREPO[$id]+x} ]] || { err "Unknown vendor repository: $id"; return 1; }
  IFS='|' read -r url suite comp dkey rurl rkey fprs <<<"${VREPO[$id]}"
  case $FAMILY in debian) keyurl=$dkey ;; rhel | fedora) pkgmgr=rpm keyurl=$rkey ;; *) err "Vendor repository '$id' is only published for deb/rpm distributions."; return 1 ;; esac
  [[ $pkgmgr == rpm && -z $rurl ]] && { err "Vendor '$id' has no RPM repository."; return 1; }
  ddist=debian; [[ $OS_ID == ubuntu || " $OS_LIKE " == *" ubuntu "* ]] && ddist=ubuntu
  rdist=rhel hdist=RHEL tdist="rhel/$OS_MAJOR" mcomp=main
  [[ $OS_ID == fedora ]] && rdist=fedora hdist=fedora tdist=fedora
  [[ $OS_ID == amzn ]] && { hdist=AmazonLinux tdist="amazon-linux/2023"; [[ $id == docker ]] && { err "Docker publishes no repository for Amazon Linux; use the 'docker' distribution package."; return 1; }; }
  [[ $ddist == ubuntu ]] && mcomp=multiverse
  local s; for s in url suite comp keyurl rurl; do
    printf -v "$s" '%s' "$(D=$ddist R=$rdist H=$hdist T=$tdist M=$OS_MAJOR C=$OS_CODENAME O=$mcomp awk '{gsub(/@DDIST@/,ENVIRON["D"]);gsub(/@RDIST@/,ENVIRON["R"]);gsub(/@HDIST@/,ENVIRON["H"]);gsub(/@TDIST@/,ENVIRON["T"]);gsub(/@MAJ@/,ENVIRON["M"]);gsub(/@CODENAME@/,ENVIRON["C"]);gsub(/@MONGOCOMP@/,ENVIRON["O"]);print}' <<<"${!s}")"
  done
  plan "Add vendor repository '$id'" "Source|$([[ $pkgmgr == deb ]] && echo "$url $suite" || echo "$rurl")" "Key|$keyurl" "Pinned|$fprs" "Rollback|repository and key files are removed"
  confirm_action "Add this third-party repository?" || return $?
  need_tool curl || return 1
  if [[ $FAMILY == debian ]]; then need_tool gpg gnupg || return 1; pkg_installed ca-certificates || pkg_install ca-certificates || return 1; fi
  if ((DRY_RUN)); then note "[dry-run] would download the key, verify its fingerprint and write the repository file"; return 0; fi
  has gpg || { err "gpg is required to verify the signing key."; return 1; }
  tmp_file; t=$TMP_OUT
  curl -fsSL --proto '=https' --max-time 30 -o "$t" -- "$keyurl" || { err "Key download failed: $keyurl"; return 1; }
  tmp_dir; mkdir -p -m 0700 "$TMP_DIR/gpg"
  got=$(gpg --homedir "$TMP_DIR/gpg" --show-keys --with-colons "$t" 2>/dev/null | awk -F: '/^pub/{p=1} /^fpr/&&p{print $10;p=0}')
  [[ -n $got ]] || { err "No OpenPGP key found at $keyurl"; return 1; }
  for f in $got; do [[ " $fprs " == *" $f "* ]] || { err "Fingerprint mismatch: got $f"; bad=1; }; done
  ((bad)) && { err "Refusing to trust this repository."; return 1; }
  ok "Signing key verified: $(tr '\n' ' ' <<<"$got")"
  txn_begin "Add vendor repository $id" || return 1
  if [[ $pkgmgr == deb ]]; then
    local kf="/etc/apt/keyrings/allset-$id.gpg"
    gpg --homedir "$TMP_DIR/gpg" --dearmor <"$t" >"$t.gpg" 2>/dev/null
    [[ -s $t.gpg ]] || cp -- "$t" "$t.gpg"
    put_file "$kf" 0644 <"$t.gpg" || return 1
    echo "deb [arch=$(arch_deb) signed-by=$kf] $url $suite${comp:+ $comp}" | put_file "/etc/apt/sources.list.d/allset-$id.list" 0644 || return 1
  else
    local kf="/etc/pki/rpm-gpg/RPM-GPG-KEY-allset-$id"
    put_file "$kf" 0644 <"$t" || return 1
    printf '[allset-%s]\nname=%s (added by AllSet)\nbaseurl=%s\nenabled=1\ngpgcheck=1\ngpgkey=file://%s\n' "$id" "$id" "$rurl" "$kf" | put_file "/etc/yum.repos.d/allset-$id.repo" 0644 || return 1
  fi
  PKG_INDEX_FRESH=0
  pkg_update_index || return 1
  txn_commit
}

###############################################################################
# SECTION 10. SERVICE MANAGER ABSTRACTION
# EN: One interface over systemd, OpenRC, runit, SysVinit and dinit.
# ID: Satu antarmuka untuk systemd, OpenRC, runit, SysVinit, dan dinit.
###############################################################################
svc_exists() {
  case $INIT in
    systemd) systemctl cat "$1" >/dev/null 2>&1 ;;
    openrc | sysvinit) [[ -x /etc/init.d/$1 ]] ;;
    runit) [[ -d /etc/sv/$1 ]] ;;
    dinit) [[ -f /etc/dinit.d/$1 ]] ;;
    *) return 1 ;;
  esac
}
svc_active() {
  case $INIT in
    systemd) systemctl is-active --quiet "$1" 2>/dev/null ;;
    openrc) rc-service "$1" status >/dev/null 2>&1 ;;
    runit) [[ $(cap sv status "$1") == run:* ]] ;;
    sysvinit) service "$1" status >/dev/null 2>&1 ;;
    dinit) dinitctl is-started "$1" >/dev/null 2>&1 ;;
    *) return 1 ;;
  esac
}
svc_enabled() {
  case $INIT in
    systemd) systemctl is-enabled --quiet "$1" 2>/dev/null ;;
    openrc) [[ -n $(cap rc-update show default | awk -v s="$1" '$1==s') ]] ;;
    runit) [[ -L /var/service/$1 || -L /etc/service/$1 ]] ;;
    sysvinit) compgen -G "/etc/rc[2-5].d/S??$1" >/dev/null ;;
    dinit) [[ -L /etc/dinit.d/boot.d/$1 ]] ;;
    *) return 1 ;;
  esac
}
# svc ACTION NAME
svc() {
  local a=$1 n=$2
  case $INIT in
    systemd) run systemctl "$a" "$n" ;;
    openrc) case $a in enable) run rc-update add "$n" default ;; disable) run rc-update del "$n" default ;; daemon-reload) : ;; *) run rc-service "$n" "$a" ;; esac ;;
    runit) case $a in enable) run ln -s "/etc/sv/$n" /var/service/ ;; disable) run rm -f -- "/var/service/$n" ;; *) run sv "$a" "$n" ;; esac ;;
    sysvinit) case $a in enable | disable) if has update-rc.d; then run update-rc.d "$n" "$a"; elif has chkconfig; then run chkconfig "$n" "$([[ $a == enable ]] && echo on || echo off)"; else return 1; fi ;; *) run service "$n" "$a" ;; esac ;;
    dinit) case $a in reload) run dinitctl reload "$n" ;; *) run dinitctl "$a" "$n" ;; esac ;;
    *) ((DRY_RUN)) && { run service-manager "$a" "$n"; return 0; }
       warn "No running init system here (container?): cannot $a $n."; return 1 ;;
  esac
}
# EN: First existing service among candidates. / ID: Service pertama yang ada.
svc_find() { local s; for s in "$@"; do svc_exists "$s" && { echo "$s"; return 0; }; done; return 1; }
svc_reload_or_restart() {
  if [[ $INIT == systemd ]]; then run systemctl reload-or-restart "$1"; else svc reload "$1" || svc restart "$1"; fi
}
svc_enable_start() {
  [[ $INIT == none ]] && { ((DRY_RUN)) || warn "No init system detected: '$1' was installed but not started."; return 0; }
  svc_enabled "$1" || svc enable "$1" || warn "Could not enable $1 at boot."
  svc_active "$1" || svc start "$1" || { err "$1 failed to start."; svc_logs "$1" 15; return 1; }
  ((DRY_RUN)) && return 0
  sleep 1; if svc_active "$1"; then ok "$1 is running."; else err "$1 is not running."; svc_logs "$1" 15; return 1; fi
}
svc_logs() {
  local n=$1 c=${2:-40} f
  if [[ $INIT == systemd ]] && has journalctl; then cap journalctl -u "$n" -n "$c" --no-pager -o short-iso | redact; return 0; fi
  for f in "/var/log/$n/error.log" "/var/log/$n.log" "/var/log/$n/$n.log" /var/log/messages /var/log/syslog; do
    [[ -r $f ]] && { note "$f"; tail -n "$c" -- "$f" | redact; return 0; }
  done
  note "No log source found for $n."
}
svc_list_running() {
  case $INIT in
    systemd) cap systemctl list-units --type=service --state=running --no-legend --plain | awk '{sub(/\.service$/,"",$1);print $1}' ;;
    openrc) cap rc-status -f ini default | awk -F' *= *' '$2=="started"{print $1}' ;;
    runit) cap sv status /var/service/* | awk '/^run:/{sub(/:$/,"",$2);n=split($2,a,"/");print a[n]}' ;;
    sysvinit) cap service --status-all 2>/dev/null | awk '/\[ \+ \]/{print $4}' ;;
    dinit) cap dinitctl list | awk '/^\[[^]]*\+/{print $NF}' ;;
  esac
}

# EN: Process lookup by exact comm name through /proc (no procps needed).
# ID: Cari process berdasarkan nama comm lewat /proc (tanpa procps).
proc_running() {
  local re=$1 f c
  for f in /proc/[0-9]*/comm; do
    c=""; { read -r c <"$f"; } 2>/dev/null || continue
    [[ $c =~ ^($re)$ ]] && return 0
  done
  return 1
}

# EN: Listening sockets, normalized: "proto addr port process".
#     Falls back to /proc/net when ss/netstat are absent.
# ID: Socket yang listening, dinormalisasi: "proto addr port process".
#     Memakai /proc/net bila ss/netstat tidak ada.
LISTEN_CACHE="" LISTEN_AT=-1
hex_ip() {
  local h=$1 i out="" w
  if ((${#h} == 8)); then printf '%d.%d.%d.%d' "0x${h:6:2}" "0x${h:4:2}" "0x${h:2:2}" "0x${h:0:2}"; return; fi
  [[ $h == 00000000000000000000000000000000 ]] && { printf '::'; return; }
  [[ $h == 00000000000000000000000001000000 ]] && { printf '::1'; return; }
  for ((i = 0; i < 32; i += 8)); do w=${h:i:8}; out+="${w:6:2}${w:4:2}:${w:2:2}${w:0:2}:"; done
  printf '%s' "${out%:}"
}
listeners() {
  if ((LISTEN_AT >= 0 && SECONDS - LISTEN_AT < 5)); then printf '%s' "$LISTEN_CACHE"; return 0; fi
  local out="" f p want l st rest
  if has ss; then
    out=$(cap ss -H -lntup | awk '{a=$5; p=a; sub(/.*:/,"",p); sub(/:[^:]*$/,"",a); gsub(/[][]/,"",a); sub(/%.*/,"",a); if(a=="*")a="::"; n="-"; if(match($0,/\(\("[^"]+"/)) n=substr($0,RSTART+3,RLENGTH-4); print $1,a,p,n}')
  else
    for f in tcp tcp6 udp udp6; do
      [[ -r /proc/net/$f ]] || continue
      want=0A; [[ $f == udp* ]] && want=07
      while read -r _ l _ st rest; do
        [[ $st == "$want" ]] || continue
        p=$((16#${l##*:})); out+="${f%6} $(hex_ip "${l%%:*}") $p -"$'\n'
      done <"/proc/net/$f"
    done
  fi
  LISTEN_CACHE=$(sort -u <<<"$out" | awk 'NF==4'); LISTEN_CACHE+=$'\n'; LISTEN_AT=$SECONDS
  printf '%s' "$LISTEN_CACHE"
}
is_loopback() { [[ $1 == 127.* || $1 == ::1 || $1 == ::ffff:127.* ]]; }
# port_scope PORT [PROTO] -> none|local|public plus the bind addresses
port_scope() {
  local a scope=none addrs=""
  while read -r a; do
    [[ -n $a ]] || continue
    addrs+="${addrs:+,}$a"
    if is_loopback "$a"; then [[ $scope == none ]] && scope=local; else scope=public; fi
  done < <(listeners | awk -v p="$1" -v t="${2:-tcp}" '$1==t && $3==p{print $2}')
  echo "$scope ${addrs:--}"
}

###############################################################################
# SECTION 11. FINDINGS ENGINE, SCORING, REPORT EXPORT
# EN: Every check calls add_finding exactly once per conclusion. PASS, WARN,
#     FAIL, SKIPPED and UNKNOWN are distinct; UNKNOWN is never counted as PASS.
# ID: Setiap pemeriksaan memanggil add_finding untuk tiap kesimpulan. PASS,
#     WARN, FAIL, SKIPPED, UNKNOWN dibedakan; UNKNOWN tidak dihitung PASS.
###############################################################################
F_ID=() F_CAT=() F_STATUS=() F_SEV=() F_COMP=() F_TITLE=() F_EVID=() F_EXP=() F_ACT=() F_REC=() F_TIME=()
FINDINGS_LIVE=1
findings_reset() { F_ID=() F_CAT=() F_STATUS=() F_SEV=() F_COMP=() F_TITLE=() F_EVID=() F_EXP=() F_ACT=() F_REC=() F_TIME=(); }

# add_finding ID CATEGORY STATUS SEVERITY COMPONENT TITLE EVIDENCE [EXPECTED] [ACTUAL] [RECOMMENDATION]
add_finding() {
  local st=$3 sev=$4 col ts ev act
  [[ $st == PASS || $st == SKIPPED || $st == UNKNOWN ]] && sev=info
  ev=$(printf '%s' "${7:-}" | tr '\n\t' '; ' | tr -d '\000-\010\013-\037' | redact)
  act=$(printf '%s' "${9:-}" | tr '\n\t' '; ' | redact)
  printf -v ts '%(%Y-%m-%dT%H:%M:%S%z)T' -1
  F_ID+=("$1") F_CAT+=("$2") F_STATUS+=("$st") F_SEV+=("$sev") F_COMP+=("$5") F_TITLE+=("$6")
  F_EVID+=("${ev:0:600}") F_EXP+=("${8:-}") F_ACT+=("${act:0:300}") F_REC+=("${10:-}") F_TIME+=("$ts")
  ((FINDINGS_LIVE)) || return 0
  case $st in PASS) col=$C_G ;; WARN) col=$C_Y ;; FAIL) col=$C_R ;; *) col=$C_D ;; esac
  printf '%-10s %s%-8s%s %-9s %s\n' "$1" "$col" "$st" "$C_0" "$([[ $sev == info ]] || echo "$sev")" "$6"
  [[ -n $ev ]] && printf '           %s%s%s\n' "$C_D" "${ev:0:160}" "$C_0"
  [[ ($st == WARN || $st == FAIL) && -n ${10:-} ]] && printf '           -> %s\n' "${10}"
  return 0
}

count_findings() { # field value
  local i n=0
  for i in "${!F_ID[@]}"; do
    case $1 in status) [[ ${F_STATUS[$i]} == "$2" ]] && n=$((n + 1)) ;; sev) [[ ${F_SEV[$i]} == "$2" && ${F_STATUS[$i]} =~ ^(WARN|FAIL)$ ]] && n=$((n + 1)) ;; esac
  done
  echo "$n"
}
domain_of() {
  case $1 in
    ssh | firewall | filesystem | account | kernel | mac | updates | container | cloud) echo security ;;
    connectivity | dns) echo connectivity ;;
    system | service | storage) echo system ;;
    web | tls | database | systemd | cron) echo config ;;
    backup | monitoring | time) echo operations ;;
    *) echo security ;;
  esac
}
domain_title() {
  case $1 in security) echo "Security Posture" ;; connectivity) echo "Connectivity Health" ;; system) echo "System Health" ;; config) echo "Configuration Quality" ;; operations) echo "Operational Readiness" ;; esac
}
readonly DOMAINS="security connectivity system config operations"

# EN: score = 100 - sum(penalty), floor 0. critical 40, high 20, medium 8, low 3.
#     Repeats of one finding ID are capped at twice its penalty. coverage =
#     assessed checks / all checks. Prints "score coverage penalties", or n/a.
# ID: skor = 100 - total penalti, minimum 0. critical 40, high 20, medium 8,
#     low 3. ID temuan yang berulang dibatasi dua kali penalti. coverage =
#     check yang ternilai / semua check.
score_domain() {
  local d=$1 i pen=0 w ass=0 tot=0 id; local -A seen=()
  for i in "${!F_ID[@]}"; do
    [[ $(domain_of "${F_CAT[$i]}") == "$d" ]] || continue
    [[ ${F_STATUS[$i]} == SKIPPED ]] && continue
    tot=$((tot + 1)); [[ ${F_STATUS[$i]} == UNKNOWN ]] && continue
    ass=$((ass + 1)); [[ ${F_STATUS[$i]} == PASS ]] && continue
    case ${F_SEV[$i]} in critical) w=40 ;; high) w=20 ;; medium) w=8 ;; low) w=3 ;; *) w=0 ;; esac
    id=${F_ID[$i]}; seen[$id]=$((${seen[$id]:-0} + 1)); ((seen[$id] <= 2)) && pen=$((pen + w))
  done
  if ((ass == 0)); then echo "n/a 0 0"; return; fi
  echo "$((pen > 100 ? 0 : 100 - pen)) $((ass * 100 / tot)) $pen"
}

show_scores() {
  local d s c p col
  title "Scores"
  printf '  %-24s %-8s %-10s %s\n' DOMAIN SCORE COVERAGE "PENALTY POINTS"
  for d in $DOMAINS; do
    read -r s c p <<<"$(score_domain "$d")"
    col=$C_G; [[ $s == n/a ]] && col=$C_D || { ((s < 80)) && col=$C_Y; ((s < 50)) && col=$C_R; }
    printf '  %-24s %s%-8s%s %-10s %s\n' "$(domain_title "$d")" "$col" "$s" "$C_0" "$c%" "$p"
  done
  note "Method: 100 minus penalties (critical 40, high 20, medium 8, low 3; one finding ID counts at most twice)."
  note "Coverage is the share of checks that could be assessed. UNKNOWN lowers coverage, not the score."
  note "A high score is not proof that this server is secure."
}
show_summary() {
  printf '\n%sSummary:%s findings=%s critical=%s high=%s medium=%s low=%s | passed=%s skipped=%s unknown=%s\n' "$C_W" "$C_0" \
    "$(($(count_findings status WARN) + $(count_findings status FAIL)))" "$(count_findings sev critical)" "$(count_findings sev high)" "$(count_findings sev medium)" "$(count_findings sev low)" \
    "$(count_findings status PASS)" "$(count_findings status SKIPPED)" "$(count_findings status UNKNOWN)"
}

json_str() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}; s=${s//$'\t'/\\t}
  printf '"%s"' "$(printf '%s' "$s" | tr -d '\000-\037')"
}
html_esc() { local s=$1; s=${s//&/&amp;}; s=${s//</&lt;}; s=${s//>/&gt;}; s=${s//\"/&quot;}; printf '%s' "$s"; }
remediation_status() { case $1 in WARN | FAIL) echo open ;; PASS) echo not-required ;; *) echo not-assessed ;; esac; }
utf8_clean() { if has iconv; then iconv -f UTF-8 -t UTF-8 -c 2>/dev/null || true; else cat; fi; }

# EN: Pairs describing the host, reused by text, JSON and HTML output.
# ID: Pasangan data host, dipakai ulang untuk output text, JSON, dan HTML.
SYS_K=() SYS_V=()
collect_sysinfo() {
  SYS_K=() SYS_V=()
  _si() { SYS_K+=("$1"); SYS_V+=("$2"); }
  _si os "$OS_NAME"; _si os_id "$OS_ID"; _si os_version "${OS_VERSION:-n/a}"; _si family "$FAMILY"; _si support "$TIER"
  _si kernel "$KERNEL"; _si arch "$ARCH"; _si package_manager "$PM"; _si init "$INIT"; _si virtualization "$VIRT"
  _si container "$CONTAINER"; _si cloud "$CLOUD"; _si hostname "$(uname -n)"; _si cpu "$(cpu_model)"; _si cpu_threads "$(cpu_count)"
  _si memory "$(mem_summary)"; _si swap "$(swap_summary)"; _si root_disk "$(disk_summary /)"; _si uptime "$(uptime_h)"; _si load "$(loadavg)"
  _si firewall "$(fw_detect; echo "$FW_ACTIVE")"; _si reboot_required "$(reboot_needed && echo yes || echo no)"
}

emit_json() {
  local i d s c p sep="" ts
  printf -v ts '%(%Y-%m-%dT%H:%M:%S%z)T' -1
  { printf '{\n  "tool": {"name": "%s", "version": "%s", "author": "%s"},\n' "$APP_NAME" "$APP_VERSION" "$APP_AUTHOR"
    printf '  "report": %s,\n  "generated": "%s",\n  "privileged": %s,\n  "system": {' "$(json_str "$1")" "$ts" "$( ((IS_ROOT)) && echo true || echo false)"
    for i in "${!SYS_K[@]}"; do printf '%s\n    %s: %s' "$sep" "$(json_str "${SYS_K[$i]}")" "$(json_str "${SYS_V[$i]}")"; sep=,; done
    printf '\n  },\n  "summary": {"critical": %s, "high": %s, "medium": %s, "low": %s, "pass": %s, "warn": %s, "fail": %s, "skipped": %s, "unknown": %s},\n' \
      "$(count_findings sev critical)" "$(count_findings sev high)" "$(count_findings sev medium)" "$(count_findings sev low)" \
      "$(count_findings status PASS)" "$(count_findings status WARN)" "$(count_findings status FAIL)" "$(count_findings status SKIPPED)" "$(count_findings status UNKNOWN)"
    printf '  "scores": {'; sep=""
    for d in $DOMAINS; do read -r s c p <<<"$(score_domain "$d")"; [[ $s == n/a ]] && s=null; printf '%s\n    "%s": {"score": %s, "coverage_percent": %s, "penalty": %s}' "$sep" "$d" "$s" "$c" "$p"; sep=,; done
    printf '\n  },\n  "findings": ['; sep=""
    for i in "${!F_ID[@]}"; do
      printf '%s\n    {"id": %s, "category": %s, "status": "%s", "severity": "%s", "component": %s, "description": %s, "evidence": %s, "expected": %s, "actual": %s, "recommendation": %s, "remediation_status": "%s", "timestamp": "%s"}' "$sep" \
        "$(json_str "${F_ID[$i]}")" "$(json_str "${F_CAT[$i]}")" "${F_STATUS[$i]}" "${F_SEV[$i]}" "$(json_str "${F_COMP[$i]}")" "$(json_str "${F_TITLE[$i]}")" \
        "$(json_str "${F_EVID[$i]}")" "$(json_str "${F_EXP[$i]}")" "$(json_str "${F_ACT[$i]}")" "$(json_str "${F_REC[$i]}")" "$(remediation_status "${F_STATUS[$i]}")" "${F_TIME[$i]}"
      sep=,
    done
    printf '\n  ]\n}\n'; } | utf8_clean
}

emit_text() {
  local i s
  printf '%s %s report: %s\n' "$APP_NAME" "$APP_VERSION" "$1"
  printf 'Generated: %(%Y-%m-%d %H:%M:%S %z)T   Coded by %s\n\n' -1 "$APP_AUTHOR"
  for i in "${!SYS_K[@]}"; do printf '%-18s %s\n' "${SYS_K[$i]}" "${SYS_V[$i]}"; done
  printf '\n'; show_summary; show_scores
  for s in FAIL WARN UNKNOWN SKIPPED PASS; do
    for i in "${!F_ID[@]}"; do
      [[ ${F_STATUS[$i]} == "$s" ]] || continue
      printf '\n[%s] %s  %s  severity=%s  component=%s\n  Description:    %s\n  Evidence:       %s\n' "$s" "${F_ID[$i]}" "${F_CAT[$i]}" "${F_SEV[$i]}" "${F_COMP[$i]}" "${F_TITLE[$i]}" "${F_EVID[$i]:--}"
      [[ $s == FAIL || $s == WARN ]] && printf '  Expected:       %s\n  Actual:         %s\n  Recommendation: %s\n  Remediation:    %s\n  Time:           %s\n' "${F_EXP[$i]:--}" "${F_ACT[$i]:--}" "${F_REC[$i]:--}" "$(remediation_status "$s")" "${F_TIME[$i]}"
    done
  done
  return 0
}

emit_html() {
  local i d s c p st
  { cat <<'HTML'
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>AllSet - VPS report</title>
<style>
:root{color-scheme:light dark;--bg:#f6f7f9;--fg:#1c2430;--card:#fff;--line:#d9dee6;--mut:#5a6676}
@media(prefers-color-scheme:dark){:root{--bg:#12161c;--fg:#e4e9f0;--card:#1a2029;--line:#303946;--mut:#9aa7b8}}
body{font:15px/1.5 system-ui,sans-serif;background:var(--bg);color:var(--fg);margin:0;padding:24px;max-width:1200px;margin-inline:auto}
h1{font-size:24px;margin:0}h2{font-size:18px;margin:32px 0 8px}.mut{color:var(--mut)}
.wrap{overflow-x:auto;background:var(--card);border:1px solid var(--line);border-radius:6px}
table{border-collapse:collapse;width:100%}td,th{padding:8px 10px;border-bottom:1px solid var(--line);text-align:left;vertical-align:top}
td{overflow-wrap:anywhere}td:first-child{white-space:nowrap}tr:last-child td{border-bottom:0}
.PASS{color:#1a7f4b}.WARN{color:#a86200}.FAIL{color:#c22f2f}.UNKNOWN,.SKIPPED{color:var(--mut)}
@media(prefers-color-scheme:dark){.PASS{color:#5fd399}.WARN{color:#f2b04b}.FAIL{color:#ff8080}}b{font-weight:600}
</style></head><body>
HTML
    printf '<h1>AllSet - VPS: %s</h1><p class="mut">%s, version %s, coded by %s</p>\n' "$(html_esc "$1")" "$(printf '%(%Y-%m-%d %H:%M:%S %z)T' -1)" "$APP_VERSION" "$APP_AUTHOR"
    printf '<h2>System</h2><div class="wrap"><table>'
    for i in "${!SYS_K[@]}"; do printf '<tr><td>%s</td><td>%s</td></tr>' "$(html_esc "${SYS_K[$i]//_/ }")" "$(html_esc "${SYS_V[$i]}")"; done
    printf '</table></div>\n<h2>Scores</h2><div class="wrap"><table><tr><th>Domain</th><th>Score</th><th>Coverage</th><th>Penalty</th></tr>'
    for d in $DOMAINS; do read -r s c p <<<"$(score_domain "$d")"; printf '<tr><td>%s</td><td><b>%s</b></td><td>%s%%</td><td>%s</td></tr>' "$(domain_title "$d")" "$s" "$c" "$p"; done
    printf '</table></div><p class="mut">100 minus penalties: critical 40, high 20, medium 8, low 3; one finding ID counts at most twice. Unknown checks lower coverage. A high score is not proof that the server is secure.</p>\n'
    printf '<h2>Findings</h2><div class="wrap"><table><tr><th>ID</th><th>Result</th><th>Severity</th><th>Component</th><th>Description and evidence</th><th>Expected / actual</th><th>Recommendation</th></tr>\n'
    for st in FAIL WARN UNKNOWN SKIPPED PASS; do for i in "${!F_ID[@]}"; do
      [[ ${F_STATUS[$i]} == "$st" ]] || continue
      printf '<tr><td>%s</td><td class="%s"><b>%s</b></td><td>%s</td><td>%s</td><td>%s<br><span class="mut">%s</span></td><td>%s<br><span class="mut">%s</span></td><td>%s</td></tr>\n' \
        "$(html_esc "${F_ID[$i]}")" "$st" "$st" "${F_SEV[$i]}" "$(html_esc "${F_COMP[$i]}")" "$(html_esc "${F_TITLE[$i]}")" "$(html_esc "${F_EVID[$i]}")" "$(html_esc "${F_EXP[$i]}")" "$(html_esc "${F_ACT[$i]}")" "$(html_esc "${F_REC[$i]}")"
    done; done
    printf '</table></div></body></html>\n'; } | utf8_clean
}

# report_emit TITLE  -> writes to OUTPUT_FILE or to fd 3 (real stdout)
report_emit() {
  collect_sysinfo
  local fn="emit_$FORMAT"
  if [[ -n $OUTPUT_FILE ]]; then
    [[ -L $OUTPUT_FILE ]] && { err "Refusing to write a report through a symlink."; return 1; }
    tmp_file; local c0=$C_0; C_R="" C_G="" C_Y="" C_B="" C_C="" C_D="" C_W="" C_0=""
    "$fn" "$1" >"$TMP_OUT"; [[ -n $c0 ]] && init_colors
    ( umask 077; cat "$TMP_OUT" >"$OUTPUT_FILE" ) || { err "Cannot write $OUTPUT_FILE"; return 1; }
    chmod 0600 "$OUTPUT_FILE" 2>/dev/null || true
    ok "Report written: $OUTPUT_FILE"
  else "$fn" "$1" >&3; fi
}

###############################################################################
# SECTION 12. FIREWALL ENGINE
# EN: Backends: ufw, firewalld, nftables (own table "inet allset", other tables
#     are never touched) and iptables (single rules only). The active SSH port
#     is always preserved and enabling a policy arms an automatic rollback.
# ID: Backend: ufw, firewalld, nftables (tabel sendiri "inet allset", tabel
#     lain tidak disentuh), dan iptables (rule tunggal). Port SSH aktif selalu
#     dipertahankan dan pengaktifan policy memasang rollback otomatis.
###############################################################################
FW_ACTIVE="unknown" FW_ALL=""
readonly FW_RULES="/etc/allset-vps/firewall.rules" FW_NFT="/etc/allset-vps/firewall.nft"
fw_detect() {
  FW_ACTIVE=none FW_ALL=""
  local r
  if has ufw && { [[ $(cap ufw status) == *"Status: active"* ]] || { ((!IS_ROOT)) && grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; }; }; then FW_ALL+=" ufw"; fi
  if has firewall-cmd && [[ $(cap firewall-cmd --state 2>&1) == running ]]; then FW_ALL+=" firewalld"; fi
  if ((IS_ROOT)); then
    if has nft; then
      # EN: Look only at input hooks that are not owned by other managers.
      # ID: Hanya lihat hook input yang bukan milik manager lain.
      r=$(cap nft list ruleset | awk '/^table/{t=$2" "$3} /hook input/{if(t !~ /firewalld|libvirt|docker|podman|netavark|f2b|crowdsec/ && t !~ /^(ip|ip6) (filter|nat|mangle|raw|security)$/) print t}')
      [[ -n $r ]] && FW_ALL+=" nftables"
    fi
    if [[ $FW_ALL != *ufw* && $FW_ALL != *firewalld* ]] && has iptables; then
      r=$(cap iptables -S INPUT)
      [[ $r == *"-P INPUT DROP"* || $r == *"-j DROP"* || $r == *"-j REJECT"* ]] && FW_ALL+=" iptables"
    fi
  fi
  FW_ALL=$(trim "$FW_ALL"); FW_ACTIVE=${FW_ALL%% *}
  if [[ -z $FW_ACTIVE ]]; then ((IS_ROOT)) && FW_ACTIVE=none || FW_ACTIVE="unknown (needs root)"; fi
  return 0
}
fw_backend() {
  fw_detect
  if in_list "$FW_ACTIVE" ufw firewalld nftables iptables; then echo "$FW_ACTIVE"; return 0; fi
  [[ ${CFG[firewall_manager]} != auto ]] && { echo "${CFG[firewall_manager]}"; return 0; }
  if has ufw; then echo ufw; elif has firewall-cmd; then echo firewalld; elif has nft; then echo nftables; else
    case $FAMILY in debian) echo ufw ;; rhel | fedora | suse) echo firewalld ;; *) echo nftables ;; esac; fi
}
# EN: ports sshd really uses: live session, listeners, effective config.
# ID: port yang benar-benar dipakai sshd: sesi aktif, listener, config efektif.
ssh_ports() {
  { [[ -n $SSH_SERVER_PORT ]] && echo "$SSH_SERVER_PORT"
    listeners | awk '$1=="tcp" && $4 ~ /^(sshd|dropbear)/{print $3}'
    if has sshd; then sshd_effective | awk '$1=="port"{print $2}'; fi
    [[ -r /etc/ssh/sshd_config ]] && awk 'tolower($1)=="port"{print $2}' /etc/ssh/sshd_config
    true; } | sort -un | awk 'NF{f=1;print} END{if(!f)print 22}'
}
fw_guard() {
  ((IS_PROXMOX)) && { err "Proxmox VE detected: use the Proxmox firewall (pve-firewall). Host firewall changes are blocked."; return "$E_DENIED"; }
  if [[ $CONTAINER != no ]]; then warn "Running inside a container ($CONTAINER): rules only affect this network namespace, if permitted at all."; fi
  return 0
}

# fw_state PORT PROTO -> allowed|blocked|unknown
fw_state() {
  local p=$1 t=$2 o s z
  fw_detect
  case $FW_ACTIVE in
    none) echo allowed ;;
    ufw)
      o=$(cap ufw status verbose)
      if awk -v p="$p" -v t="$t" '($1==p||$1==p"/"t) && /ALLOW|LIMIT/{f=1} END{exit !f}' <<<"$o"; then echo allowed
      elif [[ $o == *"allow (incoming)"* ]]; then echo allowed; elif grep -Eq '^(OpenSSH|[A-Za-z].*)ALLOW' <<<"$o"; then echo unknown; else echo blocked; fi ;;
    firewalld)
      if [[ $(cap firewall-cmd --query-port="$p/$t") == yes ]]; then echo allowed; return; fi
      for s in $(cap firewall-cmd --list-services); do o=$(cap firewall-cmd --info-service="$s"); [[ " $(awk '/^  ports:/{$1="";print}' <<<"$o") " == *" $p/$t "* ]] && { echo allowed; return; }; done
      z=$(cap firewall-cmd --get-default-zone); if [[ $z == trusted ]]; then echo allowed; elif [[ -n $(cap firewall-cmd --list-rich-rules) ]]; then echo unknown; else echo blocked; fi ;;
    nftables)
      if [[ -n $(cap nft list table inet allset) && -r $FW_RULES ]]; then
        s=$(awk -v p="$p" -v t="$t" '$2==t && $3==p{print $1; exit}' "$FW_RULES"); case $s in allow | limit) echo allowed ;; *) echo blocked ;; esac
      else echo unknown; fi ;;
    iptables)
      o=$(cap iptables -S INPUT)
      if grep -Eq -- "-p $t .*--dport $p .*-j ACCEPT" <<<"$o"; then echo allowed; else echo unknown; fi ;;
    *) echo unknown ;;
  esac
}

fw_nft_render() {
  # EN: "add; delete; add" replaces only our table, atomically.
  # ID: "add; delete; add" mengganti hanya tabel milik kita, secara atomik.
  local a t p s m
  cat <<EOF
# Managed by AllSet - VPS. Source of truth: $FW_RULES
table inet allset
delete table inet allset
table inet allset {
  chain input {
    type filter hook input priority 10; policy drop;
    ct state established,related accept
    ct state invalid drop
    iif "lo" accept
    meta l4proto { 1, 58 } accept
    udp sport 67 udp dport 68 accept
    udp dport 546 ip6 saddr fe80::/10 accept
EOF
  while read -r a t p s; do
    [[ $a == allow || $a == deny || $a == limit ]] || continue
    m=""; if [[ $s != any ]]; then [[ $s == *:* ]] && m="ip6 saddr $s " || m="ip saddr $s "; fi
    case $a in
      allow) echo "    ${m}$t dport $p accept" ;; deny) echo "    ${m}$t dport $p drop" ;;
      limit) echo "    ${m}$t dport $p ct state new limit rate over 30/minute burst 10 packets drop"; echo "    ${m}$t dport $p accept" ;;
    esac
  done < <(awk '$1=="deny"' "$1"; awk '$1!="deny"' "$1")
  printf '  }\n}\n'
}
fw_nft_apply() { # rules-file-content on stdin
  local unit=/etc/systemd/system/allset-firewall.service r
  tmp_file; r=$TMP_OUT; cat >"$r"
  put_file "$FW_RULES" 0600 <"$r" || return 1
  fw_nft_render "$r" | put_file "$FW_NFT" 0600 || return 1
  if ((!DRY_RUN)); then nft -c -f "$FW_NFT" || { err "nftables rejected the ruleset."; return 1; }; fi
  if [[ $INIT == systemd ]]; then
    if [[ ! -f $unit ]]; then
      put_file "$unit" 0644 <<EOF
[Unit]
Description=AllSet - VPS nftables rules (table inet allset)
Before=network-pre.target
Wants=network-pre.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=$(command -v nft || echo /usr/sbin/nft) -f $FW_NFT
[Install]
WantedBy=multi-user.target
EOF
      run systemctl daemon-reload; run systemctl enable allset-firewall.service >/dev/null 2>&1 || warn "Could not enable allset-firewall.service at boot."
    fi
  elif [[ $INIT == openrc && -d /etc/local.d ]]; then
    printf '#!/bin/sh\nnft -f %s\n' "$FW_NFT" | put_file /etc/local.d/allset-firewall.start 0755; svc enable local || true
  else warn "Boot persistence is not configured for init '$INIT'."; fi
  run nft -f "$FW_NFT"
}
fw_txn_files() {
  local f
  case $1 in
    ufw) for f in /etc/ufw/user.rules /etc/ufw/user6.rules /etc/ufw/ufw.conf /etc/default/ufw; do [[ -e $f ]] && { backup_file "$f" || return 1; }; done; return 0 ;;
    firewalld) for f in /etc/firewalld/zones/*.xml /etc/firewalld/firewalld.conf; do backup_file "$f" || return 1; done
      f=/etc/firewalld/zones/$(cap firewall-cmd --get-default-zone).xml; [[ $f == /etc/firewalld/zones/.xml ]] && f=/etc/firewalld/zones/public.xml; backup_file "$f" ;;
  esac
}

# fw_rule allow|deny|limit PROTO PORT SOURCE   (inside a transaction)
fw_rule() {
  local a=$1 t=$2 p=$3 s=$4 b fam
  b=$(fw_backend)
  case $b in
    ufw)
      fw_txn_files ufw || return 1; txn_undo ufw reload
      if [[ $a == limit && $t != tcp ]]; then err "ufw limit supports tcp only."; return 1; fi
      if [[ $s == any ]]; then run_quiet ufw "$a" "$p/$t"; else run_quiet ufw "$a" proto "$t" from "$s" to any port "$p"; fi ;;
    firewalld)
      fw_txn_files firewalld || return 1; txn_undo firewall-cmd --reload
      local -a c=(firewall-cmd); [[ $FW_ACTIVE == firewalld ]] || c=(firewall-offline-cmd)
      fam=ipv4; [[ $s == *:* ]] && fam=ipv6
      local -a perm=(--permanent); [[ ${c[0]} == firewall-offline-cmd ]] && perm=()
      case $a in
        allow) if [[ $s == any ]]; then run_quiet "${c[@]}" "${perm[@]}" --add-port="$p/$t"; else run_quiet "${c[@]}" "${perm[@]}" --add-rich-rule="rule family=$fam source address=$s port port=$p protocol=$t accept"; fi ;;
        deny) if [[ $s == any ]]; then run_quiet "${c[@]}" "${perm[@]}" --add-rich-rule="rule port port=$p protocol=$t drop"; else run_quiet "${c[@]}" "${perm[@]}" --add-rich-rule="rule family=$fam source address=$s port port=$p protocol=$t drop"; fi ;;
        limit) run_quiet "${c[@]}" "${perm[@]}" --add-rich-rule="rule port port=$p protocol=$t accept limit value=30/m" ;;
      esac || return 1
      [[ ${c[0]} == firewall-cmd ]] && { run_quiet firewall-cmd --reload || return 1; }; return 0 ;;
    nftables)
      if [[ $FW_ACTIVE == nftables && -z $(cap nft list table inet allset) ]]; then err "An existing custom nftables ruleset is active. AllSet will not edit it; add the rule to your own configuration."; return "$E_DENIED"; fi
      if [[ -z $(cap nft list table inet allset) ]]; then err "The AllSet nftables firewall is not enabled yet: use 'Enable firewall' first."; return 1; fi
      txn_undo nft -f "$FW_NFT"
      { awk -v t="$t" -v p="$p" -v s="$s" '!($2==t && $3==p && $4==s)' "$FW_RULES"; echo "$a $t $p $s"; } | fw_nft_apply ;;
    iptables)
      [[ $a == limit ]] && { err "Rate limiting is implemented for ufw, firewalld and nftables."; return 1; }
      local tgt=ACCEPT ipt=iptables; [[ $a == deny ]] && tgt=DROP
      local -a src=(); [[ $s != any ]] && src=(-s "$s")
      for ipt in iptables ip6tables; do
        has "$ipt" || continue
        [[ $s != any ]] && { [[ $s == *:* && $ipt == iptables || $s != *:* && $ipt == ip6tables ]] && continue; }
        "$ipt" -C INPUT "${src[@]}" -p "$t" --dport "$p" -j "$tgt" 2>/dev/null && continue
        run "$ipt" -I INPUT 1 "${src[@]}" -p "$t" --dport "$p" -j "$tgt" || return 1
        txn_undo "$ipt" -D INPUT "${src[@]}" -p "$t" --dport "$p" -j "$tgt"
      done
      warn "iptables rule is active now. Persist it with your distribution's tool (netfilter-persistent save, service iptables save)." ;;
  esac
}
fw_ask() { ask FA_PORT port "Port" "${1:-}" v_port && ask FA_PROTO proto "Protocol (tcp/udp)" tcp v_proto && ask FA_SRC source "Source (any or CIDR)" any v_source; }
fw_is_ssh() { [[ $2 == tcp ]] && ssh_ports | grep -qx "$1"; }

act_fw_status() {
  fw_detect; title "Firewall status"
  kv "Active manager" "$FW_ACTIVE"; kv "All detected" "${FW_ALL:-none}"
  kv "Installed tools" "$(for x in ufw firewall-cmd nft iptables; do has $x && printf '%s ' "$x"; done)"
  kv "SSH ports to protect" "$(ssh_ports | tr '\n' ' ')"
  case $FW_ACTIVE in
    ufw) cap ufw status verbose ;; firewalld) cap firewall-cmd --list-all ;; nftables) cap nft list ruleset | limit_lines 120 ;;
    iptables) cap iptables -S; has ip6tables && { say "--- IPv6"; cap ip6tables -S; } ;; esac
  note "Only the host firewall is visible here. Provider firewalls / security groups must be checked in the provider console."
}
act_fw_allow() {
  fw_guard && fw_ask || return $?
  local a=allow; [[ ${1:-} == limit ]] && a=limit
  plan "$a $FA_PROTO/$FA_PORT from $FA_SRC" "Backend|$(fw_backend)" "Risk|the port becomes reachable for $FA_SRC" "Rollback|operation can be undone from menu 27"
  confirm_action "Apply this rule?" || return $?
  txn_begin "firewall $a $FA_PROTO/$FA_PORT from $FA_SRC" && fw_rule "$a" "$FA_PROTO" "$FA_PORT" "$FA_SRC" && txn_commit
}
act_fw_limit() { act_fw_allow limit; }
act_fw_deny() {
  fw_guard && fw_ask || return $?
  if fw_is_ssh "$FA_PORT" "$FA_PROTO"; then err "Port $FA_PORT is in use by SSH. Denying it could lock you out, refusing."; return "$E_DENIED"; fi
  confirm_action "Deny $FA_PROTO/$FA_PORT from $FA_SRC?" || return $?
  txn_begin "firewall deny $FA_PROTO/$FA_PORT from $FA_SRC" && fw_rule deny "$FA_PROTO" "$FA_PORT" "$FA_SRC" && txn_commit
}
act_fw_remove() {
  fw_guard && fw_ask || return $?
  local b; b=$(fw_backend)
  if fw_is_ssh "$FA_PORT" "$FA_PROTO"; then err "Refusing to remove access to the active SSH port $FA_PORT."; return "$E_DENIED"; fi
  confirm_action "Remove allow rules for $FA_PROTO/$FA_PORT from $FA_SRC ($b)?" || return $?
  txn_begin "firewall remove $FA_PROTO/$FA_PORT" || return 1
  case $b in
    ufw) fw_txn_files ufw || return 1; txn_undo ufw reload
      if [[ $FA_SRC == any ]]; then run ufw --force delete allow "$FA_PORT/$FA_PROTO"; else run ufw --force delete allow proto "$FA_PROTO" from "$FA_SRC" to any port "$FA_PORT"; fi || return 1 ;;
    firewalld) fw_txn_files firewalld || return 1; txn_undo firewall-cmd --reload
      if [[ $FA_SRC == any ]]; then run firewall-cmd --permanent --remove-port="$FA_PORT/$FA_PROTO"; else run firewall-cmd --permanent --remove-rich-rule="rule family=$([[ $FA_SRC == *:* ]] && echo ipv6 || echo ipv4) source address=$FA_SRC port port=$FA_PORT protocol=$FA_PROTO accept"; fi || return 1
      run firewall-cmd --reload || return 1 ;;
    nftables) [[ -r $FW_RULES ]] || { err "No AllSet nftables rules."; return 1; }
      txn_undo nft -f "$FW_NFT"
      awk -v t="$FA_PROTO" -v p="$FA_PORT" -v s="$FA_SRC" '!($2==t && $3==p && $4==s)' "$FW_RULES" | fw_nft_apply || return 1 ;;
    iptables) local x; for x in iptables ip6tables; do if has $x && $x -C INPUT -p "$FA_PROTO" --dport "$FA_PORT" -j ACCEPT 2>/dev/null; then run $x -D INPUT -p "$FA_PROTO" --dport "$FA_PORT" -j ACCEPT && txn_undo $x -I INPUT 1 -p "$FA_PROTO" --dport "$FA_PORT" -j ACCEPT; fi; done ;;
  esac
  txn_commit
}

# EN: Enable default-deny inbound while keeping SSH and chosen ports open.
# ID: Aktifkan default-deny inbound sambil menjaga SSH dan port pilihan.
fw_enable_with() { # "proto/port ..."
  local b p s ports; b=$(fw_backend); ports=$(ssh_ports)
  fw_detect
  if [[ $FW_ACTIVE == nftables && -z $(cap nft list table inet allset) ]]; then err "A custom nftables ruleset is already active; AllSet will not stack a second policy on it."; return "$E_DENIED"; fi
  if [[ $FW_ACTIVE == iptables ]]; then err "Custom iptables filtering is active. Manage single rules, or migrate deliberately."; return "$E_DENIED"; fi
  local exposed; exposed=$(listeners | awk '$2 !~ /^(127\.|::1)/{print $1"/"$3" ("$4")"}' | sort -u | tr '\n' ' ')
  plan "Enable host firewall with default-deny inbound" "Backend|$b" "Keep SSH|$(tr '\n' ' ' <<<"$ports")" "Allow|${1:-nothing else}" "Listening|${exposed:-none}" \
    "Risk|public services not listed under Allow become unreachable" "Outbound|stays allowed" "Rollback|automatic after ${CFG[rollback_seconds]}s unless confirmed from a new session"
  confirm_action "Enable the firewall now?" || return $?
  case $b in ufw) need_tool ufw ;; firewalld) need_tool firewall-cmd firewalld ;; nftables) need_tool nft nftables ;; esac || return 1
  txn_begin "enable firewall ($b)" || return 1
  case $b in
    ufw)
      fw_txn_files ufw || return 1
      if [[ $FW_ACTIVE == ufw ]]; then txn_undo ufw reload; else txn_undo ufw --force disable; fi
      for p in $ports; do run_quiet ufw allow "$p/tcp" || return 1; done
      for s in $1; do run_quiet ufw allow "${s#*/}/${s%/*}" || return 1; done
      run_quiet ufw default deny incoming && run_quiet ufw default allow outgoing || return 1
      txn_arm && run_quiet ufw --force enable || return 1 ;;
    firewalld)
      fw_txn_files firewalld || return 1
      local -a c=(firewall-offline-cmd); [[ $FW_ACTIVE == firewalld ]] && c=(firewall-cmd --permanent)
      for p in $ports; do run_quiet "${c[@]}" --add-port="$p/tcp" || return 1; done
      for s in $1; do run_quiet "${c[@]}" --add-port="${s#*/}/${s%/*}" || return 1; done
      if [[ $FW_ACTIVE == firewalld ]]; then txn_undo firewall-cmd --reload; txn_arm && run_quiet firewall-cmd --reload || return 1
      else txn_undo systemctl disable --now firewalld; txn_arm && svc enable firewalld && svc start firewalld || return 1; fi ;;
    nftables)
      if [[ -n $(cap nft list table inet allset) ]]; then txn_undo nft -f "$FW_NFT"; else txn_undo sh -c 'nft delete table inet allset 2>/dev/null; true'; [[ $INIT == systemd ]] && txn_undo sh -c 'systemctl disable allset-firewall.service >/dev/null 2>&1; rm -f /etc/systemd/system/multi-user.target.wants/allset-firewall.service; systemctl daemon-reload; true'; fi
      tmp_dir
      { if [[ -r $FW_RULES ]]; then cat "$FW_RULES"; fi; for p in $ports; do echo "allow tcp $p any"; done; for s in $1; do echo "allow ${s%/*} ${s#*/} any"; done; } | sort -u >"$TMP_DIR/rules"
      # EN: files must be recorded before the timer is sealed.
      # ID: file harus dicatat sebelum timer disegel.
      ((DRY_RUN)) || { backup_file "$FW_RULES"; backup_file "$FW_NFT"; [[ $INIT == systemd && ! -f /etc/systemd/system/allset-firewall.service ]] && backup_file /etc/systemd/system/allset-firewall.service; }
      txn_arm && fw_nft_apply <"$TMP_DIR/rules" || return 1 ;;
    *) err "Backend $b cannot be enabled automatically."; return 1 ;;
  esac
  ((DRY_RUN)) && { txn_commit; return 0; }
  fw_detect; [[ $FW_ALL == *"$b"* ]] || { err "Firewall did not become active."; return 1; }
  ok "Firewall is active ($FW_ALL)."
  txn_keep
}
act_fw_enable() {
  local extra; fw_guard || return $?
  v_portlist() { local x; [[ $1 == none ]] && return 0; for x in $1; do v_proto "${x%/*}" && v_port "${x#*/}" || return 1; done; }
  ask extra ports "Additional ports to allow, e.g. 'tcp/80 tcp/443' or none" none v_portlist || return $?
  [[ $extra == none ]] && extra=""
  fw_enable_with "$extra"
}
fw_preset_ports() {
  case $1 in
    web) echo "tcp/80 tcp/443" ;; database) echo "" ;; mail) echo "tcp/25 tcp/465 tcp/587 tcp/993" ;; dns) echo "tcp/53 udp/53" ;;
    vpn) echo "udp/51820" ;; ssh-only) echo "" ;; monitoring) echo "" ;; esac
}
act_fw_preset() {
  local p; fw_guard || return $?
  choose p preset "Preset" web database mail dns vpn ssh-only monitoring || return $?
  [[ $p == database || $p == monitoring ]] && info "This preset opens no public port on purpose. Allow trusted source networks with 'Allow port' + source CIDR."
  fw_enable_with "$(fw_preset_ports "$p")"
}
act_fw_backup() {
  local d; printf -v d '%s/firewall-%(%Y%m%d-%H%M%S)T.txt' "${CFG[backup_dir]}" -1
  ((DRY_RUN)) || ( umask 077; mkdir -p -- "${CFG[backup_dir]}" )
  { for x in "nft list ruleset" "iptables-save" "ip6tables-save" "ufw show added" "firewall-cmd --list-all-zones"; do has "${x%% *}" && { echo "### $x"; $x 2>&1 || true; }; done; } | atomic_write "$d" 0600 && { ((DRY_RUN)) || ok "Firewall rules exported: $d"; }
  note "To restore rules changed by AllSet use menu 27 (rollback)."
}
act_fw_conflicts() {
  fw_detect; title "Firewall conflict detection"
  local n; n=$(wc -w <<<"$FW_ALL"); kv "Active managers" "${FW_ALL:-none}"
  if ((n > 1)); then warn "More than one firewall manager is active; the effective policy is hard to predict. Keep one."; else ok "No competing firewall managers."; fi
  if [[ $FW_ACTIVE == ufw ]]; then
    cap ufw status | awk '/ALLOW|DENY|REJECT/{k=$1; a=($0~/ALLOW/)?"A":"D"; if((k in s) && s[k]!=a) print "   conflicting ufw rules for " k; s[k]=a}'
  fi
  if has docker && [[ $FW_ACTIVE == ufw || $FW_ACTIVE == nftables ]]; then warn "Docker publishes ports through its own forward/NAT rules; published container ports bypass $FW_ACTIVE input rules. Bind them to 127.0.0.1 if they must stay private."; fi
  return 0
}

###############################################################################
# SECTION 13. SYSTEM FACTS AND DISCOVERY
# EN: Read-only collectors used by the dashboard, reports and checks.
# ID: Pengumpul data read-only untuk dashboard, laporan, dan pemeriksaan.
###############################################################################
cpu_model() { awk -F': *' '/^(model name|Model|Hardware|cpu model)/{print $2; f=1; exit} END{if(!f) print "unknown"}' /proc/cpuinfo 2>/dev/null; }
cpu_count() { if has nproc; then nproc; else grep -c '^processor' /proc/cpuinfo; fi; }
mem_kb() { awk -v k="$1:" '$1==k{print $2; f=1} END{if(!f) print 0}' /proc/meminfo; }
mem_pct() { awk '/^MemTotal:/{t=$2}/^MemAvailable:/{a=$2} END{if(t) printf "%d",(t-a)*100/t; else print 0}' /proc/meminfo; }
mem_summary() { awk '/^MemTotal:/{t=$2}/^MemAvailable:/{a=$2} END{printf "%.1f / %.1f GiB (%d%%)",(t-a)/1048576,t/1048576,(t-a)*100/t}' /proc/meminfo; }
swap_summary() { awk '/^SwapTotal:/{t=$2}/^SwapFree:/{f=$2} END{if(!t) print "none"; else printf "%.1f / %.1f GiB (%d%%)",(t-f)/1048576,t/1048576,(t-f)*100/t}' /proc/meminfo; }
disk_pct() { cap df -P -- "$1" | awk 'NR==2{sub(/%/,"",$5);print $5}'; }
disk_summary() { cap df -P -k -- "$1" | awk 'NR==2{printf "%.1f / %.1f GiB (%s)",$3/1048576,$2/1048576,$5}'; }
uptime_h() { awk '{d=int($1/86400);h=int($1%86400/3600);m=int($1%3600/60);printf "%dd %dh %dm",d,h,m}' /proc/uptime; }
loadavg() { cut -d' ' -f1-3 /proc/loadavg; }
fqdn() { local f; f=$(cap hostname -f | first_line); [[ $f == *.* ]] && echo "$f" || echo "not configured"; }
private_ips() { if has ip; then cap ip -o addr show scope global | awk '{print $2"="$4}' | tr '\n' ' '; else cap hostname -I; fi; }
default_gw() { if has ip; then cap ip "$1" route show default | awk '/via/{for(i=1;i<NF;i++) if($i=="via"){print $(i+1); exit}}'; elif [[ $1 == -4 ]]; then local h; h=$(awk '$2=="00000000" && $3!="00000000"{print $3; exit}' /proc/net/route 2>/dev/null); [[ -n $h ]] && hex_ip "$h"; fi; return 0; }
default_dev() { if has ip; then cap ip "$1" route show default | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}'; elif [[ $1 == -4 ]]; then awk '$2=="00000000"{print $1; exit}' /proc/net/route 2>/dev/null; fi; return 0; }
resolv_servers() { awk '$1=="nameserver"{print $2}' /etc/resolv.conf 2>/dev/null || true; }

reboot_needed() {
  [[ -f /run/reboot-required || -f /var/run/reboot-required ]] && return 0
  [[ $CONTAINER == no ]] || return 1
  if has needs-restarting && ! needs-restarting -r >/dev/null 2>&1; then return 0; fi
  # EN: Modules of the running kernel vanished after an upgrade.
  # ID: Modul kernel yang berjalan sudah hilang setelah upgrade.
  [[ -d /lib/modules && ! -d /lib/modules/$KERNEL ]] && compgen -G '/lib/modules/*/kernel' >/dev/null && return 0
  return 1
}

PUB4="" PUB6="" PUB_DONE=0
# EN: Public IP lookup, optional, with timeout and fallback endpoints.
# ID: Cek IP publik, opsional, dengan timeout dan endpoint cadangan.
public_ip() {
  local v=$1 u r t=${2:-3}
  has curl || return 1
  for u in ${CFG[ip_endpoints]}; do
    r=$(curl "-$v" -fsS --max-time "$t" -- "$u" 2>/dev/null | awk 'NR==1{print $1}') || continue
    if [[ $v == 4 ]] && v_ipv4 "$r"; then echo "$r"; return 0; fi
    if [[ $v == 6 ]] && v_ipv6 "$r"; then echo "$r"; return 0; fi
  done
  return 1
}
load_public_ips() {
  ((PUB_DONE)) && return 0
  PUB_DONE=1
  [[ ${CFG[public_ip_lookup]} == yes ]] || return 0
  [[ -n $(default_gw -4)$(default_dev -4) ]] && PUB4=$(public_ip 4 2 || true)
  [[ -n $(default_dev -6) ]] && PUB6=$(public_ip 6 2 || true)
  return 0
}

# EN: Known software: id|binaries|service candidates|process regex|ports|group
# ID: Software dikenal: id|binary|kandidat service|regex process|port|grup
readonly KNOWN_SW="nginx|nginx|nginx|nginx|80 443|web
apache|apache2 httpd|apache2 httpd|apache2|httpd|80 443|web
caddy|caddy|caddy|caddy|80 443|web
haproxy|haproxy|haproxy|haproxy|80 443|web
lighttpd|lighttpd|lighttpd|lighttpd|80 443|web
openlitespeed|/usr/local/lsws/bin/lswsctrl|lshttpd lsws|litespeed|openlitespeed|8088 7080|web
traefik|traefik|traefik|traefik|80 443|web
mysql|mysqld|mysql mysqld|mysqld|3306|database
mariadb|mariadbd|mariadb|mariadbd|3306|database
postgresql|postgres psql|postgresql|postgres|5432|database
redis|redis-server valkey-server|redis-server redis valkey|redis-server|valkey-server|6379|database
mongodb|mongod|mongod|mongod|27017|database
memcached|memcached|memcached|memcached|11211|database
docker|dockerd docker|docker|dockerd|-|container
podman|podman|podman|podman|-|container
containerd|containerd|containerd|containerd|-|container
postfix|postfix|postfix|master|25 587 465|mail
exim|exim4 exim|exim4 exim|exim4|exim|25|mail
dovecot|dovecot|dovecot|dovecot|143 993|mail
bind|named|named bind9|named|53|dns
unbound|unbound|unbound|unbound|53|dns
dnsmasq|dnsmasq|dnsmasq|dnsmasq|53|dns
openssh|sshd|sshd ssh|sshd|22|ssh
fail2ban|fail2ban-client|fail2ban|fail2ban-server|-|security
crowdsec|crowdsec cscli|crowdsec|crowdsec|8080|security
prometheus|prometheus|prometheus|prometheus|9090|monitoring
grafana|grafana-server grafana|grafana-server|grafana-server|grafana|3000|monitoring
node_exporter|node_exporter prometheus-node-exporter|prometheus-node-exporter node_exporter node-exporter|prometheus-node.*|node_exporter|9100|monitoring
netdata|netdata|netdata|netdata|19999|monitoring"
# EN: The regex column may itself contain "|", so parse from both ends.
# ID: Kolom regex bisa berisi "|", jadi parsing dilakukan dari dua ujung.
sw_parse() {
  local l=$1
  SW_ID=${l%%|*}; l=${l#*|}; SW_BINS=${l%%|*}; l=${l#*|}; SW_SVCS=${l%%|*}; l=${l#*|}
  SW_GROUP=${l##*|}; l=${l%|*}; SW_PORTS=${l##*|}; SW_RE=${l%|*}
}
sw_installed() { local b; for b in $SW_BINS; do has "$b" && return 0; [[ $b == /* && -x $b ]] && return 0; done; return 1; }
sw_state() { # -> running|stopped|installed
  local s; s=$(svc_find $SW_SVCS || true)
  if proc_running "$SW_RE" || { [[ -n $s ]] && svc_active "$s"; }; then echo running; elif [[ -n $s ]]; then echo stopped; else echo installed; fi
}
sw_group_summary() { # group -> "nginx(running) ..."
  local l out=""
  while IFS= read -r l; do sw_parse "$l"; [[ $SW_GROUP == "$1" ]] && sw_installed && out+="$SW_ID($(sw_state)) "; done <<<"$KNOWN_SW"
  echo "${out:-none}"
}
sw_get() { local l; while IFS= read -r l; do [[ $l == "$1|"* ]] && { sw_parse "$l"; return 0; }; done <<<"$KNOWN_SW"; return 1; }

mac_status() {
  if has getenforce; then echo "SELinux $(cap getenforce)"
  elif [[ -d /sys/fs/selinux && -e /sys/fs/selinux/enforce ]]; then [[ $(cat /sys/fs/selinux/enforce) == 1 ]] && echo "SELinux Enforcing" || echo "SELinux Permissive"
  elif [[ $(cap cat /sys/module/apparmor/parameters/enabled) == Y ]]; then
    if [[ -r /sys/kernel/security/apparmor/profiles ]]; then echo "AppArmor enabled ($(grep -c '(enforce)' /sys/kernel/security/apparmor/profiles || true) enforcing profiles)"; else echo "AppArmor enabled"; fi
  else echo "none active"; fi
}

show_banner() {
  printf '%s' "$C_W$C_C"
  cat <<'EOF'
===============================================
              ALLSET - VPS
       UNIVERSAL SERVER MANAGEMENT TOOLKIT
===============================================
EOF
  printf '%s v%s | Coded by %s | %s\n' "$C_0" "$APP_VERSION" "$APP_AUTHOR" "$APP_URL"
  ((DRY_RUN)) && printf '%s  DRY-RUN MODE: no changes will be made%s\n' "$C_Y" "$C_0"
  return 0
}
show_system_info() {
  local col=$C_G; load_public_ips; fw_detect
  [[ $TIER == "FULL SUPPORT" ]] || col=$C_Y
  hr
  kv "OS" "$OS_NAME"; kv "Kernel / Arch" "$KERNEL / $ARCH"
  printf '  %-24s %s%s%s %s\n' "AllSet support" "$col" "$TIER" "$C_0" "${TIER_NOTE:+($TIER_NOTE)}"
  kv "Hostname / FQDN" "$(uname -n) / $(fqdn)"
  kv "Public IPv4 / IPv6" "${PUB4:-not discovered} / ${PUB6:-not discovered}"
  kv "Interface addresses" "$(private_ips)"
  kv "CPU" "$(cpu_model) x$(cpu_count)"; kv "RAM / Swap" "$(mem_summary) / $(swap_summary)"; kv "Disk /" "$(disk_summary /)"
  kv "Uptime / Load" "$(uptime_h) / $(loadavg)"; kv "Virtualization / Init" "$VIRT, container=$CONTAINER / $INIT"
  [[ $CLOUD == none ]] || kv "Cloud" "$CLOUD"
  kv "Firewall" "$FW_ACTIVE"
  kv "SSH" "$(sw_group_summary ssh)$( ((SSH_SESSION)) && echo ' - you are connected over SSH')"
  kv "Web servers" "$(sw_group_summary web)"; kv "Databases" "$(sw_group_summary database)"; kv "Containers" "$(sw_group_summary container)"
  kv "Security framework" "$(mac_status); $(sw_group_summary security)"
  if reboot_needed; then printf '  %-24s %sREBOOT REQUIRED%s\n' "Pending reboot" "$C_Y" "$C_0"; else kv "Pending reboot" no; fi
  hr
  ((IS_ROOT)) || warn "Not running as root: changes are disabled and some checks report UNKNOWN."
  [[ $OS_ID == kali ]] && warn "Kali Linux is not a general-purpose production server distribution."
  return 0
}

act_sys_hardware() {
  title "Hardware"
  kv "CPU model" "$(cpu_model)"; kv "CPU threads" "$(cpu_count)"; kv "Architecture" "$ARCH"
  has lscpu && cap lscpu | awk -F': *' '/^(Socket|Core|Thread|CPU max MHz|CPU MHz|Virtualization|L3 cache)/{printf "  %-24s %s\n",$1,$2}'
  kv "RAM" "$(mem_summary)"; kv "Swap" "$(swap_summary)"; kv "Virtualization" "$VIRT (container: $CONTAINER)"
  if ((IS_ROOT)) && has dmidecode; then kv "System" "$(cap dmidecode -s system-manufacturer | first_line) $(cap dmidecode -s system-product-name | first_line)"; fi
  title "Block devices"; if has lsblk; then cap lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINT,MODEL; else cat /proc/partitions; fi
  title "Filesystems"; df -hP 2>/dev/null | awk 'NR==1 || $1 !~ /^(tmpfs|devtmpfs|udev|shm)$/'
  title "RAID / LVM"
  if grep -q '^md' /proc/mdstat 2>/dev/null; then cat /proc/mdstat; else note "No software RAID arrays."; fi
  if has pvs && ((IS_ROOT)); then cap pvs; cap vgs; cap lvs; else note "LVM tools not present or not root."; fi
  title "Network hardware"
  local i; for i in /sys/class/net/*; do kv "${i##*/}" "mac=$(cap cat "$i/address") state=$(cap cat "$i/operstate") mtu=$(cap cat "$i/mtu") speed=$(cap cat "$i/speed")"; done
  if has lspci; then title "PCI devices"; cap lspci | limit_lines 25; fi
  return 0
}
act_sys_software() {
  local l; title "Software inventory"
  kv "Package manager" "$PM"; kv "Installed packages" "$(cap pkg_list | wc -l)"
  title "Known services"; printf '  %-16s %-12s %-10s %s\n' NAME GROUP STATE "EXPECTED PORTS"
  while IFS= read -r l; do sw_parse "$l"; sw_installed && printf '  %-16s %-12s %-10s %s\n' "$SW_ID" "$SW_GROUP" "$(sw_state)" "$SW_PORTS"; done <<<"$KNOWN_SW"
  title "Runtimes"; act_rt_versions
  title "Backup utilities"; for l in rsync restic borg tar; do has $l && kv "$l" "$(command -v $l)"; done
  title "Repositories"; repos_list | limit_lines 40
  title "Running services"; svc_list_running | paste -sd' ' - | fold -sw 78
  return 0
}
act_sys_packages() { title "Installed packages"; if ((NON_INTERACTIVE)) || ! has less || [[ ! -t 1 ]]; then pkg_list; else pkg_list | less -FRX || true; fi; }
act_sys_network() {
  title "Interfaces"; if has ip; then cap ip -br addr; else act_sys_ifaces_fallback; fi
  title "Routes"; if has ip; then cap ip -4 route; cap ip -6 route | limit_lines 20; else cat /proc/net/route; fi
  title "DNS resolver"; cap grep -v '^#' /etc/resolv.conf; has resolvectl && cap resolvectl status | limit_lines 15
  title "Listening sockets"; printf '  %-5s %-40s %-6s %s\n' PROTO ADDRESS PORT PROCESS; listeners | awk '{printf "  %-5s %-40s %-6s %s\n",$1,$2,$3,$4}'
  title "Established TCP connections"; if has ss; then cap ss -Hnt state established | limit_lines 25; else awk '$4=="01"{c++} END{print "  " c+0 " (install iproute2 for details)"}' /proc/net/tcp; fi
  title "Special interfaces"
  if has ip; then local t o; for t in bridge vlan wireguard tun bond; do o=$(cap ip -br link show type $t | awk '{print $1}' | tr '\n' ' '); [[ -n $o ]] && kv "$t" "$o"; done; fi
  return 0
}
act_sys_ifaces_fallback() { local i; for i in /sys/class/net/*; do kv "${i##*/}" "$(cap cat "$i/operstate")"; done; }
act_sys_compat() {
  title "Compatibility"
  kv "Platform" "$OS_NAME"; kv "Tier" "$TIER"; kv "Reason" "${TIER_NOTE:-covered by the release test matrix}"
  printf '\n  %-6s %-46s %s\n' MENU MODULE SUPPORT
  local m; for m in "${MENU_ORDER[@]}"; do printf '  %-6s %-46s %s\n' "[$m]" "${MENU_TITLE[$m]}" "$(module_support "$m")"; done
}
# EN: Per-module support derived from tier plus missing platform capabilities.
# ID: Dukungan per modul berdasarkan tier dan kemampuan platform yang kurang.
module_support() {
  local m=$1
  ((IMMUTABLE)) && { [[ " 01 11 12 13 28 29 30 " == *" $m "* ]] && echo "READ-ONLY SUPPORT" || echo "READ-ONLY SUPPORT (changes blocked)"; return; }
  [[ $PM == none ]] && { echo "READ-ONLY SUPPORT"; return; }
  if ((IS_PROXMOX)) && [[ " 09 06 " == *" $m "* ]]; then echo "READ-ONLY SUPPORT (Proxmox safeguard)"; return; fi
  if [[ $INIT == none && " 03 04 06 07 08 14 21 25 " == *" $m "* ]]; then echo "PARTIAL SUPPORT (no init system)"; return; fi
  if [[ $CONTAINER != no && " 09 10 16 19 " == *" $m "* ]]; then echo "PARTIAL SUPPORT (container)"; return; fi
  case $m in 06 | 07 | 08 | 13 | 18 | 25) [[ $TIER == "FULL SUPPORT" ]] && { echo "PARTIAL SUPPORT (see FEATURE-MATRIX)"; return; } ;; esac
  echo "$TIER"
}
act_sys_cloud() {
  title "Cloud / VPS provider diagnostics (read-only)"
  kv "Detected provider" "$CLOUD"; kv "DMI vendor" "$(cap cat /sys/class/dmi/id/sys_vendor)"; kv "DMI product" "$(cap cat /sys/class/dmi/id/product_name)"
  if has cloud-init; then kv "cloud-init" "$(cap cloud-init status | tr '\n' ' ')"; kv "Data source" "$(cap cat /var/lib/cloud/instance/datasource)"; else kv "cloud-init" "not installed"; fi
  if has curl; then
    local c; c=$(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' --max-time 2 http://169.254.169.254/ 2>/dev/null || true)
    case $c in 000 | "") kv "Metadata service" "no answer at 169.254.169.254" ;; *) kv "Metadata service" "answers with HTTP $c (contents were not requested)" ;; esac
  fi
  load_public_ips; kv "Public IPv4" "${PUB4:-unknown}"
  if [[ -n $PUB4 ]]; then
    kv "Reverse DNS" "$(dns_ptr "$PUB4" | tr '\n' ' ')"
    if [[ $(private_ips) == *"$PUB4"* ]]; then kv "Address model" "public IP is bound directly to an interface"; else kv "Address model" "1:1 NAT or shared egress: bind services to the interface address, not the public one"; fi
  fi
  kv "CPU steal" "$(awk '/^cpu /{t=0;for(i=2;i<=9;i++)t+=$i; printf "%.2f%% since boot",$9*100/t}' /proc/stat)"
  has rclone && kv "Cloud storage" "rclone installed"; has aws && kv "AWS CLI" "installed"
  note "Provider firewalls, security groups and network ACLs are NOT ASSESSED: they need access to the provider control plane."
}

###############################################################################
# SECTION 14. CONNECTIVITY AND NETWORK DIAGNOSTICS ENGINE
# EN: Probes classify *why* something fails: refused, timeout, reset, routing,
#     DNS, TLS. Results are findings with evidence.
# ID: Probe mengklasifikasikan *penyebab* kegagalan: refused, timeout, reset,
#     routing, DNS, TLS. Hasilnya berupa temuan dengan bukti.
###############################################################################

# tcp_probe HOST PORT [TIMEOUT] -> sets TCP_RESULT, TCP_MS
TCP_RESULT="" TCP_MS=""
tcp_probe() {
  local h=$1 p=$2 t=${3:-${CFG[timeout]}} e rc=0 a b
  has timeout || { TCP_RESULT="unknown"; return 1; }
  a=${EPOCHREALTIME:-}; a=${a//[.,]/}
  # EN: host and port travel as arguments, never as code.
  # ID: host dan port dikirim sebagai argumen, bukan sebagai kode.
  # shellcheck disable=SC2016
  e=$(timeout "$t" bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$h" "$p" 2>&1) || rc=$?
  b=${EPOCHREALTIME:-}; b=${b//[.,]/}; TCP_MS=""; [[ -n $a && -n $b ]] && TCP_MS=$(((b - a) / 1000))
  case $rc:$e in
    0:*) TCP_RESULT=open ;; 124:* | 143:*) TCP_RESULT=timeout ;;
    *refused*) TCP_RESULT=refused ;; *"No route"*) TCP_RESULT=no-route ;; *"etwork is unreachable"* | *"annot assign"*) TCP_RESULT=net-unreachable ;;
    *"reset by peer"*) TCP_RESULT=reset ;; *"not known"* | *"ame resolution"* | *"No address"* | *"invalid"*) TCP_RESULT=dns-failure ;; *"timed out"*) TCP_RESULT=timeout ;;
    *prohibited* | *"ermission denied"*) TCP_RESULT=prohibited ;; *) TCP_RESULT=error ;;
  esac
  [[ $TCP_RESULT == open ]]
}
tcp_explain() {
  case $1 in
    open) echo "TCP handshake completed" ;;
    refused) echo "Host answered with RST: reachable, but nothing listens on that port or a firewall rejects it" ;;
    timeout) echo "No answer: packets are dropped by a firewall (host, network or provider), or the host is down" ;;
    reset) echo "Connection was reset during setup, typical for middleboxes or access control" ;;
    no-route) echo "ICMP host unreachable or REJECT rule: routing problem or filtering" ;;
    net-unreachable) echo "The local system has no route for this address family" ;;
    dns-failure) echo "The hostname could not be resolved" ;;
    prohibited) echo "Blocked by local policy or an administratively prohibited reply" ;;
    *) echo "Unclassified failure" ;;
  esac
}

# dns_query TYPE NAME [SERVER] -> records, rc 0 when an answer exists
DNS_STATUS=""
dns_query() {
  local t=$1 n=$2 s=${3:-} o tmo=${CFG[timeout]}
  if has dig; then
    o=$(dig +time="$((tmo > 3 ? 3 : tmo))" +tries=1 +noall +comments +answer ${s:+"@$s"} "$n" "$t" 2>&1 || true)
    awk -v t="$t" '$0 !~ /^;/ && $4==t{$1=$2=$3=$4="";sub(/^ +/,"");print}' <<<"$o"
  elif has host; then
    cap host -W "$tmo" -t "$t" "$n" ${s:+"$s"} | awk '/has address|has IPv6|mail is handled|descriptive text|name server|domain name pointer|has CAA|has SOA|is an alias/{sub(/^.*(has address|has IPv6 address|mail is handled by|descriptive text|name server|domain name pointer|has CAA record|has SOA record|is an alias for) /,"");print}'
  elif has nslookup; then
    cap nslookup "-type=$t" "$n" ${s:+"$s"} | awk 'NR>3 && /(Address|=|text)/{sub(/^.*(= |Address: |Address [0-9]+: )/,"");print}'
  elif [[ -z $s && ($t == A || $t == AAAA) ]]; then
    cap getent "$([[ $t == A ]] && echo ahostsv4 || echo ahostsv6)" "$n" | awk '{print $1}' | sort -u
  fi
  return 0
}
dns_rcode() { has dig || { echo UNKNOWN; return; }; local o; o=$(cap dig +time=3 +tries=1 ${3:+"@$3"} "$2" "$1"); if [[ $o =~ status:\ ([A-Z]+) ]]; then echo "${BASH_REMATCH[1]}"; else echo TIMEOUT; fi; }
dns_can() { has dig || has host || has nslookup; }
dns_ptr() {
  if has dig; then cap dig +short +time=3 +tries=1 -x "$1" | awk '!/^;/'; elif has host; then cap host -W 3 "$1" | awk '/pointer/{print $NF}'
  else cap getent hosts "$1" | awk '{print $2}'; fi
}
resolve_a() { cap getent ahosts "$1" | awk '{print $1}' | sort -u; }

conn_basic() {
  local i st rxe txe n=0 gw dev o ok4=0 ep h p r loss rtt dns_ok=0 ns u6=0
  # --- interfaces ---
  for i in /sys/class/net/*; do
    i=${i##*/}; [[ $i == lo || $i == @(veth*|docker*|br-*|podman*|cni*|bonding_masters) ]] && continue
    st=$(cap cat "/sys/class/net/$i/operstate"); [[ $st == up || $st == unknown ]] && n=$((n + 1))
    rxe=$(cap cat "/sys/class/net/$i/statistics/rx_errors"); txe=$(cap cat "/sys/class/net/$i/statistics/tx_errors")
    if ((${rxe:-0} + ${txe:-0} > 100)); then add_finding NET-002 connectivity WARN medium "$i" "Interface $i has error counters" "rx_errors=$rxe tx_errors=$txe since boot" "near zero" "$rxe/$txe" "Check whether the counters keep growing; look at driver, duplex or virtual NIC problems."; fi
  done
  if ((n)); then add_finding NET-001 connectivity PASS info interfaces "Network interface is up" "$n active interface(s): $(private_ips)"; else add_finding NET-001 connectivity FAIL critical interfaces "No active network interface" "No interface reports operstate up" "at least one interface up" "none" "Check the provider console and the network configuration."; fi
  # --- gateway ---
  gw=$(default_gw -4); dev=$(default_dev -4)
  if [[ -z $gw && -z $dev ]]; then add_finding NET-003 connectivity FAIL high routing "No IPv4 default route" "ip -4 route shows no default" "default route present" "missing" "Restore the default gateway with your network manager."
  elif [[ -z $gw ]]; then add_finding NET-003 connectivity PASS info routing "IPv4 default route present" "on-link default via $dev"
  elif has ping && ping -c 2 -W 2 "$gw" >/dev/null 2>&1; then add_finding NET-003 connectivity PASS info gateway "Default gateway reachable" "$gw via $dev answers ICMP"
  else
    r=$(has ip && cap ip neigh show "$gw" | first_line); add_finding NET-003 connectivity UNKNOWN info gateway "Default gateway does not answer ICMP" "$gw via $dev; neighbour: ${r:-n/a}. Many providers drop ping to the gateway; see the Internet check"; fi
  # --- TCP internet over IPv4 ---
  for ep in ${CFG[tcp_endpoints]}; do h=${ep%:*} p=${ep##*:}; if tcp_probe "$h" "$p"; then ok4=1; break; fi; done
  if ((ok4)); then add_finding NET-004 connectivity PASS info internet "Internet reachable over IPv4" "TCP $ep connected${TCP_MS:+ in ${TCP_MS} ms}"
  else add_finding NET-004 connectivity FAIL high internet "No IPv4 internet connectivity" "Tried ${CFG[tcp_endpoints]}; last result: $TCP_RESULT ($(tcp_explain "$TCP_RESULT"))" "TCP connection to one endpoint" "$TCP_RESULT" "Check default route, host firewall egress rules and the provider firewall."; fi
  # --- IPv6 ---
  if [[ -z $(default_dev -6) ]]; then add_finding NET-005 connectivity WARN low IPv6 "No usable IPv6 route" "No IPv6 default route" "IPv6 route when the provider offers it" "none" "Optional. Enable IPv6 at the provider, or ignore if IPv4-only is intended."
  else for ep in ${CFG[tcp6_endpoints]}; do h=${ep%:*} p=${ep##*:}; tcp_probe "$h" "$p" && { u6=1; break; }; done
    if ((u6)); then add_finding NET-005 connectivity PASS info IPv6 "Internet reachable over IPv6" "TCP $ep connected"; else add_finding NET-005 connectivity WARN medium IPv6 "IPv6 default route exists but traffic fails" "last result: $TCP_RESULT" "working IPv6" "$TCP_RESULT" "Broken IPv6 causes slow connections. Fix the route or disable IPv6 deliberately."; fi; fi
  # --- DNS ---
  for ns in $(resolv_servers); do
    if has dig; then o=$(dns_rcode A "${CFG[dns_test_name]}" "$ns"); if [[ $o == NOERROR ]]; then add_finding NET-006 connectivity PASS info "resolver $ns" "DNS server responds" "$ns answered NOERROR for ${CFG[dns_test_name]}"; else add_finding NET-006 connectivity WARN medium "resolver $ns" "DNS server does not answer correctly" "$ns returned $o" NOERROR "$o" "Remove or replace this resolver."; fi
    fi
  done
  [[ -n $(resolve_a "${CFG[dns_test_name]}") ]] && dns_ok=1
  if ((dns_ok)); then add_finding NET-007 connectivity PASS info DNS "DNS resolution works" "${CFG[dns_test_name]} -> $(resolve_a "${CFG[dns_test_name]}" | tr '\n' ' ')"
  else add_finding NET-007 connectivity FAIL high DNS "DNS resolution fails" "getent returned nothing for ${CFG[dns_test_name]}; resolvers: $(resolv_servers | tr '\n' ' ')" "an address" "none" "$( ((ok4)) && echo 'IP connectivity works, so the resolver configuration is the problem.' || echo 'IP connectivity is also down: fix routing or firewall first.')"; fi
  # --- loss and latency ---
  h=${CFG[tcp_endpoints]%% *}; h=${h%:*}
  if has ping; then
    o=$(ping -c 5 -i 0.3 -W 2 "$h" 2>&1 || true)
    if [[ $o =~ ([0-9.]+)%\ packet\ loss ]]; then loss=${BASH_REMATCH[1]%%.*}; rtt=$(awk -F'[=/]' '/min\/avg/{print $(NF-2)}' <<<"$o")
      if ((loss == 100 && ok4)); then add_finding NET-008 connectivity UNKNOWN info latency "Packet loss not measurable" "ICMP to $h gets no reply although TCP works: ICMP is filtered"
      elif ((loss > 5)); then add_finding NET-008 connectivity WARN medium latency "Packet loss detected" "$loss% loss to $h" "0%" "$loss%" "Run an mtr path test and open a provider ticket if loss starts upstream."
      else add_finding NET-008 connectivity PASS info latency "No significant packet loss" "$loss% loss, avg ${rtt:-?} ms to $h"; fi
    else add_finding NET-008 connectivity UNKNOWN info latency "Packet loss not measurable" "ping failed: $(first_line <<<"$o")"; fi
    # --- MTU ---
    if ((ok4)); then
      if ping -c 1 -W 2 -M do -s 1472 "$h" >/dev/null 2>&1; then add_finding NET-009 connectivity PASS info MTU "Path MTU 1500 works" "1472-byte ICMP payload with DF reached $h"
      elif ping -c 1 -W 2 -M do -s 1200 "$h" >/dev/null 2>&1; then add_finding NET-009 connectivity WARN low MTU "Path MTU is below 1500" "1472-byte DF probe failed, 1200 passed" "1500, or an interface MTU matching the path" "<1500" "Normal behind tunnels. If large transfers hang, lower the MTU or clamp TCP MSS."
      else add_finding NET-009 connectivity SKIPPED info MTU "MTU test not possible" "ICMP with DF is filtered or unsupported by this ping"; fi
    fi
  else add_finding NET-008 connectivity SKIPPED info latency "Latency test skipped" "ping is not installed"; fi
  # --- HTTPS ---
  if has curl; then
    if o=$(curl -sS -o /dev/null -w '%{http_code} %{time_total}s HTTP/%{http_version}' --max-time "$((10#${CFG[timeout]} * 2))" -- "${CFG[http_test_url]}" 2>&1); then add_finding NET-010 connectivity PASS info HTTPS "Outbound HTTPS works" "${CFG[http_test_url]}: $o"
    else add_finding NET-010 connectivity FAIL high HTTPS "Outbound HTTPS fails" "$o" "HTTP response" "error" "Check DNS, clock, CA certificates and proxy variables."; fi
  else add_finding NET-010 connectivity SKIPPED info HTTPS "HTTPS test skipped" "curl is not installed"; fi
}

conn_smtp() {
  local h=${CFG[smtp_test_host]}
  if tcp_probe "$h" 25; then add_finding NET-011 connectivity PASS info SMTP "Outbound SMTP port 25 is open" "$h:25 connected. This does not prove deliverability or IP reputation"
  else add_finding NET-011 connectivity WARN low SMTP "Outbound SMTP port 25 is not usable" "$h:25: $TCP_RESULT - $(tcp_explain "$TCP_RESULT")" "open, only when this server sends mail directly" "$TCP_RESULT" "Many VPS providers block port 25. Ask for unblocking, or relay through port 587."; fi
}

# EN: Config validators, shared by web/db/mail modules and diagnostics.
# ID: Validator config, dipakai bersama modul web/db/mail dan diagnostik.
validate_config() {
  case $1 in
    nginx) nginx -t ;; apache) if has apache2ctl; then apache2ctl configtest; elif has apachectl; then apachectl configtest; else httpd -t; fi ;;
    caddy) caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile ;; haproxy) haproxy -c -f /etc/haproxy/haproxy.cfg ;;
    lighttpd) lighttpd -tt -f /etc/lighttpd/lighttpd.conf ;; openssh) sshd -t ;; postfix) postfix check ;; exim) exim -bV ;; dovecot) doveconf -n >/dev/null ;;
    bind) named-checkconf ;; unbound) unbound-checkconf ;; dnsmasq) dnsmasq --test ;; samba) testparm -s >/dev/null ;;
    prometheus) promtool check config /etc/prometheus/prometheus.yml ;; fail2ban) fail2ban-client -t ;; *) return 99 ;;
  esac 2>&1
}

conn_services() {
  local l p sc addr hit out rc state s any=0
  while IFS= read -r l; do
    sw_parse "$l"; sw_installed || continue
    [[ $SW_ID == podman || $SW_ID == containerd ]] && continue
    any=1; state=$(sw_state); s=$(svc_find $SW_SVCS || true)
    if [[ $state != running ]]; then
      if [[ -n $s ]] && svc_enabled "$s"; then add_finding "SVC-${SW_ID^^}" service FAIL high "$SW_ID" "$SW_ID is enabled but not running" "service=$s state=$state; $(svc_logs "$s" 3 | tr '\n' ' ')" running "$state" "Inspect the log, validate the configuration, then start it."
      else add_finding "SVC-${SW_ID^^}" service SKIPPED info "$SW_ID" "$SW_ID is installed but not enabled" "state=$state"; fi
      continue
    fi
    hit=""; for p in $SW_PORTS; do [[ $p == - ]] && continue; read -r sc addr <<<"$(port_scope "$p")"; [[ $sc == none ]] && read -r sc addr <<<"$(port_scope "$p" udp)"; [[ $sc != none ]] && hit+="$p=$sc($addr) "; done
    if [[ -z $hit && $SW_PORTS != - ]]; then hit=$(listeners | awk -v r="^($SW_RE)" '$4 ~ r{printf "%s(%s) ",$3,$2}'); [[ -n $hit ]] && hit="non-default port: $hit"; fi
    rc=0; out=""
    if ((IS_ROOT)); then out=$(validate_config "$SW_ID") || rc=$?; fi
    if ((rc != 0 && rc != 99 && rc != 127)); then add_finding "SVC-${SW_ID^^}" service FAIL high "$SW_ID" "$SW_ID runs with an invalid configuration on disk" "$(tail -n 3 <<<"$out")" "configuration test passes" "test failed" "The next restart will fail. Fix the reported error."
    elif [[ -z $hit && $SW_PORTS != - ]]; then add_finding "SVC-${SW_ID^^}" service WARN low "$SW_ID" "$SW_ID runs but no listening port was found" "expected: $SW_PORTS" "listening socket" none "It may listen on a UNIX socket only, or the process name needs root to be visible."
    else p=${hit%%=*}; addr=127.0.0.1; if [[ $p =~ ^[0-9]+$ && $hit != *non-default* && $SW_ID != @(bind|unbound|dnsmasq) ]]; then
        [[ $hit == *0.0.0.0* || $hit == *127.0.0.1* || $hit == *"(::"* ]] || { addr=${hit#*\(}; addr=${addr%%[,)]*}; }
        if tcp_probe "$addr" "$p" 2; then add_finding "SVC-${SW_ID^^}" service PASS info "$SW_ID" "$SW_ID is running and accepts local connections" "$hit; TCP $addr:$p OK"; else add_finding "SVC-${SW_ID^^}" service WARN medium "$SW_ID" "$SW_ID listens but the local connection fails" "$hit; $addr:$p $TCP_RESULT" open "$TCP_RESULT" "Check bind address and host firewall."; fi
      else add_finding "SVC-${SW_ID^^}" service PASS info "$SW_ID" "$SW_ID is running" "${hit:-no TCP port expected}"; fi; fi
  done <<<"$KNOWN_SW"
  ((any)) || add_finding SVC-000 service SKIPPED info services "No known service installed" "inventory is empty"
}

# EN: Correlate sockets, bind addresses and host firewall rules.
# ID: Korelasikan socket, alamat bind, dan rule firewall host.
conn_firewall() {
  local proto addr port proc st seen=" "
  fw_detect
  while read -r proto addr port proc; do
    [[ -n $port ]] || continue; is_loopback "$addr" && continue
    [[ $proto == udp && $port -ge 32768 ]] && continue
    [[ $seen == *" $proto/$port "* ]] && continue; seen+="$proto/$port "
    st=$(fw_state "$port" "$proto")
    case $st in
      allowed) add_finding NET-020 connectivity PASS info "$proto/$port" "$proto/$port ($proc) listens on $addr; host firewall lets it in" "firewall=$FW_ACTIVE; a provider firewall may still filter it (not verifiable from here)" ;;
      blocked) add_finding NET-020 connectivity WARN low "$proto/$port" "$proto/$port ($proc) listens publicly but the host firewall blocks it" "bind=$addr firewall=$FW_ACTIVE" "consistent exposure" "listening, blocked" "Allow the port if it must be public, otherwise bind the service to 127.0.0.1." ;;
      *) add_finding NET-020 connectivity UNKNOWN info "$proto/$port" "Firewall effect on $proto/$port ($proc) could not be determined" "firewall=$FW_ACTIVE" ;;
    esac
  done < <(listeners)
}

connectivity_check() { conn_basic; conn_smtp; conn_services; conn_firewall; }
act_conn_full() {
  title "Connectivity report"; findings_reset; FINDINGS_LIVE=0
  info "Running checks, this can take up to a minute..."; connectivity_check; FINDINGS_LIVE=1
  local i col; printf '\n%-26s %-9s %s\n' CHECK RESULT DETAILS; hr
  for i in "${!F_ID[@]}"; do case ${F_STATUS[$i]} in PASS) col=$C_G ;; WARN) col=$C_Y ;; FAIL) col=$C_R ;; *) col=$C_D ;; esac
    printf '%-26s %s%-9s%s %s\n' "${F_COMP[$i]:0:26}" "$col" "${F_STATUS[$i]}" "$C_0" "${F_TITLE[$i]}"; printf '%-26s %-9s %s%s%s\n' "" "" "$C_D" "${F_EVID[$i]:0:150}" "$C_0"
    [[ ${F_STATUS[$i]} == @(WARN|FAIL) && -n ${F_REC[$i]} ]] && printf '%-36s -> %s\n' "" "${F_REC[$i]}"; done
  show_summary
}
act_conn_dns() {
  local n t r s a ref=""; ask n name "Domain or IP" "${CFG[dns_test_name]}" v_host || return $?
  dns_can || warn "dig/host/nslookup missing: only A/AAAA through getent are available."
  if v_ip "$n"; then title "PTR $n"; r=$(dns_ptr "$n"); say "${r:-no PTR record}"
    for a in $r; do s=$(resolve_a "${a%.}" | tr '\n' ' '); if [[ " $s " == *" $n "* ]]; then ok "Forward-confirmed: ${a%.} -> $s"; else warn "Forward/reverse mismatch: ${a%.} -> ${s:-nothing}"; fi; done; return 0; fi
  title "Records for $n"
  for t in A AAAA CNAME MX TXT NS SOA CAA SRV TLSA; do r=$(dns_query "$t" "$n"); [[ -n $r ]] && while IFS= read -r a; do printf '  %-6s %s\n' "$t" "$a"; done <<<"$r"; done
  if has dig; then
    title "DNSSEC"; r=$(cap dig +dnssec +time=3 +tries=1 "@${CFG[resolvers]%% *}" "$n" A)
    if [[ $r =~ flags:[^\;]*\ ad ]]; then ok "Validated: the resolver set the AD flag."; elif [[ $r == *SERVFAIL* ]]; then
      if [[ $(cap dig +cd +time=3 +tries=1 "@${CFG[resolvers]%% *}" "$n" A) == *NOERROR* ]]; then warn "DNSSEC validation failure: the answer is SERVFAIL but resolves with checking disabled."; else warn "SERVFAIL also without validation: broken delegation or name servers."; fi
    else info "Not signed, or not validated by the resolver."; fi
    title "Resolver comparison"
    for s in $(resolv_servers) ${CFG[resolvers]}; do r=$(dns_query A "$n" "$s" | sort | tr '\n' ' '); printf '  %-24s %-10s %s\n' "$s" "$(dns_rcode A "$n" "$s")" "${r:--}"; [[ -z $ref ]] && ref=$r; [[ $r == "$ref" ]] || a=diff; done
    [[ ${a:-} == diff ]] && note "Answers differ: propagation in progress, geo/round-robin DNS, or split-horizon."
    title "Authoritative servers"
    for s in $(dns_query NS "$n" | limit_lines 6); do r=$(cap dig +short +norecurse +time=3 +tries=1 "@${s%.}" "$n" SOA | awk 'NR==1{print $3}'); if [[ $r =~ ^[0-9]+$ ]]; then printf '  %-34s serial %s\n' "${s%.}" "$r"; else printf '  %-34s %sno authoritative answer (lame or unreachable)%s\n' "${s%.}" "$C_Y" "$C_0"; fi; done
  fi
  return 0
}
act_conn_tcp() {
  local h ps p; v_ports() { local x; for x in $1; do v_port "$x" || return 1; done; }
  ask h host "Host" 127.0.0.1 v_host && ask ps port "Port(s), space separated" "22 80 443" v_ports || return $?
  title "TCP $h"; local -A nm=([22]=SSH [25]=SMTP [53]=DNS [80]=HTTP [110]=POP3 [143]=IMAP [443]=HTTPS [465]=SMTPS [587]=Submission [993]=IMAPS [995]=POP3S [3306]=MySQL [5432]=PostgreSQL [6379]=Redis [8080]=HTTP-alt [8443]=HTTPS-alt)
  for p in $ps; do tcp_probe "$h" "$p" || true; printf '  %-6s %-12s %s%-15s%s %s\n' "$p" "${nm[$p]:-}" "$([[ $TCP_RESULT == open ]] && echo "$C_G" || echo "$C_R")" "$TCP_RESULT" "$C_0" "$(tcp_explain "$TCP_RESULT")${TCP_MS:+ (${TCP_MS} ms)}"; done
  if has ip; then local a; a=$(resolve_a "$h" | first_line); title "Route used"; cap ip route get "${a:-$h}"; fi
  if has ss; then title "Connection states"; cap ss -s | limit_lines 12; fi
  return 0
}
# EN: SNTP request in exactly one 48-byte datagram.
# ID: Request SNTP dalam tepat satu datagram 48 byte.
ntp_probe() {
  local n
  # shellcheck disable=SC2016
  n=$(timeout 4 bash -c 'exec 3<>"/dev/udp/$1/123" || exit 1; z=""; for ((i=0;i<47;i++)); do z+="\\000"; done; printf "\\043$z" >&3; dd bs=48 count=1 <&3 2>/dev/null | wc -c' _ "$1" 2>/dev/null) || return 1
  [[ $(trim "$n") == 48 ]]
}
act_conn_udp() {
  local h; ask h host "Host for UDP tests" "${CFG[resolvers]%% *}" v_host || return $?
  title "UDP diagnostics"
  note "UDP has no handshake. A timeout alone cannot prove that a service is down: the reply may be"
  note "filtered, the service may ignore the probe, or the packet may have been lost."
  if has dig; then local i okc=0; for i in 1 2 3 4 5; do [[ $(dns_rcode A "${CFG[dns_test_name]}" "$h") == TIMEOUT ]] || okc=$((okc + 1)); done; kv "DNS udp/53 $h" "$okc/5 replies"; else kv "DNS udp/53" "SKIPPED (dig missing)"; fi
  if ntp_probe pool.ntp.org; then kv "NTP udp/123" "PASS, pool.ntp.org replied"; else kv "NTP udp/123" "no reply from pool.ntp.org (outbound UDP 123 filtered, or packet lost)"; fi
  if has snmpget; then if cap snmpget -v2c -c public -t 2 -r 0 "$h" 1.3.6.1.2.1.1.1.0 | grep -q STRING; then kv "SNMP udp/161" "answers community 'public' (insecure)"; else kv "SNMP udp/161" "no answer to community 'public'"; fi; else kv "SNMP udp/161" "SKIPPED (snmpget missing)"; fi
  title "Local UDP sockets"; listeners | awk '$1=="udp"{printf "  %-40s %-6s %s\n",$2,$3,$4}'
  awk '/^Udp:/{if(!h){split($0,k);h=1}else{split($0,v);for(i in k) if(k[i] ~ /InErrors|RcvbufErrors|NoPorts/) printf "  kernel counter %-14s %s\n",k[i],v[i]}}' /proc/net/snmp
}
act_conn_http() {
  local u o code n=0 next hdr; ask u url "URL" "${CFG[http_test_url]}" v_url || return $?
  has curl || { err "curl is required."; return 1; }
  title "HTTP $u"; tmp_file; hdr=$TMP_OUT
  local cur=$u; local -A seen=()
  while ((n < 10)); do
    o=$(curl -sS -o /dev/null -D "$hdr" -w '%{http_code}|%{http_version}|%{remote_ip}|%{time_namelookup}|%{time_connect}|%{time_appconnect}|%{time_starttransfer}|%{time_total}|%{redirect_url}' --max-time "$((10#${CFG[timeout]} * 3))" -- "$cur" 2>&1) || { err "$(tail -n1 <<<"$o" | cut -c1-200)"; return 1; }
    local ver ip d c a f t; IFS='|' read -r code ver ip d c a f t next <<<"$o"
    printf '  %s  HTTP/%s  %s  from %s\n      dns=%ss connect=%ss tls=%ss first-byte=%ss total=%ss\n' "$code" "$ver" "$cur" "$ip" "$d" "$c" "$a" "$f" "$t"
    [[ -n $next && $code == 3* ]] || break
    [[ -n ${seen[$next]+x} || $next == "$cur" ]] && { warn "Redirect loop detected at $next"; break; }
    seen[$cur]=1; cur=$next; n=$((n + 1))
  done
  ((n >= 10)) && warn "Stopped after 10 redirects."
  title "Response headers"; tr -d '\r' <"$hdr" | awk 'NF' | redact | limit_lines 30
  title "Security headers"; local h; for h in Strict-Transport-Security Content-Security-Policy X-Content-Type-Options X-Frame-Options Referrer-Policy; do if grep -qi "^$h:" "$hdr"; then printf '  %-30s present\n' "$h"; else printf '  %-30s %smissing%s\n' "$h" "$C_Y" "$C_0"; fi; done
  if [[ $(cap curl -V) == *HTTP3* && $cur == https* ]]; then if curl --http3-only -sS -o /dev/null --max-time 6 -- "$cur" 2>/dev/null; then kv HTTP/3 supported; else kv HTTP/3 "not available"; fi; elif grep -qi '^alt-svc:.*h3' "$hdr"; then kv HTTP/3 "advertised through Alt-Svc (not tested, this curl lacks HTTP/3)"; else kv HTTP/3 "not advertised"; fi
  [[ -n ${https_proxy:-}${http_proxy:-}${HTTPS_PROXY:-} ]] && kv Proxy "proxy variables are set and were used"
  return 0
}

# tls_inspect HOST PORT SNI [STARTTLS] -> TLS_* variables
TLS_OK=0 TLS_VERIFY="" TLS_SUBJECT="" TLS_ISSUER="" TLS_END="" TLS_DAYS="" TLS_HOSTOK="" TLS_PROTO="" TLS_CHAIN=0 TLS_SELF=0 TLS_ERR=""
openssl_date_iso() {
  local m d y; read -r m d _ y _ <<<"$1"
  local -A mm=([Jan]=01 [Feb]=02 [Mar]=03 [Apr]=04 [May]=05 [Jun]=06 [Jul]=07 [Aug]=08 [Sep]=09 [Oct]=10 [Nov]=11 [Dec]=12)
  [[ -n ${m:-} && -n ${mm[$m]:-} ]] && printf '%s-%s-%02d' "$y" "${mm[$m]}" "$((10#$d))"
}
tls_inspect() {
  local h=$1 p=$2 sni=$3 st=${4:-} o cert e; local -a x=()
  TLS_OK=0 TLS_VERIFY="" TLS_SUBJECT="" TLS_ISSUER="" TLS_END="" TLS_DAYS="" TLS_HOSTOK="" TLS_PROTO="" TLS_CHAIN=0 TLS_SELF=0 TLS_ERR=""
  has openssl || { TLS_ERR="openssl not installed"; return 1; }
  [[ -n $st ]] && x+=(-starttls "$st"); v_ip "$sni" || x+=(-servername "$sni")
  [[ $h == *:* ]] && h="[$h]"
  o=$(with_timeout "$((10#${CFG[timeout]} * 2))" openssl s_client -connect "$h:$p" "${x[@]}" -showcerts </dev/null 2>&1 || true)
  cert=$(awk '/-----BEGIN CERTIFICATE-----/{f=1} f{print} /-----END CERTIFICATE-----/{exit}' <<<"$o")
  if [[ -z $cert ]]; then TLS_ERR=$(awk '/error|refused|timed|unreachable|errno/{print; exit}' <<<"$o"); TLS_ERR=${TLS_ERR:-no certificate received}; return 1; fi
  TLS_OK=1; TLS_CHAIN=$(grep -c 'BEGIN CERTIFICATE' <<<"$o")
  TLS_VERIFY=$(awk -F': *' '/Verify return code/{print $2; exit}' <<<"$o")
  TLS_PROTO=$(awk '/^New, /{sub(/^New, /,"");print; exit}' <<<"$o")
  TLS_SUBJECT=$(openssl x509 -noout -subject <<<"$cert" 2>/dev/null | sed 's/^subject= *//'); TLS_ISSUER=$(openssl x509 -noout -issuer <<<"$cert" 2>/dev/null | sed 's/^issuer= *//')
  [[ $TLS_SUBJECT == "$TLS_ISSUER" ]] && TLS_SELF=1
  e=$(openssl x509 -noout -enddate <<<"$cert" 2>/dev/null); TLS_END=$(openssl_date_iso "${e#notAfter=}"); [[ -n $TLS_END ]] && TLS_DAYS=$(days_until "$TLS_END")
  if v_ip "$sni"; then e=$(openssl x509 -noout -checkip "$sni" <<<"$cert" 2>/dev/null); else e=$(openssl x509 -noout -checkhost "$sni" <<<"$cert" 2>/dev/null); fi
  [[ $e == *"does match"* ]] && TLS_HOSTOK=yes || TLS_HOSTOK=no
}
# EN: yes|no|unknown; unknown when the local OpenSSL cannot speak the version.
# ID: yes|no|unknown; unknown bila OpenSSL lokal tidak mendukung versinya.
tls_accepts() {
  local o; local -a x=(); [[ $4 == tls1 || $4 == tls1_1 ]] && x=(-cipher 'ALL:@SECLEVEL=0'); v_ip "$3" || x+=(-servername "$3")
  o=$(with_timeout 6 openssl s_client -connect "$1:$2" "-$4" "${x[@]}" </dev/null 2>&1 || true)
  if [[ $o == *"unknown option"* || $o == *"no protocols available"* || $o == *"nknown option"* ]]; then echo unknown; elif [[ $o =~ New,\ TLSv && $o != *"Cipher is (NONE)"* ]]; then echo yes; else echo no; fi
}
act_conn_tls() {
  local h p sni st=""; ask h host "Host" "" v_host && ask p port "Port" 443 v_port && ask sni sni "Server name (SNI)" "$h" v_host || return $?
  case $p in 25 | 587) st=smtp ;; 143) st=imap ;; 110) st=pop3 ;; esac
  title "TLS $h:$p (SNI $sni)"; tls_inspect "$h" "$p" "$sni" "$st" || { err "TLS handshake failed: $TLS_ERR"; tcp_probe "$h" "$p" || true; kv "TCP result" "$TCP_RESULT, $(tcp_explain "$TCP_RESULT")"; return 1; }
  kv Subject "$TLS_SUBJECT"; kv Issuer "$TLS_ISSUER"; kv Expires "$TLS_END ($TLS_DAYS days)"; kv "Hostname match" "$TLS_HOSTOK"; kv "Chain" "$TLS_CHAIN certificate(s) sent"; kv "Verification" "$TLS_VERIFY"; kv "Negotiated" "$TLS_PROTO"
  ((TLS_SELF)) && warn "Self-signed certificate."; [[ $TLS_HOSTOK == no ]] && warn "The certificate does not cover $sni."
  if [[ $TLS_VERIFY == 20* || $TLS_VERIFY == 21* ]] && ((TLS_CHAIN == 1 && !TLS_SELF)); then warn "Intermediate certificate is probably missing: configure the full chain."; fi
  if [[ -z $st ]]; then local v; for v in tls1 tls1_1 tls1_2 tls1_3; do kv "$v" "$(tls_accepts "$h" "$p" "$sni" $v)"; done; note "'unknown' means the local OpenSSL build cannot test that version."; fi
  return 0
}
act_conn_route() {
  local h a; ask h host "Destination" "1.1.1.1" v_host || return $?
  has ip || { err "iproute2 is required."; return 1; }
  a=$(resolve_a "$h" | first_line); a=${a:-$h}
  title "Route selection"; cap ip route get "$a"; title "Policy rules"; cap ip rule; cap ip -6 rule
  if (($(cap ip rule | wc -l) > 3)); then note "Extra policy rules are present: check that replies leave through the interface the request came in on."; fi
  local rp; rp=$(cap cat /proc/sys/net/ipv4/conf/all/rp_filter); kv "rp_filter (all)" "$rp"
  if (($(cap ip -4 route show default | wc -l) > 1)); then warn "Multiple IPv4 default routes: asymmetric routing is possible$([[ $rp == 1 ]] && echo ', and strict rp_filter will drop such replies')."; fi
  title "VPN routes"; cap ip route | awk '/dev (wg|tun|tap|tailscale|zt|ppp)/{print; f=1} END{if(!f) print "  none"}'
  title "Path to $a"
  if has mtr; then cap with_timeout 60 mtr -n -r -c 5 "$a"; elif has traceroute; then cap with_timeout 60 traceroute -n -w 2 -q 1 -m 20 "$a"; elif has tracepath; then cap with_timeout 60 tracepath -n -m 20 "$a"; else note "Install mtr or traceroute for a path test."; fi
  note "Hops without reply are common (ICMP rate limiting). Loss matters only if it continues to the last hop."
}
act_conn_mtu() {
  local h lo=1200 hi=1472 mid; ask h host "Destination" "1.1.1.1" v_host || return $?
  has ping || { err "ping is required."; return 1; }
  title "Path MTU to $h"; ping -c 1 -W 2 -M do -s "$lo" "$h" >/dev/null 2>&1 || { warn "ICMP with DF is not answered: cannot measure."; return 0; }
  while ((lo < hi)); do mid=$(((lo + hi + 1) / 2)); if ping -c 1 -W 2 -M do -s "$mid" "$h" >/dev/null 2>&1; then lo=$mid; else hi=$((mid - 1)); fi; done
  kv "Path MTU" "$((lo + 28)) bytes"; kv "Interface MTU" "$(cap cat "/sys/class/net/$(default_dev -4)/mtu")"; kv "Suggested TCP MSS" "$((lo - 12))"
}
act_conn_services() { title "Local service connectivity"; findings_reset; conn_services; show_summary; }
act_conn_fwcorr() { title "Firewall and listener correlation"; findings_reset; conn_firewall; note "Provider-level firewalls are not visible from inside the server."; }

###############################################################################
# SECTION 15. MISCONFIGURATION DETECTION ENGINE
# EN: Read-only checks of real configuration against a baseline. Exceptions
#     listed in /etc/allset-vps/exceptions (one finding ID per line, optional
#     comment) are reported as SKIPPED, so local policy is respected.
# ID: Pemeriksaan read-only atas konfigurasi nyata terhadap baseline.
#     Pengecualian di /etc/allset-vps/exceptions (satu ID per baris) dilaporkan
#     sebagai SKIPPED, sehingga kebijakan lokal dihormati.
###############################################################################
declare -A EXCEPTIONS=()
load_exceptions() { local l; EXCEPTIONS=(); [[ -r $CONF_DIR/exceptions ]] || return 0; while read -r l _; do [[ $l =~ ^[A-Z0-9-]+$ ]] && EXCEPTIONS[$l]=1; done <"$CONF_DIR/exceptions"; return 0; }

# chk ID CAT SEV COMP TITLE_OK TITLE_BAD EVIDENCE EXPECTED ACTUAL REC RESULT(0 good,1 bad,2 warn-only,3 unknown)
chk() {
  local r=${11}
  if [[ -n ${EXCEPTIONS[$1]+x} && $r != 0 ]]; then add_finding "$1" "$2" SKIPPED info "$4" "Accepted exception: $6" "$7"; return 0; fi
  case $r in
    0) add_finding "$1" "$2" PASS info "$4" "$5" "$7" ;;
    1) add_finding "$1" "$2" FAIL "$3" "$4" "$6" "$7" "$8" "$9" "${10}" ;;
    2) add_finding "$1" "$2" WARN "$3" "$4" "$6" "$7" "$8" "$9" "${10}" ;;
    *) add_finding "$1" "$2" UNKNOWN info "$4" "Not assessed: $5" "$7" ;;
  esac
}
need_root_for() { ((IS_ROOT)) && return 0; add_finding "$1" "$2" UNKNOWN info "$3" "$4 needs root" "run AllSet with sudo for this check"; return 1; }

# --- SSH ---------------------------------------------------------------------
SSHD_T=""
# EN: OpenSSH 10.6 prints CamelCase keywords, older versions lowercase.
# ID: OpenSSH 10.6 mencetak keyword CamelCase, versi lama huruf kecil.
# EN: With socket activation (Ubuntu 24.04) /run/sshd is missing until the first
#     login, and "sshd -T" fails without it.
# ID: Dengan socket activation (Ubuntu 24.04) /run/sshd belum ada sampai login
#     pertama, dan "sshd -T" gagal tanpanya.
sshd_effective() { if ((IS_ROOT && !READ_ONLY && !DRY_RUN)) && [[ $FAMILY == debian && ! -d /run/sshd ]]; then mkdir -m 0755 /run/sshd 2>/dev/null || true; fi; cap sshd -T "$@" | awk '{k=$1; sub(/^[^ ]+/, tolower(k)); print}'; }
sshd_val() { awk -v k="$1" '$1==k{$1="";sub(/^ /,"");print;exit}' <<<"$SSHD_T"; }
ssh_audit() {
  local v rc=0 o weak f u home n t p
  if ! has sshd; then add_finding SSH-000 ssh SKIPPED info sshd "OpenSSH server not installed"; return 0; fi
  need_root_for SSH-000 ssh sshd "SSH effective configuration" || return 0
  o=$(sshd -t 2>&1) || rc=$?
  if ((rc)); then add_finding SSH-001 ssh FAIL high sshd "SSH configuration does not validate" "$o" "sshd -t passes" "error" "Fix this before sshd restarts, or remote access is lost."; else add_finding SSH-001 ssh PASS info sshd "SSH configuration syntax is valid" "sshd -t"; fi
  SSHD_T=$(sshd_effective -C user=root,host=localhost,addr=127.0.0.1)
  [[ -n $SSHD_T ]] || SSHD_T=$(sshd_effective)
  if [[ -z $SSHD_T ]]; then add_finding SSH-002 ssh UNKNOWN info sshd "Effective SSH configuration unavailable" "sshd -T failed: $o"; return 0; fi
  v=$(sshd_val permitrootlogin)
  case $v in no) n=0 ;; yes) n=1 ;; *) n=0 ;; esac
  chk SSH-002 ssh high sshd "Root password login is not allowed" "Root login with password is enabled" "PermitRootLogin $v" "no or prohibit-password" "$v" "Use a sudo user and set PermitRootLogin no (menu 10)." $n
  v=$(sshd_val passwordauthentication); chk SSH-003 ssh medium sshd "Password authentication is disabled" "Password authentication is enabled" "PasswordAuthentication $v" "no, with keys in place" "$v" "Install a public key for an admin user, verify it, then disable passwords (menu 10)." "$([[ $v == yes ]] && echo 2 || echo 0)"
  v=$(sshd_val permitemptypasswords); chk SSH-004 ssh critical sshd "Empty passwords are rejected" "Empty passwords are allowed" "PermitEmptyPasswords $v" no "$v" "Set PermitEmptyPasswords no." "$([[ $v == yes ]] && echo 1 || echo 0)"
  v=$(sshd_val maxauthtries); chk SSH-005 ssh low sshd "MaxAuthTries is reasonable" "MaxAuthTries is high" "MaxAuthTries $v" "<= 6" "$v" "Set MaxAuthTries 4." "$((v > 6 ? 2 : 0))"
  v=$(sshd_val clientaliveinterval); chk SSH-006 ssh low sshd "Idle/dead sessions are detected" "No client-alive timeout" "ClientAliveInterval $v" "> 0" "$v" "Set ClientAliveInterval 300 and ClientAliveCountMax 2." "$([[ $v == 0 ]] && echo 2 || echo 0)"
  v=$(sshd_val x11forwarding); chk SSH-007 ssh low sshd "X11 forwarding is off" "X11 forwarding is enabled" "X11Forwarding $v" no "$v" "Set X11Forwarding no on servers." "$([[ $v == yes ]] && echo 2 || echo 0)"
  weak=$(awk '$1=="ciphers"||$1=="macs"||$1=="kexalgorithms"{n=split($2,a,",");for(i=1;i<=n;i++) if(a[i] ~ /cbc|arcfour|3des|hmac-md5|hmac-sha1($|-96)|group1-sha1|group14-sha1$|group-exchange-sha1/) printf "%s ",a[i]}' <<<"$SSHD_T")
  chk SSH-008 ssh medium sshd "No weak SSH algorithms offered" "Weak SSH algorithms are offered" "${weak:-ciphers, MACs and key exchange reviewed}" "modern algorithms only" "$weak" "Remove these algorithms, or raise the system crypto policy." "$([[ -n $weak ]] && echo 2 || echo 0)"
  v=$(cap awk 'tolower($1)=="match"{m=1} !m && $1 !~ /^#/ && NF>1 {k=tolower($1); if(k !~ /^(hostkey|listenaddress|port|acceptenv|subsystem|include|allowusers|allowgroups|denyusers|denygroups)$/){ if((k in s) && s[k]!=$2) print k; s[k]=$2}}' /etc/ssh/sshd_config | sort -u | tr '\n' ' ')
  chk SSH-009 ssh low sshd "No conflicting directives in sshd_config" "Directive set more than once with different values" "${v:-none}" "one value per directive" "$v" "OpenSSH uses the first value; remove the others." "$([[ -n $v ]] && echo 2 || echo 0)"
  for f in /etc/ssh/sshd_config /etc/ssh/ssh_host_*_key; do
    [[ -e $f ]] || continue; p=$(file_mode "$f"); n=0
    if [[ $f == *_key ]]; then ((8#$p & 8#027)) && n=1; else ((8#$p & 8#022)) && n=1; fi
    ((n)) && add_finding SSH-010 ssh FAIL high "$f" "Unsafe permissions on SSH file" "$f mode=$p owner=$(file_owner "$f")" "600 for keys, not group/world writable for config" "$p" "chmod 600 $f"
  done
  while IFS=: read -r u _ n _ _ home t; do
    [[ $t == */nologin || $t == */false || -z $home || ! -d $home/.ssh ]] && continue
    p=$(file_mode "$home/.ssh"); ((8#$p & 8#022)) && add_finding SSH-011 ssh FAIL high "$u" "~/.ssh of $u is writable by others" "$home/.ssh mode=$p" 700 "$p" "chmod 700 $home/.ssh"
    f=$home/.ssh/authorized_keys; [[ -f $f ]] || continue
    p=$(file_mode "$f"); ((8#$p & 8#022)) && add_finding SSH-012 ssh FAIL high "$u" "authorized_keys of $u is writable by others" "$f mode=$p" 600 "$p" "chmod 600 $f"
    n=$(grep -cE '^[^#].*(ssh-|ecdsa-|sk-)' "$f" || true); add_finding SSH-013 ssh PASS info "$u" "authorized_keys inventory: $n key(s) for $u" "$(awk '/^[^#]/{print $NF}' "$f" | paste -sd, - | cut -c1-200). Confirm that you recognize each key"
    if grep -qE '(^|[, ])ssh-dss ' "$f"; then add_finding SSH-014 ssh WARN medium "$u" "Obsolete DSA key authorized for $u" "$f contains ssh-dss" "ed25519 or RSA >= 3072" ssh-dss "Replace the key."; fi
  done </etc/passwd
  if ! proc_running 'sshd.*' && ! { [[ $INIT == systemd ]] && systemctl is-active --quiet ssh.socket; }; then add_finding SSH-015 ssh WARN medium sshd "SSH server is not running" "no sshd process or ssh.socket" running stopped "Start sshd if remote administration is expected."; fi
  v=$(ssh_ports | tr '\n' ' '); add_finding SSH-016 ssh PASS info sshd "SSH listens on port(s) $v" "$(port_scope "${v%% *}")"
}

# --- Firewall ----------------------------------------------------------------
firewall_audit() {
  local proto addr port proc n admin="3306 5432 6379 27017 11211 9200 5984 2375 2376 10250 2379 8500 9090 9100 19999 15672 5900 111 2049 445 139" exposed=0
  fw_detect
  case $FW_ACTIVE in
    unknown*) add_finding FW-001 firewall UNKNOWN info firewall "Firewall state needs root" ;;
    none) chk FW-001 firewall high firewall "" "No active host firewall" "no ufw, firewalld, nftables or iptables input policy found" "default-deny inbound" none "Enable a host firewall (menu 09), or record an exception if the provider firewall is your control." 2 ;;
    *) add_finding FW-001 firewall PASS info firewall "Host firewall active: $FW_ACTIVE" "$FW_ALL" ;;
  esac
  n=$(wc -w <<<"$FW_ALL"); ((n > 1)) && add_finding FW-002 firewall WARN medium firewall "Several firewall managers are active" "$FW_ALL" "one manager" "$n" "Disable all but one after merging the rules."
  case $FW_ACTIVE in
    ufw) n=$(cap ufw status verbose); chk FW-003 firewall high ufw "Default inbound policy denies" "ufw default inbound policy is allow" "$(awk '/^Default/' <<<"$n")" "deny (incoming)" allow "ufw default deny incoming" "$([[ $n == *"allow (incoming)"* ]] && echo 1 || echo 0)"
      chk FW-004 firewall medium ufw "ufw manages IPv6" "ufw ignores IPv6" "$(grep -s '^IPV6=' /etc/default/ufw)" "IPV6=yes" "IPV6=no" "Set IPV6=yes in /etc/default/ufw and reload." "$(grep -qs '^IPV6=no' /etc/default/ufw && echo 1 || echo 0)"
      svc_enabled ufw || [[ $INIT == none ]] || add_finding FW-005 firewall WARN medium ufw "ufw is not enabled at boot" "" enabled disabled "systemctl enable ufw" ;;
    firewalld) n=$(cap firewall-cmd --get-default-zone); chk FW-003 firewall high firewalld "Default zone filters inbound traffic" "Default zone is 'trusted' (accepts everything)" "zone=$n" "public or stricter" "$n" "firewall-cmd --set-default-zone=public" "$([[ $n == trusted ]] && echo 1 || echo 0)"
      svc_enabled firewalld || add_finding FW-005 firewall WARN medium firewalld "firewalld is not enabled at boot" "" enabled disabled "systemctl enable firewalld"
      [[ $(cap firewall-cmd --list-all) == "$(cap firewall-cmd --permanent --list-all | sed '1s/$/ (active)/')" ]] || { [[ "$(cap firewall-cmd --list-ports | tr ' ' '\n' | sort)" == "$(cap firewall-cmd --permanent --list-ports | tr ' ' '\n' | sort)" ]] || add_finding FW-006 firewall WARN low firewalld "Runtime and permanent rules differ" "ports runtime: $(cap firewall-cmd --list-ports) / permanent: $(cap firewall-cmd --permanent --list-ports)" identical different "Run firewall-cmd --runtime-to-permanent or --reload after review."; } ;;
    iptables) n=$(cap ip6tables -S INPUT); if [[ -n $(default_dev -6) && $n != *DROP* && $n != *REJECT* ]]; then add_finding FW-004 firewall FAIL high iptables "IPv6 is routed but not filtered" "$(first_line <<<"$n")" "equivalent ip6tables policy" "ACCEPT" "Mirror the IPv4 policy in ip6tables."; fi ;;
  esac
  while read -r proto addr port proc; do
    [[ $proto == tcp ]] && ! is_loopback "$addr" && in_list "$port" $admin || continue
    [[ $addr == 10.* || $addr == 192.168.* || $addr =~ ^172\.(1[6-9]|2[0-9]|3[01])\. || $addr == fd* || $addr == fe80* ]] && continue
    case $(fw_state "$port" tcp) in blocked) continue ;; allowed) exposed=1; chk FW-010 firewall high "tcp/$port" "" "Administrative or data port $port ($proc) is reachable on a public interface" "bind=$addr firewall=$FW_ACTIVE (a provider firewall may still filter it)" "loopback, VPN or restricted sources" "$addr:$port" "Bind to 127.0.0.1 or restrict the source network." 2 ;; *) add_finding FW-010 firewall UNKNOWN info "tcp/$port" "Data port $port ($proc) listens on $addr, firewall effect unknown" "firewall=$FW_ACTIVE" ;; esac
  done < <(listeners)
  ((exposed)) || add_finding FW-011 firewall PASS info firewall "No well-known data/admin port is openly exposed" "listeners checked against: $admin"
}

# --- Web ---------------------------------------------------------------------
web_audit() {
  local id cfg rc roots r f base code hdr srv any=0 hit u h body
  tmp_file; local body_f=$TMP_OUT
  for id in nginx apache caddy haproxy lighttpd; do
    sw_get "$id"; sw_installed || continue; any=1; rc=0
    if ((IS_ROOT)); then cfg=$(validate_config "$id") || rc=$?; ((rc == 0 || rc == 99)) && add_finding WEB-001 web PASS info "$id" "$id configuration is valid" || add_finding WEB-001 web FAIL high "$id" "$id configuration is invalid" "$(tail -n 3 <<<"$cfg")" valid invalid "Fix the reported line before the next reload."; fi
    case $id in
      nginx)
        cfg=$(cap nginx -T); [[ -n $cfg ]] || { add_finding WEB-002 web UNKNOWN info nginx "nginx configuration not readable"; continue; }
        chk WEB-002 web medium nginx "Directory listing is off" "Directory listing (autoindex) is enabled" "$(grep -nE '^\s*autoindex\s+on' <<<"$cfg" | first_line)" "autoindex off" "autoindex on" "Remove autoindex on, or limit it to an intended location." "$(grep -qE '^\s*autoindex\s+on' <<<"$cfg" && echo 2 || echo 0)"
        chk WEB-003 web low nginx "Version disclosure is off" "nginx version is disclosed" "server_tokens $(awk '$1=="server_tokens"{print $2;exit}' <<<"$cfg")" "server_tokens off" "default on" "Set server_tokens off; in the http block." "$(grep -qE '^\s*server_tokens\s+off' <<<"$cfg" && echo 0 || echo 2)"
        if grep -qE '^\s*ssl_protocols' <<<"$cfg"; then f=$(grep -E '^\s*ssl_protocols' <<<"$cfg" | sort -u | tr -s ' \n' ' '); chk WEB-004 web high nginx "Only modern TLS versions configured" "Legacy TLS versions are enabled" "$f" "TLSv1.2 TLSv1.3" "$f" "ssl_protocols TLSv1.2 TLSv1.3;" "$(grep -qE 'SSLv3|TLSv1(;|\s)|TLSv1\.1' <<<"$f" && echo 1 || echo 0)"; fi
        grep -qE 'set_real_ip_from\s+0\.0\.0\.0/0' <<<"$cfg" && add_finding WEB-005 web FAIL high nginx "Client IP can be spoofed" "set_real_ip_from 0.0.0.0/0" "only your proxy networks" "0.0.0.0/0" "List the real proxy addresses only."
        grep -qE '^\s*stub_status' <<<"$cfg" && ! grep -qE '^\s*(allow|deny)\s' <<<"$cfg" && add_finding WEB-006 web WARN low nginx "stub_status without access rules" "stub_status present, no allow/deny found" "restricted" open "Restrict to 127.0.0.1."
        roots=$(awk '$1=="root"{sub(/;$/,"",$2);print $2}' <<<"$cfg" | sort -u) ;;
      apache)
        cfg=$(cat /etc/apache2/apache2.conf /etc/apache2/{conf-enabled,sites-enabled,conf.d,vhosts.d}/*.conf /etc/apache2/httpd.conf /etc/httpd/conf/httpd.conf /etc/httpd/conf.d/*.conf 2>/dev/null | grep -vE '^\s*#' || true)
        chk WEB-002 web medium apache "No Options Indexes found" "Directory listing may be enabled" "$(grep -E '^\s*Options.*Indexes' <<<"$cfg" | grep -v -- '-Indexes' | first_line)" "Options -Indexes" "Indexes" "Use Options -Indexes for web roots." "$(grep -E '^\s*Options.*\bIndexes' <<<"$cfg" | grep -qv -- '-Indexes' && echo 2 || echo 0)"
        chk WEB-003 web low apache "ServerTokens is restricted" "Apache version is disclosed" "$(grep -iE '^\s*ServerTokens' <<<"$cfg" | tail -n1)" "ServerTokens Prod" "$(grep -iE '^\s*ServerTokens' <<<"$cfg" | tail -n1 || true)" "Set ServerTokens Prod and ServerSignature Off." "$(grep -qiE '^\s*ServerTokens\s+(Prod|ProductOnly)' <<<"$cfg" && echo 0 || echo 2)"
        roots=$(awk 'tolower($1)=="documentroot"{gsub(/"/,"",$2);print $2}' <<<"$cfg" | sort -u) ;;
      *) roots="" ;;
    esac
    for r in $roots; do
      [[ -d $r ]] || continue
      hit=$(find "$r" -maxdepth 4 \( -name .git -o -name '.env' -o -name '.env.*' -o -name '*.sql' -o -name '*.sql.gz' -o -name '*.bak' -o -name '*.old' -o -name 'wp-config.php.*' -o -name '.htpasswd' -o -name 'id_rsa' \) 2>/dev/null | limit_lines 8 || true)
      chk WEB-007 web high "$r" "No sensitive files found under $r" "Sensitive files exist inside a web root" "${hit:-searched 4 levels}" "outside the web root" "present" "Move them out of the web root and deny dotfiles. Rotate any secret that was exposed." "$([[ -n $hit ]] && echo 2 || echo 0)"
      hit=$(find "$r" -maxdepth 4 -perm -0002 ! -type l 2>/dev/null | limit_lines 5 || true); [[ -n $hit ]] && add_finding WEB-008 web WARN medium "$r" "World-writable paths in a web root" "$hit" "not world-writable" "o+w" "chmod o-w the listed paths."
    done
  done
  ((any)) || { add_finding WEB-000 web SKIPPED info web "No web server installed"; return 0; }
  # EN: Live local requests confirm what is really served.
  # ID: Request lokal langsung memastikan apa yang benar-benar disajikan.
  has curl || return 0
  for u in http://127.0.0.1/ https://127.0.0.1/; do
    [[ $u == https* ]] && h=443 || h=80; [[ $(port_scope $h) == none* ]] && continue
    hdr=$(curl -ksS -D - -o "$body_f" --max-time 5 -- "$u" 2>/dev/null | tr -d '\r') || continue
    body=$(cap cat "$body_f"); base=${u%/}; code=$(awk 'NR==1{print $2}' <<<"$hdr"); srv=$(awk 'tolower($1)=="server:"{$1="";print}' <<<"$hdr" | first_line)
    [[ $srv =~ [0-9]+\.[0-9]+ ]] && add_finding WEB-010 web WARN low "$base" "Server header reveals a version" "Server:$srv" "no version" "$srv" "Hide the version (server_tokens off / ServerTokens Prod)."
    [[ $body == *"Welcome to nginx"* || $body == *"Apache2 "*" Default Page"* || $body == *"Test Page for"* || $body == *"It works!"* ]] && add_finding WEB-011 web WARN low "$base" "Default welcome page is served" "HTTP $code from the default virtual host" "your site, or 444/404" "default page" "Remove or replace the default virtual host."
    if [[ $u == https* ]]; then hit=""; for h in strict-transport-security x-content-type-options; do grep -qi "^$h:" <<<"$hdr" || hit+="$h "; done; [[ -n $hit ]] && add_finding WEB-012 web WARN low "$base" "Security headers missing on the default HTTPS host" "missing: $hit" present missing "Add the headers per site; check each virtual host as well."; fi
    for f in .git/HEAD .env server-status; do code=$(curl -ks -o "$body_f" -w '%{http_code}' --max-time 5 -- "$base/$f" 2>/dev/null || true); [[ $code == 200 ]] || continue
      if { [[ $f == .git/HEAD ]] && grep -q '^ref:' "$body_f"; } || { [[ $f == .env ]] && grep -qE '^[A-Z_]+=' "$body_f"; } || { [[ $f == server-status ]] && grep -qi 'apache server status' "$body_f"; }; then
        [[ $f == server-status ]] && { add_finding WEB-014 web PASS info "$base/$f" "server-status answers on loopback only as tested" "verify that it is not reachable remotely"; continue; }
        add_finding WEB-013 web FAIL critical "$base/$f" "Sensitive path is served over HTTP" "GET /$f returned 200 with matching content" "403/404" 200 "Block it now and rotate exposed secrets."; fi; done
  done
}

# --- Database ----------------------------------------------------------------
mysql_cli() { if has mariadb; then echo mariadb; else echo mysql; fi; }
mysql_q() { local c; c=$(mysql_cli); has "$c" || return 1; with_timeout 10 "$c" --connect-timeout=5 -N -B -e "$1" 2>/dev/null; }
pg_q() { has runuser || return 1; (cd / && with_timeout 10 runuser -u postgres -- psql -X -At -c "$1") 2>/dev/null; }
redis_conf() { local f; for f in /etc/redis/redis.conf /etc/redis.conf /etc/valkey/valkey.conf /etc/redis/default.conf /etc/valkey/default.conf; do [[ -r $f ]] && { echo "$f"; return 0; }; done; return 1; }
redis_cli() { if has redis-cli; then echo redis-cli; elif has valkey-cli; then echo valkey-cli; else return 1; fi; }
db_scope_check() { # id port engine
  local sc a; read -r sc a <<<"$(port_scope "$2")"
  case $sc in none) add_finding DB-001 database PASS info "$1" "$1 has no TCP listener on $2" "socket-only or different port" ;; local) add_finding DB-001 database PASS info "$1" "$1 listens on loopback only" "$a:$2" ;;
    *) chk DB-001 database high "$1" "" "$1 listens on a non-loopback address" "$a:$2, firewall state $(fw_state "$2" tcp)" "127.0.0.1 unless remote clients are required" "$a" "Bind to 127.0.0.1 (menu 04), or restrict sources in the firewall and require TLS." 2 ;; esac
}
database_audit() {
  local r f any=0 v c
  if proc_running 'mysqld|mariadbd'; then any=1; db_scope_check mysql/mariadb 3306
    if ((IS_ROOT)) && r=$(mysql_q "SELECT CONCAT(user,'@',host) FROM mysql.user WHERE user=''"); then
      chk DB-002 database high mysql "No anonymous accounts" "Anonymous MySQL accounts exist" "${r:-0 rows}" none "$r" "Drop the anonymous accounts." "$([[ -n $r ]] && echo 1 || echo 0)"
      r=$(mysql_q "SELECT CONCAT(user,'@',host) FROM mysql.user WHERE user='root' AND host NOT IN ('localhost','127.0.0.1','::1')" || true); chk DB-003 database high mysql "root is limited to local hosts" "MySQL root can log in remotely" "${r:-local only}" "localhost only" "$r" "Drop remote root accounts." "$([[ -n $r ]] && echo 1 || echo 0)"
      r=$(mysql_q "SELECT CONCAT(user,'@',host) FROM mysql.user WHERE authentication_string='' AND plugin NOT IN ('unix_socket','auth_socket','mysql_no_login') AND user NOT IN ('mariadb.sys','PUBLIC','')" || true)
      [[ -n $r ]] && [[ $(mysql_cli) == mariadb ]] && r=$(mysql_q "SELECT CONCAT(user,'@',host) FROM mysql.global_priv WHERE JSON_VALUE(priv,'\$.authentication_string') IN ('') AND JSON_VALUE(priv,'\$.plugin') NOT IN ('unix_socket') AND priv NOT LIKE '%unix_socket%' AND priv NOT LIKE '%\"is_role\":true%' AND JSON_VALUE(priv,'\$.account_locked') IS NULL" || true)
      chk DB-004 database critical mysql "No accounts with an empty password" "MySQL accounts without a password" "${r:-0 rows}" none "$r" "Set a password or drop the account." "$([[ -n $r ]] && echo 1 || echo 0)"
      r=$(mysql_q "SELECT CONCAT(user,'@',host) FROM mysql.user WHERE Super_priv='Y' AND user NOT IN ('root','mysql','mariadb.sys','mysql.sys','mysql.session','mysql.infoschema','debian-sys-maint')" || true); [[ -n $r ]] && add_finding DB-005 database WARN medium mysql "Non-root accounts hold SUPER" "$r" "least privilege" "$r" "Grant only the schema privileges that the application needs."
    else add_finding DB-002 database UNKNOWN info mysql "MySQL accounts not assessed" "socket login as root was not possible"; fi
  fi
  if proc_running 'postgres|postmaster'; then any=1; db_scope_check postgresql 5432
    if ((IS_ROOT)) && f=$(pg_q 'SHOW hba_file') && [[ -r $f ]]; then
      r=$(awk '$1 ~ /^host/ && $NF=="trust"' "$f" | tr -s ' ' ); v=$(awk '$1=="local" && $NF=="trust"' "$f" | tr -s ' ')
      chk DB-006 database critical postgresql "No 'trust' network rules" "PostgreSQL accepts network logins without a password" "${r:-$f reviewed}" "scram-sha-256" "$r" "Replace trust with scram-sha-256." "$([[ -n $r ]] && echo 1 || echo 0)"
      [[ -n $v ]] && add_finding DB-007 database WARN medium postgresql "Local 'trust' authentication" "$v" "peer or scram-sha-256" trust "Any local user can become any database role."
      r=$(awk '$1 ~ /^host/ && $NF=="md5"' "$f"); [[ -n $r ]] && add_finding DB-008 database WARN low postgresql "Legacy md5 authentication" "$r" scram-sha-256 md5 "Set password_encryption=scram-sha-256, reset passwords, then change the rule."
      r=$(awk '$1 ~ /^host/ && ($4=="0.0.0.0/0"||$4=="::/0"||$4=="all")' "$f"); [[ -n $r ]] && add_finding DB-009 database WARN high postgresql "pg_hba allows every address" "$r" "specific networks" "$r" "Limit the CIDR."
    else add_finding DB-006 database UNKNOWN info postgresql "pg_hba.conf not assessed" "needs root and a local peer login"; fi
  fi
  if proc_running 'redis-server|valkey-server'; then any=1; db_scope_check redis 6379
    if c=$(redis_cli); then r=$(with_timeout 5 "$c" -h 127.0.0.1 ping 2>&1 || true)
      if [[ $r == PONG ]]; then if [[ $(port_scope 6379) == local* ]]; then chk DB-010 database low redis "" "Redis accepts local commands without a password" "PING answered PONG without AUTH" "requirepass or ACL" "no auth" "Set requirepass; any local process can read and write the data." 2; else add_finding DB-010 database FAIL critical redis "Redis is unauthenticated on a non-loopback address" "PING answered PONG without AUTH" "authentication" none "Bind to loopback and set requirepass at once."; fi
      elif [[ $r == *NOAUTH* ]]; then add_finding DB-010 database PASS info redis "Redis requires authentication" "$r"; else add_finding DB-010 database UNKNOWN info redis "Redis did not answer on 127.0.0.1" "$r"; fi; fi
  fi
  if proc_running mongod; then any=1; db_scope_check mongodb 27017; r=$(cap grep -E '^\s*authorization:' /etc/mongod.conf); chk DB-011 database high mongodb "MongoDB authorization is enabled" "MongoDB authorization is not enabled" "${r:-no security.authorization in /etc/mongod.conf}" "authorization: enabled" "${r:-unset}" "Create an admin user, then enable security.authorization." "$([[ $r == *enabled* ]] && echo 0 || echo 1)"; fi
  if ((any)); then backup_present db && add_finding DB-020 backup PASS info database "Database backups exist" "$(backup_present db)" || add_finding DB-020 backup WARN medium database "No AllSet database backup found" "looked in ${CFG[backup_dir]}/db" "recent verified dump" none "Create one (menu 04 or 15), or record an exception if another tool handles it."
  else add_finding DB-000 database SKIPPED info database "No running database server found"; fi
}
backup_present() { local f; f=$(find "${CFG[backup_dir]}/$1" -type f -mtime "-${CFG[backup_retention]}" ! -name '*.sha256' 2>/dev/null | sort | tail -n 1 || true); [[ -n $f ]] && echo "$f"; }

# --- Filesystem --------------------------------------------------------------
readonly SUID_KNOWN='/(su|sudo|sudo-rs|su-rs|sudoedit|mount|umount|passwd|chsh|chfn|gpasswd|newgrp|sg|chage|expiry|crontab|at|ping6?|fusermount3?|pkexec|polkit-agent-helper-1|dbus-daemon-launch-helper|ssh-keysign|unix_chkpwd|unix2_chkpwd|pam_timestamp_check|pam_extrausers_chkpwd|userhelper|usernetctl|staprun|newuidmap|newgidmap|mount\.(nfs|cifs|fuse|ecryptfs_private)|utempter|write|wall|bsd-write|ssh-agent|locate|plocate|mlocate|dotlockfile|snap-confine|exim4?|postdrop|postqueue|sendmail(\.sendmail)?|chrome-sandbox|Xorg\.wrap|grub2-set-bootflag|cockpit-session|bbsuid|unix_chkpwd|doas|ntfs-3g|vmware-user-suid-wrapper|pppd|lxc-user-nic|ksu|ssh-keysign|screen[0-9.-]*|incus-user|suexec|abrt-action-install-debuginfo-to-abrt-cache|kismet.*|traceroute6?|sudo_logsrvd|expiry|mtr-packet|pam-auth-update|permissions|chkstat|clockdiff|agetty|opiesu|procmail|lockfile|maildrop)$'
filesystem_audit() {
  local f p r m o max=4 depth=""; local -a X=(-xdev)
  for f in /etc/passwd:644 /etc/group:644 /etc/shadow:640 /etc/gshadow:640 /etc/sudoers:440 /etc/crontab:644 /etc/ssh/sshd_config:644; do
    m=${f#*:}; f=${f%:*}; [[ -e $f ]] || continue; p=$(file_mode "$f"); o=$(file_owner "$f")
    if (((8#$p & ~8#$m & 8#0077) != 0)) || [[ ${o%%:*} != root ]]; then add_finding FS-001 filesystem FAIL high "$f" "Unsafe mode or owner on $f" "mode=$p owner=$o" "at most $m, owner root" "$p $o" "chmod $m $f; chown root $f"; else add_finding FS-001 filesystem PASS info "$f" "$f permissions are safe" "mode=$p owner=$o"; fi
  done
  p=$(cap stat -c '%a' /tmp); chk FS-002 filesystem high /tmp "/tmp has the sticky bit" "/tmp lacks the sticky bit" "mode=$p" 1777 "$p" "chmod 1777 /tmp" "$([[ $p == 1* ]] && echo 0 || echo 1)"
  if has findmnt; then r=$(cap findmnt -no OPTIONS -T /tmp); [[ $(cap findmnt -no TARGET -T /tmp) == /tmp ]] && chk FS-003 filesystem low /tmp "/tmp is mounted nosuid,nodev" "/tmp mount lacks hardening options" "$r" "nosuid,nodev" "$r" "Add nosuid,nodev to the /tmp mount." "$([[ $r == *nosuid* && $r == *nodev* ]] && echo 0 || echo 2)"; fi
  case ${CFG[diagnostic_depth]} in quick) max=2 ;; deep) max=30 ;; *) max=6 ;; esac
  r=$(find /etc /usr/local /opt /root "${X[@]}" -maxdepth "$max" -type f -perm -0002 2>/dev/null | limit_lines 10 || true)
  chk FS-004 filesystem high filesystem "No world-writable files in system paths" "World-writable files in system paths" "${r:-searched /etc /usr/local /opt /root to depth $max}" none found "chmod o-w the listed files after checking what uses them." "$([[ -n $r ]] && echo 1 || echo 0)"
  if ((IS_ROOT)); then
    r=$(find / "${X[@]}" \( -path /proc -o -path /var/lib/docker -o -path /var/lib/containers -o -path /snap \) -prune -o -type f \( -perm -4000 -o -perm -2000 \) -print 2>/dev/null | grep -vE "$SUID_KNOWN" || true); o=""
    for f in $r; do pkg_owner "$f" || o+="$f "; done
    chk FS-005 filesystem high filesystem "No unexpected SUID/SGID binaries" "SUID/SGID files not owned by any package" "${o:-packaged files reviewed; $(wc -w <<<"$r") outside the common list but package-owned}" "known, packaged binaries" "$o" "Investigate each file. Unpackaged SUID files are a classic persistence technique." "$([[ -n $o ]] && echo 1 || echo 0)"
    r=$(grep -rlE --include='*' -m1 -- '-----BEGIN ([A-Z]+ )?PRIVATE KEY-----' /etc /root /home /srv /opt /var/www 2>/dev/null | limit_lines 200 || true); o=""
    for f in $r; do [[ -f $f ]] || continue; p=$(file_mode "$f"); ((8#$p & 8#004)) && [[ $f != *snakeoil* && $f != */test*/* && $f != */examples/* ]] && o+="$f($p) "; done
    chk FS-006 filesystem high filesystem "No world-readable private keys found" "World-readable private keys" "${o:-searched /etc /root /home /srv /opt /var/www}" "600 or 640" "$o" "chmod 600 the keys, and replace them if other users had access." "$([[ -n $o ]] && echo 1 || echo 0)"
  else add_finding FS-005 filesystem UNKNOWN info filesystem "SUID and private key checks need root"; fi
  r=$(find /etc /root /home /srv /opt "${X[@]}" -maxdepth 4 -type f \( -name '*.sql' -o -name '*.sql.gz' -o -name 'shadow*' -o -name '*.env' -o -name '.env' -o -name '*backup*.tar*' \) -perm -0004 ! -name shadow.h 2>/dev/null | limit_lines 8 || true)
  [[ -n $r ]] && add_finding FS-007 filesystem WARN medium filesystem "World-readable files that may hold secrets" "$r" "not world-readable" "o+r" "Review and chmod 600 where appropriate."
  r=$(cap awk '$1=="UMASK"{print $2}' /etc/login.defs); [[ -n $r ]] && chk FS-008 filesystem low login.defs "Default umask is $r" "Default umask is permissive" "UMASK $r" "022 or stricter" "$r" "Set UMASK 027." "$(((8#$r & 8#022) == 8#022 ? 0 : 2))"
  storage_checks
}
storage_checks() {
  local fs pct mnt n=0
  while read -r fs _ _ _ pct mnt; do
    pct=${pct%\%}; is_int "$pct" || continue
    if ((pct >= 10#${CFG[disk_crit]})); then add_finding STO-001 storage FAIL critical "$mnt" "Filesystem $mnt is almost full" "$fs $pct% used" "< ${CFG[disk_warn]}%" "$pct%" "Free space now (menu 23), services fail when it fills up."; n=1
    elif ((pct >= 10#${CFG[disk_warn]})); then add_finding STO-001 storage WARN medium "$mnt" "Filesystem $mnt is filling up" "$fs $pct% used" "< ${CFG[disk_warn]}%" "$pct%" "Plan a cleanup or an extension."; n=1; fi
  done < <(cap df -P -k | awk 'NR>1 && $1 !~ /^(tmpfs|devtmpfs|udev|shm|none|efivarfs|\/dev\/loop)/ && $6 !~ /^\/(proc|sys|dev|run|snap|etc\/)/' | sort -u -k1,1)
  ((n)) || add_finding STO-001 storage PASS info disks "Filesystem capacity is healthy" "/ at $(disk_pct /)%"
  while read -r fs _ _ _ pct mnt; do pct=${pct%\%}; is_int "$pct" && ((pct >= 85)) && add_finding STO-002 storage WARN high "$mnt" "Inodes are nearly exhausted on $mnt" "$pct% inodes used" "< 85%" "$pct%" "Find directories with many small files (sessions, cache, mail queue)."; done < <(cap df -P -i | awk 'NR>1 && $1 ~ /^\/dev/ && $1 !~ /loop/')
  if grep -q '^md.*\[.*_.*\]\|\[[U]*_[U_]*\]' /proc/mdstat 2>/dev/null; then add_finding STO-003 storage FAIL critical RAID "Software RAID array is degraded" "$(grep -A1 '^md' /proc/mdstat | tr '\n' ' ')" "all members up" degraded "Replace the failed member."; fi
  if awk '$4 ~ /(^|,)ro(,|$)/ && ($2=="/"||$2=="/var"||$2=="/etc")' /proc/mounts | grep -q .; then ((IMMUTABLE)) || add_finding STO-004 storage FAIL high mounts "A system filesystem is mounted read-only" "$(awk '$4 ~ /(^|,)ro(,|$)/ && ($2=="/"||$2=="/var"||$2=="/etc"){print $1,$2}' /proc/mounts)" rw ro "Check dmesg for I/O errors before remounting."; fi
  return 0
}

# --- Accounts ----------------------------------------------------------------
account_audit() {
  local r g m u d last
  r=$(awk -F: '$3==0 && $1!="root"{print $1}' /etc/passwd | tr '\n' ' '); chk ACC-001 account critical accounts "Only root has UID 0" "Extra accounts with UID 0" "${r:-root only}" "root only" "$r" "Investigate immediately. Extra UID 0 accounts are a common backdoor." "$([[ -n $r ]] && echo 1 || echo 0)"
  if ((IS_ROOT)); then
    r=$(awk -F: '$2==""{print $1}' /etc/shadow 2>/dev/null | tr '\n' ' '); chk ACC-002 account critical accounts "No passwordless accounts" "Accounts without a password" "${r:-0 accounts}" none "$r" "Lock or set a password: passwd -l USER." "$([[ -n $r ]] && echo 1 || echo 0)"
    r=$(cat /etc/sudoers /etc/sudoers.d/* 2>/dev/null | grep -vE '^\s*(#|$|Defaults)' | grep -E 'NOPASSWD:?\s*ALL' || true)
    chk ACC-003 account medium sudo "No blanket NOPASSWD sudo rule" "Passwordless sudo to everything" "${r:-sudoers reviewed}" "password, or limited commands" "$r" "Common on cloud images (cloud-init user). Limit it, or record an exception." "$([[ -n $r ]] && echo 2 || echo 0)"
    if has visudo; then if m=$(visudo -c 2>&1); then add_finding ACC-004 account PASS info sudo "sudoers syntax is valid"; else add_finding ACC-004 account FAIL high sudo "sudoers has errors" "$m" valid invalid "Fix it with visudo."; fi; fi
    for r in /etc/sudoers.d/*; do [[ -f $r ]] && { m=$(file_mode "$r"); ((8#$m & 8#022)) && add_finding ACC-005 account FAIL critical "$r" "sudoers file is writable by others" "mode=$m" 440 "$m" "chmod 440 $r"; }; done
  else add_finding ACC-002 account UNKNOWN info accounts "Shadow and sudoers checks need root"; fi
  r=$(awk -F: '$3>0 && $3<1000 && $7 !~ /(nologin|false|sync|shutdown|halt|null)$/ && $7!="" {print $1":"$7}' /etc/passwd | tr '\n' ' ')
  chk ACC-006 account low accounts "System accounts have no login shell" "System accounts with a login shell" "${r:-reviewed}" "nologin" "$r" "Normal for some packages (postgres, git). Verify the others." "$([[ -n $r ]] && echo 2 || echo 0)"
  for g in sudo wheel admin docker lxd incus libvirt disk shadow; do m=$(awk -F: -v g=$g '$1==g{print $4}' /etc/group); [[ -n $m ]] && add_finding ACC-007 account PASS info "$g" "Privileged group $g: $m" "members of docker, lxd, incus and disk are root-equivalent. Confirm each member"; done
  if ((IS_ROOT)) && has lastlog; then for u in $(awk -F: '$1=="sudo"||$1=="wheel"{print $4}' /etc/group | tr ',' ' '); do last=$(cap lastlog -b 90 -u "$u" | awk 'NR>1'); [[ -n $last ]] && add_finding ACC-008 account WARN low "$u" "Privileged account inactive for 90+ days" "$last" "active or removed" inactive "Disable the account if it is no longer needed."; done; fi
  d=$(cap awk '$1=="PASS_MAX_DAYS"{print $2}' /etc/login.defs); [[ -n $d ]] && add_finding ACC-009 account PASS info login.defs "Password ageing: max $d days" "$(cap awk '/^PASS_(MIN|WARN)/{printf "%s=%s ",$1,$2}' /etc/login.defs)"
  if [[ -d /etc/pam.d ]]; then if grep -rqsE '^[^#].*pam_(pwquality|cracklib|passwdqc)' /etc/pam.d; then add_finding ACC-010 account PASS info PAM "Password quality module is active"; else chk ACC-010 account low PAM "" "No password quality enforcement in PAM" "pam_pwquality not found in /etc/pam.d" pam_pwquality absent "Install libpam-pwquality if local passwords are used." 2; fi; fi
  r=$(find /etc/passwd /etc/shadow /etc/group /etc/sudoers -mtime -2 2>/dev/null | tr '\n' ' ' || true); [[ -n $r ]] && add_finding ACC-011 account PASS info accounts "Account files changed within 48 hours" "$r. Expected after provisioning; otherwise investigate"
  return 0
}

# --- Kernel ------------------------------------------------------------------
sysctl_get() { cap cat "/proc/sys/${1//.//}" | tr '\t' ' '; }
# key|op|value|severity|description
readonly SYSCTL_BASE="net.ipv4.tcp_syncookies|eq|1|medium|SYN flood protection
net.ipv4.conf.all.accept_source_route|eq|0|medium|Source routing disabled
net.ipv4.conf.all.accept_redirects|eq|0|low|ICMP redirects ignored
net.ipv6.conf.all.accept_redirects|eq|0|low|IPv6 redirects ignored
net.ipv4.conf.all.send_redirects|eq|0|low|Router redirects not sent
net.ipv4.icmp_echo_ignore_broadcasts|eq|1|low|Broadcast ping ignored
net.ipv4.conf.all.rp_filter|ge|1|low|Reverse path filtering
kernel.kptr_restrict|ge|1|low|Kernel pointers hidden
kernel.dmesg_restrict|ge|1|low|dmesg restricted
kernel.unprivileged_bpf_disabled|ge|1|medium|Unprivileged BPF disabled
kernel.randomize_va_space|eq|2|high|Full address space randomization
kernel.yama.ptrace_scope|ge|1|low|ptrace restricted
fs.protected_symlinks|eq|1|medium|Symlink protection
fs.protected_hardlinks|eq|1|medium|Hardlink protection
fs.suid_dumpable|eq|0|low|No core dumps from SUID programs"
kernel_audit() {
  local k op want sev d v bad fwd
  while IFS='|' read -r k op want sev d; do
    v=$(sysctl_get "$k"); [[ -n $v ]] || { add_finding KRN-001 kernel SKIPPED info "$k" "$k is not available on this kernel"; continue; }
    is_int "$v" || continue; bad=0; case $op in eq) [[ $v == "$want" ]] || bad=2 ;; ge) ((v >= want)) || bad=2 ;; esac
    [[ $k == fs.suid_dumpable && $v == 2 ]] && bad=0
    chk "KRN-$(printf '%s' "$k" | cksum | awk '{printf "%03d",$1%1000}')" kernel "$sev" "$k" "$d" "$d: not set" "$k=$v" "$op $want" "$v" "Apply the kernel profile (menu 10)." $bad
  done <<<"$SYSCTL_BASE"
  fwd=$(sysctl_get net.ipv4.ip_forward)
  if [[ $fwd == 1 ]]; then if has dockerd || has podman || has kubelet || has incus || has libvirtd || has wg || proc_running 'tailscaled|openvpn'; then add_finding KRN-900 kernel PASS info ip_forward "IP forwarding is on and expected" "containers, VPN or virtualization software present"; else chk KRN-900 kernel low ip_forward "" "IP forwarding is on without an obvious need" "net.ipv4.ip_forward=1" 0 1 "Disable it if this host does not route." 2; fi; else add_finding KRN-900 kernel PASS info ip_forward "IP forwarding is off"; fi
}
mac_audit() {
  local s d; s=$(mac_status)
  case $s in
    "SELinux Enforcing" | "AppArmor enabled"*) add_finding MAC-001 mac PASS info MAC "$s" ;;
    *Permissive*) chk MAC-001 mac medium SELinux "" "SELinux is permissive" "$s" Enforcing Permissive "Review denials (ausearch -m avc), then set enforcing." 2 ;;
    *) if [[ $CONTAINER != no ]]; then add_finding MAC-001 mac UNKNOWN info MAC "MAC is controlled by the container host"; else chk MAC-001 mac medium MAC "" "No mandatory access control active" "$s" "SELinux or AppArmor" none "Enable the framework that your distribution supports." 2; fi ;;
  esac
  if [[ $s == SELinux* ]] && ((IS_ROOT)) && has ausearch; then d=$(cap ausearch -m avc -ts today | grep -c '^type=AVC' || true); ((${d:-0} > 0)) && add_finding MAC-002 mac WARN low SELinux "SELinux denials today" "$d AVC records" 0 "$d" "Fix labels or booleans. Do not disable SELinux."; fi
  if [[ $s == AppArmor* ]] && has journalctl; then d=$(cap journalctl -k --since today --no-pager | grep -c 'apparmor="DENIED"' || true); ((${d:-0} > 0)) && add_finding MAC-002 mac WARN low AppArmor "AppArmor denials today" "$d denials" 0 "$d" "Adjust the profile. Do not disable AppArmor."; fi
  return 0
}

# --- systemd -----------------------------------------------------------------
systemd_audit() {
  [[ $INIT == systemd ]] || { add_finding SYS-001 systemd SKIPPED info systemd "systemd checks do not apply (init: $INIT)"; return 0; }
  local r u n p f; r=$(cap systemctl list-units --state=failed --no-legend --plain | awk '{print $1}' | tr '\n' ' ')
  chk SYS-001 service high systemd "No failed units" "Failed systemd units" "${r:-0 units}" none "$r" "Inspect: systemctl status UNIT (menu 21)." "$([[ -n $r ]] && echo 2 || echo 0)"
  for u in $(cap systemctl list-units --type=service --state=running --no-legend --plain | awk '{print $1}'); do
    n=$(cap systemctl show -p NRestarts --value "$u"); is_int "$n" && ((n > 5)) && add_finding SYS-002 service WARN medium "$u" "Service restarts repeatedly" "NRestarts=$n" "0-5" "$n" "Read its log and fix the crash cause."
  done
  r=$(cap find /etc/systemd/system /run/systemd/system -maxdepth 2 -type f \( -name '*.service' -o -name '*.timer' -o -name '*.conf' \) | grep -v allset); n=$(grep -c . <<<"$r" || true)
  add_finding SYS-003 systemd PASS info systemd "Local units and overrides: $n" "$(tr '\n' ' ' <<<"$r" | cut -c1-400). Confirm that you recognize them"
  while IFS= read -r f; do [[ -n $f ]] || continue
    p=$(file_mode "$f"); ((8#$p & 8#022)) && add_finding SYS-004 systemd FAIL critical "$f" "Unit file is writable by others" "mode=$p" 644 "$p" "chmod 644 $f"
    for n in $(awk -F= '/^ExecStart=/{sub(/^[-@:+!]*/,"",$2);split($2,a," ");print a[1]}' "$f"); do [[ -e $n ]] || { [[ $n == /* ]] && add_finding SYS-005 systemd WARN medium "$f" "ExecStart target does not exist" "$n" "existing file" missing "Fix or remove the unit."; continue; }; p=$(file_mode "$n"); ((8#$p & 8#002)) && add_finding SYS-006 systemd FAIL critical "$n" "Program started by systemd is world-writable" "$f -> $n mode=$p" "not writable" "$p" "chmod o-w $n"; done
    for n in $(awk -F= '/^EnvironmentFile=/{sub(/^-/,"",$2);print $2}' "$f"); do [[ -f $n ]] && { p=$(file_mode "$n"); ((8#$p & 8#004)) && grep -qiE '(pass|secret|token|key)[a-z_]*=' "$n" && add_finding SYS-007 systemd WARN medium "$n" "World-readable environment file with secrets" "mode=$p, used by $f" 600 "$p" "chmod 600 $n"; }; done
    if [[ $f == *.service ]] && ! grep -qE '^(User=|DynamicUser=)' "$f" && ! grep -qE '^(NoNewPrivileges|ProtectSystem|PrivateTmp)=' "$f" && [[ $f == /etc/systemd/system/* && $f != *.d/* ]]; then add_finding SYS-008 systemd WARN low "$f" "Local service runs as root without sandboxing" "no User=, NoNewPrivileges= or ProtectSystem=" "least privilege" root "Add User= and basic sandboxing if the service does not need root."; fi
  done <<<"$r"
}

# --- TLS ---------------------------------------------------------------------
cert_files() {
  { for f in /etc/letsencrypt/live/*/fullchain.pem /etc/allset-vps/tls/*.crt; do [[ -r $f ]] && echo "$f"; done
    if has nginx && ((IS_ROOT)); then cap nginx -T | awk '$1=="ssl_certificate"{sub(/;$/,"",$2);print $2}'; fi
    grep -rhsiE '^\s*SSLCertificateFile' /etc/apache2/sites-enabled /etc/apache2/vhosts.d /etc/httpd/conf.d 2>/dev/null | awk '{print $2}'
    grep -hsE '^\s*smtpd_tls_cert_file' /etc/postfix/main.cf | awk -F'= *' '{print $2}'; } | awk 'NF && !s[$0]++'
}
key_for_cert() { local c=$1; case $c in */fullchain.pem) echo "${c%fullchain.pem}privkey.pem" ;; *.crt) if [[ -f ${c%.crt}.key ]]; then echo "${c%.crt}.key"; else echo "/etc/pki/tls/private/$(basename "${c%.crt}").key"; fi ;; *) echo "" ;; esac; }
cert_key_match() { local a b; a=$(openssl x509 -noout -pubkey -in "$1" 2>/dev/null | sha256sum); b=$(openssl pkey -pubout -in "$2" 2>/dev/null | sha256sum); [[ $a == "$b" ]]; }
tls_audit() {
  has openssl || { add_finding TLS-000 tls UNKNOWN info tls "openssl is not installed"; return 0; }
  local c e d k n=0 p sc sig v
  while IFS= read -r c; do
    [[ -r $c ]] || continue; n=$((n + 1))
    e=$(cap openssl x509 -noout -enddate -in "$c"); d=$(openssl_date_iso "${e#notAfter=}"); [[ -n $d ]] || continue; d=$(days_until "$d")
    if ((d < 0)); then add_finding TLS-001 tls FAIL critical "$c" "Certificate has expired" "$e" "valid" "$d days" "Renew now (menu 17)."; elif ((d < 10#${CFG[cert_warn_days]})); then add_finding TLS-001 tls WARN high "$c" "Certificate expires soon" "$e ($d days)" "> ${CFG[cert_warn_days]} days" "$d" "Check automatic renewal."; else add_finding TLS-001 tls PASS info "$c" "Certificate is valid for $d more days" "$e"; fi
    [[ $(cap openssl x509 -noout -subject -in "$c" | sed 's/^subject= *//') == "$(cap openssl x509 -noout -issuer -in "$c" | sed 's/^issuer= *//')" ]] && chk TLS-002 tls low "$c" "" "Self-signed certificate in use" "subject equals issuer" "publicly trusted certificate for public sites" self-signed "Fine for internal use. Use Let's Encrypt for public names." 2
    sig=$(cap openssl x509 -noout -text -in "$c" | awk '/Signature Algorithm/{print $3; exit}'); [[ $sig == *sha1* || $sig == *md5* ]] && add_finding TLS-003 tls FAIL high "$c" "Weak certificate signature" "$sig" sha256 "$sig" "Reissue the certificate."
    k=$(key_for_cert "$c"); if [[ -r $k ]]; then p=$(file_mode "$k"); ((8#$p & 8#007)) && add_finding TLS-004 tls FAIL high "$k" "Private key is accessible to all users" "mode=$p" "600 or 640" "$p" "chmod 600 $k"; cert_key_match "$c" "$k" && add_finding TLS-005 tls PASS info "$c" "Certificate and key match" || add_finding TLS-005 tls FAIL high "$c" "Certificate and private key do not match" "$k" match mismatch "Install the right pair before the next reload."; fi
  done < <(cert_files)
  if compgen -G '/etc/letsencrypt/renewal/*.conf' >/dev/null; then
    if cap systemctl list-timers --all --no-legend | grep -qE 'certbot|renew' || grep -rqs certbot /etc/cron* /var/spool/cron /etc/crontabs 2>/dev/null; then add_finding TLS-006 tls PASS info certbot "Automatic renewal is scheduled"; else add_finding TLS-006 tls FAIL high certbot "No renewal schedule for Let's Encrypt certificates" "no certbot timer or cron entry" "timer or cron" none "Enable certbot.timer (menu 17)."; fi
  fi
  for p in 443 8443; do read -r sc _ <<<"$(port_scope $p)"; [[ $sc == none ]] && continue
    v="$(tls_accepts 127.0.0.1 $p localhost tls1)/$(tls_accepts 127.0.0.1 $p localhost tls1_1)"
    case $v in *yes*) add_finding TLS-007 tls FAIL medium "port $p" "Legacy TLS 1.0/1.1 is accepted" "tls1/tls1_1=$v" "TLS 1.2+" "$v" "Allow TLS 1.2 and 1.3 only." ;; no/no) add_finding TLS-007 tls PASS info "port $p" "TLS 1.0 and 1.1 are rejected" ;; *) add_finding TLS-007 tls UNKNOWN info "port $p" "Legacy TLS not testable with the local OpenSSL" "$v" ;; esac; done
  ((n)) || add_finding TLS-000 tls SKIPPED info tls "No service certificates found"
}

# --- DNS ---------------------------------------------------------------------
dns_audit() {
  local s n=0 r sc id cnt=0
  for s in $(resolv_servers); do n=$((n + 1)); done
  chk DNS-001 dns high resolv.conf "Resolver configured" "No resolver configured" "$(resolv_servers | tr '\n' ' ')" "at least one" none "Configure DNS (menu 02)." "$((n ? 0 : 1))"
  for id in bind unbound dnsmasq; do sw_get $id; proc_running "$SW_RE" && cnt=$((cnt + 1)); done
  ((cnt > 1)) && add_finding DNS-002 dns WARN medium dns "Several DNS servers run at once" "$cnt of bind/unbound/dnsmasq" one "$cnt" "They compete for port 53. Keep one, or split the addresses."
  if ((cnt)); then read -r sc _ <<<"$(port_scope 53 udp)"
    if [[ $sc == public ]]; then
      r=""; has named && r=$(cap named-checkconf -p | awk '/allow-recursion|recursion no/')
      if proc_running named && [[ $r == *"recursion no"* || ($r == *allow-recursion* && $r != *'"any"'*) ]]; then add_finding DNS-003 dns PASS info bind "Recursion is restricted" "$(tr -s '\n\t ' ' ' <<<"$r")"
      elif proc_running named && [[ $r != *'"any"'* ]]; then add_finding DNS-003 dns PASS info bind "Recursion uses BIND's safe default (localnets, localhost)" "no allow-recursion statement"
      elif [[ $r == *'"any"'* ]]; then add_finding DNS-003 dns FAIL high bind "Open recursion" "$r" "trusted networks" any "allow-recursion { localhost; localnets; };"
      elif proc_running unbound; then r=$(cap unbound-checkconf -o access-control); [[ $r == *"0.0.0.0/0 allow"* || $r == *"::/0 allow"* ]] && add_finding DNS-003 dns FAIL high unbound "Open resolver" "$r" "trusted networks" "0.0.0.0/0 allow" "Restrict access-control." || add_finding DNS-003 dns PASS info unbound "Unbound access control is restricted" "${r:-default: localhost only}"
      else add_finding DNS-003 dns WARN medium dnsmasq "DNS service listens publicly" "udp/53 on a non-loopback address" "trusted networks" public "Use interface=/listen-address= and the firewall."; fi
    else add_finding DNS-003 dns PASS info dns "Local DNS service is not public" "scope=$sc"; fi
  fi
  s=$(uname -n); r=$(cap getent hosts "$s"); chk DNS-004 dns low hostname "Hostname resolves locally" "Hostname does not resolve" "$s -> ${r:-nothing}" "entry in /etc/hosts" none "Add '127.0.1.1 $s' to /etc/hosts; sudo and mail software rely on it." "$([[ -n $r ]] && echo 0 || echo 2)"
}

# EN: Public DNS posture of a domain: SPF, DKIM, DMARC, MX, CAA, delegation.
# ID: Postur DNS publik sebuah domain: SPF, DKIM, DMARC, MX, CAA, delegasi.
domain_audit() {
  local d=$1 sel=$2 r n mx ip ptr
  dns_can || { add_finding MAIL-000 dns UNKNOWN info "$d" "dig is required" "install dnsutils"; return 0; }
  r=$(dns_query NS "$d"); chk DOM-001 dns high "$d" "Delegation present" "No NS records" "$(tr '\n' ' ' <<<"$r")" "2+ name servers" none "Check the registrar delegation." "$([[ -n $r ]] && echo 0 || echo 1)"
  mx=$(dns_query MX "$d"); chk MAIL-001 dns medium "$d" "MX present" "No MX record" "$(tr '\n' ' ' <<<"$mx")" "MX to a mail host" none "Add an MX record if the domain receives mail." "$([[ -n $mx ]] && echo 0 || echo 2)"
  while read -r _ r; do [[ -n $r && $r != . ]] || continue; r=${r%.}; [[ -n $(dns_query CNAME "$r") ]] && add_finding MAIL-002 dns WARN medium "$r" "MX points to a CNAME" "$r" "A/AAAA host" CNAME "RFC 2181 requires an address record."; [[ -n $(dns_query A "$r")$(dns_query AAAA "$r") ]] || add_finding MAIL-003 dns FAIL high "$r" "MX host does not resolve" "$r" address none "Create the A/AAAA record."; done <<<"$mx"
  r=$(dns_query TXT "$d" | tr -d '"' | grep -i '^v=spf1' || true); n=$(grep -c . <<<"$r" || true)
  if ((n == 0)); then add_finding MAIL-004 dns WARN medium "$d" "SPF record missing" "no v=spf1 TXT" "one SPF record" none "Publish e.g. v=spf1 mx -all"; elif ((n > 1)); then add_finding MAIL-004 dns FAIL high "$d" "Multiple SPF records (permerror)" "$r" one "$n" "Merge them into one."; elif [[ $r == *+all* ]]; then add_finding MAIL-004 dns FAIL high "$d" "SPF allows everyone" "$r" "-all or ~all" "+all" "Replace +all."; else add_finding MAIL-004 dns PASS info "$d" "SPF present" "$r"; fi
  r=$(dns_query TXT "_dmarc.$d" | tr -d '"'); if [[ $r == *v=DMARC1* ]]; then [[ $r == *p=none* ]] && add_finding MAIL-005 dns WARN low "$d" "DMARC is in monitoring mode" "$r" "p=quarantine or reject" p=none "Tighten it after reviewing reports." || add_finding MAIL-005 dns PASS info "$d" "DMARC enforced" "$r"; else add_finding MAIL-005 dns WARN medium "$d" "DMARC missing" "_dmarc.$d has no v=DMARC1" "DMARC policy" none "Publish v=DMARC1; p=none; rua=mailto:... first."; fi
  r=$(dns_query TXT "$sel._domainkey.$d" | tr -d '" '); if [[ $r == *p=* && $r != *"p=" && $r != *"p=;"* ]]; then add_finding MAIL-006 dns PASS info "$d" "DKIM key published for selector $sel" "${r:0:80}..."; else add_finding MAIL-006 dns WARN medium "$d" "No DKIM key for selector '$sel'" "$sel._domainkey.$d" "p=<public key>" "${r:-none}" "Publish the key, or check the selector name."; fi
  r=$(dns_query CAA "$d"); chk DOM-002 dns low "$d" "CAA present" "No CAA record" "$r" "CAA naming your CA" none "Optional hardening: 0 issue \"letsencrypt.org\"." "$([[ -n $r ]] && echo 0 || echo 2)"
  load_public_ips; ip=$PUB4
  if [[ -n $ip ]]; then ptr=$(dns_ptr "$ip" | first_line); ptr=${ptr%.}
    if [[ -z $ptr ]]; then add_finding MAIL-007 dns WARN medium "$ip" "No reverse DNS for this server" "PTR $ip" "PTR to the mail hostname" none "Set it in the provider panel. Many receivers reject mail without PTR."
    elif [[ " $(dns_query A "$ptr" | tr '\n' ' ') " == *" $ip "* ]]; then add_finding MAIL-007 dns PASS info "$ip" "Reverse DNS is forward-confirmed" "$ip <-> $ptr"; else add_finding MAIL-007 dns WARN medium "$ip" "Reverse DNS does not match forward DNS" "$ip -> $ptr -> $(dns_query A "$ptr" | tr '\n' ' ')" matching mismatch "Align PTR and A record."; fi
  else add_finding MAIL-007 dns UNKNOWN info ptr "Public IP unknown, PTR not checked"; fi
}

# --- Containers --------------------------------------------------------------
ctr_cli() { if has docker && docker info >/dev/null 2>&1; then echo docker; elif has podman; then echo podman; else return 1; fi; }
container_audit() {
  local c id n r sc
  if has dockerd; then
    read -r sc _ <<<"$(port_scope 2375)"; [[ $sc == public ]] && add_finding CTR-001 container FAIL critical docker "Docker API is exposed without TLS on tcp/2375" "listening publicly" "unix socket only" public "This is remote root. Remove -H tcp:// immediately."
    if [[ -S /var/run/docker.sock ]]; then r=$(file_mode /var/run/docker.sock); chk CTR-002 container critical docker.sock "Docker socket permissions are safe" "Docker socket is world-accessible" "mode=$r" 660 "$r" "chmod 660 /var/run/docker.sock" "$(((8#$r & 8#006) ? 1 : 0))"; fi
    if [[ -r /etc/docker/daemon.json ]] && grep -q 'insecure-registries' /etc/docker/daemon.json; then add_finding CTR-003 container WARN medium docker "Insecure registries configured" "$(tr -d '\n' </etc/docker/daemon.json | cut -c1-200)" none present "Use TLS registries."; fi
  fi
  c=$(ctr_cli) || { if has docker; then add_finding CTR-000 container UNKNOWN info docker "Docker is not accessible" "daemon stopped or no permission"; else add_finding CTR-000 container SKIPPED info containers "No container runtime found"; fi; return 0; }
  local ids; ids=$(cap "$c" ps -q); [[ -n $ids ]] || { add_finding CTR-000 container PASS info "$c" "No running containers"; return 0; }
  for id in $ids; do
    r=$(cap "$c" inspect -f '{{.Name}}|{{.HostConfig.Privileged}}|{{.HostConfig.NetworkMode}}|{{.HostConfig.PidMode}}|{{.HostConfig.Memory}}|{{.Config.User}}|{{.HostConfig.CapAdd}}|{{range .Mounts}}{{.Source}}:{{.Destination}} {{end}}|{{.Config.Image}}|{{.HostConfig.RestartPolicy.Name}}' "$id")
    local priv net pid mem user capa mounts img m; IFS='|' read -r n priv net pid mem user capa mounts img _ <<<"$r"; n=${n#/}
    [[ $priv == true ]] && add_finding CTR-010 container FAIL high "$n" "Privileged container" "--privileged" "specific capabilities" true "A compromise equals host root. Drop --privileged."
    [[ $net == host ]] && add_finding CTR-011 container WARN medium "$n" "Container uses the host network" "network=host" "bridge network" host "Publish only the needed ports."
    [[ $pid == host ]] && add_finding CTR-012 container WARN high "$n" "Container shares the host PID namespace" "pid=host" private host "Remove --pid=host."
    for m in $mounts; do case ${m%%:*} in /var/run/docker.sock | /run/docker.sock | /run/podman/podman.sock) add_finding CTR-013 container FAIL high "$n" "Container runtime socket is mounted" "$m" "not mounted" mounted "This grants host root. Use a filtering socket proxy if required." ;; / | /etc | /root | /boot | /proc | /sys | /dev) add_finding CTR-014 container WARN high "$n" "Sensitive host path mounted" "$m" "narrow paths, read-only" "$m" "Mount only what is needed, with :ro." ;; esac; done
    [[ $capa =~ (SYS_ADMIN|NET_ADMIN|ALL|SYS_PTRACE|SYS_MODULE) ]] && add_finding CTR-015 container WARN medium "$n" "Powerful capabilities added" "$capa" minimal "$capa" "Drop capabilities that are not needed."
    [[ $mem == 0 ]] && chk CTR-016 container low "$n" "" "No memory limit" "Memory=0" "explicit limit" unlimited "Set --memory so one container cannot exhaust the host." 2
    [[ -z $user || $user == 0 || $user == root ]] && chk CTR-017 container low "$n" "" "Container process runs as root" "User='${user:-}'" "non-root user" root "Use an image with USER, or set --user." 2
    [[ $img == *:latest || ($img != *:* && $img != *@*) ]] && chk CTR-018 container low "$n" "" "Image tag is not pinned" "$img" "version tag or digest" "$img" "Pin a version for reproducible updates." 2
    r=$(cap "$c" port "$id" | grep -E '0\.0\.0\.0|\[::\]' | tr '\n' ' '); [[ -n $r ]] && add_finding CTR-019 container PASS info "$n" "Publicly published ports: inventory" "$r. Docker bypasses ufw/nftables input rules for these"
  done
}
cloud_audit() {
  local f p r=""
  for f in /etc/cloud/cloud.cfg /etc/cloud/cloud.cfg.d/*.cfg; do [[ -r $f ]] && grep -qE '^\s*ssh_pwauth:\s*(true|yes|1)' "$f" && add_finding CLD-001 cloud WARN low "$f" "cloud-init enables SSH password login" "ssh_pwauth: true" false true "Set ssh_pwauth: false; it can re-enable passwords on a new instance."; done
  for f in /root/.aws/credentials /home/*/.aws/credentials /root/.config/gcloud/credentials.db /home/*/.config/gcloud/credentials.db /root/.azure /home/*/.azure; do [[ -e $f ]] && { p=$(file_mode "$f"); r+="$f($p) "; }; done
  [[ -n $r ]] && add_finding CLD-002 cloud WARN medium credentials "Long-lived cloud credentials on disk" "$r" "instance role" present "Prefer instance roles. Otherwise chmod 600 and rotate."
  for f in /var/lib/cloud/instance/user-data.txt; do [[ -r $f ]] && grep -qiE '(password|passwd|secret|token)\s*:' "$f" 2>/dev/null && add_finding CLD-003 cloud WARN medium "$f" "cloud-init user data may contain secrets" "matching keys found (values not shown)" "no secrets" present "User data is readable through the metadata service. Rotate those secrets."; done
  [[ $CLOUD != none || $VIRT != none ]] && add_finding CLD-010 cloud UNKNOWN info provider "Provider firewall / security groups NOT ASSESSED" "needs the provider control plane"
  return 0
}

# --- Operations: updates, time, backup, monitoring, resources ----------------
updates_audit() {
  local e d n src; e=$(os_eol_date)
  case $e in rolling) add_finding UPD-001 updates PASS info "$OS_ID" "Rolling release" "stay supported by updating regularly" ;; unknown) add_finding UPD-001 updates UNKNOWN info "$OS_ID" "End-of-life date unknown for $OS_NAME" ;;
    *) d=$(days_until "$e"); if ((d < 0)); then add_finding UPD-001 updates FAIL critical "$OS_ID" "Operating system is past end of life" "$OS_NAME ended $e (free/LTS updates)" supported "$((-d)) days past" "Upgrade the release, or buy extended support."; elif ((d < 180)); then add_finding UPD-001 updates WARN medium "$OS_ID" "Operating system reaches end of life soon" "$OS_NAME ends $e" "> 180 days" "$d days" "Plan the release upgrade."; else add_finding UPD-001 updates PASS info "$OS_ID" "Operating system is supported until $e"; fi ;; esac
  IFS='|' read -r n src <<<"$(pending_security)"
  if [[ $n == '?' ]]; then add_finding UPD-002 updates UNKNOWN info packages "Pending security updates unknown" "$src"; else chk UPD-002 updates high packages "No pending security updates known" "Security updates are pending" "$n via $src" 0 "$n" "Install updates (menu 26)." "$((n > 0 ? 1 : 0))"; fi
  if [[ $CONTAINER == no ]]; then chk UPD-003 updates medium kernel "No reboot pending" "Reboot required to activate updates" "running $KERNEL" "no pending reboot" pending "Schedule a reboot. AllSet never reboots on its own." "$(reboot_needed && echo 2 || echo 0)"; fi
  if auto_updates_enabled; then add_finding UPD-004 updates PASS info updates "Automatic security updates are enabled" "$AUTO_UPD"; else chk UPD-004 updates low updates "" "Automatic security updates are not enabled" "no unattended-upgrades, dnf-automatic or yast2 schedule found" enabled disabled "Enable them (menu 02), or patch on a schedule." 2; fi
}
AUTO_UPD=""
auto_updates_enabled() {
  AUTO_UPD=""
  if grep -rqsE 'APT::Periodic::Unattended-Upgrade\s+"1"' /etc/apt/apt.conf.d && has unattended-upgrade; then AUTO_UPD="unattended-upgrades"; return 0; fi
  local t; for t in dnf-automatic.timer dnf-automatic-install.timer dnf5-automatic.timer transactional-update.timer; do [[ $INIT == systemd ]] && systemctl is-enabled --quiet $t 2>/dev/null && { AUTO_UPD=$t; return 0; }; done
  [[ -x /etc/periodic/daily/allset-apk-upgrade ]] && { AUTO_UPD="apk daily job"; return 0; }
  return 1
}
time_synced() {
  if has chronyc && [[ $(cap chronyc -n tracking) =~ Leap\ status\ +:\ Normal ]]; then echo chrony; return 0; fi
  if has timedatectl && [[ $(cap timedatectl show -p NTPSynchronized --value) == yes ]]; then echo timesyncd; return 0; fi
  if has ntpq && cap ntpq -pn | grep -q '^\*'; then echo ntpd; return 0; fi
  return 1
}
operations_audit() {
  local s m l c; if [[ $CONTAINER != no ]]; then add_finding OPS-001 time SKIPPED info clock "Clock is managed by the container host"; elif s=$(time_synced); then add_finding OPS-001 time PASS info clock "Clock is synchronized" "$s"; else chk OPS-001 time medium clock "" "Clock synchronization not confirmed" "chrony/timesyncd/ntpd report no sync" synchronized unknown "Configure NTP (menu 02). TLS, logs and TOTP depend on it." 2; fi
  if s=$(backup_present files) || s=$(backup_present db); then add_finding OPS-002 backup PASS info backup "Recent AllSet backup found" "$s"; elif has restic || has borg; then add_finding OPS-002 backup UNKNOWN info backup "restic/borg installed, repositories not inspected"; else chk OPS-002 backup medium backup "" "No recent backup found" "none in ${CFG[backup_dir]} within ${CFG[backup_retention]} days" "recent, verified, off-site" none "Create and schedule one (menu 15). Record an exception if provider snapshots are your backup." 2; fi
  if [[ $(sw_group_summary monitoring) == *running* ]] || proc_running 'zabbix_agent.*|telegraf|datadog-agent|collectd|glances|agent'; then add_finding OPS-003 monitoring PASS info monitoring "A monitoring agent is running" "$(sw_group_summary monitoring)"; else chk OPS-003 monitoring low monitoring "" "No monitoring agent detected" "prometheus, node_exporter, netdata, zabbix, telegraf not running" running none "Install one bound to localhost (menu 14)." 2; fi
  m=$(mem_pct); chk SYSR-001 system medium memory "Memory pressure is normal" "Memory usage is high" "$(mem_summary)" "< ${CFG[mem_warn]}%" "$m%" "Find the consumer (menu 21)." "$((m >= 10#${CFG[mem_warn]} ? 2 : 0))"
  l=$(awk '{print int($3)}' /proc/loadavg); c=$(cpu_count); chk SYSR-002 system medium cpu "Load is within CPU capacity" "15-minute load exceeds twice the CPU count" "load $(loadavg), $c CPUs" "<= $((c * 2))" "$l" "Check CPU and I/O (menu 16)." "$((l > c * 2 ? 2 : 0))"
  if ((IS_ROOT)) && has journalctl; then l=$(cap journalctl -k -b --no-pager | grep -ciE 'out of memory|oom-kill' || true); ((${l:-0} > 0)) && add_finding SYSR-003 system WARN high memory "The kernel killed processes for lack of memory" "$l OOM messages since boot" 0 "$l" "Add memory/swap or lower service limits."; fi
  l=$(awk '$3=="Z"{c++} END{print c+0}' /proc/[0-9]*/stat 2>/dev/null || echo 0); ((l > 20)) && add_finding SYSR-004 system WARN low processes "Many zombie processes" "$l" "< 20" "$l" "Restart the parent process."
  sw_get fail2ban; if [[ $(sw_group_summary security) == *running* ]]; then add_finding OPS-004 firewall PASS info "brute force" "Brute-force protection is running" "$(sw_group_summary security)"; elif has sshd && [[ $(sshd_val passwordauthentication) != no ]]; then chk OPS-004 firewall low "brute force" "" "No brute-force protection for SSH passwords" "fail2ban/crowdsec not running" running none "Install fail2ban (menu 10), or disable password logins." 2; fi
  return 0
}

misconfiguration_scan() { ssh_audit; firewall_audit; web_audit; database_audit; filesystem_audit; account_audit; systemd_audit; dns_audit; tls_audit; container_audit; cloud_audit; cron_audit; }
security_audit() { updates_audit; ssh_audit; firewall_audit; kernel_audit; mac_audit; account_audit; filesystem_audit; database_audit; web_audit; tls_audit; container_audit; cloud_audit; cron_audit; operations_audit; }
health_checks() { local d=${CFG[diagnostic_depth]}; updates_audit; ssh_audit; firewall_audit; kernel_audit; mac_audit; account_audit; filesystem_audit; database_audit; web_audit; tls_audit; container_audit; cron_audit; systemd_audit; dns_audit; operations_audit; connectivity_check; CFG[diagnostic_depth]=$d; }

audit_wrap() { title "$1"; findings_reset; load_exceptions; shift; "$@"; show_summary; ((IS_ROOT)) || note "Run as root for complete coverage."; return 0; }
act_mis_full() { audit_wrap "Misconfiguration assessment" misconfiguration_scan; }
act_mis_ssh() { audit_wrap SSH ssh_audit; }
act_mis_fw() { audit_wrap Firewall firewall_audit; }
act_mis_web() { audit_wrap "Web server" web_audit; }
act_mis_db() { audit_wrap Database database_audit; }
act_mis_fs() { audit_wrap Filesystem filesystem_audit; }
act_mis_acc() { audit_wrap Accounts account_audit; }
act_mis_sysd() { audit_wrap systemd systemd_audit; }
act_mis_dns() { audit_wrap DNS dns_audit; }
act_mis_tls() { audit_wrap TLS tls_audit; }
act_mis_ctr() { audit_wrap Containers container_audit; }
act_mis_cloud() { audit_wrap Cloud cloud_audit; }
act_mis_kernel() { audit_wrap "Kernel and MAC" kernel_mac_audit; }
kernel_mac_audit() { kernel_audit; mac_audit; }
act_mis_domain() { local d s; ask d domain "Domain" "" v_domain && ask s selector "DKIM selector" default v_name || return $?; audit_wrap "Public DNS and mail posture of $d" domain_audit "$d" "$s"; }
act_mis_except() {
  local id; ask id finding "Finding ID to accept as an exception (e.g. SSH-003)" "" v_name || return $?
  [[ $id =~ ^[A-Z]+-[0-9A-Z]+$ ]] || { err "Not a finding ID."; return 1; }
  txn_begin "add audit exception $id" || return 1
  { cap cat "$CONF_DIR/exceptions"; echo "$id"; } | sort -u | put_file "$CONF_DIR/exceptions" 0600 && txn_commit
}
act_sec_full() { audit_wrap "Security audit" security_audit; note "Scope: configuration review and package-manager advisories. This is not a complete vulnerability scan and no exploit was run."; }
act_sec_updates() { audit_wrap "Patch status" updates_audit; note "Data source: the package manager's own advisories against its local index. Refresh the index first for current data."; }
act_sec_exposed() { title "Exposed services"; local p a o c; printf '  %-5s %-34s %-6s %-18s %s\n' PROTO ADDRESS PORT PROCESS "HOST FIREWALL"; while read -r p a o c; do [[ -n $o ]] || continue; is_loopback "$a" || printf '  %-5s %-34s %-6s %-18s %s\n' "$p" "$a" "$o" "$c" "$(fw_state "$o" "$p")"; done < <(listeners); note "A public port is not a vulnerability by itself. Compare this list with what you intend to offer."; }
act_sec_tool() {
  local t; choose t tool "Scanner" lynis trivy openscap clamav rkhunter chkrootkit debsecan arch-audit || return $?
  local bin=$t; case $t in openscap) bin=oscap ;; clamav) bin=clamscan ;; esac
  if ! has $bin; then
    [[ $FAMILY == rhel ]] && { ensure_epel || true; }
    [[ $t == trivy && $FAMILY =~ ^(debian|rhel|fedora)$ ]] && { has trivy || vendor_repo_add trivy || return $?; }
    confirm_action "$t is not installed. Install it?" || return $?; pkg_install $t || return 1; ((DRY_RUN)) && return 0
    has $bin || { err "$t is not available on this distribution."; return 1; }
  fi
  case $t in
    lynis) run lynis audit system --quick --no-colors ;; trivy) run trivy rootfs --scanners vuln --severity HIGH,CRITICAL --skip-dirs /proc --skip-dirs /sys / ;;
    openscap) local ds; ds=$(compgen -G "/usr/share/xml/scap/ssg/content/ssg-*${OS_MAJOR}*-ds.xml" | first_line); [[ -n $ds ]] || { err "No SCAP content for this release (install scap-security-guide)."; return 1; }; cap oscap info "$ds" | awk '/Id: xccdf/{print}'; local pr; ask pr profile "Profile ID" xccdf_org.ssgproject.content_profile_standard v_name || return $?; mkdir -p -m 0700 "${CFG[report_dir]}"; run oscap xccdf eval --profile "$pr" --report "${CFG[report_dir]}/openscap.html" "$ds" || true; ok "Report: ${CFG[report_dir]}/openscap.html" ;;
    clamav) local p; ask p path "Path to scan" /home v_path || return $?; run clamscan -r -i -- "$p" || true ;;
    rkhunter) run rkhunter --check --sk --nocolors || true ;; chkrootkit) run chkrootkit -q || true ;; debsecan) run debsecan --suite "$OS_CODENAME" --only-fixed || true ;; arch-audit) run arch-audit ;;
  esac
  note "Signature and version based scanners reduce risk but cannot prove that a system is clean."
}

###############################################################################
# SECTION 16. INITIAL PREPARATION (MENU 02)
# EN: Base provisioning. Every action is idempotent and can run on its own.
# ID: Provisioning dasar. Setiap aksi idempotent dan bisa jalan sendiri.
###############################################################################
readonly ESSENTIALS="curl wget git vim nano htop btop tmux screen jq rsync lsof iproute2 net-tools dnsutils traceroute mtr tcpdump socat netcat openssl gnupg ca-certificates logrotate cron unzip zip tar file procps util-linux pciutils usbutils strace"
act_prep_refresh() { PKG_INDEX_FRESH=0; pkg_update_index && ok "Package index is current."; }
act_prep_upgrade() {
  pkg_update_index || return 1
  plan "Upgrade all packages" "Pending|$(pending_updates) package(s)" "Risk|services may restart; kernel updates need a reboot" "Rollback|package upgrades are not reverted by AllSet; take a snapshot first" "Config|existing configuration files are kept"
  confirm_action "Upgrade now?" || return $?
  package_update || { err "Upgrade failed."; return 1; }
  ((DRY_RUN)) || { ok "Upgrade finished."; reboot_needed && warn "A reboot is required. AllSet will not reboot by itself."; }; return 0
}
act_prep_essentials() {
  [[ $FAMILY == rhel ]] && { ensure_epel || info "Continuing without EPEL; some tools will be unavailable."; }
  pkg_update_index || return 1
  # shellcheck disable=SC2086
  pkg_resolve $ESSENTIALS
  plan "Install essential utilities" "Installed|${#PKG_HAVE[@]}" "Install|${PKG_TODO[*]:-nothing}" "Missing|${PKG_MISSING[*]:-none}"
  ((${#PKG_TODO[@]})) || { ok "All available essentials are installed."; return 0; }
  confirm_action "Install ${#PKG_TODO[@]} package(s)?" || return $?
  # shellcheck disable=SC2086
  pkg_install $ESSENTIALS
}
act_prep_hostname() {
  local h f cur; cur=$(uname -n)
  ask h hostname "Short hostname" "$cur" v_hostname && ask f fqdn "FQDN (or none)" none v_hostname || return $?
  [[ $CONTAINER != no ]] && warn "In containers the hostname is usually set by the runtime."
  plan "Set hostname" "Current|$cur" "New|$h" "FQDN|$f" "Files|/etc/hostname, /etc/hosts"
  confirm_action "Apply?" || return $?
  txn_begin "hostname $cur -> $h" || return 1
  if has hostnamectl && [[ $INIT == systemd ]]; then backup_file /etc/hostname; txn_undo hostnamectl set-hostname "$cur"; run hostnamectl set-hostname "$h" || return 1
  else echo "$h" | put_file /etc/hostname 0644 || return 1; txn_undo hostname "$cur"; run hostname "$h" || warn "Hostname becomes active after a restart."; fi
  local names="$h"; [[ $f != none ]] && names="$f $h"
  awk -v n="$names" '$1=="127.0.1.1"{if(!d)print "127.0.1.1 " n; d=1; next}{print} END{if(!d)print "127.0.1.1 " n}' /etc/hosts | put_file_inplace /etc/hosts || return 1
  txn_commit
}
# EN: Files that are bind mounts (containers) cannot be renamed over.
# ID: File bind mount (container) tidak bisa diganti lewat rename.
put_file_inplace() {
  local p=$1 t; tmp_file; t=$TMP_OUT; cat >"$t"; backup_file "$p" || return 1
  if ((DRY_RUN)) || ! grep -qs " $p " /proc/mounts; then atomic_write "$p" <"$t"; else cat "$t" >"$p"; log WRITE "$p (in place)"; fi
}
act_prep_timezone() {
  local z cur; cur=$(cap readlink -f /etc/localtime); cur=${cur#*/zoneinfo/}
  v_tz() { [[ $1 =~ ^[A-Za-z0-9_+/-]+$ && $1 != *..* && -f /usr/share/zoneinfo/$1 ]]; }
  [[ -d /usr/share/zoneinfo ]] || need_tool zdump tzdata || true
  [[ -d /usr/share/zoneinfo ]] || { ((DRY_RUN)) && return 0; err "tzdata is not installed."; return 1; }
  ask z timezone "Timezone (e.g. Asia/Jakarta, UTC)" "${cur:-UTC}" v_tz || return $?
  confirm_action "Set timezone to $z (now: ${cur:-unknown})?" || return $?
  txn_begin "timezone $z" || return 1
  if [[ $INIT == systemd ]] && has timedatectl; then txn_undo timedatectl set-timezone "${cur:-UTC}"; run timedatectl set-timezone "$z" || return 1
  else txn_undo ln -sfn "/usr/share/zoneinfo/${cur:-UTC}" /etc/localtime; run ln -sfn "/usr/share/zoneinfo/$z" /etc/localtime || return 1; [[ -f /etc/timezone ]] && { echo "$z" | put_file /etc/timezone || return 1; }; fi
  txn_commit
}
act_prep_locale() {
  local l; v_loc() { [[ $1 =~ ^([a-z]{2,3}_[A-Z]{2}|C)\.UTF-8$ ]]; }
  ask l locale "Locale" en_US.UTF-8 v_loc || return $?
  [[ $FAMILY == alpine ]] && { err "Alpine uses musl, which has no locale generation."; return "$E_DENIED"; }
  confirm_action "Set system locale to $l?" || return $?
  txn_begin "locale $l" || return 1
  case $FAMILY in
    debian) has locale-gen || pkg_install locales || return 1; if [[ $l != C.UTF-8 ]]; then { cap grep -vxF "$l UTF-8" /etc/locale.gen; echo "$l UTF-8"; } | put_file /etc/locale.gen || return 1; run_quiet locale-gen || return 1; fi; echo "LANG=$l" | put_file /etc/default/locale ;;
    arch) { cap grep -vxF "$l UTF-8" /etc/locale.gen; echo "$l UTF-8"; } | put_file /etc/locale.gen && run_quiet locale-gen && echo "LANG=$l" | put_file /etc/locale.conf ;;
    rhel | fedora) [[ $l == C.UTF-8 ]] || pkg_install "glibc-langpack-${l%%_*}" || return 1; echo "LANG=$l" | put_file /etc/locale.conf ;;
    *) echo "LANG=$l" | put_file /etc/locale.conf ;;
  esac || return 1
  txn_commit; note "New logins use the new locale."
}
act_prep_ntp() {
  local s; if [[ $CONTAINER != no ]]; then err "The container host manages the clock."; return "$E_DENIED"; fi
  if s=$(time_synced); then ok "Clock is already synchronized by $s."; return 0; fi
  if [[ $INIT == systemd ]] && ! has chronyd && svc_exists systemd-timesyncd; then confirm_action "Enable systemd-timesyncd?" || return $?; run timedatectl set-ntp true && ok "NTP enabled through systemd-timesyncd."; return $?; fi
  confirm_action "Install and enable chrony?" || return $?
  pkg_install chrony || return 1; ((DRY_RUN)) && return 0
  s=$(svc_find chrony chronyd) || { err "chrony service not found."; return 1; }
  svc_enable_start "$s" && cap chronyc tracking
}
act_prep_dns() {
  local s f x; ((IS_PROXMOX)) && { err "Proxmox VE: change DNS in the Proxmox interface."; return "$E_DENIED"; }
  v_iplist() { local i; for i in $1; do v_ip "$i" || return 1; done; }
  ask s servers "DNS servers" "${CFG[resolvers]}" v_iplist || return $?
  title "Reachability"; if has dig; then for x in $s; do kv "$x" "$(dns_rcode A "${CFG[dns_test_name]}" "$x")"; done; fi
  f=$(cap readlink -f /etc/resolv.conf)
  txn_begin "DNS resolvers: $s" || return 1
  if [[ $f == /run/systemd/resolve/* ]]; then
    plan "Configure systemd-resolved" "File|/etc/systemd/resolved.conf.d/allset.conf" "Servers|$s" "Risk|internal names served by the provider DNS may stop resolving"; confirm_action "Apply?" || return $?
    printf '[Resolve]\nDNS=%s\nDomains=~.\n' "$s" | put_file /etc/systemd/resolved.conf.d/allset.conf || return 1; txn_undo systemctl restart systemd-resolved; run systemctl restart systemd-resolved || return 1
  elif [[ $f == /run/* || $f == *resolvconf* ]] || grep -qi 'generated by NetworkManager' /etc/resolv.conf 2>/dev/null; then
    err "/etc/resolv.conf is generated by another tool ($f). Configure DNS there (for NetworkManager: nmcli connection modify NAME ipv4.dns \"$s\")."; return "$E_DENIED"
  else
    plan "Write /etc/resolv.conf" "Servers|$s" "Risk|a DHCP client may overwrite the file later"; confirm_action "Apply?" || return $?
    { cap awk '$1=="search"||$1=="domain"||$1=="options"' /etc/resolv.conf; for x in $s; do echo "nameserver $x"; done; } | put_file_inplace /etc/resolv.conf || return 1
  fi
  if ((!DRY_RUN)); then sleep 1; [[ -n $(resolve_a "${CFG[dns_test_name]}") ]] || { err "Resolution fails with the new servers."; return 1; }; ok "Name resolution verified."; fi
  txn_commit
}
act_prep_autoupdate() {
  local m=${CFG[auto_updates]} k f
  auto_updates_enabled && { ok "Already enabled: $AUTO_UPD"; return 0; }
  [[ $m == off ]] && { info "Disabled by the setting auto_updates=off."; return 0; }
  plan "Automatic updates ($m)" "Mechanism|$(case $FAMILY in debian) echo unattended-upgrades ;; rhel | fedora) echo dnf-automatic ;; alpine) echo 'daily apk upgrade job' ;; *) echo unsupported ;; esac)" "Reboot|never automatic" "Risk|a faulty update may restart a service unattended"
  case $FAMILY in
    debian) confirm_action "Enable?" || return $?; pkg_install unattended-upgrades || return 1; txn_begin "enable unattended-upgrades" || return 1
      printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' | put_file /etc/apt/apt.conf.d/20auto-upgrades 0644 || return 1; txn_commit; run_quiet unattended-upgrade --dry-run || warn "Dry run reported a problem." ;;
    rhel | fedora) [[ $PM == dnf ]] || { err "Requires dnf."; return 1; }; confirm_action "Enable?" || return $?
      local p=dnf-automatic; pkg_available dnf5-plugin-automatic && p=dnf5-plugin-automatic; pkg_install "$p" || return 1; txn_begin "enable dnf-automatic" || return 1
      f=/etc/dnf/automatic.conf; [[ $p == dnf5* && ! -f $f && -f /usr/share/dnf5/dnf5-plugins/automatic.conf ]] && { put_file $f 0644 </usr/share/dnf5/dnf5-plugins/automatic.conf || return 1; }
      ((DRY_RUN)) || { [[ -f $f ]] || printf '[commands]\nupgrade_type = default\napply_updates = no\n' | put_file $f 0644; }
      set_kv $f upgrade_type "$([[ $m == security ]] && echo security || echo default)" " = " && set_kv $f apply_updates yes " = " || return 1
      k=$(svc_find dnf5-automatic.timer dnf-automatic.timer) || { ((DRY_RUN)) && k=dnf-automatic.timer || { err "Timer not found."; return 1; }; }
      txn_undo systemctl disable --now "$k"; run systemctl enable --now "$k" || return 1; txn_commit ;;
    alpine) confirm_action "Create a daily 'apk upgrade' job (all updates, apk has no security-only mode)?" || return $?; txn_begin "daily apk upgrade" || return 1; printf '#!/bin/sh\napk -U upgrade 2>&1 | logger -t allset-apk\n' | put_file /etc/periodic/daily/allset-apk-upgrade 0755 && svc_enable_start crond && txn_commit ;;
    suse) err "Use YaST Online Update, or os-update from the distribution. AllSet does not configure this on SUSE."; return "$E_DENIED" ;;
    *) err "Unattended upgrades are not recommended on $OS_ID."; return "$E_DENIED" ;;
  esac
}
act_prep_ca() { pkg_install ca-certificates || return 1; if has update-ca-certificates; then run_quiet update-ca-certificates; elif has update-ca-trust; then run_quiet update-ca-trust; fi && ok "CA certificates are current."; }
act_prep_status() {
  title "Update and reboot status"; local n s; IFS='|' read -r n s <<<"$(pending_security)"
  kv "Pending updates" "$(pending_updates)"; kv "Security updates" "$n ($s)"; kv "Running kernel" "$KERNEL"; kv "Installed kernels" "$(for x in /lib/modules/*; do printf '%s ' "${x##*/}"; done)"
  kv "Reboot required" "$(reboot_needed && echo YES || echo no)"; kv "OS end of life" "$(os_eol_date)"; kv "Automatic updates" "$(auto_updates_enabled && echo "$AUTO_UPD" || echo off)"; kv "Clock" "$(time_synced || echo 'sync not confirmed')"
}
act_prep_full() {
  local steps=(act_prep_refresh act_prep_upgrade act_prep_essentials act_prep_ca act_prep_ntp act_prep_autoupdate) s i=0 rc fail=""
  plan "Guided base preparation" "Steps|refresh, upgrade, essentials, CA, NTP, automatic updates" "Note|each step asks again and can be skipped"
  for s in "${steps[@]}"; do i=$((i + 1)); progress_display "$i" "${#steps[@]}" "${s#act_prep_}"; rc=0; "$s" || rc=$?; ((rc != 0 && rc != E_CANCEL && rc != E_DENIED)) && fail+="${s#act_prep_} "; [[ -n $TXN_ID ]] && txn_abort; done
  [[ -z $fail ]] || { err "Failed steps: $fail"; return 1; }; ((DRY_RUN)) || ok "Base preparation finished."
}

###############################################################################
# SECTION 17. PACKAGES AND REPOSITORIES (MENU 26)
# EN: Direct package operations; signature checks are never disabled.
# ID: Operasi paket langsung; verifikasi signature tidak pernah dimatikan.
###############################################################################
act_pkg_install() { local p; ask p packages "Package name(s)" "" v_pkgs || return $?; confirm_action "Install: $p?" || return $?; read -ra _pl <<<"$p"; pkg_install "${_pl[@]}"; }
act_pkg_remove() {
  local p x; ask p packages "Package name(s) to remove" "" v_pkgs || return $?; read -ra _pl <<<"$p"
  for x in "${_pl[@]}"; do pkg_installed "$x" || { err "Not installed: $x"; return 1; }; in_list "$x" bash sudo openssh-server openssh systemd coreutils glibc libc6 apt dpkg rpm dnf apk-tools pacman && { err "$x is protected: removing it can break access or the system."; return "$E_DENIED"; }; done
  if [[ $PM == apt ]]; then title "Simulation"; cap apt-get -s remove "${_pl[@]}" | awk '/^Remv/{print "   " $2}'; fi
  confirm_danger "REMOVE ${_pl[*]}" "Packages and dependants listed above will be removed. Data directories are kept." || return $?
  package_remove "${_pl[@]}"
}
act_pkg_search() { local q; ask q query "Search term" "" v_name || return $?; pkg_search "$q" | limit_lines 60; }
act_pkg_info() { local q; ask q package "Package" "" v_name || return $?; pkg_info "$q" | limit_lines 60; }
act_pkg_repos() { title "Repositories"; repos_list; }
act_pkg_health() {
  local bad=0 r; title "Repository and package manager health"
  case $PM in
    apt) r=$(dpkg --audit 2>&1); [[ -z $r ]] && ok "dpkg database is consistent." || { warn "$r"; bad=1; }; if cap apt-get check | grep -q . || apt-get check >/dev/null 2>&1; then ok "No broken dependencies."; else warn "Broken dependencies: use 'Repair packages'."; bad=1; fi
      r=$(grep -rsE 'trusted=yes|allow-insecure=yes|AllowUnauthenticated\s+"?(true|1)' /etc/apt/sources.list /etc/apt/sources.list.d /etc/apt/apt.conf.d || true); [[ -z $r ]] && ok "Signature verification is not bypassed." || { warn "Signature checks bypassed: $r"; bad=1; } ;;
    dnf | yum | zypper) r=$(grep -lsE '^\s*gpgcheck\s*=\s*0' /etc/yum.repos.d/*.repo /etc/zypp/repos.d/*.repo /etc/dnf/dnf.conf || true); [[ -z $r ]] && ok "gpgcheck is not disabled." || { warn "gpgcheck=0 in: $r"; bad=1; }
      if [[ $PM == dnf ]]; then r=$(cap dnf -q check); [[ -z $r ]] && ok "No dependency problems." || { limit_lines 10 <<<"$r"; bad=1; }; fi ;;
    pacman) r=$(grep -E '^\s*SigLevel.*(Never|TrustAll)' /etc/pacman.conf || true); [[ -z $r ]] && ok "SigLevel is not weakened." || { warn "$r"; bad=1; }; r=$(cap pacman -Dk); info "$(tail -n1 <<<"$r")" ;;
    apk) if [[ -f /etc/apk/keys/.empty ]] || ! compgen -G '/etc/apk/keys/*' >/dev/null; then warn "No apk signing keys."; bad=1; else ok "apk signing keys present."; fi; cap apk fix -s | tail -n 2 ;;
  esac
  if ((IS_ROOT && !READ_ONLY)); then PKG_INDEX_FRESH=0; if ((DRY_RUN)); then :; elif run_quiet pkg_update_index; then ok "All repositories answered."; else warn "At least one repository failed to refresh."; bad=1; fi; fi
  return 0
}
act_pkg_verify() {
  title "Installed file integrity"; info "Comparing installed files with package metadata..."
  case $PM in
    apt) if has debsums; then cap debsums -s 2>&1 | limit_lines 40; else cap dpkg --verify | limit_lines 40; fi ;; dnf | yum | zypper) cap rpm -Va --nomtime | limit_lines 60 ;;
    pacman) cap pacman -Qkk 2>&1 | grep -v ' 0 altered' | limit_lines 40 ;; apk) cap apk audit --system | limit_lines 40 ;; *) err "Not supported by $PM."; return 1 ;;
  esac
  note "Changed configuration files (marked 'c') are normal. Changed binaries are not."
}
act_pkg_repair() {
  confirm_action "Try to repair interrupted or broken package state?" || return $?
  case $PM in
    apt) run dpkg --configure -a && run env DEBIAN_FRONTEND=noninteractive apt-get install -f -y ;; dnf | yum) run rpm --rebuilddb && run "$PM" distro-sync -y ;;
    zypper) run zypper --non-interactive verify ;; apk) run apk fix ;; pacman) run pacman -Syu --noconfirm ;; xbps) run xbps-pkgdb -a ;; *) return 1 ;;
  esac && ok "Repair finished."
}
act_pkg_clean() { confirm_action "Clean the package cache?" || return $?; pkg_clean && ok "Package cache cleaned."; }
act_pkg_vendor() { local v; mapfile -t _vl < <(printf '%s\n' "${!VREPO[@]}" | sort); choose v repo "Vendor repository" "${_vl[@]}" || return $?; vendor_repo_add "$v"; }

###############################################################################
# SECTION 18. SERVICES AND PROCESSES (MENU 21)
# EN: Service control on the detected init system, plus process diagnostics.
# ID: Kontrol service pada init yang terdeteksi, plus diagnostik process.
###############################################################################
ask_service() { ask SVC_N service "Service name" "${1:-}" v_name || return $?; svc_exists "$SVC_N" || { err "Service not found: $SVC_N"; return 1; }; }
act_svc_list() { title "Running services ($INIT)"; if [[ $INIT == systemd ]]; then cap systemctl list-units --type=service --no-pager --no-legend --plain | awk '{printf "  %-44s %-8s %s\n",$1,$3,$4}'; else svc_list_running; fi; }
act_svc_status() { ask_service || return $?; title "$SVC_N"; kv Active "$(svc_active "$SVC_N" && echo yes || echo no)"; kv "Enabled at boot" "$(svc_enabled "$SVC_N" && echo yes || echo no)"; if [[ $INIT == systemd ]]; then cap systemctl status --no-pager -n 10 "$SVC_N"; title "Unit file and overrides"; cap systemctl cat "$SVC_N" | redact; fi; return 0; }
act_svc_ctl() {
  local a; ask_service && choose a action "Action" start stop restart reload enable disable || return $?
  if [[ $SVC_N =~ ^(ssh|sshd|ssh\.socket)$ && $a =~ ^(stop|disable|restart)$ ]]; then if [[ $a == restart ]]; then rc=0; sshd -t || { err "sshd configuration is invalid; restart refused."; return "$E_DENIED"; }; else confirm_danger "LOCK ME OUT" "Stopping SSH can end remote access permanently." || return $?; fi; fi
  if [[ $SVC_N =~ ^(NetworkManager|networking|systemd-networkd|network)$ && $a != enable && $a != reload && $a != start ]]; then confirm_danger "$a $SVC_N" "This can cut the network connection." || return $?; else confirm_action "$a $SVC_N?" || return $?; fi
  svc "$a" "$SVC_N" || { svc_logs "$SVC_N" 15; return 1; }; ((DRY_RUN)) || ok "$a $SVC_N: done (active: $(svc_active "$SVC_N" && echo yes || echo no))."
}
act_svc_logs() { local n; ask_service && ask n lines "Lines" 60 v_int || return $?; svc_logs "$SVC_N" "$n"; }
act_svc_failed() { [[ $INIT == systemd ]] || { info "Only available on systemd."; return 0; }; title "Failed units"; cap systemctl --failed --no-pager; local u; for u in $(cap systemctl list-units --state=failed --no-legend --plain | awk '{print $1}'); do title "$u"; svc_logs "$u" 8; done; }
act_proc_top() { title "Top CPU"; if has ps && ps --version >/dev/null 2>&1; then cap ps -eo pid,user,pcpu,pmem,rss,etime,comm --sort=-pcpu | limit_lines 12; title "Top memory"; cap ps -eo pid,user,pcpu,pmem,rss,etime,comm --sort=-rss | limit_lines 12; else cap ps | limit_lines 40; note "Install procps for sorted output."; fi; }
act_proc_tree() { if has pstree; then cap pstree -ap | limit_lines 120; else cap ps axjf | limit_lines 120; fi; }
act_proc_inspect() {
  local p; ask p pid "PID" "" v_int || return $?; [[ -d /proc/$p ]] || { err "No such process."; return 1; }
  title "PID $p"; kv Command "$(tr '\0' ' ' <"/proc/$p/cmdline" | redact)"; kv Executable "$(cap readlink "/proc/$p/exe")"; kv User "$(stat -c %U "/proc/$p")"; awk '/^(State|PPid|Threads|VmRSS|VmSwap)/{printf "  %-24s %s %s\n",$1,$2,$3}' "/proc/$p/status"
  kv "Open files" "$(find "/proc/$p/fd" -maxdepth 1 -type l 2>/dev/null | wc -l)"; title Limits; cap awk '/open files|processes|core/' "/proc/$p/limits"
  [[ $(cap readlink "/proc/$p/exe") == *"(deleted)"* ]] && warn "The executable was deleted: a service needs a restart after an update, or this is suspicious."; return 0
}
act_proc_suspicious() {
  title "Process anomalies"; local d e p n=0; for d in /proc/[0-9]*; do e=$(readlink "$d/exe" 2>/dev/null) || continue; p=${d##*/}; case $e in /tmp/* | /var/tmp/* | /dev/shm/* | *"(deleted)"*) printf '  %-8s %-10s %s\n' "$p" "$(stat -c %U "$d" 2>/dev/null)" "$e"; n=$((n + 1)) ;; esac; done
  ((n)) || ok "No process runs from a temporary directory or a deleted file."; awk '$3=="Z"{print "  zombie pid " $1 " parent " $4}' /proc/[0-9]*/stat 2>/dev/null | limit_lines 10; ((IS_ROOT)) || note "Root is needed to see every process."; return 0
}
act_proc_signal() {
  local p s c; ask p pid "PID to signal" "" v_int && choose s signal "Signal" TERM HUP KILL || return $?
  [[ -d /proc/$p ]] || { err "No such process."; return 1; }; ((p <= 2 || p == $$)) && { err "Refused."; return "$E_DENIED"; }; c=$(cat "/proc/$p/comm")
  [[ $c == sshd* ]] && warn "This is an SSH process and may be your own session."; confirm_danger "$s $p" "Send SIG$s to $p ($c, user $(stat -c %U "/proc/$p"))." || return $?; run kill "-$s" "$p"
}

###############################################################################
# SECTION 19. USERS AND ACCESS (MENU 20)
# EN: Account management. Self-lockout and last-admin removal are refused.
# ID: Manajemen akun. Mengunci diri sendiri dan menghapus admin terakhir ditolak.
###############################################################################
admin_group() { if grep -q '^sudo:' /etc/group; then echo sudo; else echo wheel; fi; }
ask_user() { ask USR user "Username" "${1:-}" v_user || return $?; id -u "$USR" >/dev/null 2>&1 || { err "No such user: $USR"; return 1; }; }
user_home() { awk -F: -v u="$1" '$1==u{print $6}' /etc/passwd; }
act_user_list() {
  title "Login-capable users"; printf '  %-20s %-8s %-26s %-20s %s\n' USER UID HOME SHELL GROUPS
  local u uid h s; while IFS=: read -r u _ uid _ _ h s; do [[ $s =~ (nologin|false|sync|halt|shutdown)$ ]] || printf '  %-20s %-8s %-26s %-20s %s\n' "$u" "$uid" "$h" "$s" "$(cap id -nG "$u")"; done </etc/passwd
  title "Privileged groups"; awk -F: '$1 ~ /^(sudo|wheel|admin|docker|lxd|incus|libvirt|disk|adm)$/{printf "  %-20s %s\n",$1,$4}' /etc/group
  title "Recent logins"; if has last; then cap last -n 12 | limit_lines 12; else note "last is not available."; fi; return 0
}
act_user_create() {
  local u a g; ask u user "New username" "" v_user && ask a admin "Grant admin (sudo) rights? yes/no" no v_yesno || return $?
  id -u "$u" >/dev/null 2>&1 && { err "User already exists: $u"; return 1; }; g=$(admin_group)
  plan "Create user $u" "Home|/home/$u" "Shell|/bin/bash" "Admin|$a (group $g)" "Password|none set; add an SSH key next, or run passwd $u"; confirm_action "Create?" || return $?
  if has useradd; then run useradd -m -s /bin/bash "$u" || return 1; elif has adduser && [[ $FAMILY == alpine ]]; then run adduser -D -s /bin/bash "$u" || return 1; else need_tool useradd shadow-utils && run useradd -m -s /bin/bash "$u" || return 1; fi
  # EN: "!" blocks key logins on Alpine (no PAM). "*" allows keys and still has
  #     no valid password; the account never gets an empty password.
  # ID: "!" memblokir login key di Alpine (tanpa PAM). "*" mengizinkan key tetapi
  #     tetap tanpa password valid; akun tidak pernah berpassword kosong.
  if [[ $FAMILY == alpine ]] && ((!DRY_RUN)); then printf '%s:*\n' "$u" | chpasswd -e >/dev/null 2>&1 || { err "Could not set the password field of $u."; return 1; }; fi
  if [[ $a == yes ]]; then has sudo || pkg_install sudo || return 1; user_add_group "$u" "$g" || return 1; ((DRY_RUN)) || sudo_group_active "$g" || warn "Group '$g' has no active sudoers rule: enable it with visudo."; fi
  ok "User $u created."; note "sudo asks for a password: set one with 'passwd $u'."
}
sudo_group_active() { grep -rqsE "^\s*%$1\s" /etc/sudoers /etc/sudoers.d /usr/etc/sudoers /usr/etc/sudoers.d; }
user_add_group() { grep -q "^$2:" /etc/group || run groupadd "$2" || return 1; if has usermod; then run usermod -aG "$2" "$1"; else run addgroup "$1" "$2"; fi; }
act_user_group() {
  local g op; ask_user && ask g group "Group" "$(admin_group)" v_user && choose op action "Action" add remove || return $?
  if [[ $g =~ ^(sudo|wheel|docker|lxd|incus|disk|libvirt)$ ]]; then confirm_danger "$op $USR $g" "$g gives root-equivalent access." || return $?; else confirm_action "$op $USR in $g?" || return $?; fi
  if [[ $op == add ]]; then user_add_group "$USR" "$g"; else
    if [[ $g == "$(admin_group)" && $(awk -F: -v g="$g" '$1==g{n=split($4,a,",");print n}' /etc/group) -le 1 ]]; then warn "$USR is the last member of $g."; [[ $(sshd_effective | awk '$1=="permitrootlogin"{print $2}') == no ]] && { err "Root login is disabled too; removing the last admin would lock you out."; return "$E_DENIED"; }; fi
    if has gpasswd; then run gpasswd -d "$USR" "$g"; else run delgroup "$USR" "$g"; fi; fi
}
act_user_delete() {
  local h k; ask_user && ask k keep_home "Keep the home directory? yes/no" yes v_yesno || return $?
  [[ $USR == root || $USR == "${SUDO_USER:-}" || $(id -u "$USR") -lt 1000 ]] && { err "Refusing to delete root, system accounts, or the account you are using."; return "$E_DENIED"; }
  h=$(user_home "$USR"); [[ $k == no ]] && ! v_dirsafe "$h" && { err "Unsafe home path: $h"; return "$E_DENIED"; }
  confirm_danger "DELETE $USR" "User $USR will be deleted$([[ $k == no ]] && echo " together with $h")." || return $?
  if has userdel; then if [[ $k == no ]]; then run userdel -r "$USR"; else run userdel "$USR"; fi; else run deluser "$USR"; fi && ok "Deleted $USR."
}
v_sshkey() { [[ $1 =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)\ [A-Za-z0-9+/]+=*(\ [^\"\']*)?$ ]] || return 1; has ssh-keygen || return 0; ssh-keygen -l -f /dev/stdin <<<"$1" >/dev/null 2>&1; }
act_user_addkey() {
  local k h f; ask_user && ask k key "Public key (one line)" "" v_sshkey || return $?
  h=$(user_home "$USR"); [[ -d $h ]] || { err "Home directory missing."; return 1; }; f=$h/.ssh/authorized_keys
  [[ -L $h/.ssh || -L $f ]] && { err "Refusing to follow a symlink in $h/.ssh."; return "$E_DENIED"; }
  grep -qsF "$(awk '{print $2}' <<<"$k")" "$f" && { ok "Key is already authorized."; return 0; }
  confirm_action "Authorize this key for $USR?" || return $?; txn_begin "authorize SSH key for $USR" || return 1
  [[ -d $h/.ssh ]] || run install -d -m 0700 -o "$USR" -g "$(id -gn "$USR")" "$h/.ssh" || return 1
  { cap cat "$f"; echo "$k"; } | awk 'NF' | put_file "$f" 0600 || return 1; run chown "$USR:$(id -gn "$USR")" "$f" || return 1; txn_commit
}
act_user_keys() { local u h f; title "Authorized keys"; while IFS=: read -r u _ _ _ _ h _; do f=$h/.ssh/authorized_keys; [[ -r $f ]] || continue; say "  $u ($f, mode $(file_mode "$f"))"; if has ssh-keygen; then cap ssh-keygen -l -f "$f" | sed 's/^/      /'; else awk '/^[^#]/{print "      " $1, $NF}' "$f"; fi; done </etc/passwd; ((IS_ROOT)) || note "Root is needed to read every home directory."; return 0; }
act_user_shell() { local s; v_shell() { grep -qxF "$1" /etc/shells || [[ $1 == */nologin && -x $1 ]]; }; ask_user && ask s shell "Shell" /bin/bash v_shell || return $?; [[ $USR == root && $s == */nologin ]] && { err "Refused for root."; return "$E_DENIED"; }; confirm_action "Change shell of $USR to $s?" || return $?; txn_begin "shell of $USR" && backup_file /etc/passwd && if has usermod; then run usermod -s "$s" "$USR"; else run sed -i -E "s#^($USR:.*:)[^:]*\$#\\1$s#" /etc/passwd; fi && txn_commit; }
act_user_expire() { local d; has chage || { err "chage is not available."; return 1; }; v_exp() { [[ $1 == never || $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; }; ask_user || return $?; cap chage -l "$USR"; ask d date "Expiry date YYYY-MM-DD or never" never v_exp || return $?; [[ $USR == root ]] && { err "Refused for root."; return "$E_DENIED"; }; confirm_action "Set expiry of $USR to $d?" || return $?; run chage -E "$([[ $d == never ]] && echo -1 || echo "$d")" "$USR"; }
act_user_lock() { local a; ask_user && choose a action "Action" lock unlock || return $?; [[ $a == lock && ($USR == root || $USR == "${SUDO_USER:-}") ]] && { err "Refusing to lock root or your own account."; return "$E_DENIED"; }; confirm_danger "$a $USR" "$a the password of $USR. SSH keys keep working; set an expiry date to block them too." || return $?; if has usermod; then run usermod "$([[ $a == lock ]] && echo -L || echo -U)" "$USR"; else run passwd "$([[ $a == lock ]] && echo -l || echo -u)" "$USR"; fi; }

###############################################################################
# SECTION 20. SCHEDULED TASKS (MENU 22)
# EN: Inventory and review; AllSet never deletes jobs it did not create.
# ID: Inventaris dan review; AllSet tidak menghapus job yang bukan miliknya.
###############################################################################
cron_lines() { # prints: file<TAB>line
  local f; for f in /etc/crontab /etc/cron.d/* /var/spool/cron/crontabs/* /var/spool/cron/* /etc/crontabs/*; do [[ -f $f && -r $f && $f != */.placeholder ]] || continue; awk -v f="$f" '!/^[ \t]*(#|$)/ && !/^[A-Za-z_]+[ \t]*=/{print f "\t" $0}' "$f"; done
}
act_cron_list() {
  title "Cron entries"; cron_lines | sort -u | awk -F'\t' '{printf "  %-34s %s\n",$1,$2}' | redact; local d f; for d in /etc/cron.{hourly,daily,weekly,monthly} /etc/periodic/{15min,hourly,daily,weekly,monthly}; do for f in "$d"/*; do [[ -f $f ]] && printf '  %-34s %s\n' "$d" "${f##*/}"; done; done
  if [[ $INIT == systemd ]]; then title "systemd timers"; cap systemctl list-timers --all --no-pager; fi; if has atq; then title "at jobs"; cap atq; fi; return 0
}
cron_audit() {
  local f l c x bad=0 p user sys
  while IFS=$'\t' read -r f l; do [[ -n $l ]] || continue
    sys=0; [[ $f == /etc/crontab || $f == /etc/cron.d/* ]] && sys=1
    if [[ $l == @* ]]; then c=${l#* }; [[ ${l%% *} =~ ^@(reboot|hourly|daily|midnight|weekly|monthly|yearly|annually)$ ]] || { add_finding CRON-001 cron WARN medium "$f" "Invalid schedule keyword" "$l" "@daily etc." "${l%% *}" "Fix the entry."; bad=1; }
    else read -r -a x <<<"$(tr '*' '~' <<<"$l")"; for p in "${x[@]:0:5}"; do [[ $p =~ ^[~0-9A-Za-z,/#-]+$ ]] || { add_finding CRON-001 cron WARN medium "$f" "Invalid cron schedule" "$l" "five valid fields" "$p" "Fix the entry; cron ignores or rejects it."; bad=1; break; }; done; c=$(awk '{$1=$2=$3=$4=$5="";sub(/^ +/,"");print}' <<<"$l"); fi
    ((sys)) && { user=${c%% *}; c=${c#* }; id -u "${user#-}" >/dev/null 2>&1 || { add_finding CRON-002 cron WARN medium "$f" "Cron job runs as an unknown user" "$l" "existing user" "$user" "Fix the user field."; bad=1; }; }
    if grep -qE '(curl|wget)[^|;]*\|\s*(ba|z|da)?sh|base64\s+(-d|--decode)|/dev/tcp/|/dev/shm/|(^|\s)/tmp/[^ ]+|(^|\s)/var/tmp/|xmrig|kinsing|kdevtmpfsi|nc\s+-e' <<<"$c"; then add_finding CRON-003 cron FAIL high "$f" "Suspicious cron command" "$l" "known, reviewed job" "download-and-run, encoded or temp-path execution" "Investigate where it came from before removing it."; bad=1; fi
    p=$(awk '{for(i=1;i<=NF;i++) if($i ~ /^\//){print $i; exit}}' <<<"$c"); if [[ -n $p && $p =~ ^[A-Za-z0-9/._-]+$ && $c == "$p"* ]]; then if [[ ! -e $p ]]; then add_finding CRON-004 cron WARN medium "$f" "Cron job target is missing" "$p" "existing file" missing "Remove or fix the job."; bad=1; else x=$(file_mode "$p"); ((8#$x & 8#002)) && { add_finding CRON-005 cron FAIL critical "$p" "World-writable script is run by cron" "$f runs $p mode=$x" "not writable" "$x" "chmod o-w $p"; bad=1; }; fi; fi
  done < <(cron_lines | sort -u)
  ((bad)) || add_finding CRON-001 cron PASS info cron "No problems found in cron entries" "$(cron_lines | sort -u | wc -l) entries reviewed$( ((IS_ROOT)) || echo ' (user crontabs need root)')"
}
act_cron_audit() { audit_wrap "Scheduled task review" cron_audit; }
act_cron_backup() { local d; printf -v d '%s/files/crontabs-%(%Y%m%d-%H%M%S)T.tar.gz' "${CFG[backup_dir]}" -1; local -a p=(); local x; for x in /etc/crontab /etc/cron.d /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly /var/spool/cron /etc/crontabs /etc/periodic; do [[ -e $x ]] && p+=("$x"); done; ((${#p[@]})) || { info "No crontabs found."; return 0; }; ((DRY_RUN)) || ( umask 077; mkdir -p -- "${d%/*}" ); run tar -czf "$d" "${p[@]}" 2>/dev/null && { ((DRY_RUN)) || { chmod 600 "$d"; ok "Saved $d"; }; }; }
# schedule_job NAME "HH:MM" "Mon *-*-* style: daily|weekly" ARGS...  -> runs this script
schedule_job() {
  local name=$1 at=$2 freq=$3 h m cmd; shift 3; h=${at%:*} m=${at#*:}
  local inst=/usr/local/sbin/allset-vps
  if [[ $SELF_PATH != "$inst" ]]; then [[ -r $SELF_PATH && -s $SELF_PATH ]] || { err "Script file is not readable, cannot schedule it."; return 1; }; put_file "$inst" 0755 <"$SELF_PATH" || return 1; fi
  printf -v cmd '%q ' "$inst" "$@"
  if [[ $INIT == systemd ]]; then
    printf '[Unit]\nDescription=AllSet - VPS scheduled job: %s\n[Service]\nType=oneshot\nNice=10\nExecStart=%s\n' "$name" "$cmd" | put_file "/etc/systemd/system/allset-$name.service" 0644 || return 1
    printf '[Unit]\nDescription=Timer for AllSet job %s\n[Timer]\nOnCalendar=%s*-*-* %s:%s:00\nRandomizedDelaySec=300\nPersistent=true\n[Install]\nWantedBy=timers.target\n' "$name" "$([[ $freq == weekly ]] && echo 'Sun ')" "$h" "$m" | put_file "/etc/systemd/system/allset-$name.timer" 0644 || return 1
    txn_undo sh -c "systemctl disable --now allset-$name.timer >/dev/null 2>&1; systemctl daemon-reload; true"; run systemctl daemon-reload && run systemctl enable --now "allset-$name.timer"
  elif [[ -d /etc/cron.d ]]; then printf '%s %s * * %s root %s >/dev/null 2>&1\n' "$((10#$m))" "$((10#$h))" "$([[ $freq == weekly ]] && echo 0 || echo '*')" "$cmd" | put_file "/etc/cron.d/allset-$name" 0644
  elif [[ -f /etc/crontabs/root ]]; then { grep -v "# allset-$name\$" /etc/crontabs/root; printf '%s %s * * %s %s # allset-%s\n' "$((10#$m))" "$((10#$h))" "$([[ $freq == weekly ]] && echo 0 || echo '*')" "$cmd" "$name"; } | put_file /etc/crontabs/root && svc_enable_start crond
  else err "Neither systemd timers nor cron are available."; return 1; fi
}
v_time() { [[ $1 =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]]; }
act_cron_schedule() {
  local j t f; choose j job "Job" cert-check health-report cleanup || return $?; ask t time "Time (HH:MM)" 03:30 v_time && choose f frequency "Frequency" daily weekly || return $?
  local -a a; case $j in cert-check) a=(--non-interactive --module tls.inventory --log-file /var/log/allset-vps/cert-check.log) ;; health-report) a=(--health-check --format html --output "${CFG[report_dir]}/health-latest.html") ;; cleanup) a=(--non-interactive --yes --module maint.journal --set size=500M) ;; esac
  plan "Schedule $j" "When|$f at $t" "Command|allset-vps ${a[*]}" "Installs|/usr/local/sbin/allset-vps"; confirm_action "Create?" || return $?
  ((DRY_RUN)) || mkdir -p -m 0700 -- "${CFG[report_dir]}"; txn_begin "schedule $j" && schedule_job "$j" "$t" "$f" "${a[@]}" && txn_commit
}

###############################################################################
# SECTION 21. STORAGE (MENU 19)
# EN: Inspection plus swap; AllSet contains no format or partition command.
# ID: Inspeksi plus swap; AllSet tidak memiliki perintah format atau partisi.
###############################################################################
act_sto_overview() { title "Disks"; if has lsblk; then cap lsblk -f; else cat /proc/partitions; fi; title "Usage"; df -hP; title "Inodes"; cap df -hiP; title "Swap"; cat /proc/swaps; if has zpool; then title ZFS; cap zpool status; fi; if has btrfs && [[ $(cap findmnt -no FSTYPE /) == btrfs ]]; then title Btrfs; cap btrfs filesystem usage / | limit_lines 15; fi; return 0; }
act_sto_usage() { local p; ask p path "Directory to analyze" / v_path || return $?; [[ -d $p ]] || { err "Not a directory."; return 1; }; title "Largest directories in $p"; cap du -xk -d 2 "$p" | sort -rn | awk 'NR<=20{printf "  %10.1f MiB  %s\n",$1/1024,$2}'; title "Files over 200 MiB"; cap find "$p" -xdev -type f -size +204800k -exec ls -lh {} + | awk '{print "  " $5 "\t" $NF}' | limit_lines 20; title "Deleted but still open"; local l n=0; for l in /proc/[0-9]*/fd/*; do [[ $(readlink "$l" 2>/dev/null) == */*"(deleted)" ]] && [[ $(stat -Lc %s "$l" 2>/dev/null || echo 0) -gt 52428800 ]] && { printf '  pid %s: %s (%s MiB)\n' "$(cut -d/ -f3 <<<"$l")" "$(readlink "$l")" "$(($(stat -Lc %s "$l") / 1048576))"; n=1; }; done; ((n)) || note none; }
act_sto_smart() { local d; has smartctl || need_tool smartctl smart || return $?; ((DRY_RUN)) && return 0; title SMART; for d in /sys/block/{sd,nvme,hd}*; do [[ -e $d ]] || continue; d=/dev/${d##*/}; kv "$d" "$(cap smartctl -H "$d" | awk -F: '/overall-health|SMART Health/{print $2}')"; cap smartctl -A "$d" | awk '/Reallocated_Sector|Pending_Sector|Uncorrectable|Percentage Used|Media and Data|Temperature:|Power_On_Hours/{print "      " $0}'; done; [[ $VIRT == none ]] || note "Virtual disks normally expose no SMART data."; }
act_sto_mounts() { title "fstab validation"; if has findmnt; then if findmnt --verify --verbose 2>&1 | limit_lines 40; then :; fi; else cat /etc/fstab; fi; title "Mount options"; awk '$1 ~ /^\/dev/{printf "  %-24s %-20s %-8s %s\n",$1,$2,$3,$4}' /proc/mounts; findings_reset; storage_checks; }
act_sto_io() { title "Disk I/O (5 second sample)"; if has iostat; then cap iostat -xz 1 5 | tail -n 15; else local a b; a=$(awk '$3 ~ /^(sd[a-z]+|vd[a-z]+|xvd[a-z]+|nvme[0-9]+n[0-9]+)$/{print $3,$6,$10,$13}' /proc/diskstats); sleep 5; b=$(awk '$3 ~ /^(sd[a-z]+|vd[a-z]+|xvd[a-z]+|nvme[0-9]+n[0-9]+)$/{print $3,$6,$10,$13}' /proc/diskstats); awk 'NR==FNR{r[$1]=$2;w[$1]=$3;t[$1]=$4;next}{printf "  %-12s read %.1f KiB/s  write %.1f KiB/s  busy %.0f%%\n",$1,($2-r[$1])/10,($3-w[$1])/10,($4-t[$1])/50}' <(echo "$a") <(echo "$b"); fi; [[ -r /proc/pressure/io ]] && kv "I/O pressure" "$(first_line </proc/pressure/io)"; return 0; }
act_sto_swap() {
  local s kb mb f=/swapfile fst free; [[ $CONTAINER != no ]] && { err "Swap is controlled by the container host."; return "$E_DENIED"; }
  kb=$(mem_kb MemTotal); mb=$((kb / 1024)); mb=$((mb <= 2048 ? mb * 2 : (mb <= 8192 ? mb : 4096)))
  ask s size_mb "Swap file size in MiB" "$mb" v_int || return $?; ((s >= 128 && s <= 65536)) || { err "Use 128 to 65536 MiB."; return 1; }
  [[ -e $f ]] && { err "$f already exists; not overwriting it."; return 1; }; grep -q "^$f " /proc/swaps && { ok "Swap already active."; return 0; }
  fst=$(cap stat -f -c %T /); [[ $fst == btrfs || $fst == zfs ]] && { err "Swap files need special handling on $fst; not automated."; return "$E_DENIED"; }
  free=$(df -Pk / | awk 'NR==2{print int($4/1024)}'); ((free > s + 1024)) || { err "Not enough free space (${free} MiB)."; return 1; }
  plan "Create swap" "File|$f, $s MiB, mode 600" "Boot|entry in /etc/fstab" "Rollback|swapoff, fstab restored, file removed"; confirm_action "Create?" || return $?
  txn_begin "swap file ${s}M" && backup_file /etc/fstab && txn_undo sh -c "swapoff $f 2>/dev/null; rm -f $f" || return 1
  run dd if=/dev/zero of=$f bs=1M count="$s" status=none && run chmod 600 $f && run_quiet mkswap $f && run swapon $f || return 1
  { cat /etc/fstab; echo "$f none swap sw 0 0"; } | put_file /etc/fstab && txn_commit; ((DRY_RUN)) || cat /proc/swaps
}

###############################################################################
# SECTION 22. MAINTENANCE (MENU 23)
# EN: Cleanup with an estimate first; user data is never touched.
# ID: Pembersihan dengan estimasi dulu; data pengguna tidak disentuh.
###############################################################################
dir_mb() { cap du -xsm "$1" | awk '{print $1+0}'; }
act_maint_estimate() { title "Reclaimable space (MiB)"; local d; for d in /var/cache/apt/archives /var/cache/dnf /var/cache/libdnf5 /var/cache/yum /var/cache/zypp /var/cache/pacman/pkg /var/cache/apk /var/log/journal /tmp /var/tmp /var/crash /var/lib/systemd/coredump; do [[ -d $d ]] && kv "$d" "$(dir_mb "$d")"; done; if d=$(ctr_cli); then cap "$d" system df; fi; return 0; }
act_maint_journal() { local s; has journalctl || { info "No journald here."; return 0; }; ask s size "Keep journal below" 500M v_size || return $?; cap journalctl --disk-usage; confirm_action "Vacuum the journal to $s?" || return $?; run journalctl --vacuum-size="$s"; }
act_maint_tmp() { local d; ask d days "Delete files in /tmp and /var/tmp not used for N days" 10 v_int || return $?; ((d >= 3)) || { err "Minimum is 3 days."; return 1; }; title "Candidates"; cap find /tmp /var/tmp -xdev -type f -atime "+$d" -mtime "+$d" ! -path '*/systemd-private-*' | limit_lines 20; confirm_action "Delete these files?" || return $?; run find /tmp /var/tmp -xdev -type f -atime "+$d" -mtime "+$d" ! -path '*/systemd-private-*' -delete; }
act_maint_orphans() {
  title "Packages no longer required"; case $PM in
    apt) cap apt-get -s autoremove | awk '/^Remv/{print "   " $2}'; confirm_action "Remove them?" || return $?; run env DEBIAN_FRONTEND=noninteractive apt-get autoremove -y ;;
    dnf) cap dnf -q repoquery --unneeded | limit_lines 40; confirm_action "Remove them?" || return $?; run dnf autoremove -y ;;
    pacman) local -a o; mapfile -t o < <(cap pacman -Qdtq); ((${#o[@]})) || { ok None.; return 0; }; printf '   %s\n' "${o[@]}"; confirm_action "Remove them?" || return $?; run pacman -Rns --noconfirm "${o[@]}" ;;
    *) info "Not supported for $PM." ;; esac
}
act_maint_logrotate() { has logrotate || need_tool logrotate || return $?; title "logrotate dry check"; cap logrotate -d /etc/logrotate.conf 2>&1 | grep -iE 'error|warning' | limit_lines 20 || ok "No errors."; title "Largest logs"; cap find /var/log -xdev -type f -size +51200k -exec ls -lh {} + | awk '{print "  " $5 "\t" $NF}' | limit_lines 15; }
act_maint_reboot() { reboot_needed && warn "A reboot is pending." || info "No reboot is required."; confirm_danger "REBOOT $(uname -n)" "The server restarts now and all sessions end." || return $?; case $INIT in systemd) run systemctl reboot ;; none) err "No init system."; return 1 ;; *) run reboot ;; esac; }

###############################################################################
# SECTION 23. PERFORMANCE (MENU 16)
# EN: Measure first. Tuned values come from RAM/CPU, never from fixed recipes.
# ID: Ukur dulu. Nilai tuning dihitung dari RAM/CPU, bukan resep tetap.
###############################################################################
act_perf_analyze() {
  title "Resource analysis"; local a b; a=$(awk '/^cpu /{print $2+$3+$4+$7+$8,$5,$6,$9,$2+$3+$4+$5+$6+$7+$8+$9}' /proc/stat); sleep 2; b=$(awk '/^cpu /{print $2+$3+$4+$7+$8,$5,$6,$9,$2+$3+$4+$5+$6+$7+$8+$9}' /proc/stat)
  kv "CPU (2s sample)" "$(awk 'NR==1{for(i=1;i<=5;i++)a[i]=$i}NR==2{t=$5-a[5];if(t<1)t=1;printf "busy %.0f%%  iowait %.0f%%  steal %.0f%%",($1-a[1])*100/t,($3-a[3])*100/t,($4-a[4])*100/t}' <<<"$a"$'\n'"$b")"
  kv "Load / CPUs" "$(loadavg) / $(cpu_count)"; kv Memory "$(mem_summary)"; kv Swap "$(swap_summary)"; kv "Swappiness" "$(sysctl_get vm.swappiness)"
  local r; for r in cpu memory io; do [[ -r /proc/pressure/$r ]] && kv "Pressure $r" "$(first_line <"/proc/pressure/$r")"; done
  kv "Open files (used/max)" "$(awk '{print $1" / "$3}' /proc/sys/fs/file-nr)"; kv "Shell nofile limit" "$(ulimit -n)"; kv "Congestion control" "$(sysctl_get net.ipv4.tcp_congestion_control) (available: $(sysctl_get net.ipv4.tcp_available_congestion_control))"; kv "somaxconn" "$(sysctl_get net.core.somaxconn)"
  title "Network throughput (2s)"; a=$(awk -F'[: ]+' 'NR>2{print $2,$3,$11}' /proc/net/dev); sleep 2; b=$(awk -F'[: ]+' 'NR>2{print $2,$3,$11}' /proc/net/dev); awk 'NR==FNR{r[$1]=$2;t[$1]=$3;next} $1!="lo"{printf "  %-14s rx %.1f KiB/s  tx %.1f KiB/s\n",$1,($2-r[$1])/2048,($3-t[$1])/2048}' <(echo "$a") <(echo "$b"); act_proc_top
}
act_perf_sysctl() {
  local p mb buf f=/etc/sysctl.d/60-allset-performance.conf k v; [[ $CONTAINER != no ]] && { err "Kernel settings belong to the container host."; return "$E_DENIED"; }
  choose p profile "Profile" conservative balanced high-performance || return $?; mb=$(($(mem_kb MemTotal) / 1024))
  buf=$((mb < 1024 ? 4194304 : (mb < 4096 ? 8388608 : 16777216)))
  local -a s=("vm.swappiness=$([[ $p == conservative ]] && echo 30 || echo 10)" "net.core.somaxconn=$([[ $p == high-performance ]] && echo 16384 || echo 4096)")
  [[ $p != conservative ]] && s+=("net.core.rmem_max=$buf" "net.core.wmem_max=$buf" "net.ipv4.tcp_rmem=4096 131072 $buf" "net.ipv4.tcp_wmem=4096 65536 $buf" "net.ipv4.tcp_slow_start_after_idle=0")
  if [[ $p != conservative ]] && { [[ $(sysctl_get net.ipv4.tcp_available_congestion_control) == *bbr* ]] || cap modinfo tcp_bbr | grep -q filename; }; then s+=("net.core.default_qdisc=fq" "net.ipv4.tcp_congestion_control=bbr"); fi
  [[ $p == high-performance ]] && s+=("net.ipv4.tcp_max_syn_backlog=8192" "net.core.netdev_max_backlog=8192" "vm.vfs_cache_pressure=50")
  plan "sysctl profile $p for ${mb} MiB RAM" "File|$f" "Risk|low; larger buffers use more memory with many connections"; for k in "${s[@]}"; do printf '   %-42s now: %s\n' "$k" "$(sysctl_get "${k%%=*}")"; done
  confirm_action "Apply?" || return $?; sysctl_apply "$f" "performance profile $p" "${s[@]}"
}
# sysctl_apply FILE DESC key=value...   EN: undo restores the live values too.
sysctl_apply() {
  local f=$1 d=$2 kv_ k v bad=0; shift 2; txn_begin "$d" || return 1
  for kv_ in "$@"; do k=${kv_%%=*}; v=$(sysctl_get "$k"); [[ -n $v ]] && txn_undo sh -c "printf '%s' \"\$1\" > \"\$2\" || true" _ "$v" "/proc/sys/${k//.//}"; done
  { echo "# Managed by AllSet - VPS ($d)"; for kv_ in "$@"; do echo "${kv_%%=*} = ${kv_#*=}"; done; } | put_file "$f" 0644 || return 1
  if ((!DRY_RUN)); then has modprobe && [[ " $* " == *bbr* ]] && { modprobe tcp_bbr 2>/dev/null || true; }
    for kv_ in "$@"; do k=${kv_%%=*}; [[ -e /proc/sys/${k//.//} ]] || continue; [[ $(sysctl_get "$k" | tr -s '[:space:]' ' ') == "${kv_#*=}" ]] && continue; printf '%s' "${kv_#*=}" 2>/dev/null >"/proc/sys/${k//.//}" || { warn "Kernel rejected $kv_"; bad=$((bad + 1)); continue; }; [[ $(sysctl_get "$k" | tr -s ' ') == "${kv_#*=}" ]] || warn "$k is $(sysctl_get "$k") after the write"; done
    ((bad == $#)) && { err "No value could be applied."; return 1; }; fi
  txn_commit
}
act_perf_limits() { local n; ask n nofile "Open file limit" 65535 v_int || return $?; ((n >= 1024 && n <= 1048576)) || { err "Use 1024 to 1048576."; return 1; }; confirm_action "Set nofile=$n for logins$([[ $INIT == systemd ]] && echo ' and systemd services')?" || return $?; txn_begin "nofile limit $n" || return 1; printf '* soft nofile %s\n* hard nofile %s\nroot soft nofile %s\nroot hard nofile %s\n' "$n" "$n" "$n" "$n" | put_file /etc/security/limits.d/60-allset.conf 0644 || return 1; if [[ $INIT == systemd ]]; then printf '[Manager]\nDefaultLimitNOFILE=%s\n' "$n" | put_file /etc/systemd/system.conf.d/60-allset.conf 0644 || return 1; txn_undo systemctl daemon-reexec; run systemctl daemon-reexec || return 1; fi; txn_commit; note "Applies to new logins and restarted services."; }
act_perf_svclimit() { local m c; [[ $INIT == systemd ]] || { err "Requires systemd."; return 1; }; ask_service && ask m memory "MemoryMax (e.g. 512M)" 512M v_size && ask c cpu "CPUQuota in percent" 100 v_int || return $?; confirm_action "Limit $SVC_N to MemoryMax=$m CPUQuota=$c%? The kernel kills processes over the memory limit." || return $?; txn_begin "limits for $SVC_N" || return 1; printf '[Service]\nMemoryMax=%s\nCPUQuota=%s%%\n' "$m" "$c" | put_file "/etc/systemd/system/${SVC_N%.service}.service.d/60-allset-limits.conf" 0644 || return 1; txn_undo systemctl daemon-reload; run systemctl daemon-reload && txn_commit; ((DRY_RUN)) || cap systemctl show -p MemoryMax -p CPUQuotaPerSecUSec "$SVC_N"; }
act_perf_zram() {
  [[ $CONTAINER != no ]] && { err "Not available in containers."; return "$E_DENIED"; }; grep -q zram /proc/swaps && { ok "zram swap is active."; return 0; }
  confirm_action "Install and enable compressed RAM swap (zram), up to half of RAM?" || return $?; pkg_install zram || return 1; ((DRY_RUN)) && return 0
  if compgen -G '/usr/lib/systemd/system-generators/zram-generator' >/dev/null; then txn_begin zram || return 1; printf '[zram0]\nzram-size = min(ram / 2, 4096)\ncompression-algorithm = zstd\n' | put_file /etc/systemd/zram-generator.conf 0644 && run systemctl daemon-reload && run systemctl start systemd-zram-setup@zram0.service || return 1; txn_commit
  else local s; s=$(svc_find zramswap zram-swap zram-init) || { err "No zram service in this package."; return 1; }; svc_enable_start "$s"; fi; cat /proc/swaps
}
act_perf_journal() { local s; [[ $INIT == systemd ]] || { err "Requires journald."; return 1; }; ask s size "Maximum journal size" 500M v_size || return $?; confirm_action "Limit the journal to $s?" || return $?; txn_begin "journald limit $s" || return 1; printf '[Journal]\nSystemMaxUse=%s\nMaxRetentionSec=3month\n' "$s" | put_file /etc/systemd/journald.conf.d/60-allset.conf 0644 && txn_undo systemctl restart systemd-journald && run systemctl restart systemd-journald && txn_commit; }
act_perf_nginx() { local f=/etc/nginx/nginx.conf c n; has nginx && [[ -f $f ]] || { err "nginx is not installed."; return 1; }; c=$(($(ulimit -n) > 65535 ? 4096 : 2048)); n=$(awk '$1=="worker_connections"{print $2+0}' $f); plan "nginx workers" "worker_processes|auto ($(cpu_count) CPUs)" "worker_connections|${n:-unset} -> $c"; ((${n:-0} >= c)) && { ok "Already $n; no change."; return 0; }; confirm_action "Apply?" || return $?; txn_begin "nginx worker tuning" || return 1; awk -v c=$c '$1=="worker_connections"{sub(/[0-9]+/,c)} $1=="worker_processes"{sub(/worker_processes.*/,"worker_processes auto;")}{print}' $f | put_file $f || return 1; web_apply nginx && txn_commit; }
act_perf_db() {
  local mb; mb=$(($(mem_kb MemTotal) / 1024)); title "Database tuning advice for ${mb} MiB RAM"; note "Assumes the database shares the host with other services. Values are advice, not applied."
  if proc_running 'mysqld|mariadbd'; then kv "innodb_buffer_pool_size" "suggest $((mb / 4))M; now $(( $(mysql_q 'SELECT @@innodb_buffer_pool_size' || echo 0) / 1048576 ))M"; local h; h=$(mysql_q "SELECT ROUND(100-100*(SELECT VARIABLE_VALUE FROM information_schema.GLOBAL_STATUS WHERE VARIABLE_NAME='INNODB_BUFFER_POOL_READS')/(SELECT VARIABLE_VALUE FROM information_schema.GLOBAL_STATUS WHERE VARIABLE_NAME='INNODB_BUFFER_POOL_READ_REQUESTS'),2)" || true); [[ -n $h && $h != NULL ]] && kv "Buffer pool hit rate" "$h% (above 99% means more memory will not help)"; kv max_connections "$(mysql_q 'SELECT @@max_connections' || echo '?')"; fi
  if proc_running 'postgres|postmaster'; then kv shared_buffers "suggest $((mb / 4))MB; now $(pg_q 'SHOW shared_buffers' || echo '?')"; kv effective_cache_size "suggest $((mb / 2))MB; now $(pg_q 'SHOW effective_cache_size' || echo '?')"; kv "Cache hit rate" "$(pg_q "SELECT round(100*sum(blks_hit)/nullif(sum(blks_hit)+sum(blks_read),0),2) FROM pg_stat_database" || echo '?')%"; fi
  proc_running 'mysqld|mariadbd|postgres|postmaster' || info "No MySQL/MariaDB or PostgreSQL is running."; return 0
}

###############################################################################
# SECTION 24. SOFTWARE CATALOG
# EN: One table drives install/status/remove for optional software.
#     Format: id|group|title|min RAM MiB|service candidates|vendor repo|note
# ID: Satu tabel untuk install/status/remove software opsional.
#     Format: id|grup|judul|RAM minimum MiB|kandidat service|repo vendor|catatan
###############################################################################
readonly CATALOG="nginx|web|Nginx|64|nginx||
apache|web|Apache HTTP Server|128|apache2 httpd||
caddy|web|Caddy (automatic HTTPS)|64|caddy|caddy|
haproxy|web|HAProxy|64|haproxy||
lighttpd|web|Lighttpd|32|lighttpd||
traefik|web|Traefik|128|traefik||Packaged by few distributions; the vendor recommends its container image
openlitespeed|web|OpenLiteSpeed|256|lshttpd lsws||Vendor repository only: https://openlitespeed.org (not automated)
mariadb|db|MariaDB|256|mariadb mysql||
mysql|db|MySQL|512|mysql mysqld||Debian, SUSE, Arch and Alpine ship MariaDB instead
postgresql|db|PostgreSQL|256|postgresql||
redis|db|Redis / Valkey|64|redis-server valkey-server redis valkey||
mongodb|db|MongoDB 8.0|1024|mongod|mongodb|x86_64 needs a CPU with AVX
sqlite|db|SQLite|16|||
memcached|cache|Memcached|64|memcached||
php|runtime|PHP with FPM and common extensions|128|||
composer|runtime|Composer|128|||
nodejs|runtime|Node.js and npm|128||nodesource|Distribution version by default, Node.js 26 LTS through the vendor repo
python|runtime|Python 3, pip, venv, pipx|64|||
golang|runtime|Go|256|||
rust|runtime|Rust and Cargo|512|||
java|runtime|OpenJDK (headless)|512|||
ruby|runtime|Ruby|128|||
dotnet|runtime|.NET SDK|512|||
perl|runtime|Perl|32|||
lua|runtime|Lua|16|||
supervisor|runtime|Supervisor|32|supervisor supervisord||
buildtools|dev|GCC, G++, Make|256|||
cmake|dev|CMake|64|||
ninja|dev|Ninja|32|||
pkgconfig|dev|pkg-config|16|||
git|dev|Git|32|||
gh|dev|GitHub CLI|32||github-cli|
docker|container|Docker (distribution package)|512|docker||
docker-ce|container|Docker Engine (docker.com)|512|docker|docker|
podman|container|Podman|256|||
buildah|container|Buildah|128|||
skopeo|container|Skopeo|64|||
containerd|container|containerd|256|containerd||
lxc|container|LXC|256|lxc lxc-net||
incus|container|Incus|512|incus||
libvirt|container|KVM / QEMU / libvirt|2048|libvirtd virtqemud||
kubeadm|orchestration|kubeadm, kubelet, kubectl 1.38|2048|kubelet|kubernetes|Does not initialize a cluster
helm|orchestration|Helm|64|||
postfix|mail|Postfix|64|postfix||
exim|mail|Exim|64|exim4 exim||
opensmtpd|mail|OpenSMTPD|32|opensmtpd smtpd||
dovecot|mail|Dovecot|128|dovecot||
rspamd|mail|Rspamd|512|rspamd||
spamassassin|mail|SpamAssassin|512|spamd spamassassin||
opendkim|mail|OpenDKIM|32|opendkim||
bind|dns|BIND 9|256|named bind9||
unbound|dns|Unbound|64|unbound||
powerdns|dns|PowerDNS Authoritative|128|pdns||
dnsmasq|dns|dnsmasq|16|dnsmasq||
coredns|dns|CoreDNS|64|coredns||Packaged by few distributions
knot|dns|Knot DNS|64|knot||
wireguard|vpn|WireGuard tools|32|||
openvpn|vpn|OpenVPN and easy-rsa|64|||
strongswan|vpn|strongSwan (IPsec)|64|strongswan strongswan-starter||
tailscale|vpn|Tailscale|64|tailscaled|tailscale|
headscale|vpn|Headscale|128|headscale||Packaged by few distributions
zerotier-one|vpn|ZeroTier|64|zerotier-one||Vendor repository only on most distributions
samba|files|Samba|128|smbd smb samba||
nfs|files|NFS server|64|nfs-server nfs-kernel-server nfs||
vsftpd|files|vsftpd|16|vsftpd||Plain FTP is unencrypted, prefer SFTP
minio|files|MinIO|512|minio||Packaged by few distributions
fail2ban|security|Fail2ban (prevention)|64|fail2ban||
crowdsec|security|CrowdSec (detection; needs a bouncer to block)|256|crowdsec|crowdsec|
auditd|security|auditd (detection)|32|auditd||
aide|security|AIDE (file integrity detection)|128|||
lynis|security|Lynis (audit)|32|||
clamav|security|ClamAV (signature detection)|1536|clamav-freshclam||
rkhunter|security|RKHunter (detection)|32|||
chkrootkit|security|chkrootkit (detection)|32|||
node_exporter|monitoring|Prometheus node_exporter|32|prometheus-node-exporter node_exporter node-exporter||
prometheus|monitoring|Prometheus|512|prometheus||
grafana|monitoring|Grafana|512|grafana-server|grafana|
netdata|monitoring|Netdata|256|netdata||
glances|monitoring|Glances|64|||
sysstat|monitoring|sysstat|16|sysstat||
vnstat|monitoring|vnStat|16|vnstat vnstatd||
goaccess|monitoring|GoAccess|64|||
logwatch|monitoring|Logwatch|64|||
vector|monitoring|Vector|128|vector||Vendor repository only
fluent-bit|monitoring|Fluent Bit|64|fluent-bit||Vendor repository only on most distributions
restic|backup|Restic|128|||
borg|backup|BorgBackup|128|||
rsync|backup|rsync|16|||
certbot|tls|Certbot|64|||
rabbitmq|infra|RabbitMQ|512|rabbitmq-server rabbitmq||
mosquitto|infra|Mosquitto MQTT|16|mosquitto||
opensearch|infra|OpenSearch|4096|opensearch||Vendor repository only (not automated)
elasticsearch|infra|Elasticsearch|4096|elasticsearch||Vendor repository only (not automated)
meilisearch|infra|Meilisearch|512|meilisearch||Use the application deployment menu (container)
vault|infra|HashiCorp Vault|256|vault|hashicorp|
consul|infra|HashiCorp Consul|256|consul|hashicorp|
nomad|infra|HashiCorp Nomad|512|nomad|hashicorp|
terraform|infra|Terraform|256||hashicorp|
packer|infra|Packer|128||hashicorp|
ansible|infra|Ansible|256|||"
cat_get() { local l; while IFS= read -r l; do [[ $l == "$1|"* ]] && { IFS='|' read -r CT_ID CT_GROUP CT_TITLE CT_RAM CT_SVC CT_REPO CT_NOTE <<<"$l"; return 0; }; done <<<"$CATALOG"; return 1; }
cat_ids() { local g=$1 l; while IFS= read -r l; do IFS='|' read -r a b _ <<<"$l"; [[ $g == all || " $g " == *" $b "* ]] && printf '%s\n' "$a"; done <<<"$CATALOG"; }
cat_installed() { local t a; local -a alts; t=$(pkg_name "$1"); t=${t%% *}; [[ $t == - ]] && return 1; IFS='|' read -ra alts <<<"$t"; for a in "${alts[@]}"; do pkg_installed "$a" && return 0; done; return 1; }

# EN: Never reinstall; stop before replacing a competing service on a port.
# ID: Tidak menginstal ulang; berhenti bila port sudah dipakai service lain.
catalog_install() {
  local id=$1 s p mem busy=""; cat_get "$id" || { err "Not in the catalog: $id"; return 1; }
  if cat_installed "$id"; then ok "$CT_TITLE is already installed; leaving it unchanged."; return 0; fi
  if ((IS_PROXMOX)) && [[ $CT_GROUP == container ]]; then err "Proxmox VE safeguard: do not install container or virtualization stacks on the hypervisor."; return "$E_DENIED"; fi
  mem=$(($(mem_kb MemTotal) / 1024))
  case $id in nginx | apache | caddy | lighttpd) for p in 80 443; do [[ $(port_scope $p) == none* ]] || busy+="$p "; done ;; mariadb | mysql) [[ $(port_scope 3306) == none* ]] || busy=3306 ;; bind | unbound | dnsmasq) [[ $(port_scope 53 udp) == none* ]] || busy=53 ;; postfix | exim | opensmtpd) [[ $(port_scope 25) == none* ]] || busy=25 ;; esac
  plan "Install $CT_TITLE" "Packages|$(pkg_name "$id")" "Service|${CT_SVC:-none}" "RAM|$CT_RAM MiB recommended, $mem MiB present" "Vendor|${CT_REPO:-distribution repositories}" "Note|${CT_NOTE:-none}"
  ((mem < CT_RAM)) && warn "This server has less RAM than recommended."
  [[ -n $busy ]] && warn "Port(s) already in use: $busy- the new service may fail to start. Existing services are not touched."
  confirm_action "Install $CT_TITLE?" || return $?
  pkg_update_index || return 1; pkg_resolve "$id"
  if ((${#PKG_TODO[@]} == 0)) && [[ $FAMILY == rhel ]] && ! pkg_installed epel-release; then ensure_epel && { pkg_update_index; pkg_resolve "$id"; } || true; fi
  if [[ -n $CT_REPO ]] && [[ $FAMILY =~ ^(debian|rhel|fedora)$ ]] && { ((${#PKG_TODO[@]} == 0)) || [[ $id == docker-ce || ${CFG[prefer_vendor_repo]} == yes ]]; }; then vendor_repo_add "$CT_REPO" || return $?; cat_get "$id"; ((DRY_RUN)) && return 0; fi
  pkg_install "$id" || { err "$CT_TITLE is not installable here. ${CT_NOTE:-Check the vendor documentation.}"; return 1; }
  ((DRY_RUN)) && return 0
  s=$(svc_find $CT_SVC) || s=""
  if [[ -n $s ]]; then db_init "$id" || return 1; svc_enable_start "$s" || return 1; fi
  case $id in mariadb | mysql | postgresql | redis | mongodb | memcached | node_exporter | prometheus | grafana | netdata | rabbitmq | mosquitto | crowdsec) catalog_bind_check "$id" ;; esac
  ok "$CT_TITLE installed."
}
catalog_bind_check() { local p sc a; sw_get "$1" || return 0; for p in $SW_PORTS; do [[ $p == - ]] && continue; read -r sc a <<<"$(port_scope "$p")"; [[ $sc == public ]] && warn "$1 listens on $a:$p. Bind it to 127.0.0.1 or restrict it in the firewall."; [[ $sc == local ]] && ok "$1 is bound to loopback only."; done; return 0; }
db_init() {
  case $1:$FAMILY in
    postgresql:rhel | postgresql:fedora) [[ -f /var/lib/pgsql/data/PG_VERSION ]] || run postgresql-setup --initdb ;;
    postgresql:arch) [[ -f /var/lib/postgres/data/PG_VERSION ]] || run runuser -u postgres -- initdb -D /var/lib/postgres/data --auth-local=peer --auth-host=scram-sha-256 ;;
    postgresql:alpine) compgen -G '/var/lib/postgresql/*/data/PG_VERSION' >/dev/null || run rc-service postgresql setup ;;
    mariadb:arch | mariadb:alpine) [[ -d /var/lib/mysql/mysql ]] || run_quiet mariadb-install-db --user=mysql --basedir=/usr --datadir=/var/lib/mysql ;;
  esac
  # EN: Some distributions (RHEL family) ship MariaDB/MySQL listening on every
  #     interface. A fresh installation is bound to loopback before it is used.
  # ID: Sebagian distribusi (keluarga RHEL) mengirim MariaDB/MySQL yang listen di
  #     semua interface. Instalasi baru diikat ke loopback sebelum dipakai.
  if [[ $1 == mariadb || $1 == mysql ]]; then
    local f; f=$(mysql_conf_dir) || { err "No MySQL configuration directory: cannot bind to localhost."; return 1; }
    [[ -e $f ]] || printf '# Managed by AllSet - VPS\n[mysqld]\nbind-address=127.0.0.1\nloose-mysqlx-bind-address=127.0.0.1\n' | atomic_write "$f" 0644 || return 1
    LISTEN_AT=-1; if [[ $(port_scope 3306) == public* ]]; then svc restart "$(svc_find mariadb mysql mysqld)" || return 1; LISTEN_AT=-1; fi
  fi
}
catalog_menu_install() { local id; mapfile -t _ci < <(cat_ids "$1"); choose id software "Software" "${_ci[@]}" || return $?; catalog_install "$id"; }
catalog_status() { local g=$1 id s; printf '  %-16s %-46s %-10s %s\n' ID SOFTWARE INSTALLED SERVICE; for id in $(cat_ids "$g"); do cat_get "$id"; if cat_installed "$id"; then s=$(svc_find $CT_SVC || true); printf '  %-16s %-46s %s%-10s%s %s\n' "$id" "$CT_TITLE" "$C_G" yes "$C_0" "${s:+$s: $(svc_active "$s" && echo running || echo stopped)}"; else printf '  %-16s %-46s %-10s %s\n' "$id" "$CT_TITLE" no "$([[ $(pkg_name "$id") == - ]] && echo 'not offered by this distribution')"; fi; done; }
catalog_remove() {
  local id t a s; local -a rm=() alts have=(); for id in $(cat_ids "$1"); do cat_installed "$id" && have+=("$id"); done; ((${#have[@]})) || { info "Nothing from this group is installed."; return 0; }
  choose id software "Remove which software" "${have[@]}" || return $?; cat_get "$id"
  for t in $(pkg_name "$id"); do IFS='|' read -ra alts <<<"$t"; for a in "${alts[@]}"; do pkg_installed "$a" && ! in_list "$a" python3 perl git curl && rm+=("$a"); done; done
  ((${#rm[@]})) || { err "$id is required by the system and will not be removed."; return "$E_DENIED"; }
  confirm_danger "REMOVE $id" "Packages: ${rm[*]}. Configuration and data directories stay on disk. Make a backup first." || return $?
  s=$(svc_find $CT_SVC || true); [[ -n $s ]] && { svc stop "$s" || true; svc disable "$s" || true; }; package_remove "${rm[@]}" && ok "$CT_TITLE removed."
}
catalog_ctl() { local id a s; local -a have=(); for id in $(cat_ids "$1"); do cat_get "$id"; [[ -n $CT_SVC ]] && svc_find $CT_SVC >/dev/null && have+=("$id"); done; ((${#have[@]})) || { info "No service from this group is installed."; return 0; }; choose id software "Service" "${have[@]}" && choose a action "Action" status start stop restart reload enable disable logs validate || return $?; cat_get "$id"; s=$(svc_find $CT_SVC)
  case $a in status) kv "$s" "active=$(svc_active "$s" && echo yes || echo no) enabled=$(svc_enabled "$s" && echo yes || echo no)"; return 0 ;; logs) svc_logs "$s" 60; return 0 ;; validate) local rc=0; validate_config "$id" || rc=$?; ((rc == 99)) && info "No validator known for $id."; ((rc == 0)) && ok "Configuration is valid."; return "$((rc == 99 ? 0 : rc))" ;; restart | reload) local o rc=0; o=$(validate_config "$id") || rc=$?; ((rc == 0 || rc == 99)) || { err "Configuration is invalid, $a refused:"; say "$o"; return 1; } ;; esac
  confirm_action "$a $s?" || return $?; svc "$a" "$s" && { ((DRY_RUN)) || ok "$a $s done."; }; }

###############################################################################
# SECTION 25. WEB SERVERS, VIRTUAL HOSTS, REVERSE PROXY, LOAD BALANCER
# EN: Site metadata is stored in /etc/allset-vps/sites/DOMAIN; configuration is
#     rendered from it, validated, reloaded, and rolled back on failure.
# ID: Metadata situs disimpan di /etc/allset-vps/sites/DOMAIN; konfigurasi
#     dirender darinya, divalidasi, di-reload, dan di-rollback bila gagal.
###############################################################################
readonly SITES_DIR="/etc/allset-vps/sites"
declare -A SITE=()
web_running_id() { local i; for i in nginx apache caddy; do sw_get $i; [[ $(sw_installed && sw_state) == running ]] && { echo $i; return 0; }; done; for i in nginx apache caddy; do sw_get $i; sw_installed && { echo $i; return 0; }; done; return 1; }
web_conf_path() {
  local d=$2
  case $1 in
    nginx) if [[ -d /etc/nginx/sites-available ]]; then echo "/etc/nginx/sites-available/allset-$d.conf"; elif [[ -d /etc/nginx/http.d ]]; then echo "/etc/nginx/http.d/allset-$d.conf"; else echo "/etc/nginx/conf.d/allset-$d.conf"; fi ;;
    apache) if [[ -d /etc/apache2/sites-available ]]; then echo "/etc/apache2/sites-available/allset-$d.conf"; elif [[ -d /etc/apache2/vhosts.d ]]; then echo "/etc/apache2/vhosts.d/allset-$d.conf"; elif [[ -d /etc/apache2/conf.d ]]; then echo "/etc/apache2/conf.d/allset-$d.conf"; else echo "/etc/httpd/conf.d/allset-$d.conf"; fi ;;
    caddy) echo "/etc/caddy/allset.d/$d.caddy" ;;
  esac
}
fpm_target() { local s; for s in /run/php/php-fpm.sock /run/php/php*-fpm.sock /run/php-fpm/www.sock /run/php-fpm/php-fpm.sock /run/php-fpm.sock; do [[ -S $s ]] && { echo "unix:$s"; return; }; done; echo "127.0.0.1:9000"; }
web_logdir() { if [[ $1 == nginx ]]; then echo /var/log/nginx; elif [[ -d /var/log/apache2 ]]; then echo /var/log/apache2; else echo /var/log/httpd; fi; }

render_nginx() {
  local d=${SITE[domain]} n=${SITE[domain]//[.-]/_} lvl=${SITE[level]} kind=${SITE[kind]} tls=${SITE[tls]} b names; names="$d${SITE[aliases]:+ ${SITE[aliases]}}"
  echo "# Managed by AllSet - VPS. Regenerated from $SITES_DIR/$d"
  [[ $lvl != basic ]] && { echo "limit_req_zone \$binary_remote_addr zone=as_$n:10m rate=$([[ $lvl == high ]] && echo 10 || echo 30)r/s;"; echo "limit_conn_zone \$binary_remote_addr zone=ac_$n:10m;"; }
  if [[ $kind == proxy ]]; then
    echo "map \$http_upgrade \$as_conn_$n { default upgrade; '' \"\"; }"
    echo "upstream up_$n {"; [[ ${SITE[balance]:-} == least_conn || ${SITE[balance]:-} == ip_hash ]] && echo "  ${SITE[balance]};"
    for b in ${SITE[backends]}; do echo "  server $b max_fails=3 fail_timeout=15s;"; done; [[ ${SITE[balance]:-} == ip_hash ]] || echo "  keepalive 16;"; echo "}"
  fi
  if [[ $tls == yes ]]; then cat <<EOF
server {
  listen 80;
  listen [::]:80;
  server_name $names;
  location ^~ /.well-known/acme-challenge/ { root ${SITE[root]}; default_type text/plain; }
  location / { return 301 https://\$host\$request_uri; }
}
EOF
  fi
  echo "server {"
  if [[ $tls == yes ]]; then cat <<EOF
  listen 443 ssl;
  listen [::]:443 ssl;
  ssl_certificate ${SITE[cert]};
  ssl_certificate_key ${SITE[key]};
  ssl_protocols TLSv1.2 TLSv1.3;
  ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305;
  ssl_prefer_server_ciphers off;
  ssl_session_cache shared:AllSet:10m;
  ssl_session_timeout 1d;
  ssl_session_tickets off;
EOF
    [[ $lvl != basic ]] && echo "  add_header Strict-Transport-Security \"max-age=$([[ $lvl == high ]] && echo '31536000; includeSubDomains' || echo 15552000)\" always;"
  else echo "  listen 80;"; echo "  listen [::]:80;"; fi
  cat <<EOF
  server_name $names;
  server_tokens off;
  root ${SITE[root]};
  access_log /var/log/nginx/$d.access.log;
  error_log /var/log/nginx/$d.error.log;
  client_max_body_size ${SITE[body]};
  autoindex off;
  location ^~ /.well-known/acme-challenge/ { root ${SITE[root]}; default_type text/plain; }
  location ~ /\\.(?!well-known) { deny all; }
  location ~* \\.(bak|old|orig|sql|swp|log|ini)\$ { deny all; }
EOF
  if [[ $lvl != basic ]]; then cat <<EOF
  add_header X-Content-Type-Options nosniff always;
  add_header X-Frame-Options SAMEORIGIN always;
  add_header Referrer-Policy strict-origin-when-cross-origin always;
  limit_conn ac_$n $([[ $lvl == high ]] && echo 20 || echo 60);
  client_body_timeout 15s;
  client_header_timeout 15s;
  gzip on;
  gzip_vary on;
  gzip_types text/plain text/css application/json application/javascript text/xml application/xml image/svg+xml;
EOF
    [[ $lvl == high ]] && echo "  add_header Permissions-Policy \"camera=(), microphone=(), geolocation=()\" always;"
    [[ $lvl == high && $kind == static ]] && echo "  add_header Content-Security-Policy \"default-src 'self'; object-src 'none'; frame-ancestors 'self'; base-uri 'self'\" always;"
  fi
  local rl=""; [[ $lvl != basic ]] && rl="limit_req zone=as_$n burst=$([[ $lvl == high ]] && echo 20 || echo 60) nodelay;"
  case $kind in
    static) echo "  index index.html;"; echo "  location / { $rl try_files \$uri \$uri/ =404; }"; [[ $lvl != basic ]] && echo "  location ~* \\.(css|js|jpg|jpeg|png|gif|webp|avif|svg|ico|woff2?)\$ { expires 7d; }" ;;
    php) cat <<EOF
  index index.php index.html;
  location / { $rl try_files \$uri \$uri/ /index.php?\$query_string; }
  location ~ \\.php\$ {
    try_files \$uri =404;
    include fastcgi_params;
    fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
    fastcgi_param HTTP_PROXY "";
    fastcgi_pass ${SITE[fpm]};
    fastcgi_read_timeout 60s;
  }
EOF
      ;;
    proxy) cat <<EOF
  location / {
    $rl
    proxy_pass http://up_$n;
    proxy_http_version 1.1;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$remote_addr;
    proxy_set_header X-Forwarded-Proto \$scheme;
    proxy_set_header Upgrade \$http_upgrade;
    proxy_set_header Connection \$as_conn_$n;
    proxy_connect_timeout 5s;
    proxy_read_timeout ${SITE[timeout]:-60}s;
    proxy_send_timeout ${SITE[timeout]:-60}s;
    proxy_next_upstream error timeout;
  }
EOF
      ;;
  esac
  echo "}"
}
render_apache() {
  local d=${SITE[domain]} n=${SITE[domain]//[.-]/_} lvl=${SITE[level]} kind=${SITE[kind]} b lg; lg=$(web_logdir apache)
  echo "# Managed by AllSet - VPS. Regenerated from $SITES_DIR/$d"
  if [[ $kind == proxy ]]; then echo "<Proxy balancer://up_$n>"; for b in ${SITE[backends]}; do echo "  BalancerMember http://$b retry=15"; done; [[ ${SITE[balance]:-} == least_conn ]] && echo "  ProxySet lbmethod=bybusyness"; echo "</Proxy>"; fi
  _apache_body() {
    echo "  ServerName $d"; [[ -n ${SITE[aliases]:-} ]] && echo "  ServerAlias ${SITE[aliases]}"
    echo "  DocumentRoot \"${SITE[root]}\""; echo "  ErrorLog $lg/$d.error.log"; echo "  CustomLog $lg/$d.access.log combined"
    echo "  LimitRequestBody $(($(awk -v s="${SITE[body]}" 'BEGIN{n=s+0;u=toupper(substr(s,length(s)));print n*(u=="G"?1073741824:u=="M"?1048576:u=="K"?1024:1)}')))"
  }
  _apache_dir() { printf '  <Directory "%s">\n    Options -Indexes +FollowSymLinks\n    AllowOverride %s\n    Require all granted\n  </Directory>\n  <FilesMatch "(^\\.(?!well-known)|\\.(bak|old|orig|sql|swp|log|ini)$)">\n    Require all denied\n  </FilesMatch>\n  <DirectoryMatch "/\\.git">\n    Require all denied\n  </DirectoryMatch>\n' "${SITE[root]}" "$([[ $kind == php ]] && echo All || echo None)"; }
  if [[ ${SITE[tls]} == yes ]]; then
    echo "<VirtualHost *:80>"; _apache_body; _apache_dir; echo "  RedirectMatch permanent \"^/(?!\\.well-known/acme-challenge/)(.*)\" \"https://$d/\$1\""; echo "</VirtualHost>"
    echo "<VirtualHost *:443>"; _apache_body; _apache_dir; printf '  SSLEngine on\n  SSLCertificateFile %s\n  SSLCertificateKeyFile %s\n  SSLProtocol -all +TLSv1.2 +TLSv1.3\n' "${SITE[cert]}" "${SITE[key]}"
    [[ $lvl != basic ]] && echo "  Header always set Strict-Transport-Security \"max-age=15552000\""
  else echo "<VirtualHost *:80>"; _apache_body; _apache_dir; fi
  [[ $lvl != basic ]] && printf '  Header always set X-Content-Type-Options nosniff\n  Header always set X-Frame-Options SAMEORIGIN\n  Header always set Referrer-Policy strict-origin-when-cross-origin\n'
  case $kind in php) printf '  DirectoryIndex index.php index.html\n  <FilesMatch "\\.php$">\n    SetHandler "proxy:%s"\n  </FilesMatch>\n' "$([[ ${SITE[fpm]} == unix:* ]] && echo "${SITE[fpm]}|fcgi://localhost" || echo "fcgi://${SITE[fpm]}")" ;;
    proxy) printf '  ProxyRequests Off\n  ProxyPreserveHost On\n  ProxyTimeout %s\n  RequestHeader set X-Forwarded-Proto "%s"\n  ProxyPass "/.well-known/acme-challenge/" "!"\n  ProxyPass "/" "balancer://up_%s/"\n  ProxyPassReverse "/" "balancer://up_%s/"\n' "${SITE[timeout]:-60}" "$([[ ${SITE[tls]} == yes ]] && echo https || echo http)" "$n" "$n" ;; esac
  echo "</VirtualHost>"
}
render_caddy() {
  local d=${SITE[domain]} a names; names=$d; for a in ${SITE[aliases]:-}; do names+=", $a"; done
  [[ ${SITE[tls]} == no ]] && { names="http://$d"; for a in ${SITE[aliases]:-}; do names+=", http://$a"; done; }
  echo "# Managed by AllSet - VPS. Regenerated from $SITES_DIR/$d"; echo "$names {"
  [[ ${SITE[level]} != basic ]] && printf '\theader {\n\t\tX-Content-Type-Options nosniff\n\t\tX-Frame-Options SAMEORIGIN\n\t\tReferrer-Policy strict-origin-when-cross-origin\n\t\t-Server\n%s\t}\n' "$([[ ${SITE[tls]} != no ]] && printf '\t\tStrict-Transport-Security "max-age=15552000"\n ')"
  printf '\trequest_body {\n\t\tmax_size %sB\n\t}\n\tencode zstd gzip\n' "${SITE[body]}"
  printf '\t@hidden path */.git/* */.env *.bak *.sql *.old\n\trespond @hidden 403\n'
  case ${SITE[kind]} in static) printf '\troot * %s\n\tfile_server\n' "${SITE[root]}" ;; php) printf '\troot * %s\n\tphp_fastcgi %s\n\tfile_server\n' "${SITE[root]}" "${SITE[fpm]/unix:/unix/}" ;;
    proxy) printf '\treverse_proxy %s {\n\t\tlb_policy %s\n\t\tfail_duration 15s\n\t}\n' "${SITE[backends]}" "$(case ${SITE[balance]:-} in least_conn) echo least_conn ;; ip_hash) echo ip_hash ;; *) echo round_robin ;; esac)" ;; esac
  echo "}"
}
# EN: Validate, then reload; caller's transaction rolls back on failure.
# ID: Validasi, lalu reload; transaksi pemanggil melakukan rollback bila gagal.
web_apply() {
  local o rc=0 s; cat_get "$1"; ((DRY_RUN)) && { note "[dry-run] would validate and reload $1"; return 0; }
  o=$(validate_config "$1") || rc=$?; ((rc == 0)) || { err "Configuration test failed:"; say "$o"; return 1; }; ok "Configuration test passed."
  s=$(svc_find $CT_SVC || true); [[ -n $s ]] || { warn "No service manager entry for $1; reload it manually."; return 0; }
  txn_undo sh -c 'systemctl reload-or-restart "$1" 2>/dev/null || rc-service "$1" reload 2>/dev/null || service "$1" reload 2>/dev/null || true' _ "$s"
  if svc_active "$s"; then svc_reload_or_restart "$s"; else svc start "$s"; fi || { svc_logs "$s" 10; return 1; }; sleep 1; svc_active "$s" || { err "$s is not running after the change."; svc_logs "$s" 10; return 1; }
}
nginx_include_check() { local p=$1; [[ $p == */sites-available/* ]] && p=/etc/nginx/sites-enabled/x.conf; ((DRY_RUN)) && return 0; grep -rqsE "include\s+(/etc/nginx/)?$(basename "$(dirname "$p")")/" /etc/nginx/nginx.conf && return 0; info "nginx.conf does not include $(dirname "$p"); adding it."; mkdir -p -- "$(dirname "$p")"; awk -v l="    include $(dirname "$p")/*.conf;" '{print} !d && /^[ \t]*http[ \t]*\{/{print l; d=1}' /etc/nginx/nginx.conf | put_file /etc/nginx/nginx.conf; }
site_write() {
  local srv=${SITE[server]} d=${SITE[domain]} p k u; p=$(web_conf_path "$srv" "$d")
  for k in "${!SITE[@]}"; do printf '%s=%s\n' "$k" "${SITE[$k]}"; done | sort | put_file "$SITES_DIR/$d" 0600 || return 1
  "render_$srv" | put_file "$p" 0644 || return 1
  case $srv in
    nginx) nginx_include_check "$p" || return 1; [[ $p == */sites-available/* && ! -e /etc/nginx/sites-enabled/allset-$d.conf ]] && { run ln -s "$p" "/etc/nginx/sites-enabled/allset-$d.conf" || return 1; txn_undo rm -f "/etc/nginx/sites-enabled/allset-$d.conf"; } ;;
    apache) if has a2enmod; then run_quiet a2enmod headers rewrite ssl proxy proxy_http proxy_fcgi proxy_balancer lbmethod_byrequests lbmethod_bybusyness proxy_wstunnel || return 1; fi
      if has a2ensite; then run_quiet a2ensite "allset-$d" || return 1; txn_undo sh -c "rm -f /etc/apache2/sites-enabled/allset-$d.conf"; fi
      [[ $FAMILY == arch && ! -e /etc/httpd/conf.d ]] && { ((DRY_RUN)) || mkdir -p /etc/httpd/conf.d; }; [[ $FAMILY == arch ]] && ! grep -qs 'IncludeOptional conf.d' /etc/httpd/conf/httpd.conf && { { cat /etc/httpd/conf/httpd.conf; echo 'IncludeOptional conf.d/*.conf'; } | put_file /etc/httpd/conf/httpd.conf || return 1; } ;;
    caddy) grep -qs 'import allset.d/\*' /etc/caddy/Caddyfile || { { cap cat /etc/caddy/Caddyfile; echo 'import allset.d/*.caddy'; } | put_file /etc/caddy/Caddyfile || return 1; } ;;
  esac
  has selinuxenabled && selinuxenabled && [[ ${SITE[kind]} == proxy ]] && [[ $(cap getsebool httpd_can_network_connect) == *off* ]] && { info "SELinux: allowing the web server to open network connections (httpd_can_network_connect)."; run setsebool -P httpd_can_network_connect on || return 1; txn_undo setsebool -P httpd_can_network_connect off; }
  return 0
}
site_load() { local k v; SITE=(); [[ -r $SITES_DIR/$1 ]] || { err "No AllSet site: $1"; return 1; }; while IFS='=' read -r k v; do [[ $k =~ ^[a-z]+$ ]] && SITE[$k]=$v; done <"$SITES_DIR/$1"; }
site_webroot() {
  local r=${SITE[root]} u=root; [[ -d $r ]] && { info "Web root exists; content is left untouched."; return 0; }
  run mkdir -p -- "$r" || return 1; ((DRY_RUN)) && return 0; txn_undo rmdir --ignore-fail-on-non-empty "$r"
  [[ ${SITE[kind]} == proxy ]] || printf '<!doctype html>\n<meta charset="utf-8"><title>%s</title>\n<p>%s is ready.</p>\n' "${SITE[domain]}" "${SITE[domain]}" | put_file "$r/index.html" 0644; chmod 0755 "$r"; has restorecon && { restorecon -R "$r" 2>/dev/null || true; }; return 0
}
v_backends() { local x; for x in $1; do v_hostport "$x" || return 1; done; }
v_aliases() { local x; [[ $1 == none ]] && return 0; for x in $1; do v_domain "$x" || return 1; done; }
site_create() { # kind-preset
  local srv pf d al root body bk lb=round_robin; srv=$(web_running_id) || { err "Install nginx, Apache or Caddy first."; return 1; }
  ask srv server "Web server (nginx/apache/caddy)" "$srv" v_name || return $?; sw_get "$srv" && sw_installed || { err "$srv is not installed."; return 1; }; [[ $srv =~ ^(nginx|apache|caddy)$ ]] || { err "Virtual hosts are supported for nginx, apache and caddy."; return 1; }
  if [[ -n ${1:-} ]]; then pf=$1; else choose pf profile "Profile" basic production high-security reverse-proxy static php api || return $?; fi
  ask d domain "Domain" "" v_domain && ask al aliases "Aliases (space separated) or none" none v_aliases || return $?; d=${d,,}; [[ $al == none ]] && al=""
  SITE=([server]=$srv [domain]=$d [aliases]=$al [level]=production [kind]=static [tls]=no [body]=16M [profile]=$pf)
  [[ $srv == caddy ]] && SITE[tls]=auto
  case $pf in basic) SITE[level]=basic ;; high-security) SITE[level]=high ;; reverse-proxy | api) SITE[kind]=proxy ;; php) SITE[kind]=php ;; esac
  ask root root "Web root" "/var/www/$d" v_dirsafe && ask body max_body "Maximum request size" 16M v_size || return $?; SITE[root]=$root SITE[body]=$body
  if [[ ${SITE[kind]} == proxy ]]; then ask bk backends "Backend(s) host:port, space separated" 127.0.0.1:3000 v_backends || return $?; [[ $bk == *" "* ]] && { choose lb balance "Balancing" round_robin least_conn ip_hash || return $?; }; SITE[backends]=$bk SITE[balance]=$lb; for body in $bk; do tcp_probe "${body%:*}" "${body##*:}" 3 && ok "Backend $body reachable." || warn "Backend $body: $TCP_RESULT, $(tcp_explain "$TCP_RESULT")"; done; fi
  if [[ ${SITE[kind]} == php ]]; then SITE[fpm]=$(fpm_target); [[ ${SITE[fpm]} == 127.* && $(port_scope 9000) == none* ]] && warn "PHP-FPM is not running yet; using ${SITE[fpm]}."; fi
  [[ -e $SITES_DIR/$d ]] && info "This site exists and will be regenerated."; [[ -e $(web_conf_path "$srv" "$d") && ! -e $SITES_DIR/$d ]] && { err "An unmanaged configuration file is in the way: $(web_conf_path "$srv" "$d")"; return 1; }
  if [[ $srv == nginx && ! -e $SITES_DIR/$d ]] && ((IS_ROOT)) && cap nginx -T | grep -qE "server_name[^;]*\s$d(\s|;)"; then err "nginx already serves $d in another file. AllSet will not create a duplicate."; return 1; fi
  plan "Create site $d on $srv" "Profile|$pf (kind ${SITE[kind]}, level ${SITE[level]})" "Config|$(web_conf_path "$srv" "$d")" "Web root|$root" "TLS|$([[ $srv == caddy ]] && echo 'automatic through Caddy' || echo 'HTTP now; run Enable HTTPS next')" "Rollback|automatic when the configuration test or reload fails"
  confirm_action "Create the site?" || return $?
  txn_begin "site $d ($srv, $pf)" && site_webroot && site_write && web_apply "$srv" || return 1
  txn_commit; ((DRY_RUN)) && return 0; if has curl; then kv "Local test" "HTTP $(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H "Host: $d" http://127.0.0.1/ || true)"; fi
  [[ -n $(resolve_a "$d") ]] || warn "$d does not resolve yet. Create its DNS record before enabling HTTPS."
}
act_web_site() { site_create; }
act_web_list() { title "AllSet sites"; local f; for f in "$SITES_DIR"/*; do site_load "${f##*/}" && printf '  %-34s %-8s %-14s tls=%-5s %s\n' "${SITE[domain]}" "${SITE[server]}" "${SITE[profile]}" "${SITE[tls]}" "${SITE[backends]:-${SITE[root]}}"; done; compgen -G "$SITES_DIR/*" >/dev/null || note none; if has nginx && ((IS_ROOT)); then title "All nginx server names"; cap nginx -T | awk '/^# configuration file/{f=$4} $1=="server_name"{$1="";sub(/;$/,"");printf "  %-44s %s\n",$0,f}'; fi; return 0; }
act_web_unsite() { local d; ask d domain "Site to disable" "" v_domain && site_load "$d" || return $?; local p; p=$(web_conf_path "${SITE[server]}" "$d"); confirm_action "Disable $d? The web root and certificates are kept." || return $?; txn_begin "disable site $d" && backup_file "$p" && backup_file "$SITES_DIR/$d" || return 1; if [[ -L /etc/nginx/sites-enabled/allset-$d.conf ]]; then run rm -f "/etc/nginx/sites-enabled/allset-$d.conf"; txn_undo ln -sfn "$p" "/etc/nginx/sites-enabled/allset-$d.conf"; fi; if [[ -L /etc/apache2/sites-enabled/allset-$d.conf ]]; then run rm -f "/etc/apache2/sites-enabled/allset-$d.conf"; txn_undo ln -sfn "$p" "/etc/apache2/sites-enabled/allset-$d.conf"; fi; run rm -f -- "$p" "$SITES_DIR/$d" && web_apply "${SITE[server]}" && txn_commit; }
# EN: ACME HTTP-01 through webroot, then the site is re-rendered with TLS.
# ID: ACME HTTP-01 lewat webroot, lalu situs dirender ulang dengan TLS.
act_web_tls() {
  local d e c a st; ask d domain "Site" "" v_domain && site_load "$d" || return $?; [[ ${SITE[server]} == caddy ]] && { info "Caddy obtains and renews certificates automatically once $d resolves here."; return 0; }
  choose c method "Certificate" letsencrypt letsencrypt-staging existing self-signed || return $?
  local -a doms=(-d "$d"); for a in ${SITE[aliases]:-}; do doms+=(-d "$a"); done
  case $c in
    letsencrypt*) ask e email "Contact email for the CA" "" v_email || return $?; [[ $FAMILY == rhel ]] && ! has certbot && { ensure_epel || true; }; has certbot || { confirm_action "Install certbot?" || return $?; pkg_install certbot || return 1; }
      plan "Request a certificate for ${doms[*]}" "CA|Let's Encrypt$([[ $c == *staging ]] && echo ' STAGING (not trusted, for testing)')" "Challenge|HTTP-01 on port 80" "Sent|domain names and email go to the CA; names become public in CT logs" "Terms|you accept the Let's Encrypt subscriber agreement"; confirm_action "Request it?" || return $?
      local -a x=(certonly --webroot -w "${SITE[root]}" "${doms[@]}" --email "$e" --agree-tos --non-interactive --keep-until-expiring --cert-name "$d"); [[ $c == *staging ]] && x+=(--test-cert); run certbot "${x[@]}" || { err "The CA could not validate the domain. Check DNS, port 80 and the provider firewall."; return 1; }; SITE[cert]=/etc/letsencrypt/live/$d/fullchain.pem SITE[key]=/etc/letsencrypt/live/$d/privkey.pem ;;
    existing) local cf kf; ask cf cert "Full chain file" "" v_path && ask kf key "Private key file" "" v_path || return $?; [[ -r $cf && -r $kf ]] || { err "File not readable."; return 1; }; cert_key_match "$cf" "$kf" || { err "Certificate and key do not match."; return 1; }; SITE[cert]=$cf SITE[key]=$kf ;;
    self-signed) SITE[cert]=/etc/allset-vps/tls/$d.crt SITE[key]=/etc/allset-vps/tls/$d.key; [[ -f ${SITE[cert]} ]] || make_selfsigned "$d" || return $? ;;
  esac
  SITE[tls]=yes; txn_begin "enable HTTPS for $d" && site_write && web_apply "${SITE[server]}" || return 1; txn_commit; ((DRY_RUN)) && return 0
  [[ $c == letsencrypt* ]] && act_tls_autorenew; tls_inspect 127.0.0.1 443 "$d" && ok "HTTPS answers: expires $TLS_END, hostname match $TLS_HOSTOK"
}
make_selfsigned() { local d=$1; need_tool openssl || return $?; ((DRY_RUN)) && { note "[dry-run] would create a self-signed certificate for $d"; return 0; }; ( umask 077; mkdir -p /etc/allset-vps/tls; openssl req -x509 -newkey rsa:3072 -nodes -days 397 -subj "/CN=$d" -addext "subjectAltName=DNS:$d" -keyout "/etc/allset-vps/tls/$d.key" -out "/etc/allset-vps/tls/$d.crt" 2>/dev/null ) || { err "openssl failed."; return 1; }; chmod 0644 "/etc/allset-vps/tls/$d.crt"; ok "Created /etc/allset-vps/tls/$d.crt (397 days, self-signed)"; }
act_web_harden() {
  local id; id=$(web_running_id) || { err "No web server."; return 1; }; plan "Global $id hardening" "Change|hide version and signature" "Risk|minimal"; confirm_action "Apply?" || return $?; txn_begin "$id global hardening" || return 1
  case $id in nginx) if grep -qE '^\s*server_tokens' /etc/nginx/nginx.conf; then awk '$1=="server_tokens"{sub(/server_tokens.*/,"server_tokens off;")}{print}' /etc/nginx/nginx.conf | put_file /etc/nginx/nginx.conf; else awk '{print} !d && /^[ \t]*http[ \t]*\{/{print "    server_tokens off;"; d=1}' /etc/nginx/nginx.conf | put_file /etc/nginx/nginx.conf; fi ;;
    apache) local f=/etc/httpd/conf.d/zz-allset-hardening.conf; [[ -d /etc/apache2/conf-enabled ]] && f=/etc/apache2/conf-enabled/zz-allset-hardening.conf; [[ $FAMILY == alpine || $FAMILY == suse ]] && f=/etc/apache2/conf.d/zz-allset-hardening.conf; printf 'ServerTokens Prod\nServerSignature Off\nTraceEnable Off\n' | put_file $f 0644 ;; caddy) txn_abort; info "Caddy does not disclose its version."; return 0 ;; esac || return 1
  web_apply "$id" && txn_commit
}
act_web_perms() { local f r o; title "Web root permissions"; for f in "$SITES_DIR"/*; do site_load "${f##*/}" || continue; r=${SITE[root]}; [[ -d $r ]] || continue; o=$(cap find "$r" -xdev -perm -0002 ! -type l | limit_lines 10); if [[ -n $o ]]; then warn "World-writable below $r:"; say "$o"; else ok "$r: no world-writable paths."; fi; o=$(cap find "$r" -xdev \( -name '.env' -o -name '*.sql' -o -name '.git' \) | limit_lines 10); [[ -n $o ]] && { warn "Sensitive names below $r:"; say "$o"; }; done; return 0; }
act_web_logs() { local d; ask d domain "Site" "" v_domain && site_load "$d" || return $?; local l; l=$(web_logdir "${SITE[server]}"); title "Errors"; cap tail -n 25 "$l/$d.error.log" | redact; title "Status codes (last 2000 requests)"; cap tail -n 2000 "$l/$d.access.log" | awk '{c[$9]++} END{for(i in c) print "  " i, c[i]}' | sort; }
act_web_install() { catalog_menu_install web; }
act_web_status() { title "Web servers"; catalog_status web; }
act_web_ctl() { catalog_ctl web; }
act_web_remove() { catalog_remove web; }
act_proxy_site() { site_create reverse-proxy; }
act_proxy_check() { local f b; title "Upstream health"; for f in "$SITES_DIR"/*; do site_load "${f##*/}" || continue; [[ ${SITE[kind]} == proxy ]] || continue; for b in ${SITE[backends]}; do tcp_probe "${b%:*}" "${b##*:}" 3 || true; printf '  %-30s %-22s %-10s %s\n' "${SITE[domain]}" "$b" "$TCP_RESULT" "$([[ $TCP_RESULT == open ]] && has curl && echo "HTTP $(curl -s -o /dev/null -w '%{http_code} in %{time_total}s' --max-time 5 "http://$b/" || true)" || tcp_explain "$TCP_RESULT")"; done; done; if has haproxy && [[ -S /run/haproxy/admin.sock ]] && has socat; then title HAProxy; echo "show stat" | cap socat stdio /run/haproxy/admin.sock | awk -F, 'NR>1{printf "  %-20s %-20s %s\n",$1,$2,$18}'; fi; return 0; }
act_proxy_haproxy() {
  local n p bk alg b i=0 f=/etc/haproxy/haproxy.cfg sni m; has haproxy || { err "Install HAProxy first (menu 03)."; return 1; }
  ask n name "Service name" app v_ident && ask p port "Listen port" 80 v_port && ask bk backends "Backends host:port" "127.0.0.1:3000 127.0.0.1:3001" v_backends && choose alg balance "Algorithm" roundrobin leastconn source && choose m mode "Mode" http tcp || return $?
  sni=$(port_scope "$p"); [[ $sni == none* ]] || grep -qs "bind .*:$p\b" $f || { err "Port $p is already in use ($sni)."; return 1; }
  plan "HAProxy $n on :$p" "Backends|$bk" "Health check|$([[ $m == http ]] && echo 'HTTP GET /' || echo TCP) every 5s" "TLS|terminate with: bind :443 ssl crt FILE.pem (not generated here)"; confirm_action "Add to $f?" || return $?; txn_begin "haproxy $n" || return 1
  { cap awk -v n="$n" '$0=="# allset:" n " begin"{s=1} !s{print} $0=="# allset:" n " end"{s=0}' $f; echo "# allset:$n begin"; printf 'frontend fe_%s\n  mode %s\n  bind :%s\n' "$n" "$m" "$p"; [[ $m == http ]] && printf '  option forwardfor\n  http-request set-header X-Forwarded-Proto http\n  stick-table type ipv6 size 100k expire 60s store http_req_rate(10s)\n  http-request track-sc0 src\n  http-request deny deny_status 429 if { sc_http_req_rate(0) gt 300 }\n'; printf '  timeout client 60s\n  default_backend be_%s\nbackend be_%s\n  mode %s\n  balance %s\n  timeout connect 5s\n  timeout server 60s\n' "$n" "$n" "$m" "$alg"; [[ $m == http ]] && echo "  option httpchk GET /"; for b in $bk; do i=$((i + 1)); echo "  server s$i $b check inter 5s fall 3 rise 2"; done; echo "# allset:$n end"; } | put_file $f || return 1
  web_apply haproxy && txn_commit
}

###############################################################################
# SECTION 26. DATABASES (MENU 04)
# EN: Local-only by default. Passwords are generated, passed over stdin and
#     stored root-only; they never appear in process arguments.
# ID: Default hanya lokal. Password dibuat acak, dikirim lewat stdin, dan
#     disimpan khusus root; tidak pernah muncul di argumen process.
###############################################################################
act_db_install() { catalog_menu_install "db cache"; }
act_db_status() {
  title "Databases"; catalog_status "db cache"; if proc_running 'mysqld|mariadbd'; then title "MySQL/MariaDB"; kv Version "$(mysql_q 'SELECT VERSION()' || echo 'no root socket access')"; kv "Connections" "$(mysql_q "SHOW STATUS LIKE 'Threads_connected'" | awk '{print $2}') / $(mysql_q 'SELECT @@max_connections')"; kv "Slow queries" "$(mysql_q "SHOW GLOBAL STATUS LIKE 'Slow_queries'" | awk '{print $2}')"; title Databases; mysql_q "SELECT table_schema, ROUND(SUM(data_length+index_length)/1048576,1) FROM information_schema.tables GROUP BY 1" | awk '{printf "  %-32s %s MiB\n",$1,$2}' || true; fi
  if proc_running 'postgres|postmaster'; then title PostgreSQL; kv Version "$(pg_q 'SHOW server_version' || echo 'no peer access')"; kv Connections "$(pg_q 'SELECT count(*) FROM pg_stat_activity') / $(pg_q 'SHOW max_connections')"; pg_q "SELECT datname||' '||pg_size_pretty(pg_database_size(datname)) FROM pg_database WHERE NOT datistemplate" | sed 's/^/  /' || true; fi
  local c; if proc_running 'redis-server|valkey-server' && c=$(redis_cli); then title Redis; cap "$c" info | tr -d '\r' | awk -F: '/^(redis_version|valkey_version|used_memory_human|connected_clients|maxmemory_human|evicted_keys|rdb_last_bgsave_status)/{printf "  %-24s %s\n",$1,$2}'; fi; return 0
}
db_engines_running() { proc_running 'mysqld|mariadbd' && echo mysql; proc_running 'postgres|postmaster' && echo postgresql; return 0; }
act_db_create() {
  local e db u pw; mapfile -t _e < <(db_engines_running); ((${#_e[@]})) || { ((DRY_RUN)) && _e=(mysql postgresql) || { err "No running MySQL/MariaDB or PostgreSQL."; return 1; }; }
  choose e engine "Engine" "${_e[@]}" && ask db database "Database name" "" v_ident && ask u user "Database user" "$db" v_ident || return $?
  plan "Create $e database $db" "User|$u, limited to $db, local connections only" "Password|generated, stored root-only"; confirm_action "Create?" || return $?; pw=$(gen_secret 28)
  ((DRY_RUN)) && { note "[dry-run] would create database $db and user $u"; return 0; }; db_create "$e" "$db" "$u" "$pw" || { err "Creation failed (name already used, or no admin access)."; return 1; }
  printf 'engine=%s\nhost=%s\ndatabase=%s\nuser=%s\npassword=%s\n' "$e" "$([[ $e == mysql ]] && echo localhost || echo 127.0.0.1)" "$db" "$u" "$pw" | save_secret "$e-$db.txt"
}
db_create() {
  local e=$1 db=$2 u=$3 pw=$4; log CMD "create $e database $db user $u"
  if [[ $e == mysql ]]; then [[ -z $(mysql_q "SELECT 1 FROM information_schema.schemata WHERE schema_name='$db'") && -z $(mysql_q "SELECT 1 FROM mysql.user WHERE user='$u' AND host='localhost'") ]] || { err "Database or user exists already."; return 1; }
    printf "CREATE DATABASE \`%s\` CHARACTER SET utf8mb4;\nCREATE USER '%s'@'localhost' IDENTIFIED BY '%s';\nGRANT ALL PRIVILEGES ON \`%s\`.* TO '%s'@'localhost';\n" "$db" "$u" "$pw" "$db" "$u" | "$(mysql_cli)"
  else [[ -z $(pg_q "SELECT 1 FROM pg_database WHERE datname='$db'")$(pg_q "SELECT 1 FROM pg_roles WHERE rolname='$u'") ]] || { err "Database or role exists already."; return 1; }
    printf "CREATE ROLE \"%s\" LOGIN PASSWORD '%s';\nCREATE DATABASE \"%s\" OWNER \"%s\";\nREVOKE CONNECT ON DATABASE \"%s\" FROM PUBLIC;\n" "$u" "$pw" "$db" "$u" "$db" | (cd / && runuser -u postgres -- psql -X -q -v ON_ERROR_STOP=1); fi
}
mysql_conf_dir() { local d; for d in /etc/mysql/mariadb.conf.d /etc/mysql/mysql.conf.d /etc/my.cnf.d /etc/mysql/conf.d; do [[ -d $d ]] && { echo "$d/zz-allset.cnf"; return 0; }; done; return 1; }
db_restart_verify() { local s=$1; ((DRY_RUN)) && { note "[dry-run] would restart $s"; return 0; }; txn_undo sh -c 'systemctl restart "$1" 2>/dev/null || rc-service "$1" restart 2>/dev/null || true' _ "$s"; svc restart "$s" || { svc_logs "$s" 15; return 1; }; sleep 2; svc_active "$s" || { svc_logs "$s" 15; return 1; }; LISTEN_AT=-1; }
act_db_bind() {
  local e a p c mc f s; choose e engine "Engine" mysql postgresql redis || return $?
  ask a address "Bind address (127.0.0.1 = local only)" 127.0.0.1 v_ip && ask p port "Port" "$(case $e in mysql) echo 3306 ;; postgresql) echo 5432 ;; redis) echo 6379 ;; esac)" v_port && ask mc max_connections "Maximum connections" 100 v_int || return $?
  if ! is_loopback "$a"; then
    fw_detect; plan "REMOTE database access" "Bind|$a:$p" "Firewall|$FW_ACTIVE" "Required|TLS, strong passwords, and a source-restricted firewall rule"; [[ $FW_ACTIVE == none ]] && { err "Refusing: no host firewall is active. Enable it first (menu 09)."; return "$E_DENIED"; }
    [[ $e == redis ]] && ! grep -qE '^\s*(requirepass|aclfile)\s' "$(redis_conf || echo /dev/null)" && { err "Refusing: Redis has no password. Use 'Set Redis password' first."; return "$E_DENIED"; }; confirm_danger "EXPOSE $e" "The database will accept connections from the network." || return $?
  else confirm_action "Set $e to $a:$p with max $mc connections (restarts the database)?" || return $?; fi
  txn_begin "$e bind $a:$p" || return 1
  case $e in
    mysql) f=$(mysql_conf_dir) || { err "Configuration directory not found."; return 1; }; printf '[mysqld]\nbind-address=%s\nport=%s\nmax_connections=%s\nlocal_infile=0\n' "$a" "$p" "$mc" | put_file "$f" 0644 || return 1; s=$(svc_find mariadb mysql mysqld) ;;
    postgresql) f=$(pg_q 'SHOW config_file') || { err "Cannot query PostgreSQL."; return 1; }; set_block "$f" bottom <<<"listen_addresses = '$a$(is_loopback "$a" || echo ', 127.0.0.1')'"$'\n'"port = $p"$'\n'"max_connections = $mc"$'\n'"password_encryption = 'scram-sha-256'" || return 1; s=$(svc_find "postgresql@$(basename "$(dirname "$(dirname "$f")")")-main" postgresql) ;;
    redis) f=$(redis_conf) || { err "redis.conf not found."; return 1; }; set_kv "$f" bind "$a$(is_loopback "$a" && [[ -e /proc/net/if_inet6 ]] && echo ' -::1')" " " && set_kv "$f" port "$p" " " && set_kv "$f" maxclients "$mc" " " && set_kv "$f" protected-mode yes " " || return 1; s=$(svc_find redis-server valkey-server redis valkey) ;;
  esac
  [[ -n $s ]] || { err "Service not found."; return 1; }; db_restart_verify "$s" || return 1; ((DRY_RUN)) || kv "Now listening" "$(port_scope "$p")"; txn_commit
  is_loopback "$a" || note "Now allow only trusted sources: menu 09, Allow port, port $p, source CIDR."
}
act_db_secure() {
  local n; proc_running 'mysqld|mariadbd' || { err "MySQL/MariaDB is not running."; return 1; }; [[ -n $(mysql_q 'SELECT 1') ]] || { err "No root access through the local socket."; return 1; }; title "Findings"; n=$(mysql_q "SELECT CONCAT(\"'\",user,\"'@'\",host,\"'\") FROM mysql.user WHERE user='' OR (user='root' AND host NOT IN ('localhost','127.0.0.1','::1'))"); kv "Accounts to drop" "${n:-none}"; kv "Test database" "$(mysql_q "SHOW DATABASES LIKE 'test'" || true)"
  [[ -z $n ]] && { ok "No anonymous or remote root accounts."; return 0; }; confirm_danger "DROP ACCOUNTS" "The accounts above will be dropped. Databases are not touched." || return $?; ((DRY_RUN)) && return 0; while IFS= read -r n; do echo "DROP USER $n;"; done <<<"$n" | "$(mysql_cli)" && ok "Done."
}
act_db_redispw() { local f s pw; f=$(redis_conf) || { err "redis.conf not found."; return 1; }; confirm_action "Set a generated password for Redis? Clients must be updated." || return $?; pw=$(gen_secret 40); txn_begin "redis password" || return 1; { grep -vE '^\s*requirepass\s' "$f"; echo "requirepass $pw"; } | put_file "$f" || return 1; s=$(svc_find redis-server valkey-server redis valkey) || return 1; db_restart_verify "$s" && txn_commit && printf 'password=%s\n' "$pw" | save_secret redis.txt; }
# db_dump ENGINE DB -> verified, checksummed dump
db_dump() {
  local e=$1 db=$2 f rc=0; while :; do printf -v f '%s/db/%s-%s-%(%Y%m%d-%H%M%S)T.sql.gz' "${CFG[backup_dir]}" "$e" "$db" -1; [[ -e $f ]] || break; sleep 1; done; ((DRY_RUN)) && { note "[dry-run] would dump $e/$db to $f"; return 0; }; ( umask 077; mkdir -p -- "${CFG[backup_dir]}/db" ) || return 1; [[ -e $f ]] && { err "Backup exists: $f"; return 1; }
  if [[ $e == mysql ]]; then local d=mysqldump; has mariadb-dump && d=mariadb-dump; ( umask 077; "$d" --single-transaction --quick --routines --triggers --events --databases "$db" | gzip >"$f.part" ) || rc=$?
  elif [[ $e == postgresql ]]; then ( umask 077; cd /; runuser -u postgres -- pg_dump --create --clean --if-exists "$db" | gzip >"$f.part" ) || rc=$?
  else return 1; fi
  if ((rc)) || ! gzip -t "$f.part" 2>/dev/null || ! gzip -dc "$f.part" | tail -n 5 | grep -qiE 'dump complete'; then rm -f -- "$f.part"; err "Dump failed or is incomplete: $e/$db"; return 1; fi
  mv -- "$f.part" "$f"; (cd "$(dirname "$f")" && umask 077 && sha256sum "$(basename "$f")" >"$f.sha256"); LAST_BACKUP=$f; ok "Verified dump: $f ($(du -h "$f" | awk '{print $1}'))"; note "Checked: gzip integrity, end-of-dump marker, checksum. A test restore is the only full proof."
}
LAST_BACKUP=""
db_names() { if [[ $1 == mysql ]]; then mysql_q 'SHOW DATABASES' | grep -vE '^(information_schema|performance_schema|mysql|sys)$' || true; else pg_q "SELECT datname FROM pg_database WHERE NOT datistemplate AND datname<>'postgres'"; fi; }
act_db_backup() { local e d bad=0 n=0; mapfile -t _e < <(db_engines_running); ((${#_e[@]})) || { info "No running MySQL/MariaDB or PostgreSQL."; return 0; }; local w; ask w database "Database name or all" all v_name || return $?; confirm_action "Create backup in ${CFG[backup_dir]}/db?" || return $?; for e in "${_e[@]}"; do for d in $(db_names "$e"); do [[ $w == all || $w == "$d" ]] || continue; n=$((n + 1)); db_dump "$e" "$d" || bad=1; done; done; ((n)) || { warn "No matching database."; return 1; }; backup_prune db; return $bad; }
act_db_restore() {
  local f e db; title "Available dumps"; cap ls -lh "${CFG[backup_dir]}/db" | awk 'NR>1 && !/sha256/{print "  " $5, $NF}'; ask f file "Dump file (full path)" "" v_path || return $?; [[ -r $f ]] || { err "Not readable."; return 1; }; e=$(basename "$f"); e=${e%%-*}; [[ $e =~ ^(mysql|postgresql)$ ]] || { err "File name does not follow the AllSet pattern ENGINE-DB-DATE.sql.gz."; return 1; }; db=$(basename "$f"); db=${db#*-}; db=${db%-????????-??????.sql.gz}
  gzip -t "$f" || { err "Corrupt archive."; return 1; }; if [[ -f $f.sha256 ]]; then (cd "$(dirname "$f")" && sha256sum -c --quiet "$f.sha256") || { err "Checksum mismatch."; return 1; }; fi; confirm_danger "RESTORE $db" "Current contents of $e database $db will be REPLACED. A safety dump is taken first." || return $?
  ((DRY_RUN)) && return 0; if db_names "$e" | grep -qx "$db"; then db_dump "$e" "$db" || { err "Safety dump failed; restore cancelled."; return 1; }; fi; log CMD "restore $f"; if [[ $e == mysql ]]; then gzip -dc "$f" | "$(mysql_cli)"; else gzip -dc "$f" | (cd / && runuser -u postgres -- psql -X -q -v ON_ERROR_STOP=0 postgres >/dev/null); fi && ok "Restored $db."
}
act_db_sqlite() { local f o; has sqlite3 || need_tool sqlite3 sqlite || return $?; ((DRY_RUN)) && return 0; ask f file "SQLite file" "" v_path || return $?; [[ -f $f ]] || { err "Not found."; return 1; }; kv Integrity "$(sqlite3 "file:$f?mode=ro" 'PRAGMA integrity_check' 2>&1 | first_line)"; printf -v o '%s/db/sqlite-%s-%(%Y%m%d-%H%M%S)T.db' "${CFG[backup_dir]}" "$(basename "$f")" -1; confirm_action "Create an online backup at $o?" || return $?; ( umask 077; mkdir -p "${o%/*}" ); run sqlite3 "$f" ".backup '$o'" && [[ $(sqlite3 "$o" 'PRAGMA integrity_check') == ok ]] && ok "Verified: $o"; }
act_db_ctl() { catalog_ctl "db cache"; }
act_db_remove() { catalog_remove "db cache"; }

###############################################################################
# SECTION 27. RUNTIMES (MENU 05)
# EN: Existing runtimes are never replaced; versions are shown first.
# ID: Runtime yang ada tidak diganti; versi ditampilkan lebih dulu.
###############################################################################
act_rt_versions() { local c; for c in "php -v" "node --version" "npm --version" "pnpm --version" "yarn --version" "pm2 --version" "composer --version" "python3 --version" "pip3 --version" "uv --version" "poetry --version" "go version" "rustc --version" "java -version" "ruby --version" "dotnet --version" "perl -v" "lua -v" "gcc --version" "cmake --version" "git --version" "gh --version"; do has "${c%% *}" && kv "${c%% *}" "$(with_timeout 8 $c 2>&1 </dev/null | awk 'NF{print; exit}' | cut -c1-70 || true)"; done; return 0; }
act_rt_install() { catalog_menu_install "runtime dev"; }
act_rt_status() { title "Runtimes"; act_rt_versions; title Catalog; catalog_status "runtime dev"; }
php_ini_dir() { local d; for d in /etc/php/*/fpm/conf.d /etc/php.d /etc/php8/fpm/conf.d /etc/php8/conf.d /etc/php8[0-9]/conf.d /etc/php/conf.d; do [[ -d $d ]] && echo "$d"; done; }
fpm_bin() { local b; for b in php-fpm php-fpm8.5 php-fpm8.4 php-fpm8.3 php-fpm8.2 php-fpm8.1 php-fpm8.0 php-fpm7.4 php-fpm85 php-fpm84 php-fpm83; do has $b && { echo $b; return 0; }; done; return 1; }
fpm_svc() { svc_find php-fpm php8.5-fpm php8.4-fpm php8.3-fpm php8.2-fpm php8.1-fpm php8.0-fpm php7.4-fpm php-fpm85 php-fpm84 php-fpm83; }
act_php_tune() {
  local m t u d s b; [[ -n $(php_ini_dir) ]] || { err "PHP is not installed."; return 1; }; ask m memory_limit "memory_limit" 256M v_size && ask t max_execution_time "max_execution_time (s)" 60 v_int && ask u upload "Upload size" 32M v_size || return $?
  plan "PHP production settings" "Files|$(php_ini_dir | tr '\n' ' ')" "Errors|logged, not displayed" "Other|expose_php off, OPcache on, strict sessions"; confirm_action "Apply and reload PHP-FPM?" || return $?; txn_begin "php.ini production settings" || return 1
  for d in $(php_ini_dir); do printf '; Managed by AllSet - VPS\nmemory_limit=%s\nmax_execution_time=%s\nupload_max_filesize=%s\npost_max_size=%s\nexpose_php=Off\ndisplay_errors=Off\nlog_errors=On\nallow_url_include=Off\nsession.use_strict_mode=1\nsession.cookie_httponly=1\nopcache.enable=1\n' "$m" "$t" "$u" "$u" | put_file "$d/99-allset.ini" 0644 || return 1; done
  ((DRY_RUN)) && { txn_commit; return 0; }; b=$(fpm_bin) && { run_quiet "$b" -t || return 1; }; if s=$(fpm_svc); then txn_undo sh -c 'systemctl reload "$1" 2>/dev/null || true' _ "$s"; svc_reload_or_restart "$s" || return 1; fi; txn_commit
}
act_php_check() { local b d; title PHP; has php && { php -v | first_line; kv "Loaded ini" "$(php --ini | awk -F': *' '/Loaded Conf/{print $2}')"; for d in memory_limit max_execution_time upload_max_filesize post_max_size display_errors expose_php allow_url_include disable_functions opcache.enable; do kv "$d" "$(php -r "echo ini_get('$d');" 2>/dev/null)"; done; note "CLI values shown; FPM may differ."; kv Extensions "$(php -m | grep -v '^\[' | paste -sd' ' - | cut -c1-300)"; }; if b=$(fpm_bin); then title "PHP-FPM"; if ((IS_ROOT)); then "$b" -t 2>&1 || true; fi; grep -rhsE '^\s*(\[|user|listen|pm|pm\.max_children)' /etc/php/*/fpm/pool.d /etc/php-fpm.d /etc/php8*/fpm/php-fpm.d /etc/php8*/php-fpm.d | sed 's/^/  /'; fi; return 0; }
act_php_pool() {
  local n u c mb d s b avg; b=$(fpm_bin) || { err "PHP-FPM is not installed."; return 1; }; for d in /etc/php/*/fpm/pool.d /etc/php-fpm.d /etc/php8*/php-fpm.d /etc/php8*/fpm/php-fpm.d; do [[ -d $d ]] && break; d=""; done; [[ -n $d ]] || return 1
  ask n pool "Pool name" "" v_user && ask u user "Run as user" "$n" v_user || return $?; id -u "$u" >/dev/null 2>&1 || { err "Create the user first (menu 20)."; return 1; }; [[ $u == root ]] && { err "Refusing to run PHP as root."; return "$E_DENIED"; }; mb=$(($(mem_kb MemAvailable) / 1024)); avg=$(cap ps -C "$b" -o rss= | awk '{s+=$1;n++} END{print n?int(s/n/1024):0}'); ((avg >= 20)) || avg=60; c=$((mb / 2 / avg)); ((c < 2)) && c=2; ((c > 100)) && c=100
  ask c max_children "pm.max_children (calculated: half of available RAM / ${avg} MiB)" "$c" v_int || return $?; local g=www-data; getent group www-data >/dev/null || g=$(getent group nginx >/dev/null && echo nginx || echo "$(getent group apache >/dev/null && echo apache || echo root)")
  confirm_action "Create pool $n in $d?" || return $?; txn_begin "php-fpm pool $n" || return 1; printf '[%s]\nuser = %s\ngroup = %s\nlisten = /run/php-fpm-%s.sock\nlisten.owner = %s\nlisten.group = %s\nlisten.mode = 0660\npm = ondemand\npm.max_children = %s\npm.process_idle_timeout = 30s\npm.max_requests = 500\nphp_admin_flag[log_errors] = on\n' "$n" "$u" "$(id -gn "$u")" "$n" "$u" "$g" "$c" | put_file "$d/$n.conf" 0644 || return 1; ((DRY_RUN)) || run_quiet "$b" -t || return 1; s=$(fpm_svc) && { svc_reload_or_restart "$s" || return 1; }; txn_commit; note "Socket: /run/php-fpm-$n.sock"
}
act_node_tools() { local t; has npm || { err "Install Node.js first."; return 1; }; choose t tool "Tool" pnpm yarn pm2 corepack || return $?; has "$t" && { ok "$t is already installed."; return 0; }; confirm_action "Install $t globally from the npm registry (install scripts disabled)?" || return $?; run npm install -g --ignore-scripts "$t" && { ((DRY_RUN)) || { has "$t" && ok "$t $($t --version 2>/dev/null | tail -n1)"; }; }; }
act_py_tools() { local t; choose t tool "Tool" uv poetry gunicorn uvicorn || return $?; has pipx || { pkg_install pipx || { err "pipx is not packaged here; use a virtual environment instead."; return 1; }; }; confirm_action "Install $t from PyPI in an isolated pipx environment under /opt/pipx?" || return $?; run env PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install "$t"; }
act_py_venv() { local d u; ask d path "Virtual environment directory" "" v_dirsafe && ask u user "Owner" root v_user || return $?; [[ -e $d ]] && { err "$d already exists; not overwriting."; return 1; }; id -u "$u" >/dev/null 2>&1 || { err "No such user."; return 1; }; confirm_action "Create $d?" || return $?; if [[ $FAMILY == debian ]] && ! pkg_installed python3-venv; then pkg_install python3-venv || return 1; fi; run install -d -o "$u" -g "$(id -gn "$u")" "$d" && if [[ $u == root ]]; then run python3 -m venv "$d"; else run runuser -u "$u" -- python3 -m venv "$d"; fi && ok "Created $d"; }
act_app_service() {
  local n u d c p; [[ $INIT == systemd ]] || { err "Requires systemd."; return 1; }; v_cmd() { [[ $1 == /* && $1 =~ ^[A-Za-z0-9/._:=@,\ -]+$ ]]; }
  ask n name "Service name" "" v_user && ask u user "Run as user (not root)" "" v_user && ask d workdir "Working directory" "/srv/$n" v_dirsafe && ask c command "Command (absolute path)" "" v_cmd || return $?; [[ $u != root ]] && id -u "$u" >/dev/null 2>&1 || { err "An existing non-root user is required."; return 1; }; [[ -d $d ]] || { err "$d does not exist."; return 1; }; [[ -x ${c%% *} ]] || { err "${c%% *} is not executable."; return 1; }; svc_exists "$n" && [[ ! -f /etc/systemd/system/$n.service ]] && { err "A packaged service named $n exists."; return 1; }
  confirm_action "Create a sandboxed systemd service $n?" || return $?; txn_begin "app service $n" || return 1; printf '[Unit]\nDescription=%s (created by AllSet - VPS)\nAfter=network-online.target\nWants=network-online.target\n[Service]\nUser=%s\nWorkingDirectory=%s\nEnvironmentFile=-/etc/allset-vps/env/%s\nExecStart=%s\nRestart=on-failure\nRestartSec=3\nNoNewPrivileges=true\nPrivateTmp=true\nProtectSystem=full\nProtectKernelTunables=true\nProtectControlGroups=true\nRestrictSUIDSGID=true\n[Install]\nWantedBy=multi-user.target\n' "$n" "$u" "$d" "$n" "$c" | put_file "/etc/systemd/system/$n.service" 0644 || return 1; txn_undo sh -c "systemctl disable --now $n 2>/dev/null; systemctl daemon-reload; true"; run systemctl daemon-reload; svc_enable_start "$n" && txn_commit
}

###############################################################################
# SECTION 28. CONTAINERS, VIRTUALIZATION, KUBERNETES (MENU 06)
# EN: Works with Docker or Podman. The runtime API is never exposed over TCP.
# ID: Bekerja dengan Docker atau Podman. API runtime tidak dibuka lewat TCP.
###############################################################################
act_ctr_install() { catalog_menu_install "container orchestration"; }
act_ctr_status() { title "Container and virtualization software"; catalog_status "container orchestration"; local c; if c=$(ctr_cli); then title "$c containers"; cap "$c" ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'; title Images; cap "$c" images | limit_lines 30; title Networks; cap "$c" network ls; title Volumes; cap "$c" volume ls | limit_lines 30; title Storage; cap "$c" system df; fi; return 0; }
ask_container() { CC=$(ctr_cli) || { err "No usable Docker or Podman."; return 1; }; local -a n; mapfile -t n < <(cap "$CC" ps -a --format '{{.Names}}'); ((${#n[@]})) || { info "No containers."; return 1; }; choose CN container "Container" "${n[@]}"; }
act_ctr_logs() { ask_container || return $?; "$CC" logs --tail 80 "$CN" 2>&1 | redact; }
act_ctr_health() { ask_container || return $?; title "$CN"; "$CC" inspect -f 'Status: {{.State.Status}}  Restarts: {{.RestartCount}}  Exit: {{.State.ExitCode}}  OOM: {{.State.OOMKilled}}
Policy: {{.HostConfig.RestartPolicy.Name}}  Memory: {{.HostConfig.Memory}}  CPUs: {{.HostConfig.NanoCpus}}' "$CN"; cap "$CC" stats --no-stream "$CN"; }
act_ctr_ctl() { local a; ask_container && choose a action "Action" start stop restart || return $?; confirm_action "$a $CN?" || return $?; run "$CC" "$a" "$CN"; }
act_ctr_limits() { local m c r; ask_container && ask m memory "Memory limit" 512M v_size && ask c cpus "CPUs" 1 v_int && choose r restart "Restart policy" unless-stopped on-failure always no || return $?; confirm_action "Update $CN: memory=$m cpus=$c restart=$r?" || return $?; run "$CC" update --memory "$m" --memory-swap "$m" --cpus "$c" --restart "$r" "$CN"; }
act_ctr_logrotate() {
  local f=/etc/docker/daemon.json t; has dockerd || { err "Docker only. Podman uses journald or its own log size option."; return 1; }; has jq || need_tool jq || return $?; ((DRY_RUN)) && ! has jq && return 0
  plan "Docker log rotation" "File|$f (merged with existing keys)" "Settings|json-file, 10m x 3, live-restore" "Applies|to newly created containers" "Risk|daemon restart; running containers stay up only when live-restore was already active"; confirm_action "Apply and restart Docker?" || return $?; txn_begin "docker log rotation" || return 1; tmp_file; t=$TMP_OUT; { if [[ -s $f ]]; then cat $f; else echo '{}'; fi; } | jq '. + {"log-driver":"json-file","log-opts":((."log-opts" // {}) + {"max-size":"10m","max-file":"3"}),"live-restore":true}' >"$t" || { err "daemon.json is not valid JSON."; return 1; }; put_file $f 0644 <"$t" && db_restart_verify docker && txn_commit
}
act_ctr_clean() { local c w; c=$(ctr_cli) || { err "No runtime."; return 1; }; cap "$c" system df; choose w what "Remove" dangling-images unused-images stopped-containers || return $?; case $w in dangling-images) confirm_action "Remove dangling images?" || return $?; run "$c" image prune -f ;; unused-images) confirm_danger "PRUNE IMAGES" "All images without a container are removed." || return $?; run "$c" image prune -a -f ;; stopped-containers) confirm_danger "PRUNE CONTAINERS" "All stopped containers and their writable layers are removed. Volumes are kept." || return $?; run "$c" container prune -f ;; esac; }
act_ctr_net() { ask_container || return $?; local pid ns; title "Network of $CN"; "$CC" inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}} ip={{$v.IPAddress}} gw={{$v.Gateway}}{{println}}{{end}}' "$CN"; cap "$CC" port "$CN"; pid=$("$CC" inspect -f '{{.State.Pid}}' "$CN"); { is_int "$pid" && ((pid > 0)); } || { warn "Container is not running."; return 1; }; title "DNS inside"; cap cat "/proc/$pid/root/etc/resolv.conf"; if ((IS_ROOT)) && has nsenter; then title "Tests from the container's network namespace"; for ns in ${CFG[tcp_endpoints]%% *}; do if nsenter -t "$pid" -n timeout 5 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "${ns%:*}" "${ns##*:}" 2>/dev/null; then ok "Outbound TCP $ns works."; else warn "Outbound TCP $ns fails: check ip_forward, NAT and FORWARD rules."; fi; done; title Sockets; cap nsenter -t "$pid" -n ss -lntu; fi; kv ip_forward "$(sysctl_get net.ipv4.ip_forward)"; }
act_ctr_audit() { audit_wrap "Container security" container_audit; }
act_virt_status() {
  title "Virtualization"; kv "CPU extensions" "$(grep -oE -m1 '\b(vmx|svm)\b' /proc/cpuinfo || echo 'none (nested virtualization disabled?)')"; kv /dev/kvm "$([[ -e /dev/kvm ]] && echo present || echo absent)"; kv "Memory" "$(mem_summary)"; if has virsh; then title libvirt; cap virsh list --all; cap virsh pool-list --all; cap virsh net-list --all; fi
  if ((IS_PROXMOX)); then title "Proxmox VE"; cap pveversion; cap qm list; cap pct list; cap pvesm status; cap pvecm status | limit_lines 12; note "Read-only: AllSet never changes Proxmox networking or storage."; fi; if has incus; then title Incus; cap incus list; elif has lxc-ls; then title LXC; cap lxc-ls -f; fi; return 0
}
act_k8s_check() {
  title "Kubernetes prerequisites and state"; local m p s; kv CPUs "$(cpu_count) (2+ for a control plane)"; kv RAM "$(mem_summary) (2 GiB+)"; kv Swap "$(swap_summary) (kubelet default expects none)"; for m in overlay br_netfilter; do kv "module $m" "$([[ -d /sys/module/$m ]] && echo loaded || { cap modinfo $m | grep -q ^filename && echo available || echo 'missing or built in'; })"; done; for s in net.ipv4.ip_forward net.bridge.bridge-nf-call-iptables; do kv $s "$(sysctl_get $s)"; done; kv "Runtime socket" "$(for s in /run/containerd/containerd.sock /run/crio/crio.sock; do [[ -S $s ]] && echo -n "$s "; done)"; kv "cgroup v2" "$([[ -f /sys/fs/cgroup/cgroup.controllers ]] && echo yes || echo no)"
  title Ports; for p in 6443 2379 2380 10250 10257 10259 8472; do kv "$p" "$(port_scope $p)"; done; local k=""; for s in kubectl "k3s kubectl" "microk8s kubectl"; do has "${s%% *}" && { k=$s; break; }; done; if [[ -n $k ]]; then title Cluster; cap with_timeout 15 $k get nodes -o wide; cap with_timeout 15 $k get pods -A --field-selector=status.phase!=Running,status.phase!=Succeeded; cap with_timeout 15 $k top nodes; else note "No kubectl, k3s or microk8s found."; fi; return 0
}
act_k8s_prep() { ((IS_PROXMOX)) || [[ $CONTAINER != no ]] && { err "Not on this kind of host."; return "$E_DENIED"; }; plan "Prepare node for Kubernetes" "Modules|overlay, br_netfilter at boot" "sysctl|ip_forward and bridge filtering on" "Not done|swap is not disabled, no cluster is initialized"; confirm_action "Apply?" || return $?; txn_begin "kubernetes node prerequisites" || return 1; printf 'overlay\nbr_netfilter\n' | put_file /etc/modules-load.d/allset-k8s.conf 0644 && run modprobe overlay && run modprobe br_netfilter || return 1; TXN_KEEP=$TXN_ID; txn_commit; sysctl_apply /etc/sysctl.d/70-allset-k8s.conf "kubernetes sysctl" net.ipv4.ip_forward=1 net.bridge.bridge-nf-call-iptables=1 net.bridge.bridge-nf-call-ip6tables=1; }
TXN_KEEP=""

###############################################################################
# SECTION 29. MAIL (MENU 07)
# EN: Postfix is configured as local-only, relay client, or receiving server.
#     smtpd_relay_restrictions always end in reject, so no open relay results.
# ID: Postfix dikonfigurasi sebagai lokal, klien relay, atau server penerima.
#     smtpd_relay_restrictions selalu berakhir reject, jadi bukan open relay.
###############################################################################
act_mail_install() { catalog_menu_install mail; }
act_mail_status() { title Mail; catalog_status mail; local p; title Ports; for p in 25 465 587 143 993; do kv "tcp/$p" "$(port_scope $p)"; done; if has postconf; then title Postfix; cap postconf -n | grep -E '^(myhostname|mydestination|mynetworks|relayhost|inet_interfaces|smtpd_relay_restrictions|smtpd_tls_security_level|smtp_tls_security_level)' | redact; if has postqueue; then title Queue; cap postqueue -p | tail -n 8; fi; fi; return 0; }
act_mail_postfix() {
  local m h r="" u pw cert="" key="" dom; has postconf || { err "Install Postfix first."; return 1; }; [[ -r /etc/postfix/main.cf ]] || { err "main.cf not found."; return 1; }
  choose m mode "Mode" local-only relay server && ask h hostname "Mail hostname (FQDN)" "$(f=$(fqdn); [[ $f == *.* ]] && echo "$f")" v_domain || return $?
  if [[ $m == relay ]]; then ask r relayhost "Relay host:port" "" v_hostport || return $?; ask u relay_user "Relay username (or none)" none v_any || return $?; if [[ $u != none ]]; then if ((NON_INTERACTIVE)); then pw=${ALLSET_RELAY_PASSWORD:-}; [[ -n $pw ]] || { err "Provide the password in the environment variable ALLSET_RELAY_PASSWORD."; return "$E_USAGE"; }; else printf 'Relay password (hidden): '; IFS= read -rs pw; printf '\n'; fi; [[ -n $pw && $pw != *$'\n'* && $u != *[[:space:]:]* ]] || { err "Invalid credentials format."; return 1; }; fi; fi
  if [[ $m == server ]]; then dom=${h#*.}; ask dom domain "Mail domain" "$dom" v_domain && ask cert cert "TLS certificate chain" "/etc/letsencrypt/live/$h/fullchain.pem" v_path && ask key key "TLS key" "/etc/letsencrypt/live/$h/privkey.pem" v_path || return $?; [[ -r $cert && -r $key ]] && cert_key_match "$cert" "$key" || { ((DRY_RUN)) || { err "A valid certificate and key are required for a public mail server (menu 17)."; return 1; }; }; fi
  plan "Postfix mode $m" "Hostname|$h" "Relay|${r:-none}" "Listens|$([[ $m == server ]] && echo 'all interfaces: 25 and 587 (submission, TLS + auth required)' || echo 'loopback only')" "Open relay|prevented: unauthenticated clients outside mynetworks are rejected" "Not promised|external delivery depends on DNS, IP reputation and port 25"; confirm_action "Apply?" || return $?
  txn_begin "postfix $m" && backup_file /etc/postfix/main.cf && backup_file /etc/postfix/master.cf || return 1
  local -a k=("myhostname=$h" "mynetworks=127.0.0.0/8 [::ffff:127.0.0.0]/104 [::1]/128" "smtpd_relay_restrictions=permit_mynetworks,permit_sasl_authenticated,reject_unauth_destination" "smtpd_banner=\$myhostname ESMTP" "disable_vrfy_command=yes" "smtpd_helo_required=yes" "smtp_tls_security_level=may" "smtp_tls_loglevel=1" "smtpd_tls_auth_only=yes" "relayhost=")
  case $m in local-only) k+=("inet_interfaces=loopback-only" "mydestination=\$myhostname, localhost.\$mydomain, localhost") ;; relay) k+=("inet_interfaces=loopback-only" "mydestination=\$myhostname, localhost" "relayhost=[${r%:*}]:${r##*:}" "smtp_tls_security_level=encrypt"); [[ ${r##*:} == 465 ]] && k+=("smtp_tls_wrappermode=yes"); [[ $u != none ]] && k+=("smtp_sasl_auth_enable=yes" "smtp_sasl_security_options=noanonymous" "smtp_sasl_password_maps=texthash:/etc/postfix/sasl_passwd") ;;
    server) k+=("inet_interfaces=all" "mydestination=\$myhostname, $dom, localhost" "smtpd_tls_cert_file=$cert" "smtpd_tls_key_file=$key" "smtpd_tls_security_level=may" "smtpd_tls_mandatory_protocols=>=TLSv1.2" "smtpd_sasl_auth_enable=no" "smtpd_client_message_rate_limit=100" "message_size_limit=26214400"); has dovecot && k+=("smtpd_sasl_type=dovecot" "smtpd_sasl_path=private/auth") ;; esac
  [[ $m == relay && $u != none ]] && { put_file /etc/postfix/sasl_passwd 0600 <<<"[${r%:*}]:${r##*:} $u:$pw" || return 1; }
  if [[ $m == server ]] && has dovecot; then
    # EN: Dovecot exposes the SASL socket that Postfix submission uses.
    # ID: Dovecot menyediakan socket SASL yang dipakai submission Postfix.
    printf 'service auth {\n  unix_listener /var/spool/postfix/private/auth {\n    mode = 0660\n    user = postfix\n    group = postfix\n  }\n}\n' | put_file /etc/dovecot/conf.d/99-allset-postfix.conf 0644 || return 1; ((DRY_RUN)) || validate_config dovecot || return 1; local ds; ds=$(svc_find dovecot) && { svc_reload_or_restart "$ds" || return 1; }
    run postconf -M "submission/inet=submission inet n - y - - smtpd" && run postconf -P "submission/inet/syslog_name=postfix/submission" "submission/inet/smtpd_tls_security_level=encrypt" "submission/inet/smtpd_sasl_auth_enable=yes" "submission/inet/smtpd_client_restrictions=permit_sasl_authenticated,reject" || return 1
  elif [[ $m == server ]]; then warn "Dovecot is not installed, so authenticated submission on 587 is not enabled."; fi
  run postconf -e "${k[@]}" && web_apply_generic postfix postfix && txn_commit; [[ $m == server ]] && act_mail_relaytest_quiet; return 0
}
# web_apply_generic VALIDATOR SERVICE...  -- validate, restart, verify
web_apply_generic() { local v=$1 o rc=0 s; shift; ((DRY_RUN)) && { note "[dry-run] would validate and restart $v"; return 0; }; o=$(validate_config "$v") || rc=$?; ((rc == 0 || rc == 99)) || { err "Validation failed:"; say "$o"; return 1; }; s=$(svc_find "$@") || { warn "Service not found; start it manually."; return 0; }; db_restart_verify "$s"; }
# EN: Local relay test: an outside sender to an outside recipient must fail.
#     The connection comes from a non-loopback local address and stops at RCPT.
# ID: Tes relay lokal: pengirim luar ke penerima luar harus ditolak.
#     Koneksi memakai alamat lokal non-loopback dan berhenti di RCPT.
smtp_rcpt_test() {
  # shellcheck disable=SC2016
  with_timeout 20 bash -c 'exec 3<>"/dev/tcp/$1/25" || exit 9; r(){ local l; while IFS= read -r -t 10 l <&3; do printf "%s\n" "$l"; [[ $l == ???" "* ]] && break; done; }; r; for c in "EHLO relaytest.example.net" "MAIL FROM:<test@example.net>" "RCPT TO:<test@example.org>" "QUIT"; do printf "%s\r\n" "$c" >&3; echo "> $c"; r; done' _ "$1" 2>/dev/null
}
act_mail_relaytest_quiet() { local a o; a=$(private_ips | tr ' ' '\n' | awk -F'[=/]' '/=/{print $2}' | grep -v : | first_line); [[ -n $a ]] || return 0; o=$(smtp_rcpt_test "$a" || true); if grep -A1 '^> RCPT' <<<"$o" | grep -q '^250'; then err "OPEN RELAY: an unauthenticated outside recipient was accepted."; elif grep -A1 '^> RCPT' <<<"$o" | grep -qE '^[45]'; then ok "Relay attempt rejected: $(grep -A1 '^> RCPT' <<<"$o" | tail -n1 | tr -d '\r')"; else info "Relay test inconclusive (no listener on $a:25)."; fi; }
act_mail_diag() {
  local h p o; title "SMTP diagnostics"; findings_reset; conn_smtp; act_mail_relaytest_quiet; ask h host "SMTP server to inspect" "${CFG[smtp_test_host]}" v_host && ask p port "Port" 25 v_port || return $?; tcp_probe "$h" "$p" || { err "$h:$p $TCP_RESULT: $(tcp_explain "$TCP_RESULT")"; return 1; }
  # shellcheck disable=SC2016
  if [[ $p != 465 ]]; then o=$(with_timeout 12 bash -c 'exec 3<>"/dev/tcp/$1/$2"; IFS= read -r -t 8 l <&3; echo "$l"; printf "EHLO %s\r\n" "$3" >&3; while IFS= read -r -t 5 l <&3; do echo "$l"; [[ $l == ???" "* ]] && break; done; printf "QUIT\r\n" >&3' _ "$h" "$p" "$(uname -n)" 2>/dev/null || true); say "$(tr -d '\r' <<<"$o")"; [[ $o == *STARTTLS* ]] && ok "STARTTLS offered." || warn "STARTTLS not offered."; [[ $o == *AUTH* ]] && info "AUTH offered: $(grep -m1 AUTH <<<"$o" | tr -d '\r')"; fi
  if tls_inspect "$h" "$p" "$h" "$([[ $p == 465 ]] || echo smtp)"; then kv Certificate "$TLS_SUBJECT, expires $TLS_END, match=$TLS_HOSTOK"; fi; note "Reachability is not deliverability: receivers also judge IP reputation, PTR, SPF, DKIM and content."
}
act_mail_queue() { title Queue; if has postqueue; then cap postqueue -p | tail -n 40; elif has exim; then cap exim -bp; elif has exim4; then cap exim4 -bp; else info "No supported MTA."; return 0; fi; title "Recent mail log"; if [[ -r /var/log/mail.log ]]; then tail -n 30 /var/log/mail.log | redact; elif [[ -r /var/log/maillog ]]; then tail -n 30 /var/log/maillog | redact; elif has journalctl; then cap journalctl -t postfix/smtp -t postfix/smtpd -t postfix/qmgr -t postfix/bounce -n 30 --no-pager | redact; fi; }
act_mail_send() { local t; ask t to "Recipient" "" v_email || return $?; has sendmail || { err "No sendmail command."; return 1; }; confirm_action "Send one test message to $t?" || return $?; ((DRY_RUN)) && return 0; printf 'To: %s\nSubject: AllSet - VPS test from %s\n\nTest message sent %s.\n' "$t" "$(uname -n)" "$(date -u)" | sendmail -t && ok "Accepted by the local MTA. This is not proof of delivery; the log follows."; sleep 4; act_mail_queue; }
act_mail_dkim() {
  local d s dir pub; ask d domain "Domain" "" v_domain && ask s selector "Selector" "as$(printf '%(%Y%m)T' -1)" v_user || return $?; need_tool openssl || return $?; dir=/etc/allset-vps/dkim/$d; [[ -e $dir/$s.private ]] && { err "Key exists: $dir/$s.private"; return 1; }; confirm_action "Generate a 2048-bit DKIM key for $s._domainkey.$d?" || return $?; ((DRY_RUN)) && return 0
  ( umask 077; mkdir -p "$dir" && openssl genrsa -out "$dir/$s.private" 2048 2>/dev/null ) || return 1; pub=$(openssl rsa -in "$dir/$s.private" -pubout 2>/dev/null | grep -v '^---' | tr -d '\n'); title "DNS record"; printf '%s._domainkey.%s. IN TXT ( "v=DKIM1; k=rsa; p="\n  "%s"\n  "%s" )\n' "$s" "$d" "${pub:0:250}" "${pub:250}"
  if has opendkim && has postconf; then confirm_action "Configure OpenDKIM and Postfix to sign mail for $d?" || return 0; local u=opendkim f=/etc/opendkim.conf; [[ -f /etc/opendkim/opendkim.conf ]] && f=/etc/opendkim/opendkim.conf; chown -R "$u" /etc/allset-vps/dkim; chmod 0711 /etc/allset-vps; txn_begin "OpenDKIM $d" || return 1; printf 'Syslog yes\nPidFile /run/opendkim/opendkim.pid\nUMask 007\nMode sv\nCanonicalization relaxed/simple\nDomain %s\nSelector %s\nKeyFile %s\nSocket inet:8891@127.0.0.1\nUserID %s\nOversignHeaders From\n' "$d" "$s" "$dir/$s.private" "$u" | put_file $f 0644 || return 1; [[ -f /etc/default/opendkim ]] && { set_kv /etc/default/opendkim SOCKET inet:8891@127.0.0.1 || return 1; }; web_apply_generic opendkim opendkim && backup_file /etc/postfix/main.cf && run postconf -e milter_default_action=accept smtpd_milters=inet:127.0.0.1:8891 non_smtpd_milters=inet:127.0.0.1:8891 && web_apply_generic postfix postfix && txn_commit; else note "Private key: $dir/$s.private. Point your signer (OpenDKIM, Rspamd) at it."; fi
}
act_mail_template() { local d h ip; ask d domain "Domain" "" v_domain && ask h mailhost "Mail host" "mail.$d" v_domain || return $?; load_public_ips; ip=${PUB4:-203.0.113.10}; title "DNS template for $d"; cat <<EOF
$h.            IN A     $ip$([[ -n $PUB6 ]] && printf '\n%s.            IN AAAA  %s' "$h" "$PUB6")
$d.            IN MX    10 $h.
$d.            IN TXT   "v=spf1 mx -all"
_dmarc.$d.     IN TXT   "v=DMARC1; p=none; rua=mailto:postmaster@$d"
SELECTOR._domainkey.$d. IN TXT "v=DKIM1; k=rsa; p=..."   (menu: DKIM key)
PTR for $ip    ->       $h   (set in the provider panel)
EOF
[[ -n $PUB4 ]] || note "203.0.113.10 is a placeholder: the public IP was not detected."; }
act_mail_mailcow() { title "mailcow readiness"; local m p; m=$(($(mem_kb MemTotal) / 1048576)); kv RAM "$m GiB (6 GiB plus 1 GiB swap recommended)"; kv Disk "$(disk_summary /) (20 GiB plus mail)"; kv Architecture "$ARCH"; kv Docker "$(has docker && docker --version || echo missing)"; kv Compose "$(docker compose version 2>/dev/null || echo missing)"; for p in 25 80 110 143 443 465 587 993 995 4190; do [[ $(port_scope $p) == none* ]] || warn "Port $p is in use."; done; kv FQDN "$(fqdn)"; note "AllSet checks readiness only. Install by following https://docs.mailcow.email/getstarted/install/"; }

###############################################################################
# SECTION 30. DNS SERVERS AND VPN (MENU 08)
# EN: Resolvers listen on loopback; authoritative zones disable recursion.
# ID: Resolver listen di loopback; zona authoritative mematikan recursion.
###############################################################################
act_dns_install() { catalog_menu_install dns; }
act_dns_status() { title DNS; catalog_status dns; kv "udp/53" "$(port_scope 53 udp)"; kv "tcp/53" "$(port_scope 53)"; findings_reset; dns_audit; }
act_dns_unbound() {
  local mode fw="" d s p; has unbound || { err "Install Unbound first."; return 1; }; choose mode mode "Mode" recursive forward-tls || return $?; for d in /etc/unbound/unbound.conf.d /etc/unbound/conf.d /etc/unbound/local.d; do [[ -d $d ]] && break; d=/etc/unbound/unbound.conf.d; done; p=$d/allset.conf
  grep -rqsE 'include(-toplevel)?:' /etc/unbound/unbound.conf || { ((DRY_RUN)) || mkdir -p "$d"; }; s=$(port_scope 53 udp); if [[ $s != none* ]] && ! proc_running unbound; then if [[ $s == *127.0.0.53* && $s != *127.0.0.1* ]]; then info "systemd-resolved keeps 127.0.0.53; Unbound uses 127.0.0.1."; else err "Port 53 is already in use: $s"; return 1; fi; fi
  plan "Unbound local caching resolver" "Listen|127.0.0.1 and ::1 only" "DNSSEC|validation on" "Upstream|$mode"; confirm_action "Apply?" || return $?; txn_begin "unbound $mode" || return 1; [[ $mode == forward-tls ]] && fw=$'forward-zone:\n  name: "."\n  forward-tls-upstream: yes\n  forward-addr: 1.1.1.1@853#cloudflare-dns.com\n  forward-addr: 9.9.9.9@853#dns.quad9.net\n'
  { printf '# Managed by AllSet - VPS\nserver:\n  interface: 127.0.0.1\n%s  access-control: 127.0.0.0/8 allow\n  access-control: ::1 allow\n  access-control: 0.0.0.0/0 refuse\n  access-control: ::/0 refuse\n  hide-identity: yes\n  hide-version: yes\n  harden-dnssec-stripped: yes\n  qname-minimisation: yes\n  prefetch: yes\n' "$([[ -e /proc/net/if_inet6 ]] && printf '  interface: ::1\n ')"; [[ $mode == forward-tls ]] && echo "  tls-cert-bundle: $(for x in /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt /etc/ssl/ca-bundle.pem /etc/ssl/cert.pem; do [[ -r $x ]] && { echo $x; break; }; done)"; printf '%s' "$fw"; } | put_file "$p" 0644 || return 1
  if ! grep -rqsE "include(-toplevel)?:.*$(basename "$d")" /etc/unbound/unbound.conf; then { cat /etc/unbound/unbound.conf; echo "include: \"$d/*.conf\""; } | put_file /etc/unbound/unbound.conf || return 1; fi
  web_apply_generic unbound unbound || return 1; if ((!DRY_RUN)) && has dig; then sleep 2; [[ $(dns_rcode A "${CFG[dns_test_name]}" 127.0.0.1) == NOERROR ]] || { err "Unbound does not resolve."; return 1; }; ok "Unbound resolves on 127.0.0.1."; [[ $(dns_rcode A dnssec-failed.org 127.0.0.1) == SERVFAIL ]] && ok "DNSSEC validation works (a deliberately broken domain is rejected)."; fi; txn_commit; note "To use it, set the resolver to 127.0.0.1 in menu 02, DNS."
}
bind_dir() { if [[ -d /etc/bind ]]; then echo /etc/bind; else echo /etc/named; fi; }
act_dns_zone() {
  local d ns ip z c f serial; has named || { err "Install BIND first."; return 1; }; load_public_ips; ask d domain "Zone" "" v_domain && ask ns nameserver "Primary name server" "ns1.$d" v_domain && ask ip address "IPv4 address for $d and the name server" "$PUB4" v_ipv4 || return $?
  if [[ -d /etc/bind ]]; then c=/etc/bind/named.conf.local z=/etc/bind/allset.db.$d; else c=/etc/named.conf z=/var/named/allset.db.$d; fi; [[ $FAMILY == alpine ]] && { [[ -f /etc/bind/named.conf ]] || { err "Create /etc/bind/named.conf from the packaged example first."; return 1; }; c=/etc/bind/named.conf; }; [[ -e $z ]] && { err "Zone file exists: $z"; return 1; }; grep -qs "zone \"$d\"" "$c" && { err "Zone is already defined in $c."; return 1; }; printf -v serial '%(%Y%m%d)T01' -1
  plan "Authoritative zone $d" "File|$z" "Recursion|disabled for this zone's clients: allow-query any, allow-transfer none" "Next|allow tcp/53 and udp/53, then delegate at the registrar"; confirm_action "Create?" || return $?; txn_begin "DNS zone $d" || return 1
  printf '$TTL 3600\n@ IN SOA %s. hostmaster.%s. ( %s 7200 900 1209600 300 )\n@ IN NS %s.\n@ IN A %s\nwww IN CNAME @\n' "$ns" "$d" "$serial" "$ns" "$ip" >"$(tmp_file; echo "$TMP_OUT")"; f=$TMP_OUT; { printf '$TTL 3600\n@ IN SOA %s. hostmaster.%s. ( %s 7200 900 1209600 300 )\n@ IN NS %s.\n@ IN A %s\nwww IN CNAME @\n' "$ns" "$d" "$serial" "$ns" "$ip"; [[ $ns == *".$d" ]] && echo "${ns%."$d"} IN A $ip"; } | put_file "$z" 0644 || return 1
  if ((!DRY_RUN)); then named-checkzone "$d" "$z" || return 1; fi; { cat "$c"; printf 'zone "%s" {\n  type primary;\n  file "%s";\n  allow-query { any; };\n  allow-transfer { none; };\n};\n' "$d" "$z"; } | put_file "$c" || return 1; web_apply_generic bind named bind9 || return 1; if ((!DRY_RUN)) && has dig; then sleep 1; [[ $(dig +short +norecurse +time=2 @127.0.0.1 "$d" A) == "$ip" ]] && ok "Zone answers locally."; fi; txn_commit
}
act_dns_dnsmasq() { local s; has dnsmasq || { err "Install dnsmasq first."; return 1; }; s=$(port_scope 53 udp); [[ $s == none* ]] || proc_running dnsmasq || [[ $s == *127.0.0.53* && $s != *127.0.0.1,* ]] || { err "Port 53 in use: $s"; return 1; }; confirm_action "Configure dnsmasq as a loopback-only forwarder to ${CFG[resolvers]}?" || return $?; txn_begin "dnsmasq forwarder" || return 1; { echo "# Managed by AllSet - VPS"; echo "listen-address=127.0.0.1"; echo bind-interfaces; echo no-resolv; for s in ${CFG[resolvers]}; do echo "server=$s"; done; echo cache-size=1000; echo domain-needed; echo bogus-priv; } | put_file /etc/dnsmasq.d/allset.conf 0644 || return 1; grep -qsE '^conf-dir=' /etc/dnsmasq.conf || grep -qs 'conf-dir=/etc/dnsmasq.d' /etc/default/dnsmasq /usr/share/dnsmasq/* 2>/dev/null || { { cap cat /etc/dnsmasq.conf; echo 'conf-dir=/etc/dnsmasq.d,*.conf'; } | put_file /etc/dnsmasq.conf || return 1; }; web_apply_generic dnsmasq dnsmasq && txn_commit; }
act_dns_ctl() { catalog_ctl dns; }

act_vpn_install() { catalog_menu_install vpn; }
act_vpn_status() { title VPN; catalog_status vpn; if has wg && ((IS_ROOT)); then title "WireGuard peers"; cap wg show | grep -v 'preshared key'; fi; has tailscale && { title Tailscale; cap tailscale status | limit_lines 20; }; has swanctl && ((IS_ROOT)) && { title IPsec; cap swanctl --list-sas; }; has zerotier-cli && { title ZeroTier; cap zerotier-cli listnetworks; }; if [[ $INIT == systemd ]]; then cap systemctl list-units 'openvpn*' --no-legend --plain; fi; kv ip_forward "$(sysctl_get net.ipv4.ip_forward)"; return 0; }
act_wg_server() {
  local p net ep dev pk cfg=/etc/wireguard/wg0.conf ip nat; has wg || { catalog_install wireguard || return $?; }; [[ -e $cfg ]] && { err "$cfg exists; not overwriting. Use 'Add WireGuard peer'."; return 1; }; ((DRY_RUN)) || has wg-quick || { err "wg-quick is missing."; return 1; }
  v_net24() { [[ $1 =~ ^10\.[0-9]{1,3}\.[0-9]{1,3}\.0/24$ ]] && v_cidr "$1"; }; load_public_ips; ask p port "UDP port" 51820 v_port && ask net network "VPN network (10.x.y.0/24)" 10.66.66.0/24 v_net24 && ask ep endpoint "Public endpoint (IP or name)" "$PUB4" v_host && ask nat full_tunnel "Route client internet traffic through this server? yes/no" yes v_yesno || return $?
  has ip && [[ -n $(cap ip route show "$net") ]] && { err "Network $net is already routed here."; return 1; }; dev=$(default_dev -4); ip=${net%.0/24}.1; plan "WireGuard server wg0" "Listen|udp/$p" "Network|$net, server $ip" "Forwarding|net.ipv4.ip_forward=1$([[ $nat == yes ]] && echo ", NAT through $dev")" "Firewall|udp/$p is opened if AllSet manages the active firewall"; confirm_action "Create?" || return $?; ((DRY_RUN)) && { note "[dry-run] would create keys, $cfg and start wg-quick@wg0"; return 0; }
  sysctl_apply /etc/sysctl.d/70-allset-wireguard.conf "ip_forward for WireGuard" net.ipv4.ip_forward=1 || return 1; pk=$(wg genkey) || return 1; txn_begin "WireGuard wg0" || return 1; mkdir -p -m 0700 /etc/wireguard
  { printf '# Managed by AllSet - VPS. endpoint=%s full=%s\n[Interface]\nAddress = %s/24\nListenPort = %s\nPrivateKey = %s\n' "$ep" "$nat" "$ip" "$p" "$pk"; if [[ $nat == yes ]]; then if has nft; then printf 'PostUp = nft add table ip allset_wg; nft add chain ip allset_wg post { type nat hook postrouting priority 100 \\; }; nft add rule ip allset_wg post ip saddr %s oifname "%s" masquerade\nPostDown = nft delete table ip allset_wg\n' "$net" "$dev"; else printf 'PostUp = iptables -t nat -A POSTROUTING -s %s -o %s -j MASQUERADE\nPostDown = iptables -t nat -D POSTROUTING -s %s -o %s -j MASQUERADE\n' "$net" "$dev" "$net" "$dev"; fi; fi; } | put_file $cfg 0600 || return 1
  case $INIT in systemd) txn_undo sh -c 'systemctl disable --now wg-quick@wg0 2>/dev/null; true'; run systemctl enable --now wg-quick@wg0 ;; *) txn_undo sh -c 'wg-quick down wg0 2>/dev/null; true'; run wg-quick up wg0 ;; esac || { svc_logs wg-quick@wg0 10; return 1; }; txn_commit; fw_detect; if [[ $FW_ACTIVE != none && $FW_ACTIVE != unknown* ]]; then txn_begin "firewall allow udp/$p (WireGuard)" && fw_rule allow udp "$p" any && txn_commit || txn_abort; [[ $FW_ACTIVE == ufw && $nat == yes ]] && warn "ufw blocks forwarded traffic by default: run 'ufw route allow in on wg0 out on $dev'."; fi; ok "WireGuard is up. Next: add a peer."
}
act_wg_peer() {
  local n cfg=/etc/wireguard/wg0.conf ep full port base i ip sk pk psk spk f; [[ -r $cfg ]] || { err "Create the server first."; return 1; }; ask n name "Peer name" "" v_user || return $?; grep -q "^# peer $n\$" $cfg && { err "Peer exists."; return 1; }; ep=$(awk -F'endpoint=| full=' '/endpoint=/{print $2;exit}' $cfg); full=$(awk -F'full=' '/full=/{print $2;exit}' $cfg); port=$(awk '/^ListenPort/{print $3}' $cfg); base=$(awk '/^Address/{sub(/\.[0-9]+\/.*/,"",$3);print $3}' $cfg)
  for ((i = 2; i < 255; i++)); do grep -q "AllowedIPs = $base.$i/32" $cfg || break; done; ((i < 255)) || { err "Network is full."; return 1; }; ip=$base.$i; confirm_action "Add peer $n with $ip?" || return $?; ((DRY_RUN)) && return 0; sk=$(wg genkey); pk=$(wg pubkey <<<"$sk"); psk=$(wg genpsk); spk=$(awk '/^PrivateKey/{print $3}' $cfg | wg pubkey); txn_begin "WireGuard peer $n" || return 1
  { cat $cfg; printf '\n# peer %s\n[Peer]\nPublicKey = %s\nPresharedKey = %s\nAllowedIPs = %s/32\n' "$n" "$pk" "$psk" "$ip"; } | put_file $cfg 0600 || return 1; tmp_file; wg-quick strip wg0 >"$TMP_OUT" && run wg syncconf wg0 "$TMP_OUT" || return 1; txn_commit; f="wireguard-$n.conf"; printf '[Interface]\nPrivateKey = %s\nAddress = %s/32\nDNS = %s\n\n[Peer]\nPublicKey = %s\nPresharedKey = %s\nEndpoint = %s:%s\nAllowedIPs = %s\nPersistentKeepalive = 25\n' "$sk" "$ip" "${CFG[resolvers]%% *}" "$spk" "$psk" "$ep" "$port" "$([[ $full == yes ]] && echo '0.0.0.0/0, ::/0' || echo "$base.0/24")" | save_secret "$f"; has qrencode && note "QR code: qrencode -t ansiutf8 < $STATE_DIR/secrets/$f"; note "DNS leak check: on the client, the resolver must be the DNS value above. Compare with menu 11, DNS diagnostics."
}
act_wg_unpeer() { local n cfg=/etc/wireguard/wg0.conf; [[ -r $cfg ]] || { err "No wg0."; return 1; }; awk '/^# peer /{print "  " $3}' $cfg; ask n name "Peer to remove" "" v_user || return $?; grep -q "^# peer $n\$" $cfg || { err "No such peer."; return 1; }; confirm_action "Revoke $n?" || return $?; txn_begin "remove WireGuard peer $n" || return 1; awk -v n="# peer $n" '$0==n{s=1;next} /^# peer /{s=0} !s' $cfg | put_file $cfg 0600 || return 1; ((DRY_RUN)) || { tmp_file; wg-quick strip wg0 >"$TMP_OUT" && run wg syncconf wg0 "$TMP_OUT" || return 1; }; txn_commit; }

###############################################################################
# SECTION 31. FILE SERVERS (MENU 19)
# EN: Shares require authentication or an explicit client network.
# ID: Share wajib memakai autentikasi atau network klien eksplisit.
###############################################################################
act_file_install() { catalog_menu_install files; }
share_dir() { if [[ ! -d $1 ]]; then run install -d -m "$2" -o "$3" -g "$4" "$1" || return 1; else info "$1 exists; ownership and content are unchanged."; fi; }
act_file_samba() { local n p u; has smbd || { err "Install Samba first."; return 1; }; ask n share "Share name" "" v_user && ask p path "Directory" "/srv/samba/$n" v_dirsafe && ask u user "Allowed local user" "" v_user || return $?; id -u "$u" >/dev/null 2>&1 || { err "Create the user first (menu 20)."; return 1; }; grep -qs "^\[$n\]" /etc/samba/smb.conf && { err "Share exists."; return 1; }; plan "Samba share $n" "Path|$p" "Access|user $u only, no guests" "Protocol|SMB3 with signing" "Firewall|not opened; allow tcp/445 only for your LAN or VPN"; confirm_action "Create?" || return $?; txn_begin "samba share $n" && share_dir "$p" 0770 "$u" "$(id -gn "$u")" || return 1; { cap cat /etc/samba/smb.conf | awk '{print} /^\[global\]/ && !d{print "   server min protocol = SMB3\n   server signing = mandatory\n   map to guest = never"; d=1}' | awk '!( /server min protocol = SMB3|server signing = mandatory|map to guest = never/ && s[$0]++)'; printf '\n[%s]\n   path = %s\n   valid users = %s\n   read only = no\n   guest ok = no\n   create mask = 0660\n   directory mask = 0770\n' "$n" "$p" "$u"; } | put_file /etc/samba/smb.conf || return 1; has semanage && run semanage fcontext -a -t samba_share_t "$p(/.*)?" && run restorecon -R "$p"; web_apply_generic samba smbd smb samba && txn_commit; note "Set the SMB password now: smbpasswd -a $u"; }
act_file_nfs() { local p c rw; has exportfs || { err "Install the NFS server first."; return 1; }; ask p path "Directory" /srv/nfs/share v_dirsafe && ask c client "Client network (CIDR)" "" v_cidr && choose rw access "Access" ro rw || return $?; [[ $c == 0.0.0.0/0 || $c == ::/0 ]] && { err "Exporting to the whole internet is refused."; return "$E_DENIED"; }; grep -qs "^$p " /etc/exports && { err "Already exported."; return 1; }; plan "NFS export $p" "Client|$c ($rw, root_squash)" "Encryption|none by default: use it inside a VPN or trusted LAN"; confirm_action "Export?" || return $?; txn_begin "NFS export $p" && share_dir "$p" 0755 nobody "$(id -gn nobody)" || return 1; { cap cat /etc/exports; echo "$p $c($rw,sync,root_squash,no_subtree_check)"; } | put_file /etc/exports 0644 && txn_undo exportfs -ra && { ((DRY_RUN)) || svc_enable_start "$(svc_find nfs-server nfs-kernel-server nfs)"; } && run exportfs -ra && txn_commit; }
act_file_sftp() {
  local u d; has sshd || { err "OpenSSH is not installed."; return 1; }; ask u user "New SFTP-only user" "" v_user || return $?; id -u "$u" >/dev/null 2>&1 && { err "User exists. SFTP chroot is only set up for new accounts."; return 1; }; d=/srv/sftp/$u; has useradd || { err "useradd is required."; return 1; }
  plan "SFTP-only account $u" "Chroot|$d (root owned)" "Upload|$d/upload" "Shell, forwarding|disabled" "Login|public key; add it to /etc/allset-vps/sftp-keys/$u"; confirm_action "Create?" || return $?; grep -q '^sftponly:' /etc/group || run groupadd sftponly || return 1; run useradd -M -d /upload -s "$(command -v nologin || echo /usr/sbin/nologin)" -G sftponly "$u" && run install -d -m 0755 -o root -g root /srv/sftp "$d" && run install -d -m 0750 -o "$u" -g "$u" "$d/upload" && run install -d -m 0755 /etc/allset-vps/sftp-keys && run touch "/etc/allset-vps/sftp-keys/$u" && run chmod 0644 "/etc/allset-vps/sftp-keys/$u" && run chmod 0755 /etc/allset-vps || return 1
  grep -qs 'Match Group sftponly' /etc/ssh/sshd_config && { ok "Account created; the Match block already exists."; return 0; }; txn_begin "sshd SFTP chroot" || return 1; { cat /etc/ssh/sshd_config; printf '\nMatch Group sftponly\n  ChrootDirectory /srv/sftp/%%u\n  ForceCommand internal-sftp\n  AuthorizedKeysFile /etc/allset-vps/sftp-keys/%%u\n  PasswordAuthentication no\n  AllowTcpForwarding no\n  X11Forwarding no\n  PermitTunnel no\nMatch all\n'; } | put_file /etc/ssh/sshd_config || return 1; ssh_apply_risky
}
act_file_status() { title "File sharing"; catalog_status files; has testparm && { title "Samba shares"; cap testparm -s 2>/dev/null | awk '/^\[/{print "  " $0} /path =|valid users|guest ok/{print "    " $0}'; }; has exportfs && ((IS_ROOT)) && { title "NFS exports"; cap exportfs -v; }; local p; for p in 445 2049 21; do kv "tcp/$p" "$(port_scope $p)"; [[ $(port_scope $p) == public* ]] && warn "Port $p should not face the internet."; done; return 0; }

###############################################################################
# SECTION 32. SECURITY HARDENING (MENU 10)
# EN: SSH and firewall changes use a rollback timer. A password login is only
#     disabled when an admin-capable account has an authorized key.
# ID: Perubahan SSH dan firewall memakai timer rollback. Login password hanya
#     dimatikan bila ada akun admin yang memiliki authorized key.
###############################################################################
# EN: Admin accounts with at least one key: root and sudo/wheel members.
# ID: Akun admin yang punya minimal satu key: root dan anggota sudo/wheel.
admin_with_key() { # allow_root yes|no
  local u h n; for u in $([[ $1 == yes ]] && echo root) $(awk -F: '$1=="sudo"||$1=="wheel"||$1=="admin"{print $4}' /etc/group | tr ',' ' ') $(cat /etc/sudoers.d/* 2>/dev/null | awk '$1 !~ /^[#%]/ && /ALL=/{print $1}'); do h=$(user_home "$u"); [[ -r $h/.ssh/authorized_keys ]] || continue; n=$(grep -cE '^[^#]*(ssh-(rsa|ed25519)|ecdsa-|sk-)' "$h/.ssh/authorized_keys" || true); ((n > 0)) && { [[ $u != root ]] || ! grep -qE 'command="echo' "$h/.ssh/authorized_keys"; } && echo "$u"; done | sort -u
}
ssh_reload() { local s; if [[ $INIT == systemd ]]; then s=$(svc_find ssh sshd) || return 1; if svc_active "$s"; then run systemctl reload "$s"; else info "sshd is not running (socket activation?); new connections use the new settings."; fi; else s=$(svc_find sshd ssh) || { warn "No SSH service entry; the change applies at the next start."; return 0; }; if svc_active "$s"; then svc reload "$s"; fi; fi; }
# EN: Validate, arm timer, reload (never restart), then require confirmation.
# ID: Validasi, pasang timer, reload (bukan restart), lalu minta konfirmasi.
ssh_apply_risky() {
  local o; ((DRY_RUN)) && { note "[dry-run] would run sshd -t, arm the rollback timer and reload sshd"; txn_commit; return 0; }
  [[ -d /run/sshd || $FAMILY != debian ]] || mkdir -p -m 0755 /run/sshd; o=$(sshd -t 2>&1) || { err "sshd rejected the configuration: $o"; return 1; }; ok "sshd configuration is valid."
  txn_undo sh -c 'systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || rc-service sshd reload 2>/dev/null || service ssh reload 2>/dev/null || kill -HUP "$(cat /run/sshd.pid 2>/dev/null)" 2>/dev/null || true'
  txn_arm && ssh_reload || return 1; local p; p=$(ssh_ports | first_line); if proc_running 'sshd.*'; then sleep 1; tcp_probe 127.0.0.1 "$p" 5 || { err "sshd no longer accepts connections on port $p."; return 1; }; ok "sshd still accepts connections on port $p."; fi; txn_keep
}
ssh_harden_with() { # key=value directives
  local -a d=("$@"); local f=/etc/ssh/sshd_config.d/00-allset.conf x k v bad=0; if grep -qsiE '^\s*Include\s+.*sshd_config\.d/' /etc/ssh/sshd_config; then { echo "# Managed by AllSet - VPS"; for x in "${d[@]}"; do echo "${x%%=*} ${x#*=}"; done; } | put_file $f 0600 || return 1; else for x in "${d[@]}"; do echo "${x%%=*} ${x#*=}"; done | set_block /etc/ssh/sshd_config top || return 1; fi
  if ((!DRY_RUN)); then [[ -d /run/sshd || $FAMILY != debian ]] || mkdir -p -m 0755 /run/sshd; SSHD_T=$(sshd_effective); for x in "${d[@]}"; do k=${x%%=*}; v=$(sshd_val "${k,,}"); [[ ${v,,} == "$(lower "${x#*=}")" || ${k,,} == allowusers || (${v,,} == without-password && ${x#*=} == prohibit-password) ]] || { warn "$k is still '$v': an earlier directive or a Match block wins."; bad=1; }; done; ((bad)) && { err "The effective configuration does not match the plan."; return 1; }; fi; ssh_apply_risky
}
ssh_plan() { # level -> fills SSH_DIRS
  SSH_DIRS=("PermitEmptyPasswords=no" "MaxAuthTries=4" "LoginGraceTime=30" "X11Forwarding=no"); [[ $1 == basic ]] && return 0; SSH_DIRS+=("ClientAliveInterval=300" "ClientAliveCountMax=2"); local a; a=$(admin_with_key no | tr '\n' ' ')
  if [[ -n $a ]]; then SSH_DIRS+=("PermitRootLogin=$([[ $1 == standard ]] && echo prohibit-password || echo no)" "PasswordAuthentication=no" "KbdInteractiveAuthentication=no"); elif [[ -n $(admin_with_key yes) ]]; then SSH_DIRS+=("PermitRootLogin=prohibit-password" "PasswordAuthentication=no" "KbdInteractiveAuthentication=no"); warn "Only root has an SSH key: root key login stays enabled. Create a sudo user with a key for stricter settings."; else warn "No admin account has an authorized key: password login stays enabled to avoid a lockout."; fi
  [[ $1 == advanced || $1 == strict ]] && SSH_DIRS+=("AllowAgentForwarding=no"); [[ $1 == strict ]] && SSH_DIRS+=("AllowTcpForwarding=no" "MaxSessions=4"); local v; v=$(sshd_effective); [[ -z $v || $v == *kbdinteractiveauthentication* ]] || SSH_DIRS=("${SSH_DIRS[@]/KbdInteractiveAuthentication=/ChallengeResponseAuthentication=}"); return 0
}
SSH_DIRS=()
act_hard_ssh() {
  local l x; has sshd || { err "OpenSSH server is not installed."; return 1; }; choose l level "SSH level" basic standard advanced strict || return $?; ssh_plan "$l"; SSHD_T=$(sshd_effective); title "Planned SSH settings"; for x in "${SSH_DIRS[@]}"; do printf '  %-34s now: %s\n' "$x" "$(sshd_val "$(lower "${x%%=*}")")"; done; kv "Admin accounts with keys" "$(admin_with_key yes | tr '\n' ' ')"; ((SSH_SESSION)) && warn "You are connected over SSH. This session stays open; the change reverts unless you confirm a new login."
  plan "SSH hardening ($l)" "Benefit|stops password guessing and direct root logins" "Risk|clients without a key lose access" "Rollback|automatic after ${CFG[rollback_seconds]}s"; confirm_action "Apply?" || return $?; txn_begin "SSH hardening $l" && ssh_harden_with "${SSH_DIRS[@]}"
}
act_hard_allowusers() { local u x; v_ulist() { local i; for i in $1; do v_user "$i" && id -u "$i" >/dev/null 2>&1 || return 1; done; }; ask u users "Users allowed to log in over SSH" "" v_ulist || return $?; x=${SUDO_USER:-}; [[ -n $x && $x != root && " $u " != *" $x "* ]] && { err "Your own account ($x) is not in the list."; return "$E_DENIED"; }; [[ -n $(admin_with_key yes | grep -xF -f <(tr ' ' '\n' <<<"$u")) ]] || warn "None of these accounts is an admin with a key."; confirm_danger "ALLOW ONLY $u" "Every other account loses SSH access." || return $?; txn_begin "SSH AllowUsers" || return 1; local f=/etc/ssh/sshd_config.d/01-allset-users.conf; if grep -qsiE '^\s*Include\s+.*sshd_config\.d/' /etc/ssh/sshd_config; then echo "AllowUsers $u" | put_file $f 0600 || return 1; else { echo "AllowUsers $u"; grep -viE '^\s*AllowUsers\s' /etc/ssh/sshd_config; } | put_file /etc/ssh/sshd_config || return 1; fi; ssh_apply_risky; }
kernel_values() { # level
  local router=0; { [[ $(sysctl_get net.ipv4.ip_forward) == 1 ]] || has dockerd || has kubelet || has libvirtd || has incus; } && router=1
  KV=(net.ipv4.tcp_syncookies=1 net.ipv4.conf.all.accept_source_route=0 net.ipv4.conf.default.accept_source_route=0 net.ipv4.icmp_echo_ignore_broadcasts=1 kernel.randomize_va_space=2 fs.protected_symlinks=1 fs.protected_hardlinks=1); [[ $1 == basic ]] && return 0
  KV+=(net.ipv4.conf.all.accept_redirects=0 net.ipv4.conf.default.accept_redirects=0 net.ipv6.conf.all.accept_redirects=0 net.ipv6.conf.default.accept_redirects=0 kernel.kptr_restrict=1 kernel.dmesg_restrict=1 fs.suid_dumpable=0 net.ipv4.conf.all.rp_filter=$([[ $router == 1 ]] && echo 2 || echo 1) net.ipv4.conf.default.rp_filter=$([[ $router == 1 ]] && echo 2 || echo 1)); ((router)) || KV+=(net.ipv4.conf.all.send_redirects=0 net.ipv4.conf.default.send_redirects=0); [[ $1 == standard ]] && return 0
  KV+=(kernel.unprivileged_bpf_disabled=1 net.core.bpf_jit_harden=2 kernel.yama.ptrace_scope=1 fs.protected_fifos=2 fs.protected_regular=2); [[ $1 == strict ]] && KV+=(kernel.kptr_restrict=2 net.ipv4.conf.all.log_martians=1 kernel.kexec_load_disabled=1); return 0
}
KV=()
act_hard_kernel() { local l x; [[ $CONTAINER != no ]] && { err "Kernel settings belong to the container host."; return "$E_DENIED"; }; ((IS_PROXMOX)) && { err "Blocked on Proxmox VE."; return "$E_DENIED"; }; choose l level "Kernel level" basic standard advanced strict || return $?; kernel_values "$l"; local -a v=(); for x in "${KV[@]}"; do [[ -e /proc/sys/$(tr . / <<<"${x%%=*}") ]] && v+=("$x"); done; title "Planned sysctl changes"; for x in "${v[@]}"; do [[ $(sysctl_get "${x%%=*}") == "${x#*=}" ]] || printf '  %-48s now: %s\n' "$x" "$(sysctl_get "${x%%=*}")"; done; note "ip_forward is not changed. rp_filter is loose (2) when the host routes for containers, VPN or VMs."; [[ $l == strict || $l == advanced ]] && note "unprivileged_bpf_disabled and kexec_load_disabled cannot be reverted before a reboot."; confirm_action "Apply?" || return $?; sysctl_apply /etc/sysctl.d/80-allset-hardening.conf "kernel hardening $l" "${v[@]}"; }
act_hard_accounts() { local m w; [[ -f /etc/login.defs ]] || { err "/etc/login.defs not found."; return 1; }; ask m max_days "Maximum password age (days)" 365 v_int && ask w umask "Default umask" 027 v_int || return $?; [[ $w =~ ^0?[0-7]{3}$ ]] || { err "Invalid umask."; return 1; }; plan "Account policy" "New accounts|PASS_MAX_DAYS $m, PASS_WARN_AGE 14, UMASK $w" "Existing accounts|unchanged" "Quality|pam_pwquality minlen=12 when installed"; confirm_action "Apply?" || return $?; txn_begin "account policy" || return 1; awk -v m="$m" -v u="$w" '$1=="PASS_MAX_DAYS"{print "PASS_MAX_DAYS\t" m;next} $1=="PASS_WARN_AGE"{print "PASS_WARN_AGE\t14";next} $1=="UMASK"{print "UMASK\t\t" u;next}{print}' /etc/login.defs | put_file /etc/login.defs || return 1; if [[ $FAMILY == debian ]]; then pkg_installed libpam-pwquality || pkg_install libpam-pwquality || true; fi; [[ -f /etc/security/pwquality.conf ]] && { printf 'minlen = 12\nminclass = 2\nretry = 3\n' | put_file /etc/security/pwquality.conf.d/60-allset.conf 0644 || return 1; }; txn_commit; }
act_hard_mac() { title "Mandatory access control"; kv Status "$(mac_status)"; if has sestatus; then cap sestatus; if ((IS_ROOT)) && has ausearch; then title "Denials today"; cap ausearch -m avc -ts today | tail -n 12; fi; fi; if has aa-status && ((IS_ROOT)); then cap aa-status | limit_lines 25; fi; if has journalctl; then cap journalctl -k -g 'apparmor="DENIED"|avc: *denied' --since -1d --no-pager | tail -n 10; fi; if has getenforce && [[ $(getenforce) == Permissive ]] && ((IS_ROOT && !READ_ONLY)); then warn "SELinux is permissive."; confirm_action "Switch to enforcing now and at boot?" || return 0; txn_begin "SELinux enforcing" || return 1; txn_undo setenforce 0; set_kv /etc/selinux/config SELINUX enforcing && run setenforce 1 && txn_commit; fi; note "AllSet never disables SELinux or AppArmor."; return 0; }
act_hard_fail2ban() {
  local s b p ign; [[ $FAMILY == rhel ]] && ! has fail2ban-client && { ensure_epel || return $?; }; has fail2ban-client || { catalog_install fail2ban || return $?; }; p=$(ssh_ports | paste -sd, -); ign="127.0.0.1/8 ::1${SSH_CLIENT_IP:+ $SSH_CLIENT_IP}"; fw_detect; case $FW_ACTIVE in ufw) b=ufw ;; firewalld) b=firewallcmd-rich-rules ;; *) if has nft; then b=nftables-multiport; else b=iptables-multiport; fi ;; esac
  plan "Fail2ban jail for SSH" "Ports|$p" "Ban|1 hour after 5 failures in 10 minutes, growing for repeat offenders" "Ignored|$ign" "Action|$b"; confirm_action "Apply?" || return $?; txn_begin "fail2ban sshd jail" || return 1; printf '# Managed by AllSet - VPS\n[DEFAULT]\nignoreip = %s\nbantime = 1h\nbantime.increment = true\nbantime.maxtime = 1w\nfindtime = 10m\nmaxretry = 5\nbanaction = %s\n%s[sshd]\nenabled = true\nport = %s\n' "$ign" "$b" "$([[ $INIT == systemd ]] && printf 'backend = systemd\n ')" "$p" | sed 's/^ \[/[/' | put_file /etc/fail2ban/jail.d/60-allset.local 0644 || return 1; web_apply_generic fail2ban fail2ban || return 1; ((DRY_RUN)) || { sleep 2; cap fail2ban-client status sshd | grep -q 'Status for' || { err "The sshd jail is not active."; return 1; }; ok "sshd jail is active."; }; txn_commit
}
act_hard_install() { note "Prevention: fail2ban. Detection: crowdsec, auditd, aide, lynis, clamav, rkhunter, chkrootkit."; [[ $FAMILY == rhel ]] && { ensure_epel || true; }; catalog_menu_install security; }
act_hard_audit_rules() { has auditctl || { catalog_install auditd || return $?; }; [[ $CONTAINER != no ]] && { err "auditd needs the host kernel."; return "$E_DENIED"; }; confirm_action "Install audit rules for identity, sudoers, SSH, cron and kernel module changes?" || return $?; txn_begin "audit rules" || return 1; local w; { echo "## Managed by AllSet - VPS"; for w in "/etc/passwd wa identity" "/etc/shadow wa identity" "/etc/group wa identity" "/etc/sudoers wa privilege" "/etc/sudoers.d wa privilege" "/etc/ssh/sshd_config wa sshd" "/etc/ssh/sshd_config.d wa sshd" "/etc/crontab wa cron" "/etc/cron.d wa cron" "/etc/systemd/system wa systemd" "/root/.ssh wa rootkey"; do read -r a b c <<<"$w"; [[ -e $a ]] && echo "-w $a -p $b -k $c"; done; echo "-a always,exit -F arch=b64 -S init_module,finit_module,delete_module -k modules"; } | put_file /etc/audit/rules.d/60-allset.rules 0640 || return 1; if has augenrules; then txn_undo augenrules --load; run_quiet augenrules --load || return 1; fi; txn_commit; ((DRY_RUN)) || cap auditctl -l | limit_lines 15; }
act_hard_aide() { has aide || { catalog_install aide || return $?; }; ((DRY_RUN)) && return 0; local db new; if compgen -G '/var/lib/aide/aide.db*' >/dev/null && ls /var/lib/aide/aide.db /var/lib/aide/aide.db.gz >/dev/null 2>&1; then title "Integrity check"; run aide --check $([[ -f /etc/aide/aide.conf ]] && echo --config=/etc/aide/aide.conf) | tail -n 40 || warn "Differences found, see above."; else confirm_action "Build the AIDE baseline now (CPU and disk intensive)?" || return $?; if has aideinit; then run aideinit -y -f; else run aide --init || return 1; fi; new=$(compgen -G '/var/lib/aide/aide.db.new*' | first_line); db=${new/.new/}; [[ -n $new ]] && run mv -n "$new" "$db"; ok "Baseline: $db. Copy it off this server, an intruder could change it here."; fi; }
act_hard_profile() {
  local l l2; choose l profile "Hardening profile" basic standard advanced strict custom || return $?
  if [[ $l == custom ]]; then info "Pick single measures from menu 10."; return 0; fi
  title "Profile: $l"; case $l in basic) plan basic "Changes|SSH sanity limits, safe sysctl values" "Compat|no known impact" "Benefit|closes trivial gaps" "Risk|very low" "Rollback|per step, menu 27" ;; standard) plan standard "Changes|basic + SSH keys only when safe, kernel info hiding, default-deny firewall, fail2ban" "Compat|unlisted public ports become unreachable" "Benefit|stops brute force and accidental exposure" "Risk|medium: check your ports first" "Rollback|timers for SSH and firewall" ;; advanced) plan advanced "Changes|standard + no root SSH, no agent forwarding, BPF limits, audit rules, account policy" "Compat|some debuggers and agents need exceptions" "Benefit|limits local privilege escalation" "Risk|medium" "Rollback|per step; BPF setting needs a reboot" ;; strict) plan strict "Changes|advanced + no TCP forwarding, kexec disabled, martian logging" "Compat|breaks SSH tunnels, IDE remotes and kdump" "Benefit|smallest attack surface" "Risk|high for shared or developer servers" "Rollback|per step; kexec setting needs a reboot" ;; esac
  confirm_action "Run this profile? Every step still shows its own plan and asks." || return $?; l2=$l
  local -A keep=(); local k; for k in "${!CLI_ARGS[@]}"; do keep[$k]=${CLI_ARGS[$k]}; done; CLI_ARGS[level]=$l2; [[ -n ${CLI_ARGS[ports]+x} ]] || { ((NON_INTERACTIVE)) && CLI_ARGS[ports]=$(listeners | awk '$2 !~ /^(127\.|::1)/ && ($3==80||$3==443) && $1=="tcp"{print $1"/"$3}' | sort -u | tr '\n' ' ' | sed 's/ $//'); [[ -n ${CLI_ARGS[ports]:-} ]] || { ((NON_INTERACTIVE)) && CLI_ARGS[ports]=none || unset 'CLI_ARGS[ports]'; }; }
  local s rc bad="" skip=""; local -a st=(act_hard_kernel); [[ $l != basic ]] && st+=(act_hard_fail2ban); [[ $l == advanced || $l == strict ]] && st+=(act_hard_accounts act_hard_audit_rules); [[ $l != basic ]] && st+=(act_fw_enable); has sshd && st+=(act_hard_ssh)
  for s in "${st[@]}"; do title "Step: ${s#act_}"; rc=0; "$s" || rc=$?; [[ -n $TXN_ID ]] && txn_abort; ((rc == E_CANCEL || rc == E_DENIED)) && skip+="${s#act_} "; ((rc != 0 && rc != E_CANCEL && rc != E_DENIED)) && bad+="${s#act_} "; done
  CLI_ARGS=(); for k in "${!keep[@]}"; do CLI_ARGS[$k]=${keep[$k]}; done; [[ -n $skip ]] && warn "Skipped: $skip"; [[ -n $bad ]] && { err "Failed: $bad"; return 1; }; ok "Profile $l processed."
}
act_hard_logins() { title "Login review"; has last && { cap last -n 15 -a | limit_lines 15; }; title "Failed logins by source (24h)"; if has journalctl; then cap journalctl -u ssh -u sshd -t sshd -t sshd-session --since -1d --no-pager; else cap cat /var/log/auth.log /var/log/secure; fi | grep -E 'Failed (password|publickey)|Invalid user' | grep -oE 'from [0-9a-fA-F.:]+' | sort | uniq -c | sort -rn | limit_lines 15 || note "None found."; title "Accepted logins (24h)"; if has journalctl; then cap journalctl -t sshd -t sshd-session --since -1d --no-pager | grep Accepted | tail -n 10 || note none; fi; return 0; }

###############################################################################
# SECTION 33. CERTIFICATES (MENU 17)
# EN: Inventory, inspection, key matching and renewal. Keys are never printed.
# ID: Inventaris, inspeksi, pencocokan key, dan renewal. Key tidak dicetak.
###############################################################################
act_tls_inventory() { local c e d n=0 rc=0; title "Certificates"; printf '  %-60s %-12s %s\n' FILE EXPIRES "DAYS LEFT"; while IFS= read -r c; do [[ -r $c ]] || continue; n=1; e=$(cap openssl x509 -noout -enddate -in "$c"); e=$(openssl_date_iso "${e#notAfter=}"); [[ -n $e ]] || continue; d=$(days_until "$e"); printf '  %-60s %-12s %s\n' "$c" "$e" "$d"; ((d < 10#${CFG[cert_warn_days]})) && { warn "Expires in $d days: $c"; rc=1; }; done < <(cert_files); ((n)) || note "none found"; return $rc; }
act_tls_file() { local c k=""; ask c cert "Certificate file" "" v_path || return $?; [[ -r $c ]] || { err "Not readable."; return 1; }; title "$c"; openssl x509 -noout -subject -issuer -dates -serial -fingerprint -sha256 -ext subjectAltName -in "$c" 2>/dev/null || openssl x509 -noout -subject -issuer -dates -in "$c" || return 1; kv "Chain length" "$(grep -c 'BEGIN CERT' "$c")"; if openssl verify -untrusted "$c" "$c" >/dev/null 2>&1; then ok "Chain verifies against the system trust store."; else warn "Chain does not verify against the system trust store: $(openssl verify -untrusted "$c" "$c" 2>&1 | grep -m1 error)"; fi; k=$(key_for_cert "$c"); [[ -r $k ]] || return 0; if cert_key_match "$c" "$k"; then ok "Matches $k (mode $(file_mode "$k"))"; else err "Does not match $k"; return 1; fi; }
act_tls_autorenew() { local t; [[ -d /etc/letsencrypt ]] || has certbot || { info "Certbot is not in use. Caddy renews by itself."; return 0; }; if [[ $INIT == systemd ]]; then for t in certbot.timer certbot-renew.timer snap.certbot.renew.timer; do if systemctl cat $t >/dev/null 2>&1; then systemctl is-active --quiet $t && { ok "$t is active."; break; }; run systemctl enable --now $t && ok "$t enabled."; break; fi; t=""; done; fi; if [[ -z ${t:-} || $INIT != systemd ]]; then if grep -rqs certbot /etc/cron.d /etc/periodic; then ok "Cron renewal exists."; elif [[ -d /etc/periodic/daily ]]; then txn_begin "certbot cron" && printf '#!/bin/sh\ncertbot renew -q\n' | put_file /etc/periodic/daily/allset-certbot 0755 && txn_commit; elif [[ -d /etc/cron.d ]]; then txn_begin "certbot cron" && echo '17 3,15 * * * root certbot renew -q' | put_file /etc/cron.d/allset-certbot 0644 && txn_commit; fi; fi; local w; w=$(web_running_id || true); if [[ $w == nginx || $w == apache ]] && [[ ! -e /etc/letsencrypt/renewal-hooks/deploy/allset-reload ]]; then txn_begin "certbot reload hook" || return 1; ((DRY_RUN)) || mkdir -p /etc/letsencrypt/renewal-hooks/deploy; cat_get $w; printf '#!/bin/sh\nfor s in %s; do systemctl reload "$s" 2>/dev/null || rc-service "$s" reload 2>/dev/null; done; true\n' "$CT_SVC" | put_file /etc/letsencrypt/renewal-hooks/deploy/allset-reload 0755 && txn_commit; fi; return 0; }
act_tls_renewtest() { has certbot || { err "Certbot is not installed."; return 1; }; confirm_action "Run 'certbot renew --dry-run' against the staging CA?" || return $?; run certbot renew --dry-run; }
act_tls_self() { local d; ask d domain "Name" "$(uname -n)" v_hostname || return $?; [[ -e /etc/allset-vps/tls/$d.crt ]] && { err "Exists already."; return 1; }; confirm_action "Create a self-signed certificate for $d?" || return $?; make_selfsigned "$d"; }

###############################################################################
# SECTION 34. MONITORING AND LOGS (MENU 14)
# EN: Metric endpoints are bound to loopback after installation.
# ID: Endpoint metrik diikat ke loopback setelah instalasi.
###############################################################################
act_mon_install() { local id; mapfile -t _ci < <(cat_ids monitoring); choose id software "Software" "${_ci[@]}" || return $?; [[ $FAMILY == rhel ]] && { ensure_epel || true; }; catalog_install "$id" || return $?; mon_localhost "$id"; }
mon_localhost() {
  local id=$1 f s v; case $id in node_exporter | prometheus | grafana | netdata) ;; *) return 0 ;; esac; ((DRY_RUN)) && { note "[dry-run] would bind $id to 127.0.0.1"; return 0; }; cat_get "$id"; s=$(svc_find $CT_SVC) || { warn "Service not found; check the bind address yourself."; return 0; }; sw_get "$id"; LISTEN_AT=-1; [[ $(port_scope "${SW_PORTS%% *}") == local* ]] && return 0; txn_begin "bind $id to localhost" || return 1
  case $id in
    node_exporter | prometheus) v="--web.listen-address=127.0.0.1:${SW_PORTS%% *}"; f=""; local x; for x in /etc/default/prometheus-node-exporter /etc/default/prometheus /etc/conf.d/prometheus-node-exporter /etc/conf.d/node-exporter /etc/conf.d/prometheus /etc/sysconfig/prometheus; do [[ $id == node_exporter && $x != *node* ]] && continue; [[ $id == prometheus && $x == *node* ]] && continue; [[ -f $x ]] && f=$x; done; if [[ -n $f ]] && grep -qE '^#?\s*ARGS=' "$f"; then x=$(awk -F'"' '/^ARGS=/{print $2}' "$f"); set_kv "$f" ARGS "\"$(trim "$x $v")\"" || return 1; elif [[ $INIT == systemd ]]; then x=$(systemctl cat "$s" | awk '/^ExecStart=/{sub(/^ExecStart=/,"");print;exit}'); [[ $x == *\\ ]] && { warn "Multi-line ExecStart: set $v manually."; txn_abort; return 0; }; printf '[Service]\nExecStart=\nExecStart=%s %s\n' "$x" "$v" | put_file "/etc/systemd/system/$s.service.d/60-allset.conf" 0644 || return 1; run systemctl daemon-reload; txn_undo systemctl daemon-reload; fi ;;
    grafana) awk '/^\[server\]/{print;print "http_addr = 127.0.0.1";next} /^;?http_addr *=/{next}{print}' /etc/grafana/grafana.ini | put_file /etc/grafana/grafana.ini || return 1 ;;
    netdata) f=/etc/netdata/netdata.conf; [[ -f $f ]] || return 0; { grep -vE '^\s*#?\s*bind (to|socket to IP)' $f | awk '{print} /^\[web\]/{print "    bind to = 127.0.0.1"; d=1} END{if(!d) print "[web]\n    bind to = 127.0.0.1"}'; } | put_file $f || return 1 ;;
  esac; db_restart_verify "$s" || return 1; sleep 2; LISTEN_AT=-1; v=$(port_scope "${SW_PORTS%% *}"); if [[ $v == public* ]]; then warn "$id still listens on $v. Restrict it in the firewall."; txn_abort; return 0; fi; ok "$id listens on ${v}."; txn_commit; note "Reach it through an SSH tunnel: ssh -L ${SW_PORTS%% *}:127.0.0.1:${SW_PORTS%% *} user@server"
}
act_mon_status() { title "Monitoring software"; catalog_status monitoring; title "Snapshot"; kv CPU "$(loadavg) load, $(cpu_count) CPUs"; kv RAM "$(mem_summary)"; kv Disk "$(disk_summary /)"; kv Processes "$(find /proc -maxdepth 1 -name '[0-9]*' | wc -l)"; }
act_mon_thresholds() { title "Threshold check"; findings_reset; storage_checks; operations_audit; show_summary; local n; n=$(($(count_findings status FAIL) + $(count_findings status WARN))); ((n == 0)); }
act_mon_journal() { local p n; if has journalctl; then choose p priority "Priority" err warning info || return $?; ask n lines "Lines" 50 v_int || return $?; cap journalctl -p "$p" -b -n "$n" --no-pager -o short-iso | redact; else cap tail -n 50 /var/log/messages | redact; fi; }
act_mon_topweb() { local f; f=$(find /var/log/nginx /var/log/apache2 /var/log/httpd -name '*access*log' -size +0 2>/dev/null | first_line); [[ -n $f ]] || { info "No access log."; return 0; }; title "$f (last 20000 lines)"; tail -n 20000 "$f" | awk '{ip[$1]++;c[$9]++;p[$7]++} END{for(i in ip)print "ip",ip[i],i;for(i in c)print "status",c[i],i;for(i in p)print "path",p[i],i}' | sort -k1,1 -k2,2nr | awk 'c[$1]++<8{printf "  %-8s %8s  %s\n",$1,$2,substr($3,1,90)}'; }

###############################################################################
# SECTION 35. BACKUP AND RECOVERY (MENU 15)
# EN: An archive counts as valid only after a full read, checksum and a listing
#     comparison. Restores go to a new directory, never over live data.
# ID: Arsip dianggap valid hanya setelah dibaca penuh, checksum, dan listing.
#     Restore ke direktori baru, tidak pernah menimpa data aktif.
###############################################################################
comp_ext() { if has zstd; then echo zst; else echo gz; fi; }
backup_prune() { # keeps the newest archive per name regardless of age
  local d="${CFG[backup_dir]}/$1" f b; local -A newest=(); [[ -d $d ]] || return 0; for f in "$d"/*; do [[ $f == *.sha256 ]] && continue; b=$(basename "$f"); newest[${b%-????????-??????.*}]=$f; done; while IFS= read -r f; do b=$(basename "$f"); [[ ${newest[${b%-????????-??????.*}]:-} == "$f" ]] && continue; run rm -f -- "$f" "$f.sha256" && info "Retention: removed $b"; done < <(find "$d" -maxdepth 1 -type f -regextype posix-extended -regex '.*-[0-9]{8}-[0-9]{6}\..*' ! -name '*.sha256' -mtime "+${CFG[backup_retention]}" 2>/dev/null); return 0
}
file_backup() { # name path...
  local n=$1 f x rc=0; shift; x=$(comp_ext); while :; do printf -v f '%s/files/%s-%(%Y%m%d-%H%M%S)T.tar.%s' "${CFG[backup_dir]}" "$n" -1 "$x"; [[ -e $f ]] || break; sleep 1; done; ((DRY_RUN)) && { note "[dry-run] would archive $* to $f"; return 0; }; ( umask 077; mkdir -p -- "${CFG[backup_dir]}/files" ) || return 1; [[ -e $f ]] && { err "Backup exists: $f"; return 1; }
  local need free; need=$(cap du -scxk -- "$@" | tail -n1 | awk '{print $1+0}'); free=$(df -Pk "${CFG[backup_dir]}" | awk 'NR==2{print $4}'); ((free > need / 2 + 102400)) || { err "Not enough space: $(human_kb "$need") of data, $(human_kb "$free") free."; return 1; }
  ( umask 077; tar --exclude="${CFG[backup_dir]}" -cpf - -- "$@" 2>"$f.err" | if [[ $x == zst ]]; then zstd -q -T0; else gzip; fi >"$f.part" ) || rc=$?; if ((rc > 1)) || [[ ! -s $f.part ]]; then err "tar failed: $(tail -n 2 "$f.err")"; rm -f "$f.part" "$f.err"; return 1; fi; grep -q 'file changed as we read it' "$f.err" && warn "Some files changed during the backup."; rm -f "$f.err"; mv -- "$f.part" "$f"; (cd "${f%/*}" && umask 077 && sha256sum "${f##*/}" >"${f##*/}.sha256"); backup_verify "$f" || return 1; LAST_BACKUP=$f
}
tar_cat() { case $1 in *.zst) zstd -dcq -- "$1" ;; *.gz) gzip -dc -- "$1" ;; *) cat -- "$1" ;; esac; }
backup_verify() { local f=$1 n; [[ -r $f ]] || { err "Not readable: $f"; return 1; }; [[ -f $f.sha256 ]] || { err "No checksum file for $f."; return 1; }; (cd "${f%/*}" && sha256sum -c --quiet "${f##*/}.sha256" >/dev/null 2>&1) || { err "CHECKSUM MISMATCH: $f"; return 1; }; case $f in *.tar.*) n=$(tar_cat "$f" | tar -tf - 2>/dev/null | wc -l) || { err "Archive is damaged: $f"; return 1; } ;; *.sql.gz) gzip -t "$f" || return 1; n=1 ;; *) n=1 ;; esac; ((n > 0)) || { err "Archive is empty."; return 1; }; ok "Verified $f ($n entries, $(du -h "$f" | awk '{print $1}'))"; }
act_bak_config() { local -a p=(); local x; for x in /etc /root/.ssh /var/spool/cron /usr/local/etc; do [[ -e $x ]] && p+=("$x"); done; confirm_action "Archive ${p[*]} to ${CFG[backup_dir]}/files? It contains secrets and is stored with mode 600." || return $?; file_backup config "${p[@]}" && backup_prune files; }
act_bak_dir() { local p n; ask p path "Directory" /var/www v_path || return $?; [[ -d $p ]] || { err "Not a directory."; return 1; }; ask n name "Backup name" "$(basename "$p" | tr -c 'A-Za-z0-9\n' _)" v_ident || return $?; confirm_action "Archive $p?" || return $?; file_backup "$n" "$p" && backup_prune files; }
act_bak_list() { title "Backups in ${CFG[backup_dir]}"; cap find "${CFG[backup_dir]}/files" "${CFG[backup_dir]}/db" -type f ! -name '*.sha256' -exec ls -lh {} + | awk '{print "  " $5 "\t" $6, $7, $8 "\t" $NF}'; }
act_bak_verify() { local f bad=0 n=0; for f in "${CFG[backup_dir]}"/files/* "${CFG[backup_dir]}"/db/*; do [[ -f $f && $f != *.sha256 ]] || continue; n=$((n + 1)); backup_verify "$f" || bad=1; done; ((n)) || info "No backups."; return $bad; }
act_bak_restore() { local f d; act_bak_list; ask f file "Archive (full path)" "" v_path || return $?; [[ $f == *.tar.* ]] || { err "For database dumps use menu 04."; return 1; }; backup_verify "$f" || return 1; ask d target "Extract to a NEW directory" "/var/tmp/allset-restore-$(printf '%(%H%M%S)T' -1)" v_dirsafe || return $?; [[ -e $d ]] && { err "$d exists. AllSet restores only into new directories."; return 1; }; confirm_action "Extract into $d?" || return $?; run mkdir -m 0700 -p -- "$d" || return 1; ((DRY_RUN)) && return 0; tar_cat "$f" | tar -xpf - -C "$d" && ok "Extracted $(find "$d" -type f | wc -l) files to $d. Compare, then copy what you need."; }
act_bak_run() { local rc=0; file_backup config /etc || rc=1; [[ -d /var/www ]] && { file_backup www /var/www || rc=1; }; local e d; for e in $(db_engines_running); do for d in $(db_names "$e"); do db_dump "$e" "$d" || rc=1; done; done; backup_prune files; backup_prune db; if [[ -r $CONF_DIR/backup-remote ]]; then bak_sync || rc=1; fi; return $rc; }
act_bak_schedule() { local t f; ask t time "Time (HH:MM)" 02:30 v_time && choose f frequency "Frequency" daily weekly || return $?; plan "Scheduled backup" "Content|/etc, /var/www, all databases" "Target|${CFG[backup_dir]}, retention ${CFG[backup_retention]} days" "Remote|$([[ -r $CONF_DIR/backup-remote ]] && cat "$CONF_DIR/backup-remote" || echo 'none configured')"; confirm_action "Create?" || return $?; txn_begin "schedule backup" && schedule_job backup "$t" "$f" --non-interactive --yes --module backup.run && txn_commit; }
v_remote() { [[ $1 =~ ^[a-z_][a-z0-9_-]*@[A-Za-z0-9.-]+:/[A-Za-z0-9/._-]+$ ]]; }
bak_sync() { local r; read -r r <"$CONF_DIR/backup-remote"; v_remote "$r" || { err "Invalid remote."; return 1; }; need_tool rsync || return $?; run rsync -a --partial --timeout=60 --exclude=ops -e "ssh -o BatchMode=yes -o ConnectTimeout=15" "${CFG[backup_dir]}/" "$r/" && { ((DRY_RUN)) || ok "Synchronized to $r"; }; }
act_bak_remote() { local r; has rsync || need_tool rsync || return $?; ask r remote "Remote (user@host:/path)" "" v_remote || return $?; note "Key-based SSH login must already work. The archives are not encrypted; use Restic for untrusted storage."; confirm_action "Save $r and synchronize now?" || return $?; ((DRY_RUN)) && { note "[dry-run] would sync"; return 0; }; run ssh -o BatchMode=yes -o ConnectTimeout=15 "${r%%:*}" mkdir -p "${r#*:}" || { err "SSH key login failed (host key unknown or key missing)."; return 1; }; echo "$r" | atomic_write "$CONF_DIR/backup-remote" 0600 && bak_sync; }
act_bak_restic() { local a r p pf="$STATE_DIR/secrets/restic-password"; has restic || { catalog_install restic || return $?; }; choose a action "Restic" init backup check snapshots || return $?; v_repo() { v_path "$1" || [[ $1 =~ ^(sftp|s3|rest|b2|azure|gs|rclone):[A-Za-z0-9._@:/-]+$ ]]; }; ask r repo "Repository" "${CFG[backup_dir]}/restic" v_repo || return $?; if [[ $a == init ]]; then confirm_action "Create encrypted repository $r?" || return $?; [[ -s $pf ]] || { gen_secret 40 | save_secret restic-password || return 1; }; run restic -r "$r" --password-file "$pf" init && warn "Copy $pf to a safe place. Without it the backup cannot be decrypted."; return $?; fi; ((DRY_RUN)) || [[ -r $pf ]] || { err "Initialize first."; return 1; }; case $a in backup) ask p path "Path" /etc v_path || return $?; confirm_action "Back up $p?" || return $?; run restic -r "$r" --password-file "$pf" backup "$p" && run restic -r "$r" --password-file "$pf" check ;; check) run restic -r "$r" --password-file "$pf" check --read-data-subset=10% ;; snapshots) run restic -r "$r" --password-file "$pf" snapshots ;; esac; }
act_bak_dr() { local f="${CFG[report_dir]}/recovery-$(uname -n).md"; confirm_action "Write a recovery document to $f?" || return $?; ((DRY_RUN)) || mkdir -p -m 0700 "${CFG[report_dir]}"; { echo "# Recovery plan: $(uname -n)"; printf 'Generated %(%Y-%m-%d)T by AllSet - VPS\n\n' -1; echo "## System"; echo "- $OS_NAME, kernel $KERNEL, $ARCH"; echo "- Addresses: $(private_ips)"; echo "- Web: $(sw_group_summary web)"; echo "- Databases: $(sw_group_summary database)"; echo; echo "## Disks"; echo '```'; if has lsblk; then cap lsblk -f; fi; cap cat /etc/fstab; echo '```'; echo; echo "## Latest backups"; echo '```'; act_bak_list | tail -n +3; echo '```'; echo "Remote copy: $(cap cat "$CONF_DIR/backup-remote")"; echo; echo "## Steps"; echo "1. Install the same OS release and restore network access."; echo "2. Copy allset-vps.sh and the backup directory to the new server."; echo "3. Verify archives: \`bash allset-vps.sh --non-interactive --module backup.verify\`"; echo "4. Reinstall packages: compare with the list below."; echo "5. Extract the config archive to a new directory; copy files selectively, not all of /etc."; echo "6. Restore databases: menu 04, Restore."; echo "7. Run \`bash allset-vps.sh --health-check\`."; echo; echo "## Installed packages"; echo '```'; pkg_list; echo '```'; } | atomic_write "$f" 0600 && ok "Written. Keep a copy outside this server."; }

###############################################################################
# SECTION 36. APPLICATION DEPLOYMENT AND ROLE PRESETS (MENU 25)
# EN: Applications run as Compose projects from official images, published on
#     127.0.0.1 only; expose them through a reverse proxy with HTTPS.
# ID: Aplikasi berjalan sebagai project Compose dari image resmi, hanya di
#     127.0.0.1; buka lewat reverse proxy dengan HTTPS.
###############################################################################
readonly APPS="wordpress|8081|80|512|docker.io/library/wordpress:6|/var/www/html|mariadb
drupal|8082|80|512|docker.io/library/drupal:11|/opt/drupal/web/sites|mariadb
ghost|8083|2368|512|docker.io/library/ghost:6|/var/lib/ghost/content|mysql
nextcloud|8084|80|1024|docker.io/library/nextcloud:stable|/var/www/html|mariadb
gitea|8085|3000|256|docker.io/gitea/gitea:1|/data|sqlite
uptime-kuma|8086|3001|256|docker.io/louislam/uptime-kuma:2|/app/data|none
vaultwarden|8087|80|128|docker.io/vaultwarden/server:latest|/data|none
meilisearch|8088|7700|512|docker.io/getmeili/meilisearch:v1|/meili_data|none
gitlab|8089|80|8192|docker.io/gitlab/gitlab-ce:latest|/var/opt/gitlab|none"
app_get() { local l; while IFS= read -r l; do [[ $l == "$1|"* ]] && { IFS='|' read -r AP_ID AP_PORT AP_CPORT AP_RAM AP_IMG AP_VOL AP_DB <<<"$l"; return 0; }; done <<<"$APPS"; return 1; }
compose_cmd() { if docker compose version >/dev/null 2>&1; then echo "docker compose"; elif has docker-compose; then echo docker-compose; elif has podman-compose; then echo podman-compose; else return 1; fi; }
app_render() { # app domain
  local d=$2 url="https://$2"; echo "# Generated by AllSet - VPS (coded by sudo3rs)"; echo "services:"; echo "  app:"; echo "    image: $AP_IMG"; echo "    restart: unless-stopped"; echo "    ports: [\"127.0.0.1:$AP_PORT:$AP_CPORT\"]"; echo "    volumes: [\"app:$AP_VOL\"]"; echo "    security_opt: [\"no-new-privileges:true\"]"; echo "    mem_limit: $((AP_RAM * 2))m"; [[ $AP_DB == mariadb || $AP_DB == mysql ]] && printf '    depends_on:\n      db:\n        condition: service_healthy\n'
  case $1 in wordpress) printf '    environment:\n      WORDPRESS_DB_HOST: db\n      WORDPRESS_DB_USER: app\n      WORDPRESS_DB_PASSWORD: ${DB_PASSWORD}\n      WORDPRESS_DB_NAME: app\n' ;; ghost) printf '    environment:\n      url: %s\n      database__client: mysql\n      database__connection__host: db\n      database__connection__user: app\n      database__connection__password: ${DB_PASSWORD}\n      database__connection__database: app\n' "$url" ;; nextcloud) printf '    environment:\n      MYSQL_HOST: db\n      MYSQL_USER: app\n      MYSQL_PASSWORD: ${DB_PASSWORD}\n      MYSQL_DATABASE: app\n      NEXTCLOUD_TRUSTED_DOMAINS: %s\n      OVERWRITEPROTOCOL: https\n' "$d" ;; gitea) printf '    environment:\n      GITEA__server__ROOT_URL: %s/\n      GITEA__service__DISABLE_REGISTRATION: "true"\n' "$url" ;; vaultwarden) printf '    environment:\n      DOMAIN: %s\n      SIGNUPS_ALLOWED: "true"\n' "$url" ;; meilisearch) printf '    environment:\n      MEILI_ENV: production\n      MEILI_MASTER_KEY: ${APP_SECRET}\n' ;; gitlab) printf '    shm_size: 256m\n    environment:\n      GITLAB_OMNIBUS_CONFIG: "external_url '"'"'%s'"'"'; nginx['"'"'listen_port'"'"'] = 80; nginx['"'"'listen_https'"'"'] = false"\n' "$url" ;; esac
  case $AP_DB in mariadb) printf '  db:\n    image: docker.io/library/mariadb:11.8\n    restart: unless-stopped\n    environment:\n      MARIADB_DATABASE: app\n      MARIADB_USER: app\n      MARIADB_PASSWORD: ${DB_PASSWORD}\n      MARIADB_RANDOM_ROOT_PASSWORD: "1"\n    volumes: ["db:/var/lib/mysql"]\n    healthcheck:\n      test: ["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"]\n      interval: 10s\n      timeout: 5s\n      retries: 12\n' ;; mysql) printf '  db:\n    image: docker.io/library/mysql:8.4\n    restart: unless-stopped\n    environment:\n      MYSQL_DATABASE: app\n      MYSQL_USER: app\n      MYSQL_PASSWORD: ${DB_PASSWORD}\n      MYSQL_RANDOM_ROOT_PASSWORD: "1"\n    volumes: ["db:/var/lib/mysql"]\n    healthcheck:\n      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -uapp -p$$MYSQL_PASSWORD"]\n      interval: 10s\n      timeout: 5s\n      retries: 18\n' ;; esac
  echo "volumes:"; echo "  app: {}"; [[ $AP_DB == mariadb || $AP_DB == mysql ]] && echo "  db: {}"; return 0
}
act_app_deploy() {
  local a d dir cc i; choose a app "Application" wordpress drupal ghost nextcloud gitea uptime-kuma vaultwarden meilisearch gitlab || return $?; app_get "$a"; ask d domain "Public domain" "" v_domain || return $?; dir=/opt/allset-apps/$a; [[ -e $dir ]] && { err "$dir exists; an existing application is never overwritten."; return 1; }; cc=$(compose_cmd) || { ((DRY_RUN)) && cc="docker compose" || { err "Docker with Compose is required (menu 06)."; return 1; }; }
  i=$(($(mem_kb MemAvailable) / 1024)); [[ $(port_scope "$AP_PORT") == none* ]] || { err "Port $AP_PORT is in use."; return 1; }; ((i < AP_RAM)) && { [[ $a == gitlab ]] && { err "GitLab needs about 8 GiB of free RAM; $i MiB available."; return "$E_DENIED"; }; warn "Only $i MiB RAM available, $AP_RAM MiB recommended."; }
  plan "Deploy $a" "Image|$AP_IMG" "Database|$AP_DB" "Directory|$dir" "Address|127.0.0.1:$AP_PORT (not public)" "Backup|volumes ${a}_app$([[ $AP_DB == m* ]] && echo ", ${a}_db") are not covered by menu 15 automatically"; confirm_action "Deploy?" || return $?; ((DRY_RUN)) && { app_render "$a" "$d"; return 0; }
  ( umask 077; mkdir -p /opt/allset-apps && mkdir "$dir" ) || return 1; app_render "$a" "$d" | atomic_write "$dir/compose.yaml" 0600 && printf 'DB_PASSWORD=%s\nAPP_SECRET=%s\n' "$(gen_secret 32)" "$(gen_secret 32)" | atomic_write "$dir/.env" 0600 || return 1; (cd "$dir" && $cc config -q && run $cc -p "$a" up -d) || { err "Deployment failed. Files are in $dir."; return 1; }
  info "Waiting for the application..."; for ((i = 0; i < 36; i++)); do sleep 5; has curl && [[ $(curl -s -o /dev/null -w '%{http_code}' --max-time 4 "http://127.0.0.1:$AP_PORT/" || true) =~ ^[2-4][0-9][0-9]$ ]] && { ok "$a answers on 127.0.0.1:$AP_PORT."; note "Next: menu 18, reverse proxy $d -> 127.0.0.1:$AP_PORT, then Enable HTTPS. Finish the first-run setup before making it public."; [[ $a == vaultwarden ]] && warn "Sign-ups are open. Set SIGNUPS_ALLOWED to \"false\" in $dir/compose.yaml after creating your account."; return 0; }; done; err "No HTTP answer after 3 minutes: cd $dir && $cc logs"; return 1
}
act_app_php() { local f d; choose f framework "Framework" laravel symfony || return $?; has composer && has php || { err "Install PHP and Composer first (menu 05)."; return 1; }; ask d path "New project directory" "/var/www/$f" v_dirsafe || return $?; [[ -e $d ]] && { err "$d exists; not overwriting."; return 1; }; local u=www-data; id -u $u >/dev/null 2>&1 || u=$(id -u nginx >/dev/null 2>&1 && echo nginx || echo apache); confirm_action "Create a $f project in $d owned by $u?" || return $?; local pkg=laravel/laravel; [[ $f == symfony ]] && pkg=symfony/skeleton; run install -d -o "$u" -g "$(id -gn "$u" 2>/dev/null || echo root)" "$d" && run runuser -u "$u" -- env COMPOSER_HOME="$d/.composer" composer create-project --no-interaction "$pkg" "$d" && ok "Created. Use $d/public as web root (menu 03, profile php), then set APP_ENV=production and APP_DEBUG=false."; }
act_app_status() { local d cc; title "AllSet applications"; cc=$(compose_cmd) || { info "No Compose."; return 0; }; for d in /opt/allset-apps/*/; do d=${d%/}; say "  ${d##*/}"; (cd "$d" && cap $cc -p "${d##*/}" ps); app_get "${d##*/}" && kv Local "$(tcp_probe 127.0.0.1 "$AP_PORT" 3 && echo reachable || echo "$TCP_RESULT")"; done; return 0; }

# role|title|catalog ids|ports|RAM|security note
readonly ROLES="general|General Purpose VPS|git fail2ban||512|SSH only
lemp|LEMP Stack|nginx mariadb php certbot|tcp/80 tcp/443|1024|Database stays on localhost
lamp|LAMP Stack|apache mariadb php certbot|tcp/80 tcp/443|1024|Database stays on localhost
php|PHP Application Server|nginx php composer redis certbot|tcp/80 tcp/443|1024|Redis stays on localhost
nodejs|Node.js Application Server|nginx nodejs certbot|tcp/80 tcp/443|1024|Run apps as a non-root service behind nginx
python|Python Application Server|nginx python supervisor certbot|tcp/80 tcp/443|1024|Run apps in a venv as a non-root user
go|Go Application Server|nginx golang certbot|tcp/80 tcp/443|1024|Prefer building elsewhere, deploy the binary
java|Java Application Server|nginx java certbot|tcp/80 tcp/443|2048|Bind the JVM service to localhost
docker|Docker Host|docker|tcp/80 tcp/443|1024|Published ports bypass host input rules
k8s|Kubernetes Worker Preparation|containerd kubeadm|tcp/10250 udp/8472|2048|Restrict 10250 and 8472 to cluster nodes; no join is performed
database|Database Server|postgresql restic||2048|No public port; allow client networks explicitly
mail|Mail Server|postfix dovecot rspamd certbot|tcp/25 tcp/465 tcp/587 tcp/993|2048|Needs PTR, SPF, DKIM, DMARC and an open port 25
dns|DNS Server|bind|tcp/53 udp/53|512|Authoritative only, no public recursion
proxy|Reverse Proxy Server|nginx certbot|tcp/80 tcp/443|512|Forward only to known backends
vpn|VPN Server|wireguard|udp/51820|256|Enables IP forwarding after the server is created
monitoring|Monitoring Server|prometheus node_exporter grafana||2048|Endpoints stay on localhost
backup|Backup Server|restic borg rsync||512|Clients connect over SSH with restricted keys
security|Security Monitoring Server|auditd aide lynis crowdsec||2048|Detection tools do not prove absence of compromise
cicd|CI/CD Runner|docker git buildtools||2048|Jobs can control Docker, which equals root; use a dedicated host
git|Git Server|git nginx certbot|tcp/80 tcp/443|1024|Deploy Gitea from the application menu
files|File Server|samba nfs||1024|Do not expose SMB or NFS to the internet
dev|Development Server|git buildtools cmake python nodejs tmux||2048|Not for production workloads
custom|Custom Profile||||Choose software yourself"
act_role() {
  local id l rid rt rs rp rm rn s bad="" x; mapfile -t _r < <(cut -d'|' -f1 <<<"$ROLES"); ((NON_INTERACTIVE)) || { title "Server roles"; awk -F'|' '{printf "   %-12s %s\n",$1,$2}' <<<"$ROLES"; }; choose id role "Role" "${_r[@]}" || return $?; l=$(awk -F'|' -v r="$id" '$1==r' <<<"$ROLES"); IFS='|' read -r rid rt rs rp rm rn <<<"$l"
  v_ids() { local i; for i in $1; do cat_get "$i" || v_name "$i" || return 1; done; }; if [[ $id == custom ]]; then note "Catalog: $(cat_ids all | tr '\n' ' ' | fold -sw 90)"; ask rs software "Software ids" "" v_ids || return $?; ask rp ports "Public ports (tcp/80 ...) or none" none v_any || return $?; [[ $rp == none ]] && rp=""; fi
  plan "Role: $rt" "Software|$rs" "Packages|$(for s in $rs; do printf '%s ' "$(pkg_name "$s")"; done)" "Ports|${rp:-none public} plus SSH" "RAM|${rm:-?} MiB recommended, $(($(mem_kb MemTotal) / 1024)) MiB present" "Security|$rn" "Flow|every component asks for approval and existing services are kept"; confirm_action "Start this role?" || return $?
  local i=0 n rc; n=$(wc -w <<<"$rs"); for s in $rs; do i=$((i + 1)); progress_display $i "$n" "$s"; rc=0; if cat_get "$s"; then catalog_install "$s" || rc=$?; else pkg_install "$s" || rc=$?; fi; ((rc == 0 || rc == E_CANCEL)) || bad+="$s "; [[ -n $TXN_ID ]] && txn_abort; [[ $s == node_exporter || $s == prometheus || $s == grafana ]] && ((rc == 0)) && { mon_localhost "$s" || bad+="$s-bind "; }; done
  if [[ $id == k8s ]]; then act_k8s_prep || true; fi
  if [[ -n $rp ]] || [[ $id != custom ]]; then fw_detect; if [[ $FW_ACTIVE == none ]]; then info "No firewall is active."; fw_guard && { fw_enable_with "$rp" || [[ $? == "$E_CANCEL" ]] || bad+="firewall "; }; elif [[ $FW_ACTIVE != unknown* && -n $rp ]]; then confirm_action "Allow $rp in $FW_ACTIVE?" && { txn_begin "role $id ports" && for x in $rp; do fw_rule allow "${x%/*}" "${x#*/}" any || { bad+="fw:$x "; txn_abort; break; }; done; [[ -n $TXN_ID ]] && txn_commit; }; fi; fi
  [[ -z $bad ]] || { err "Not completed: $bad"; return 1; }; ok "Role '$rt' processed."
}

###############################################################################
# SECTION 37. GUIDED TROUBLESHOOTING (MENU 24)
# EN: Each workflow gathers evidence, ranks causes (weight 0-100), prints the
#     root cause, and offers only safe, confirmed fixes followed by a re-check.
# ID: Tiap workflow mengumpulkan bukti, memberi peringkat penyebab (bobot
#     0-100), menampilkan akar masalah, dan hanya menawarkan perbaikan aman
#     dengan konfirmasi, diikuti pemeriksaan ulang.
###############################################################################
T_W=() T_C=() T_R=() T_F=()
t_reset() { T_W=() T_C=() T_R=() T_F=(); }
# cause WEIGHT "cause" "recommendation" ["fix command function + args"]
cause() { T_W+=("$1"); T_C+=("$2"); T_R+=("$3"); T_F+=("${4:-}"); }
evid() { printf '  %s%-8s%s %-26s %s\n' "$(case $1 in PASS) echo "$C_G" ;; FAIL) echo "$C_R" ;; WARN) echo "$C_Y" ;; *) echo "$C_D" ;; esac)" "$1" "$C_0" "$2" "$3"; }
t_result() { # recheck-function args
  local i best=-1 order rc; if ((${#T_W[@]} == 0)); then printf '\n%sROOT CAUSE:%s none found by these checks.\n' "$C_W" "$C_0"; note "If the problem continues, it is probably upstream: provider firewall, remote side, or the application itself."; t_report; return 0; fi
  order=$(for i in "${!T_W[@]}"; do echo "${T_W[$i]} $i"; done | sort -rn | awk '{print $2}'); best=${order%%$'\n'*}
  printf '\n%sROOT CAUSE (most probable):%s\n  %s\n%sRECOMMENDATION:%s\n  %s\n' "$C_W" "$C_0" "${T_C[$best]}" "$C_W" "$C_0" "${T_R[$best]}"
  if ((${#T_W[@]} > 1)); then say "Other possible causes, ranked:"; for i in $order; do [[ $i == "$best" ]] || printf '  (%s) %s -> %s\n' "${T_W[$i]}" "${T_C[$i]}" "${T_R[$i]}"; done; fi; t_report
  for i in $order; do [[ -n ${T_F[$i]} ]] || continue; printf '%sREMEDIATION available:%s %s\n' "$C_W" "$C_0" "${T_F[$i]}"; if ((!IS_ROOT || READ_ONLY)); then note "Needs root and write mode."; return 0; fi; confirm_action "Run it now?" || return 0; read -ra _fx <<<"${T_F[$i]}"; rc=0; "${_fx[@]}" || rc=$?; [[ -n $TXN_ID ]] && txn_abort; ((rc == 0)) || { err "Remediation failed."; return 1; }; if [[ $# -gt 0 ]] && ((!DRY_RUN)); then LISTEN_AT=-1; if "$@"; then ok "Validation passed: the check now succeeds."; else warn "Validation failed: the problem is not solved yet."; fi; fi; return 0; done; return 0
}
t_report() { ((READ_ONLY || DRY_RUN || !IS_ROOT)) && return 0; local f i; printf -v f '%s/troubleshoot-%(%Y%m%d-%H%M%S)T.txt' "${CFG[report_dir]}" -1; mkdir -p -m 0700 -- "${CFG[report_dir]}" 2>/dev/null || return 0; { echo "AllSet - VPS troubleshooting report: ${BREADCRUMB}"; for i in "${!T_W[@]}"; do printf '[%s] %s\n    %s\n' "${T_W[$i]}" "${T_C[$i]}" "${T_R[$i]}"; done; } | redact >"$f"; chmod 600 "$f"; note "Report: $f"; }
fix_start() { svc restart "$1" && sleep 1 && svc_active "$1"; }
fix_fw_open() { fw_guard && txn_begin "troubleshooting: allow $1/$2" && fw_rule allow "$1" "$2" any && txn_commit; }
t_disk() { local p; p=$(disk_pct /); if ((${p:-0} >= 98)); then evid FAIL "Disk /" "$p% used"; cause 95 "The root filesystem is full ($p%)." "Free space: menu 23, or menu 19 to find large files."; else evid PASS "Disk /" "$p% used"; fi; }
# EN: Generic service triage: exists, running, valid config, recent errors.
# ID: Triase service umum: ada, berjalan, config valid, error terbaru.
t_service() { # known-id
  local s o rc=0 e; sw_get "$1" || return 1; if ! sw_installed; then evid FAIL "$1" "not installed"; cause 90 "$1 is not installed." "Install it from the matching menu."; return 1; fi; s=$(svc_find $SW_SVCS || true); if ((IS_ROOT)); then o=$(validate_config "$1") || rc=$?; if ((rc != 0 && rc != 99)); then evid FAIL "Configuration" "$(tail -n 2 <<<"$o" | tr '\n' ' ')"; cause 92 "$1 has an invalid configuration." "Fix the reported line. $(tail -n 1 <<<"$o")"; else evid PASS Configuration valid; fi; fi
  if [[ $(sw_state) == running ]]; then evid PASS Service "$1 is running"; return 0; fi; evid FAIL Service "$1 is not running"; e=$([[ -n $s ]] && svc_logs "$s" 6 | tail -n 4 || true); [[ -n $e ]] && say "$(sed 's/^/           /' <<<"$e")"; [[ $e == *"ddress already in use"* ]] && cause 94 "Another process already uses the port of $1." "Find it in menu 13, Exposed services, and stop or move one of them."; cause 85 "$1 is not running." "Start it and read its log." "$([[ -n $s && $rc -ne 1 ]] && echo "fix_start $s")"; return 1
}
t_ports() { # proto port...
  local t=$1 p sc a st; shift; for p in "$@"; do read -r sc a <<<"$(port_scope "$p" "$t")"; case $sc in none) evid WARN "Port $p" "not listening" ;; local) evid FAIL "Port $p" "listens on $a only"; cause 88 "The service listens only on $a:$p." "Review the listen directive and bind it to the intended interface." ;; public) evid PASS "Port $p" "listens on $a"; st=$(fw_state "$p" "$t"); case $st in blocked) evid FAIL "Firewall $p" "$FW_ACTIVE blocks it"; cause 90 "The host firewall ($FW_ACTIVE) blocks $t/$p." "Allow the port." "fix_fw_open $t $p" ;; allowed) evid PASS "Firewall $p" "$FW_ACTIVE allows it" ;; *) evid UNKNOWN "Firewall $p" "rules not interpretable ($FW_ACTIVE)" ;; esac ;; esac; done
}
t_domain() { local d=$1 a; a=$(resolve_a "$d" | tr '\n' ' '); if [[ -z $a ]]; then evid FAIL DNS "$d does not resolve"; cause 93 "$d does not resolve." "Create the A/AAAA record or fix the resolver."; return 1; fi; load_public_ips; if [[ -n $PUB4 && " $a " != *" $PUB4 "* ]]; then evid WARN DNS "$d -> $a, this server is $PUB4"; cause 60 "$d points to $a, not to this server ($PUB4)." "Correct if a CDN or proxy is in front; otherwise update DNS."; else evid PASS DNS "$d -> $a"; fi; }
t_header() { title "Troubleshooting: $1"; t_reset; fw_detect; }
recheck_http() { [[ $(curl -ks -o /dev/null -w '%{http_code}' --max-time 6 "http://127.0.0.1/" || true) =~ ^[2-4] ]]; }
act_ts_web() {
  local d w c h t; ask d domain "Domain (or none)" none v_hostname || return $?; t_header "website unavailable"; w=$(web_running_id || echo ""); [[ -n $w ]] || { evid FAIL "Web server" "none installed"; cause 95 "No supported web server is installed." "Install one in menu 03."; t_result; return 0; }
  t_service "$w" || true; t_ports tcp 80 443; [[ $(port_scope 80) == none* && $(port_scope 443) == none* ]] && [[ $(sw_state) == running ]] && cause 87 "$w runs but listens on neither 80 nor 443." "Check the listen directives and the enabled sites."; t_disk
  if [[ $d != none ]]; then t_domain "$d" || true; for h in http https; do [[ $h == https ]] && t=443 || t=80; [[ $(port_scope $t) == none* ]] && continue; c=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$d:$t:127.0.0.1" "$h://$d/" || true); if [[ $c =~ ^[23] ]]; then evid PASS "$h locally" "HTTP $c"; else evid FAIL "$h locally" "HTTP $c"; t_http_code "$c" "$w"; fi; done; if [[ $(port_scope 443) != none* ]]; then t_tls_local "$d"; fi; fi
  if ((IS_ROOT)); then h=$(tail -qn 40 /var/log/nginx/error.log /var/log/nginx/*.error.log /var/log/apache2/error.log /var/log/httpd/error_log 2>/dev/null | grep -E 'crit|emerg|\[error\]|denied' | tail -n 3 || true); [[ -n $h ]] && { evid WARN "Error log" ""; redact <<<"$h" | cut -c1-220 | sed 's/^/           /'; }; fi; t_result recheck_http
}
t_upstreams() { local b seen=" " src; src=$({ cap nginx -T; cap cat /etc/haproxy/haproxy.cfg /etc/apache2/sites-enabled/*.conf /etc/httpd/conf.d/*.conf; } | grep -vE '^\s*#' || true); for b in $(grep -oE '(proxy_pass +https?://|^\s*server +|BalancerMember +http://|ProxyPass +\S+ +http://)[A-Za-z0-9._-]*[: ]*[A-Za-z0-9._-]*:[0-9]+' <<<"$src" | grep -oE '[A-Za-z0-9._-]+:[0-9]+$' | sort -u); do [[ $seen == *" $b "* ]] && continue; seen+="$b "; if tcp_probe "${b%:*}" "${b##*:}" 3; then evid PASS "Upstream $b" "accepts TCP"; else evid FAIL "Upstream $b" "$TCP_RESULT"; cause 91 "Upstream $b is not reachable ($TCP_RESULT)." "Start the application behind it. $(tcp_explain "$TCP_RESULT")"; fi; done; for b in $(grep -oE 'fastcgi_pass +unix:[^;]+' <<<"$src" | sed 's/.*unix://' | sort -u); do if [[ -S $b ]]; then evid PASS "PHP socket" "$b"; else evid FAIL "PHP socket" "$b missing"; local s; s=$(fpm_svc || true); cause 92 "The PHP-FPM socket $b does not exist." "Start PHP-FPM or correct fastcgi_pass." "${s:+fix_start $s}"; fi; done; }
t_http_code() { case $1 in 502) t_upstreams; ((${#T_W[@]})) || cause 70 "The upstream closed the connection or sent an invalid answer (502)." "Read the application log; check for crashes and SELinux denials (httpd_can_network_connect)." ;; 503) t_upstreams; cause 55 "The service is overloaded, in maintenance mode, or a limit was hit (503)." "Check rate limits, worker counts and the application's maintenance flag." ;; 504) t_upstreams; cause 72 "The upstream accepts connections but answers too slowly (504)." "Profile the application and its database before raising timeouts." ;; 403) cause 65 "Access is denied (403)." "Check file permissions, the index file and deny rules." ;; 404) cause 40 "The content was not found (404)." "Check the document root." ;; 5*) cause 60 "The application fails internally ($1)." "Read the application log." ;; 000) cause 75 "No HTTP answer from the local server." "Check that it listens on this port and that TLS is configured." ;; esac; }
act_ts_http5xx() { local u c; ask u url "Failing URL" "http://127.0.0.1/" v_url || return $?; t_header "HTTP 502/503/504"; c=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 65 -- "$u" || true); evid "$([[ $c =~ ^[23] ]] && echo PASS || echo FAIL)" "$u" "HTTP $c"; if [[ $c =~ ^[23] ]]; then t_upstreams; else t_http_code "$c"; fi; kv Load "$(loadavg)"; kv Memory "$(mem_summary)"; t_disk; t_result; }
t_tls_local() { local d=$1; tls_inspect 127.0.0.1 443 "$d" || { evid FAIL TLS "$TLS_ERR"; cause 80 "The TLS handshake fails: $TLS_ERR" "Check certificate paths and the 443 listener."; return 0; }; if ((TLS_DAYS < 0)); then evid FAIL Certificate "expired $TLS_END"; cause 94 "The certificate expired on $TLS_END." "Renew it (menu 17)." "$(has certbot && echo 'run certbot renew')"; elif [[ $TLS_HOSTOK == no ]]; then evid FAIL Certificate "does not cover $d"; cause 90 "The certificate does not cover $d (subject $TLS_SUBJECT)." "Issue one that includes $d, and check which virtual host answers."; elif ((TLS_SELF)); then evid WARN Certificate self-signed; cause 70 "The certificate is self-signed." "Use Let's Encrypt for public sites."; elif [[ $TLS_VERIFY != 0* ]]; then evid FAIL Chain "$TLS_VERIFY"; cause 85 "Certificate verification fails: $TLS_VERIFY" "Serve the full chain (fullchain.pem)."; else evid PASS Certificate "valid until $TLS_END"; fi; }
act_ts_tls() { local d; ask d domain "Domain" "" v_hostname || return $?; t_header "SSL certificate error"; t_domain "$d" || true; [[ $(port_scope 443) == none* ]] && { evid FAIL "Port 443" "not listening locally"; cause 80 "Nothing listens on 443." "Enable HTTPS (menu 03)."; } || t_tls_local "$d"; local y; y=$(date +%Y); ((y < 2026)) && cause 96 "The system clock is wrong ($(date))." "Fix NTP (menu 02)."; t_result; }
act_ts_ssh() { local p f; t_header "SSH connection failure"; t_service openssh || true; for p in $(ssh_ports); do t_ports tcp "$p"; tcp_probe 127.0.0.1 "$p" 3 && evid PASS "Local connect" "port $p" || evid FAIL "Local connect" "$TCP_RESULT"; done; if ((IS_ROOT)); then SSHD_T=$(sshd_effective); kv Settings "PermitRootLogin=$(sshd_val permitrootlogin) PasswordAuthentication=$(sshd_val passwordauthentication) AllowUsers=$(sshd_val allowusers)"; [[ $(sshd_val passwordauthentication) == no && -z $(admin_with_key yes) ]] && cause 90 "Password login is off and no admin account has a key." "Add a key (menu 20) before closing this session."; if has fail2ban-client; then f=$(cap fail2ban-client status sshd | awk -F: '/Banned IP/{print $2}'); [[ -n $(trim "$f") ]] && { evid WARN Fail2ban "banned:$f"; cause 65 "Fail2ban currently blocks addresses:$f" "If your IP is listed: fail2ban-client set sshd unbanip IP."; }; fi; for f in /root /home/*; do [[ -d $f/.ssh ]] && { p=$(file_mode "$f"); ((8#$p & 8#022)) && { evid FAIL Permissions "$f mode $p"; cause 85 "$f is writable by others, so sshd ignores its keys." "chmod go-w $f"; }; }; done; title "Recent SSH log"; { if has journalctl; then cap journalctl -t sshd -t sshd-session -n 8 --no-pager; else cap tail -n 8 /var/log/auth.log; fi; } | redact; fi; t_disk; t_result; }
act_ts_dns() { local s ok1=0 n=0; t_header "DNS resolution failure"; kv "resolv.conf" "$(cap readlink -f /etc/resolv.conf)"; for s in $(resolv_servers); do n=$((n + 1)); if has dig; then s="$s $(dns_rcode A "${CFG[dns_test_name]}" "$s")"; [[ $s == *NOERROR ]] && { evid PASS Resolver "$s"; ok1=1; } || evid FAIL Resolver "$s"; fi; done; ((n)) || cause 95 "No DNS server is configured." "Set resolvers (menu 02)." act_prep_dns; if [[ -n $(resolve_a "${CFG[dns_test_name]}") ]]; then evid PASS System "getent resolves"; else evid FAIL System "getent fails"; if tcp_probe 1.1.1.1 443; then cause 88 "The network works, but the configured resolvers do not answer." "Switch to working resolvers." act_prep_dns; else cause 90 "There is no internet connectivity ($TCP_RESULT); DNS is only a symptom." "Run the routing workflow."; fi; ((ok1)) && cause 80 "The resolver answers, but the system does not use it." "Check 'hosts:' in /etc/nsswitch.conf: $(cap awk '/^hosts:/' /etc/nsswitch.conf)"; fi; t_result recheck_dns; }
recheck_dns() { [[ -n $(resolve_a "${CFG[dns_test_name]}") ]]; }
act_ts_smtp() { local d; ask d domain "Sending domain" "" v_domain || return $?; t_header "SMTP delivery failure"; if has postconf; then t_service postfix || true; fi; if tcp_probe "${CFG[smtp_test_host]}" 25; then evid PASS "Outbound 25" open; else evid FAIL "Outbound 25" "$TCP_RESULT"; cause 93 "Outbound port 25 is blocked ($TCP_RESULT), usually by the provider." "Ask the provider to unblock it, or relay through port 587 (menu 07)."; fi; findings_reset; FINDINGS_LIVE=0; domain_audit "$d" default; FINDINGS_LIVE=1; local i; for i in "${!F_ID[@]}"; do evid "${F_STATUS[$i]}" "${F_ID[$i]}" "${F_TITLE[$i]}"; [[ ${F_STATUS[$i]} =~ ^(WARN|FAIL)$ && ${F_ID[$i]} == MAIL-00[4-7] ]] && cause "$([[ ${F_SEV[$i]} == high ]] && echo 80 || echo 60)" "${F_TITLE[$i]}." "${F_REC[$i]}"; done; ((IS_ROOT)) && has postqueue && { title "Deferred reasons"; cap postqueue -p | grep -oE '\(.*\)?' | sort | uniq -c | sort -rn | limit_lines 5; }; t_result; }
act_ts_db() { local e p; choose e engine "Engine" mariadb mysql postgresql redis mongodb || return $?; t_header "$e connection failure"; t_service $e || true; sw_get $e; p=$SW_PORTS; if [[ $(port_scope "$p") == local* ]]; then evid PASS "Port $p" "loopback only (secure default)"; cause 50 "$e accepts local connections only. Remote clients are refused by design." "For remote clients use a VPN/SSH tunnel, or menu 04, Bind address."; elif [[ $(port_scope "$p") == public* ]]; then t_ports tcp "$p"; else evid WARN "Port $p" "not listening; socket only?"; fi; case $e in mariadb | mysql) local a b; a=$(mysql_q "SHOW STATUS LIKE 'Threads_connected'" | awk '{print $2}'); b=$(mysql_q 'SELECT @@max_connections'); [[ -n $b ]] && { evid PASS Connections "$a of $b"; ((a * 10 >= b * 9)) && cause 85 "Connection limit nearly reached ($a of $b)." "Fix connection leaks or raise max_connections."; } ;; postgresql) local a b; a=$(pg_q 'SELECT count(*) FROM pg_stat_activity'); b=$(pg_q 'SHOW max_connections'); [[ -n $b ]] && { evid PASS Connections "$a of $b"; ((a * 10 >= b * 9)) && cause 85 "Connection limit nearly reached ($a of $b)." "Use a pooler or raise max_connections."; } ;; esac; t_disk; t_result; }
act_ts_docker() { t_header "Docker connectivity"; has dockerd || { cause 90 "Docker Engine is not installed." "Install it in menu 06."; t_result; return 0; }; if docker info >/dev/null 2>&1; then evid PASS Daemon responding; else evid FAIL Daemon "not reachable"; cause 90 "The Docker daemon is not running or not accessible." "Start it." "fix_start docker"; svc_logs docker 5; fi; local v; v=$(sysctl_get net.ipv4.ip_forward); [[ $v == 1 ]] && evid PASS ip_forward 1 || { evid FAIL ip_forward "$v"; cause 92 "IP forwarding is off; containers cannot reach the network." "Set net.ipv4.ip_forward=1." "sysctl_apply /etc/sysctl.d/70-allset-docker.conf ip_forward net.ipv4.ip_forward=1"; }; if has iptables && ((IS_ROOT)); then cap iptables -t nat -S | grep -q DOCKER && evid PASS "NAT rules" present || { evid FAIL "NAT rules" missing; cause 88 "Docker's NAT rules are missing, often after a firewall reload." "Restart Docker; running containers restart unless live-restore is on." "fix_start docker"; }; fi; [[ $(resolv_servers) == 127.* ]] && evid WARN DNS "host uses a loopback resolver; Docker substitutes public DNS"; t_result; }
act_ts_fw() { local p t; ask p port "Port that should be reachable" "" v_port && ask t proto "Protocol" tcp v_proto || return $?; t_header "firewall and port $p"; kv Firewall "$FW_ACTIVE"; t_ports "$t" "$p"; [[ $(port_scope "$p" "$t") == none* ]] && cause 90 "Nothing listens on $t/$p." "Start the service first; the firewall is not the problem."; ((${#T_W[@]})) || cause 50 "The host side looks correct." "Check the provider firewall / security group, which cannot be read from here. Test from outside with: nc -vz IP $p"; t_result; }
act_ts_cpu() { t_header "high CPU"; local c l; c=$(cpu_count); l=$(awk '{print int($1)}' /proc/loadavg); kv Load "$(loadavg) on $c CPUs"; act_proc_top; local s w; read -r w s <<<"$(awk '/^cpu /{print $6,$9}' /proc/stat; )"; sleep 2; read -r l s w <<<"$(awk -v w="$w" -v s="$s" '/^cpu /{print int($2),$9-s,$6-w}' /proc/stat)"; ((w > c * 40)) && cause 75 "Processes wait for disk I/O." "Run menu 19, Disk I/O."; ((s > c * 20)) && cause 80 "The hypervisor steals CPU time (noisy neighbour or CPU credits exhausted)." "Move the VPS, or change the plan."; if has ps; then read -r l s w <<<"$(cap ps -eo pcpu=,pid=,comm= --sort=-pcpu | first_line)"; [[ ${l%%.*} =~ ^[0-9]+$ ]] && ((${l%%.*} > 70)) && cause 78 "Process $w (PID $s) uses $l% CPU." "Inspect it in menu 21 before restarting or limiting it."; [[ $w =~ (xmrig|kdevtmpfsi|kinsing|minerd) ]] && cause 99 "$w is a known cryptominer name. The server is probably compromised." "Isolate the server and start incident response; do not only kill the process."; fi; t_result; }
act_ts_mem() { t_header "high memory"; kv RAM "$(mem_summary)"; kv Swap "$(swap_summary)"; local m l; m=$(mem_pct); if has ps; then title "Top consumers"; cap ps -eo rss=,pid=,comm= --sort=-rss | awk 'NR<=8{printf "  %8.1f MiB  %-8s %s\n",$1/1024,$2,$3}'; read -r l _ m2 <<<"$(cap ps -eo rss=,pid=,comm= --sort=-rss | first_line)"; ((m > 80)) && cause 75 "$m2 is the largest consumer ($((l / 1024)) MiB)." "Lower its cache/worker settings or set a systemd MemoryMax (menu 16)."; fi; if ((IS_ROOT)) && has journalctl; then l=$(cap journalctl -k -b --no-pager | grep -iE 'killed process' | tail -n 3 || true); [[ -n $l ]] && { evid FAIL "OOM killer" "$(cut -c1-200 <<<"$l")"; cause 90 "The kernel killed processes because memory ran out." "Add RAM or swap, or reduce limits."; }; fi; [[ $(mem_kb SwapTotal) == 0 && $m -gt 80 ]] && cause 60 "No swap is configured." "Add swap." act_sto_swap; ((m <= 80)) && note "Memory in cache is available to programs; $m% real use is not critical."; t_result; }
act_ts_disk() { local m p; t_header "disk full"; df -hP; while read -r p m; do ((p >= 90)) && cause "$p" "$m is $p% full." "Find large files (menu 19, Disk usage), then clean up."; done < <(cap df -P | awk 'NR>1 && $1 ~ /^\/dev/{sub(/%/,"",$5);print $5,$6}' | sort -u); while read -r p m; do ((p >= 90)) && cause 93 "$m has no free inodes ($p%)." "Delete directories with many small files."; done < <(cap df -Pi | awk 'NR>1 && $1 ~ /^\/dev/ && $5 ~ /%/{sub(/%/,"",$5);print $5,$6}'); title "Largest under /var"; cap du -xk -d 2 /var | sort -rn | awk 'NR<=8{printf "  %9.1f MiB  %s\n",$1/1024,$2}'; act_maint_estimate; ((${#T_W[@]})) && has journalctl && cause 40 "Logs may be reclaimable." "Vacuum the journal." act_maint_journal; t_result; }
act_ts_crash() { local s o rc=0; ask_service || return $?; s=$SVC_N; t_header "service $s"; if svc_active "$s"; then evid PASS State active; else evid FAIL State inactive; fi; if [[ $INIT == systemd ]]; then o=$(systemctl show -p Result,ExecMainStatus,NRestarts,ActiveState --value "$s" | tr '\n' ' '); kv "Result exit restarts state" "$o"; [[ $o == *oom-kill* ]] && cause 95 "$s was killed for exceeding memory." "Raise MemoryMax or fix the leak."; [[ $o == *start-limit-hit* ]] && cause 70 "Too many failed starts." "Fix the cause, then: systemctl reset-failed $s"; fi; o=$(svc_logs "$s" 25); title "Log"; tail -n 15 <<<"$o"; case $o in *"ddress already in use"*) cause 93 "The port is used by another process." "See menu 13, Exposed services." ;; esac; case $o in *"ermission denied"*) cause 85 "The service lacks permission for a file or port." "Check ownership and SELinux/AppArmor denials (menu 10)." ;; esac; case $o in *"No such file"*) cause 84 "A file or directory is missing." "See the log line above." ;; esac; case $o in *"o space left"*) cause 96 "The disk is full." "Run the disk workflow." ;; esac; case $o in *"yntax error"* | *"nvalid"*"onfig"*) cause 88 "The configuration has an error." "Fix the line named in the log." ;; esac; t_disk; svc_active "$s" || { ((${#T_W[@]})) || cause 50 "The service stopped without a recognized error." "Try to start it and watch the log." "fix_start $s"; }; t_result svc_active "$s"; }
act_ts_loss() { t_header "packet loss"; findings_reset; conn_basic; local i; for i in "${!F_ID[@]}"; do [[ ${F_STATUS[$i]} =~ ^(WARN|FAIL)$ && ${F_ID[$i]} =~ ^NET-00(2|3|4|8|9)$ ]] && cause "$([[ ${F_STATUS[$i]} == FAIL ]] && echo 85 || echo 65)" "${F_TITLE[$i]}." "${F_REC[$i]}"; done; if has mtr; then title "Path"; cap with_timeout 60 mtr -n -r -c 10 "${CFG[resolvers]%% *}"; fi; t_result; }
act_ts_route() { t_header "routing and IPv6"; local g d; g=$(default_gw -4); d=$(default_dev -4); [[ -n $g$d ]] && evid PASS "IPv4 default" "$g dev $d" || { evid FAIL "IPv4 default" none; cause 95 "No IPv4 default route." "Restore the gateway with the network manager used here ($(for x in NetworkManager systemd-networkd networking; do svc_active $x && echo -n "$x "; done))."; }; if tcp_probe 1.1.1.1 443; then evid PASS "IPv4 internet" ok; else evid FAIL "IPv4 internet" "$TCP_RESULT"; cause 80 "IPv4 traffic does not leave the server ($TCP_RESULT)." "Check egress firewall rules and the provider."; fi; d=$(default_dev -6); if [[ -z $d ]]; then evid WARN "IPv6 default" none; [[ $(sysctl_get net.ipv6.conf.all.disable_ipv6) == 1 ]] && cause 45 "IPv6 is disabled by sysctl." "Set net.ipv6.conf.all.disable_ipv6=0 if you want IPv6." || cause 40 "There is no IPv6 route." "Enable IPv6 at the provider. Not a fault on IPv4-only servers."; else evid PASS "IPv6 default" "dev $d"; tcp_probe 2606:4700:4700::1111 443 && evid PASS "IPv6 internet" ok || { evid FAIL "IPv6 internet" "$TCP_RESULT"; cause 75 "IPv6 has a route but no connectivity ($TCP_RESULT)." "Check accept_ra, the gateway (often fe80::1) and ICMPv6 filtering."; }; fi; has ip && { title Rules; cap ip rule; }; t_result; }
act_ts_pkg() { t_header "package installation failure"; t_disk; [[ -n $(resolve_a "${CFG[dns_test_name]}") ]] && evid PASS DNS ok || { evid FAIL DNS fails; cause 92 "DNS does not work, so repositories cannot be reached." "Run the DNS workflow."; }; local l h; case $PM in apt) if has fuser && fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; then evid WARN Lock "dpkg is in use"; cause 90 "Another apt/dpkg process is running (often unattended-upgrades)." "Wait for it. Never delete the lock file."; fi; [[ -n $(dpkg --audit 2>/dev/null) ]] && cause 88 "dpkg was interrupted." "Repair the package state." act_pkg_repair ;; dnf | yum) cap pgrep -x dnf >/dev/null && cause 80 "Another dnf process is running." "Wait for it." ;; esac; h=$(date +%Y); ((h < 2026)) && cause 94 "The system clock is wrong; signatures look invalid." "Fix NTP."; h=$(os_eol_date); [[ $h =~ ^2 ]] && (($(days_until "$h") < 0)) && { evid WARN "End of life" "$h"; cause 70 "This release is past end of life; its mirrors may be gone." "Upgrade the release."; }; if ((IS_ROOT)); then PKG_INDEX_FRESH=0; if ((DRY_RUN)); then :; else tmp_file; l=$TMP_OUT; if pkg_update_index >"$l" 2>&1; then evid PASS Repositories refreshed; else evid FAIL Repositories "refresh failed"; grep -iE 'err|fail|not signed|expired|404' "$l" | limit_lines 5; cause 86 "A repository cannot be refreshed." "$(grep -m1 -iE 'not signed|NO_PUBKEY|expired|404|Could not resolve' "$l" || echo 'See the messages above.')"; fi; fi; fi; t_result; }

###############################################################################
# SECTION 38. ROLLBACK, SCORE, REPORTS, SETTINGS (MENUS 27-30)
# EN: Operation history plus unified assessment and export.
# ID: Riwayat operasi serta penilaian terpadu dan ekspor.
###############################################################################
act_rb_list() { local d n=0; title "Operation history (${CFG[backup_dir]}/ops)"; printf '  %-20s %-12s %-6s %s\n' ID STATUS FILES DESCRIPTION; for d in "${CFG[backup_dir]}"/ops/*/; do d=${d%/}; n=1; printf '  %-20s %-12s %-6s %s\n' "${d##*/}" "$(cap cat "$d/status")" "$(cap wc -l <"$d/manifest.tsv")" "$(cap cat "$d/description")"; done; ((n)) || note none; }
ask_op() { local last; last=$(compgen -G "${CFG[backup_dir]}/ops/*" | sort | tail -n 1 || true); v_op() { [[ $1 =~ ^[0-9]{8}-[0-9]{6}-[0-9]+$ && -d ${CFG[backup_dir]}/ops/$1 ]]; }; ask OP operation "Operation ID" "${last##*/}" v_op; }
act_rb_show() { ask_op || return $?; local d="${CFG[backup_dir]}/ops/$OP" t p m o s n; title "$OP: $(cat "$d/description")"; kv Status "$(cat "$d/status")"; while IFS=$'\t' read -r t p m o s n; do printf '\n  %s  %s  mode=%s owner=%s sha256=%s\n' "$t" "$p" "$m" "$o" "${s:0:16}"; if [[ $t == file ]] && has diff; then { diff -u "$d/$n" "$p" 2>/dev/null || true; } | redact | limit_lines 40 | sed 's/^/    /'; elif [[ $t == new ]]; then note "created by this operation"; fi; done <"$d/manifest.tsv"; }
act_rb_undo() { act_rb_list; ask_op || return $?; rollback "$OP"; }
act_rb_last() { local d last=""; for d in "${CFG[backup_dir]}"/ops/*/; do [[ $(cap cat "${d}status") == applied ]] && last=$d; done; [[ -n $last ]] || { info "No operation to roll back."; return 0; }; last=${last%/}; rollback "${last##*/}"; }
act_rb_commit() { ask_op || return $?; commit_op "$OP"; }
act_rb_export() { local f; ask_op || return $?; f="${CFG[backup_dir]}/export-$OP.tar.gz"; [[ -e $f ]] && { err "$f exists."; return 1; }; run tar -czf "$f" -C "${CFG[backup_dir]}/ops" "$OP" && { ((DRY_RUN)) || { chmod 600 "$f"; ok "Exported $f (contains configuration, possibly secrets)."; }; }; }
act_rb_prune() { confirm_action "Delete finished operations older than ${CFG[backup_retention]} days?" || return $?; ((DRY_RUN)) && { note "[dry-run] would prune"; return 0; }; prune_ops; ok "Done."; }
act_score() { audit_wrap "Security and health assessment" score_body; }
score_body() { FINDINGS_LIVE=$VERBOSE; info "Running all checks..."; health_checks; FINDINGS_LIVE=1; show_scores; local s i n=0; title "Most important findings"; for s in critical high medium; do for i in "${!F_ID[@]}"; do [[ ${F_SEV[$i]} == "$s" && ${F_STATUS[$i]} =~ ^(WARN|FAIL)$ ]] && ((n < 15)) && { printf '  %-9s %-10s %s\n            %s\n' "$s" "${F_ID[$i]}" "${F_TITLE[$i]}" "${F_REC[$i]}"; n=$((n + 1)); }; done; done; ((n)) || ok "No finding of medium severity or higher."; }
report_collect() { # type
  findings_reset; load_exceptions; FINDINGS_LIVE=0; case $1 in connectivity) connectivity_check ;; misconfiguration) misconfiguration_scan ;; security) security_audit ;; firewall) firewall_audit; conn_firewall ;; tls) tls_audit ;; service) conn_services; systemd_audit ;; performance) operations_audit; storage_checks ;; backup) operations_audit; database_audit ;; inventory | installation) report_inventory ;; full) health_checks ;; *) return 1 ;; esac; FINDINGS_LIVE=1
}
report_inventory() { local l; while IFS= read -r l; do sw_parse "$l"; sw_installed && add_finding "INV-${SW_ID^^}" system PASS info "$SW_ID" "$SW_ID is $(sw_state)" "group=$SW_GROUP expected ports=$SW_PORTS"; done <<<"$KNOWN_SW"; while read -r a b c d; do [[ -n $c ]] && add_finding INV-PORT system PASS info "$a/$c" "Listening socket $a/$c on $b" "process=$d"; done < <(listeners); add_finding INV-PKG system PASS info "$PM" "$(cap pkg_list | wc -l) packages installed" "package manager $PM"; local o; for o in "${CFG[backup_dir]}"/ops/*/; do add_finding INV-OP system PASS info "$(basename "$o")" "AllSet operation: $(cap cat "$o/description")" "status=$(cap cat "$o/status")"; done; }
act_report() {
  local t f of=$FORMAT oo=$OUTPUT_FILE x; choose t type "Report" full inventory installation connectivity misconfiguration security firewall tls service performance backup && choose f format "Format" text json html || return $?; x=$f; [[ $f == text ]] && x=txt; FORMAT=$f; if [[ -z $OUTPUT_FILE ]]; then ( umask 077; mkdir -p -- "${CFG[report_dir]}" ) || return 1; printf -v OUTPUT_FILE '%s/%s-%(%Y%m%d-%H%M%S)T.%s' "${CFG[report_dir]}" "$t" -1 "$x"; fi; info "Collecting data..."; report_collect "$t"; report_emit "$t"; local rc=$?; FORMAT=$of OUTPUT_FILE=$oo; return $rc
}
act_set_show() { title "Settings ($CONF_FILE)"; local k; for k in $CFG_KEYS; do kv "$k" "${CFG[$k]}"; done; }
act_set_change() { local k v; if ((NON_INTERACTIVE)) || [[ -n ${CLI_ARGS[key]+x} ]]; then ask k key "Setting" "" v_name || return $?; else act_set_show; ask k key "Setting name" "" v_name || return $?; fi; [[ -n ${CFG[$k]+x} ]] || { err "Unknown setting: $k"; return 1; }; ask v value "New value" "${CFG[$k]}" v_any || return $?; cfg_valid "$k" "$v" || { err "Invalid value for $k."; return 1; }; CFG[$k]=$v; ((DRY_RUN)) || mkdir -p -m 0711 "$CONF_DIR"; save_config && { ((DRY_RUN)) || ok "Saved $k."; }; init_colors; [[ $k == dry_run ]] && { [[ $v == yes ]] && DRY_RUN=1 || DRY_RUN=0; }; [[ $k == verbose ]] && { [[ $v == yes ]] && VERBOSE=1 || VERBOSE=0; }; return 0; }
act_set_edit() { has "${CFG[editor]}" || { err "Editor ${CFG[editor]} not found."; return 1; }; [[ -f $CONF_FILE ]] || save_config || return 1; ((NON_INTERACTIVE)) && { err "Interactive only."; return 1; }; run "${CFG[editor]}" "$CONF_FILE" && load_config; }
act_set_toggle_dry() { DRY_RUN=$((1 - DRY_RUN)); info "Dry-run is now $( ((DRY_RUN)) && echo ON || echo off) for this session."; }
act_set_install() { local d=/usr/local/sbin/allset-vps; [[ $SELF_PATH == "$d" ]] && { ok "Already running from $d."; return 0; }; confirm_action "Install this script as $d?" || return $?; txn_begin "install allset-vps command" && put_file "$d" 0755 <"$SELF_PATH" && txn_commit; }

###############################################################################
# SECTION 39. ACTION REGISTRY AND MENUS
# EN: Single source of truth: the menus, --list-modules, --module and the
#     documentation all read this table. A menu entry cannot exist without a
#     function, and the test-suite verifies that.
# ID: Satu sumber kebenaran: menu, --list-modules, --module, dan dokumentasi
#     membaca tabel ini. Entri menu tidak bisa ada tanpa fungsi, dan
#     test-suite memverifikasinya.
###############################################################################
MENU_ORDER=() A_ORDER=()
declare -A MENU_TITLE=() A_PARENT=() A_MODE=() A_FN=() A_TITLE=()
menu() { MENU_ORDER+=("$1"); MENU_TITLE[$1]=$2; CUR_MENU=$1; }
CUR_MENU=""
# act ID MODE FUNCTION TITLE     MODE: ro (read-only) | rw (changes the system)
act() { A_ORDER+=("$1"); A_PARENT[$1]=$CUR_MENU; A_MODE[$1]=$2; A_FN[$1]=$3; A_TITLE[$1]=$4; }

register_actions() {
  menu 01 "System Information & Discovery"
  act sys.dashboard ro show_system_info "Dashboard"; act sys.hardware ro act_sys_hardware "Hardware discovery"; act sys.software ro act_sys_software "Software and service inventory"; act sys.packages ro act_sys_packages "Installed packages"; act sys.network ro act_sys_network "Network discovery"; act sys.cloud ro act_sys_cloud "Cloud / VPS provider diagnostics"; act sys.compat ro act_sys_compat "Compatibility matrix"
  menu 02 "Initial VPS Preparation"
  act prep.full rw act_prep_full "Guided base preparation"; act prep.status ro act_prep_status "Update, kernel and reboot status"; act prep.refresh rw act_prep_refresh "Refresh package index"; act prep.upgrade rw act_prep_upgrade "Upgrade all packages"; act prep.essentials rw act_prep_essentials "Install essential utilities"; act prep.hostname rw act_prep_hostname "Hostname and FQDN"; act prep.timezone rw act_prep_timezone "Timezone"; act prep.locale rw act_prep_locale "Locale"; act prep.ntp rw act_prep_ntp "Time synchronization"; act prep.dns rw act_prep_dns "DNS resolver"; act prep.ca rw act_prep_ca "CA certificates"; act prep.autoupdate rw act_prep_autoupdate "Automatic security updates"
  menu 03 "Web Server Installation & Configuration"
  act web.status ro act_web_status "Web server status"; act web.install rw act_web_install "Install a web server"; act web.site rw act_web_site "Create or regenerate a site (virtual host)"; act web.tls rw act_web_tls "Enable HTTPS for a site"; act web.sites ro act_web_list "List sites"; act web.unsite rw act_web_unsite "Disable a site"; act web.harden rw act_web_harden "Global hardening (version, signature)"; act web.perms ro act_web_perms "Web root permission review"; act web.logs ro act_web_logs "Site logs"; act web.audit ro act_mis_web "Audit web configuration"; act web.ctl rw act_web_ctl "Start, stop, reload, validate"; act web.remove rw act_web_remove "Remove a web server"
  menu 04 "Database Server Management"
  act db.status ro act_db_status "Status and health"; act db.install rw act_db_install "Install a database or cache"; act db.create rw act_db_create "Create database and user"; act db.bind rw act_db_bind "Bind address, port, connection limit"; act db.secure rw act_db_secure "Remove anonymous and remote root accounts (MySQL/MariaDB)"; act db.redispw rw act_db_redispw "Set Redis password"; act db.backup rw act_db_backup "Back up databases"; act db.restore rw act_db_restore "Restore a dump"; act db.sqlite rw act_db_sqlite "SQLite integrity check and backup"; act db.tune ro act_perf_db "Tuning advice"; act db.audit ro act_mis_db "Audit database configuration"; act db.ctl rw act_db_ctl "Service control and logs"; act db.remove rw act_db_remove "Remove a database server"
  menu 05 "Programming Runtime & Development Tools"
  act rt.status ro act_rt_status "Installed versions"; act rt.install rw act_rt_install "Install a runtime or tool"; act rt.php-check ro act_php_check "PHP configuration review"; act rt.php-tune rw act_php_tune "PHP production settings"; act rt.php-pool rw act_php_pool "Create PHP-FPM pool"; act rt.node-tools rw act_node_tools "pnpm, Yarn, PM2, Corepack"; act rt.py-tools rw act_py_tools "uv, Poetry, Gunicorn, Uvicorn"; act rt.py-venv rw act_py_venv "Create Python virtual environment"; act rt.app-service rw act_app_service "Run an application as a sandboxed service"
  menu 06 "Container & Virtualization Management"
  act ctr.status ro act_ctr_status "Status, images, networks, volumes"; act ctr.install rw act_ctr_install "Install runtime or orchestration tools"; act ctr.logs ro act_ctr_logs "Container logs"; act ctr.health ro act_ctr_health "Container health and usage"; act ctr.ctl rw act_ctr_ctl "Start, stop, restart a container"; act ctr.limits rw act_ctr_limits "Resource limits and restart policy"; act ctr.logrotate rw act_ctr_logrotate "Docker log rotation"; act ctr.clean rw act_ctr_clean "Clean up images and containers"; act ctr.net ro act_ctr_net "Container network and DNS diagnostics"; act ctr.audit ro act_ctr_audit "Container security audit"; act virt.status ro act_virt_status "KVM, libvirt, LXC, Incus, Proxmox status"; act k8s.check ro act_k8s_check "Kubernetes prerequisites and cluster state"; act k8s.prep rw act_k8s_prep "Prepare node for Kubernetes"
  menu 07 "Mail & SMTP Infrastructure"
  act mail.status ro act_mail_status "Mail service status"; act mail.install rw act_mail_install "Install mail software"; act mail.postfix rw act_mail_postfix "Configure Postfix (local, relay, server)"; act mail.dkim rw act_mail_dkim "Generate DKIM key and signing"; act mail.dns ro act_mis_domain "Check MX, SPF, DKIM, DMARC, PTR"; act mail.template ro act_mail_template "DNS record template"; act mail.diag ro act_mail_diag "SMTP connectivity, banner, relay test"; act mail.queue ro act_mail_queue "Queue and mail log"; act mail.send rw act_mail_send "Send a test message"; act mail.mailcow ro act_mail_mailcow "mailcow readiness check"
  menu 08 "DNS & Network Services"
  act dns.status ro act_dns_status "DNS service status and audit"; act dns.install rw act_dns_install "Install a DNS server"; act dns.unbound rw act_dns_unbound "Unbound local validating resolver"; act dns.dnsmasq rw act_dns_dnsmasq "dnsmasq local forwarder"; act dns.zone rw act_dns_zone "Create authoritative BIND zone"; act dns.lookup ro act_conn_dns "Record lookup and resolver comparison"; act dns.ctl rw act_dns_ctl "Service control and logs"; act vpn.status ro act_vpn_status "VPN status"; act vpn.install rw act_vpn_install "Install VPN software"; act vpn.wg-server rw act_wg_server "Create WireGuard server"; act vpn.wg-peer rw act_wg_peer "Add WireGuard peer"; act vpn.wg-unpeer rw act_wg_unpeer "Revoke WireGuard peer"
  menu 09 "Firewall & Network Protection"
  act fw.status ro act_fw_status "Status and rules"; act fw.enable rw act_fw_enable "Enable firewall (default-deny inbound)"; act fw.preset rw act_fw_preset "Enable with a service preset"; act fw.allow rw act_fw_allow "Allow a port"; act fw.limit rw act_fw_limit "Rate-limit a port"; act fw.deny rw act_fw_deny "Deny a port"; act fw.remove rw act_fw_remove "Remove an allow rule"; act fw.conflicts ro act_fw_conflicts "Conflict detection"; act fw.audit ro act_mis_fw "Audit firewall"; act fw.export rw act_fw_backup "Export current rules"
  menu 10 "Security Hardening"
  act hard.profile rw act_hard_profile "Apply a hardening profile"; act hard.ssh rw act_hard_ssh "Harden SSH (with rollback timer)"; act hard.allowusers rw act_hard_allowusers "Restrict SSH to named users"; act hard.kernel rw act_hard_kernel "Kernel sysctl hardening"; act hard.accounts rw act_hard_accounts "Password and umask policy"; act hard.mac rw act_hard_mac "SELinux / AppArmor status"; act hard.fail2ban rw act_hard_fail2ban "Fail2ban jail for SSH"; act hard.auditd rw act_hard_audit_rules "auditd rules"; act hard.aide rw act_hard_aide "AIDE baseline or check"; act hard.install rw act_hard_install "Install security tools"; act hard.logins ro act_hard_logins "Login and brute-force review"
  menu 11 "Connectivity & Network Diagnostics"
  act net.full ro act_conn_full "Full connectivity report"; act net.dns ro act_conn_dns "DNS diagnostics"; act net.tcp ro act_conn_tcp "TCP port test"; act net.udp ro act_conn_udp "UDP, NTP, SNMP diagnostics"; act net.http ro act_conn_http "HTTP / HTTPS diagnostics"; act net.tls ro act_conn_tls "TLS diagnostics"; act net.route ro act_conn_route "Routing and path"; act net.mtu ro act_conn_mtu "Path MTU"; act net.services ro act_conn_services "Local service connectivity"; act net.firewall ro act_conn_fwcorr "Firewall correlation"
  menu 12 "Misconfiguration Detection & Assessment"
  act mis.full ro act_mis_full "Full assessment"; act mis.ssh ro act_mis_ssh "SSH"; act mis.firewall ro act_mis_fw "Firewall"; act mis.web ro act_mis_web "Web server"; act mis.db ro act_mis_db "Database"; act mis.fs ro act_mis_fs "Filesystem"; act mis.accounts ro act_mis_acc "Accounts"; act mis.systemd ro act_mis_sysd "systemd services"; act mis.dns ro act_mis_dns "DNS service"; act mis.domain ro act_mis_domain "Public domain records"; act mis.tls ro act_mis_tls "TLS"; act mis.containers ro act_mis_ctr "Containers"; act mis.cloud ro act_mis_cloud "Cloud and VPS"; act mis.kernel ro act_mis_kernel "Kernel and MAC"; act mis.except rw act_mis_except "Accept a finding as exception"
  menu 13 "Vulnerability & Security Audit"
  act sec.audit ro act_sec_full "Security audit"; act sec.updates ro act_sec_updates "Patch and end-of-life status"; act sec.exposed ro act_sec_exposed "Exposed services"; act sec.integrity ro act_pkg_verify "Installed file integrity"; act sec.processes ro act_proc_suspicious "Process anomalies"; act sec.scanner rw act_sec_tool "Run Lynis, Trivy, OpenSCAP, ClamAV and others"
  menu 14 "Monitoring, Logging & Observability"
  act mon.status ro act_mon_status "Monitoring status"; act mon.install rw act_mon_install "Install monitoring (bound to localhost)"; act mon.thresholds ro act_mon_thresholds "Threshold check"; act mon.top ro act_proc_top "Top processes"; act mon.journal ro act_mon_journal "System log by priority"; act mon.logins ro act_hard_logins "Failed login monitoring"; act mon.web ro act_mon_topweb "Web access summary"; act mon.logrotate ro act_maint_logrotate "Log rotation check"; act mon.retention rw act_perf_journal "Journal retention"
  menu 15 "Backup & Disaster Recovery"
  act backup.run rw act_bak_run "Run full backup now (config, web, databases)"; act backup.config rw act_bak_config "Back up configuration"; act backup.dir rw act_bak_dir "Back up a directory"; act backup.db rw act_db_backup "Back up databases"; act backup.list ro act_bak_list "List backups"; act backup.verify ro act_bak_verify "Verify all backups"; act backup.restore rw act_bak_restore "Restore archive to a new directory"; act backup.schedule rw act_bak_schedule "Schedule backups"; act backup.remote rw act_bak_remote "Remote copy with rsync over SSH"; act backup.restic rw act_bak_restic "Encrypted backup with Restic"; act backup.plan rw act_bak_dr "Write recovery document"
  menu 16 "Performance & Resource Optimization"
  act perf.analyze ro act_perf_analyze "Analyze resources"; act perf.sysctl rw act_perf_sysctl "Kernel and TCP profile"; act perf.swap rw act_sto_swap "Create swap file"; act perf.zram rw act_perf_zram "Enable zram"; act perf.limits rw act_perf_limits "File descriptor limits"; act perf.service rw act_perf_svclimit "Limit a systemd service"; act perf.nginx rw act_perf_nginx "Nginx worker tuning"; act perf.db ro act_perf_db "Database tuning advice"; act perf.journal rw act_perf_journal "Journal size limit"
  menu 17 "SSL/TLS & Certificate Management"
  act tls.inventory ro act_tls_inventory "Certificate inventory and expiry"; act tls.inspect ro act_tls_file "Inspect a certificate file and key match"; act tls.remote ro act_conn_tls "Test a TLS endpoint"; act tls.issue rw act_web_tls "Issue certificate for a site"; act tls.autorenew rw act_tls_autorenew "Automatic renewal and reload hook"; act tls.renewtest rw act_tls_renewtest "Test renewal (staging)"; act tls.selfsigned rw act_tls_self "Create self-signed certificate"; act tls.audit ro act_mis_tls "Audit TLS"
  menu 18 "Reverse Proxy & Load Balancer"
  act proxy.site rw act_proxy_site "Reverse proxy / load balancer site (nginx, Apache, Caddy)"; act proxy.haproxy rw act_proxy_haproxy "HAProxy frontend and backend"; act proxy.check ro act_proxy_check "Upstream health"; act proxy.tls rw act_web_tls "Enable HTTPS"; act proxy.trouble ro act_ts_http5xx "Diagnose 502 / 503 / 504"
  menu 19 "Storage & Filesystem Management"
  act sto.overview ro act_sto_overview "Disks, usage, inodes, swap"; act sto.usage ro act_sto_usage "Find large directories and files"; act sto.mounts ro act_sto_mounts "fstab and mount validation"; act sto.smart rw act_sto_smart "SMART health"; act sto.io ro act_sto_io "Disk I/O"; act sto.audit ro act_mis_fs "Permission audit"; act sto.swap rw act_sto_swap "Create swap file"; act file.status ro act_file_status "File server status"; act file.install rw act_file_install "Install file server"; act file.samba rw act_file_samba "Create Samba share"; act file.nfs rw act_file_nfs "Create NFS export"; act file.sftp rw act_file_sftp "Create SFTP-only account"
  menu 20 "User, Group & Access Management"
  act user.list ro act_user_list "Users, groups, logins"; act user.create rw act_user_create "Create user"; act user.addkey rw act_user_addkey "Authorize SSH key"; act user.keys ro act_user_keys "Authorized key audit"; act user.group rw act_user_group "Group membership and sudo"; act user.shell rw act_user_shell "Change shell"; act user.expire rw act_user_expire "Account expiry"; act user.lock rw act_user_lock "Lock or unlock password"; act user.delete rw act_user_delete "Delete user"
  menu 21 "Service & Process Management"
  act svc.list ro act_svc_list "Running services"; act svc.status ro act_svc_status "Service status and unit"; act svc.ctl rw act_svc_ctl "Start, stop, restart, enable, disable"; act svc.logs ro act_svc_logs "Service logs"; act svc.failed ro act_svc_failed "Failed units"; act proc.top ro act_proc_top "Top processes"; act proc.tree ro act_proc_tree "Process tree"; act proc.inspect ro act_proc_inspect "Inspect a process"; act proc.suspicious ro act_proc_suspicious "Process anomalies"; act proc.signal rw act_proc_signal "Send a signal"
  menu 22 "Cron & Scheduled Task Management"
  act cron.list ro act_cron_list "List cron jobs, timers, at jobs"; act cron.audit ro act_cron_audit "Review for errors and suspicious jobs"; act cron.backup rw act_cron_backup "Back up crontabs"; act cron.schedule rw act_cron_schedule "Schedule certificate check, report or cleanup"; act cron.backupjob rw act_bak_schedule "Schedule backups"
  menu 23 "System Maintenance & Cleanup"
  act maint.estimate ro act_maint_estimate "Reclaimable space"; act maint.cache rw act_pkg_clean "Clean package cache"; act maint.orphans rw act_maint_orphans "Remove unneeded packages"; act maint.journal rw act_maint_journal "Vacuum journal"; act maint.tmp rw act_maint_tmp "Clean old temporary files"; act maint.logrotate ro act_maint_logrotate "Log rotation check"; act maint.containers rw act_ctr_clean "Clean up containers"; act maint.reboot rw act_maint_reboot "Reboot (explicit phrase)"
  menu 24 "Troubleshooting & Automated Remediation"
  act fix.web rw act_ts_web "Website unavailable"; act fix.http5xx rw act_ts_http5xx "HTTP 502 / 503 / 504"; act fix.tls rw act_ts_tls "SSL certificate error"; act fix.ssh rw act_ts_ssh "SSH connection failure"; act fix.dns rw act_ts_dns "DNS resolution failure"; act fix.smtp rw act_ts_smtp "SMTP delivery failure"; act fix.db rw act_ts_db "Database connection failure"; act fix.docker rw act_ts_docker "Docker connectivity"; act fix.firewall rw act_ts_fw "Port or firewall issue"; act fix.cpu rw act_ts_cpu "High CPU"; act fix.memory rw act_ts_mem "High memory"; act fix.disk rw act_ts_disk "Disk full"; act fix.service rw act_ts_crash "Service crash or failed start"; act fix.loss rw act_ts_loss "Packet loss"; act fix.route rw act_ts_route "Routing and IPv6"; act fix.package rw act_ts_pkg "Package installation failure"
  menu 25 "Server Role Presets"
  act role.apply rw act_role "Apply a server role"; act app.deploy rw act_app_deploy "Deploy an application (Compose)"; act app.php rw act_app_php "Create Laravel or Symfony project"; act app.status ro act_app_status "Application status"
  menu 26 "Package & Repository Management"
  act pkg.search ro act_pkg_search "Search packages"; act pkg.info ro act_pkg_info "Package information"; act pkg.install rw act_pkg_install "Install packages"; act pkg.remove rw act_pkg_remove "Remove packages"; act pkg.upgrade rw act_prep_upgrade "Upgrade all"; act pkg.catalog ro act_pkg_catalog "Software catalog"; act pkg.catalog-install rw act_pkg_catalog_install "Install from the catalog"; act pkg.repos ro act_pkg_repos "List repositories"; act pkg.vendor rw act_pkg_vendor "Add vendor repository (pinned key)"; act pkg.health ro act_pkg_health "Repository and signature health"; act pkg.verify ro act_pkg_verify "Verify installed files"; act pkg.repair rw act_pkg_repair "Repair packages"; act pkg.clean rw act_pkg_clean "Clean cache"
  menu 27 "Configuration Backup & Rollback"
  act rb.list ro act_rb_list "Operation history"; act rb.show ro act_rb_show "Inspect and compare"; act rb.last rw act_rb_last "Roll back the last operation"; act rb.undo rw act_rb_undo "Roll back a chosen operation"; act rb.commit rw act_rb_commit "Keep a pending operation"; act rb.export rw act_rb_export "Export an operation"; act rb.prune rw act_rb_prune "Apply retention"
  menu 28 "AllSet Security & Health Score"
  act score.run ro act_score "Run assessment and show scores"
  menu 29 "Generate Infrastructure Report"
  act report.create ro act_report "Create report (text, JSON, HTML)"
  menu 30 "AllSet Settings & Preferences"
  act set.show ro act_set_show "Show settings"; act set.change rw act_set_change "Change a setting"; act set.edit rw act_set_edit "Open in editor"; act set.dryrun ro act_set_toggle_dry "Toggle dry-run for this session"; act set.install rw act_set_install "Install as system command"
}
act_pkg_catalog() { title "Software catalog"; catalog_status all; }
act_pkg_catalog_install() { catalog_menu_install all; }

# EN: Actions that only write inside AllSet's own directories stay usable
#     without root and on immutable systems.
# ID: Aksi yang hanya menulis di direktori AllSet tetap bisa dipakai tanpa
#     root dan pada sistem immutable.
guard_mutation() {
  local id=$1; [[ ${A_MODE[$id]} == ro ]] && return 0; ((READ_ONLY)) && { err "'$id' changes the system and is blocked in read-only mode."; return "$E_DENIED"; }
  case $id in set.* | fix.* | fw.export) [[ $id == set.install ]] || return 0 ;; esac
  if ((IMMUTABLE)); then err "$OS_NAME: $IMMUTABLE_WHY. AllSet offers read-only modules here."; return "$E_DENIED"; fi
  if ((!IS_ROOT && !DRY_RUN)); then err "This action needs root. Run: sudo bash $SELF_PATH"; return "$E_DENIED"; fi; return 0
}
run_action() {
  local id=$1 rc=0; [[ -n ${A_FN[$id]+x} ]] || { err "Unknown module: $id (see --list-modules)"; return "$E_USAGE"; }; BREADCRUMB="Main > ${MENU_TITLE[${A_PARENT[$id]}]} > ${A_TITLE[$id]}"; ((NON_INTERACTIVE)) || printf '\n%s%s%s\n' "$C_D" "$BREADCRUMB" "$C_0"
  guard_mutation "$id" || return $?; log ACTION "start $id"; TXN_ID="" TXN_DIR="" LISTEN_AT=-1
  "${A_FN[$id]}" || rc=$?
  # EN: An open transaction after an error means "restore what was changed".
  # ID: Transaksi yang masih terbuka setelah error berarti "pulihkan perubahan".
  [[ -n $TXN_ID ]] && txn_abort; log ACTION "end $id rc=$rc"; return "$rc"
}
submenu() {
  local m=$1 id i in; local -a ids=(); for id in "${A_ORDER[@]}"; do [[ ${A_PARENT[$id]} == "$m" ]] && ids+=("$id"); done
  while :; do
    printf '\n%sMain > %s%s   [%s]\n' "$C_W" "${MENU_TITLE[$m]}" "$C_0" "$(module_support "$m")"; hr; for i in "${!ids[@]}"; do printf ' [%02d] %-58s %s%s%s\n' "$((i + 1))" "${A_TITLE[${ids[$i]}]}" "$C_D" "$([[ ${A_MODE[${ids[$i]}]} == ro ]] && echo read-only)" "$C_0"; done; printf ' [00] Back\n\nSelect an option: '
    IFS= read -r in || return 0; in=$(trim "$in"); [[ $in =~ ^(0|00|q|b)$ ]] && return 0; if ! is_int "$in" || ((10#$in < 1 || 10#$in > ${#ids[@]})); then warn "Invalid option: $in"; continue; fi
    run_action "${ids[$((10#$in - 1))]}" || { i=$?; ((i == E_CANCEL)) || warn "The action ended with code $i."; }; pause
  done
}
main_menu() {
  local in m
  while :; do
    show_banner; show_system_info; printf '\n'; for m in "${MENU_ORDER[@]}"; do printf ' [%s] %s\n' "$m" "${MENU_TITLE[$m]}"; done; printf ' [00] Exit\n\nSelect an option: '
    while :; do IFS= read -r in || { printf '\n'; return 0; }; in=$(trim "$in"); [[ $in =~ ^(0|00|q|exit)$ ]] && { say "Goodbye."; return 0; }; if is_int "$in" && ((10#$in >= 1 && 10#$in <= 30)); then printf -v m '%02d' "$((10#$in))"; submenu "$m"; break; fi; [[ -z $in ]] && break; warn "Invalid option: $in"; printf 'Select an option: '; done
  done
}
list_modules() { local id; printf '%-20s %-4s %-46s %s\n' MODULE MODE CATEGORY TITLE; for id in "${A_ORDER[@]}"; do printf '%-20s %-4s %-46s %s\n' "$id" "${A_MODE[$id]}" "${MENU_TITLE[${A_PARENT[$id]}]}" "${A_TITLE[$id]}"; done; }

###############################################################################
# SECTION 40. COMMAND LINE
# EN: Report modes are strictly read-only and never prompt.
# ID: Mode laporan sepenuhnya read-only dan tidak pernah meminta input.
###############################################################################
usage() {
  cat <<EOF
$APP_NAME $APP_VERSION - One Script. Everything Set.   Coded by $APP_AUTHOR

Usage: bash allset-vps.sh [mode] [options]

Modes
  (none)                    Interactive dashboard and menu
  --diagnose                Read-only discovery, connectivity and assessment
  --audit                   Read-only security audit
  --health-check            Read-only full check with scores
  --module ID               Run one module (see --list-modules)
  --rollback OPERATION      Undo a recorded operation
  --commit OPERATION        Keep an operation whose rollback timer is running
  --list-modules            List module IDs
  --help, --version

Options
  --dry-run                 Show intended changes without applying them
  --non-interactive         Never prompt; needs --module and explicit arguments
  --set KEY=VALUE           Answer for a prompt (repeatable)
  --yes                     Accept normal confirmations in non-interactive mode
  --confirm 'PHRASE'        Authorize one dangerous action in non-interactive mode
  --format text|json|html   Report format
  --output FILE             Write the report to FILE (mode 600)
  --log-file FILE           Log to FILE
  --verbose                 Show commands and debug messages
  --no-color

Exit codes: 0 ok, 1 failed (health-check/audit: critical findings), 2 usage,
            3 environment, 4 refused or not authorized, 130 cancelled

Examples
  sudo bash allset-vps.sh
  sudo bash allset-vps.sh --health-check --format json --output health.json
  sudo bash allset-vps.sh --non-interactive --yes --module fw.allow --set port=443
  sudo bash allset-vps.sh --dry-run --non-interactive --module hard.ssh --set level=standard
EOF
}
need_arg() { [[ $# -ge 2 && -n $2 ]] || { echo "Option $1 needs a value." >&2; exit "$E_USAGE"; }; }
parse_args() {
  while (($#)); do case $1 in
    -h | --help) usage; exit 0 ;; -V | --version) echo "$APP_NAME $APP_VERSION (coded by $APP_AUTHOR)"; exit 0 ;; --list-modules) RUN_MODE=list ;;
    --dry-run) DRY_RUN=1 ;; -v | --verbose) VERBOSE=1 ;; --non-interactive) NON_INTERACTIVE=1 ;; -y | --yes) ASSUME_YES=1 ;; --no-color) CFG[color]=no; CLI_NOCOLOR=1 ;;
    --diagnose) RUN_MODE=diagnose ;; --audit) RUN_MODE=audit ;; --health-check) RUN_MODE=health ;; --module) need_arg "$@"; RUN_MODE=module CLI_MODULE=$2; shift ;;
    --rollback) need_arg "$@"; RUN_MODE=rollback CLI_MODULE=$2; shift ;; --commit) need_arg "$@"; RUN_MODE=commit CLI_MODULE=$2; shift ;;
    --set) need_arg "$@"; [[ $2 =~ ^[a-z_0-9]+=.*$ ]] || { echo "--set expects key=value." >&2; exit "$E_USAGE"; }; CLI_ARGS[${2%%=*}]=${2#*=}; shift ;;
    --confirm) need_arg "$@"; CLI_CONFIRM=$2; shift ;; --format) need_arg "$@"; FORMAT=$2; shift ;; --output) need_arg "$@"; OUTPUT_FILE=$2; shift ;; --log-file) need_arg "$@"; CLI_LOG_FILE=$2; shift ;;
    *) echo "Unknown option: $1 (try --help)" >&2; exit "$E_USAGE" ;; esac; shift; done
  [[ $FORMAT =~ ^(text|json|html)$ ]] || { echo "Unknown format: $FORMAT" >&2; exit "$E_USAGE"; }
}
CLI_NOCOLOR=0
check_root() { ((IS_ROOT)); }
main() {
  local rc=0; parse_args "$@"; load_config || true; ((CLI_NOCOLOR)) && CFG[color]=no
  # EN: fd 3 is the real stdout; machine formats keep it free of messages.
  # ID: fd 3 adalah stdout asli; format mesin menjaganya bebas dari pesan.
  exec 3>&1; init_colors; case $RUN_MODE in diagnose | audit | health) NON_INTERACTIVE=1 READ_ONLY=1; exec 1>&2 ;; esac
  register_actions; [[ $RUN_MODE == list ]] && { list_modules; exit 0; }
  local tool_; for tool_ in awk sed grep; do has "$tool_" || die "'$tool_' is required. Install it first, for example: zypper install gawk | apt install gawk | dnf install gawk (or sed, grep)." "$E_ENV"; done
  initialize_environment || true; logging_init; log INFO "$APP_NAME $APP_VERSION mode=$RUN_MODE os=$OS_ID:$OS_VERSION user=$EUID"
  case $RUN_MODE in
    diagnose) info "Read-only diagnosis, please wait..."; findings_reset; load_exceptions; FINDINGS_LIVE=0; { report_inventory; connectivity_check; misconfiguration_scan; operations_audit; } || true; report_emit diagnosis || rc=$? ;;
    audit) info "Read-only security audit, please wait..."; report_collect security || true; report_emit "security audit" || rc=$?; (($(count_findings sev critical) == 0)) || rc=1 ;;
    health) info "Read-only health check, please wait..."; report_collect full || true; report_emit "health check" || rc=$?; (($(count_findings sev critical) == 0)) || rc=1 ;;
    module) run_action "$CLI_MODULE" || rc=$? ;;
    rollback | commit) check_root || ((DRY_RUN)) || die "Root is required." "$E_DENIED"; if [[ $RUN_MODE == rollback ]]; then rollback "$CLI_MODULE" || rc=$?; else commit_op "$CLI_MODULE" || rc=$?; fi ;;
    interactive) ((NON_INTERACTIVE)) && { err "--non-interactive needs --module ID or a report mode."; exit "$E_USAGE"; }; [[ -t 0 || -n ${ALLSET_ALLOW_PIPE:-} ]] || { err "No terminal. Use --module, --diagnose, --audit or --health-check."; exit "$E_USAGE"; }; main_menu || rc=$? ;;
  esac
  log INFO "exit rc=$rc"; exit "$rc"
}

main "$@"
