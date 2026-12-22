#!/usr/bin/env bash
# AllSet - VPS functional test suite (coded by sudo3rs)
# EN: Runs INSIDE a disposable container or VM, as root. It installs packages,
#     creates users and changes configuration. Never run it on a real server.
# ID: Dijalankan DI DALAM container atau VM sekali pakai, sebagai root. Suite
#     ini memasang paket, membuat user, dan mengubah konfigurasi. Jangan
#     jalankan pada server sungguhan.
# Usage: ALLSET_TEST_DISPOSABLE=yes bash suite.sh /path/allset-vps.sh [group...]
set -uo pipefail
S=${1:?script path}; shift || true
[[ ${ALLSET_TEST_DISPOSABLE:-} == yes ]] || { echo "Refusing: set ALLSET_TEST_DISPOSABLE=yes in a throw-away machine." >&2; exit 2; }
[[ $EUID == 0 ]] || { echo "root needed" >&2; exit 2; }
GROUPS_WANTED="${*:-base pkg menu txn svc web db user cron fw ssh}"
O=/tmp/allset-out; P=0; F=0; K=0
A() { timeout "${T:-300}" bash "$S" --no-color "$@" >"$O" 2>&1 </dev/null; }
M() { local id=$1; shift; A --non-interactive --yes --module "$id" "$@"; }
pass() { P=$((P + 1)); echo "PASS $1"; }
fail() { F=$((F + 1)); echo "FAIL $1"; sed 's/^/     | /' "$O" | tail -n "${LINES_ON_FAIL:-14}"; }
skip() { K=$((K + 1)); echo "SKIP $1 ($2)"; }
# t NAME EXPECTED_RC COMMAND...
t() { local n=$1 want=$2 rc=0; shift 2; "$@" || rc=$?; if [[ $rc == "$want" ]]; then pass "$n"; else echo "     rc=$rc want=$want" >>"$O"; fail "$n"; fi; }
# has_out NAME REGEX   -- checks the last output
has_out() { if grep -qE -- "$2" "$O"; then pass "$1"; else fail "$1"; fi; }
ok_if() { local n=$1; shift; if "$@" >/dev/null 2>&1; then pass "$n"; else fail "$n"; fi; }
want() { [[ " $GROUPS_WANTED " == *" $1 "* ]]; }
have() { command -v "$1" >/dev/null 2>&1; }
have_init() { [[ -d /run/systemd/system || -e /run/openrc/softlevel ]]; }

if want base; then
  t version 0 A --version; has_out version-credit 'coded by sudo3rs'
  t help 0 A --help; t bad-option 2 A --bogus; t unknown-module 2 M no.such
  t list-modules 0 A --list-modules
  t noninteractive-needs-module 2 A --non-interactive
  t dashboard 0 M sys.dashboard; has_out detects-pm 'AllSet support'
  for m in sys.hardware sys.software sys.network sys.compat sys.cloud user.list cron.list sto.overview sto.mounts proc.top rb.list set.show backup.list maint.estimate rt.status prep.status fw.status pkg.repos; do t "ro-$m" 0 M "$m"; done
  T=400 A --health-check --format json --output /tmp/h.json; rc=$?; if [[ $rc == 0 || $rc == 1 ]]; then pass health-check; else fail health-check; fi
  ok_if report-mode-600 test "$(stat -c %a /tmp/h.json)" = 600
  T=400 A --health-check --format html --output /tmp/h.html; ok_if html-report grep -q '</html>' /tmp/h.html
  t diagnose 0 A --diagnose --format text
  T=300; timeout 300 bash "$S" --audit --format json >/tmp/a.json 2>/dev/null </dev/null; for f in /tmp/h.json /tmp/a.json; do if have python3; then ok_if "json-valid ${f##*/}" python3 -m json.tool "$f"; elif have jq; then ok_if "json-valid ${f##*/}" jq . "$f"; else cp "$f" "/out/$(cat /etc/hostname)-${f##*/}" 2>/dev/null; skip "json-valid ${f##*/}" "no parser here, validated by the matrix runner"; fi; done
fi
if want menu; then
  printf '99\nabc\n1\n2\n\n0\n28\n0\n0\n' | ALLSET_ALLOW_PIPE=1 timeout 200 bash "$S" --no-color >"$O" 2>&1; rc=$?; [[ $rc == 0 ]] && pass menu-navigation || fail menu-navigation
  has_out menu-invalid-input 'Invalid option: 99'; has_out menu-breadcrumb 'Main > System Information'; has_out menu-exit 'Goodbye'
  printf '' | ALLSET_ALLOW_PIPE=1 timeout 60 bash "$S" --no-color >"$O" 2>&1; ok_if menu-eof-exits test $? -eq 0
  { for i in $(seq 1 30); do printf '%s\n0\n' "$i"; done; echo 0; } | ALLSET_ALLOW_PIPE=1 timeout 280 bash "$S" --no-color >"$O" 2>&1; [[ $? == 0 && $(grep -c '^Main > ' "$O") -ge 30 ]] && pass menu-all-30-open || fail menu-all-30-open
  printf '20\n2\nq1x\n!!\n\n0\n0\n' | ALLSET_ALLOW_PIPE=1 timeout 60 bash "$S" --no-color >"$O" 2>&1; ok_if cancel-returns-to-menu test $? -eq 0
fi
if want pkg; then
  if command -v pacman >/dev/null; then t pacman-unsynced-refused 1 M pkg.install --set packages=zip; T=600 M prep.upgrade; fi
  t dryrun-install 0 A --dry-run --non-interactive --yes --module pkg.install --set packages=zip; ok_if dryrun-changes-nothing bash -c '! command -v zip'
  t noninteractive-needs-yes 4 A --non-interactive --module pkg.install --set packages=zip
  T=600 M pkg.install --set packages=zip; ok_if pkg-install bash -c 'command -v zip'
  t pkg-injection-rejected 2 M pkg.install --set 'packages=zip;id'
  t remove-needs-phrase 4 M pkg.remove --set packages=zip
  M pkg.remove --set packages=zip --confirm 'REMOVE zip'; ok_if pkg-remove bash -c '! command -v zip'
  t pkg-search 0 M pkg.search --set query=curl --set term=curl --set name=curl
fi
if want txn; then
  echo original >/etc/allset-test.conf 2>/dev/null
  M perf.limits --set nofile=65535; f=/etc/security/limits.d; if compgen -G "$f/*allset*" >/dev/null; then pass txn-apply; else fail txn-apply; fi
  id=$(ls /var/backups/allset-vps/ops 2>/dev/null | sort | tail -n1); [[ -n $id ]] && t txn-rollback 0 A --non-interactive --yes --rollback "$id"; ok_if txn-rollback-removed-file bash -c "! compgen -G '$f/*allset*'"
  t rollback-twice-refused 1 A --non-interactive --yes --rollback "$id"
  t set-change 0 M set.change --set key=backup_retention --set value=21; ok_if set-persisted grep -q '21' /etc/allset-vps/allset.conf
  t set-invalid 1 M set.change --set key=backup_retention --set value=abc
  A --non-interactive --yes --module rb.last --dry-run; ok_if log-exists test -s /var/log/allset-vps/allset.log
fi
if want svc && have_init; then t svc-list 0 M svc.list; t svc-failed 0 M svc.failed; fi
if want web; then
  if [[ ${SKIP_WEB:-} ]]; then skip web "$SKIP_WEB"; else
  T=600 M web.install --set software=nginx; ok_if nginx-installed bash -c 'command -v nginx'
  if have_init; then
    t site-static 0 M web.site --set server=nginx --set domain=test.example.com --set aliases=none --set profile=static --set root=/var/www/test.example.com
    ok_if site-answers bash -c 'curl -s -H "Host: test.example.com" http://127.0.0.1/ | grep -qi html'
    t site-https-selfsigned 0 M web.tls --set domain=test.example.com --set method=self-signed; ok_if https-answers bash -c 'curl -sk --resolve test.example.com:443:127.0.0.1 https://test.example.com/ | grep -qi html'
    t site-list 0 M web.sites; has_out site-listed test.example.com
    (cd /tmp && exec python3 -m http.server 3999 --bind 127.0.0.1) >/dev/null 2>&1 & BP=$!; sleep 1
    t proxy-site 0 M proxy.site --set server=nginx --set domain=app.example.com --set aliases=none --set backends=127.0.0.1:3999 --set balance=round_robin --set websocket=yes
    if have python3; then ok_if proxy-answers bash -c '[[ $(curl -s -o /dev/null -w "%{http_code}" -H "Host: app.example.com" http://127.0.0.1/) == 200 ]]'; fi; kill $BP 2>/dev/null
    M fix.http5xx --set url=http://app.example.com/; T=60; curl -s -o /dev/null -H 'Host: app.example.com' http://127.0.0.1/; M proxy.check; has_out proxy-check-detects-down refused
    t unsite 0 M web.unsite --set domain=app.example.com
    # broken config must be rejected and rolled back / config rusak harus ditolak
    t bad-domain-rejected 2 M web.site --set server=nginx --set 'domain=bad;x' --set profile=static
    t web-audit 0 M web.audit
  else skip site-tests "no init system"; fi; fi
fi
if want db; then
  if have_init && [[ -z ${SKIP_DB:-} ]]; then
    T=600 M db.install --set software=mariadb; ok_if mariadb-running bash -c 'pgrep -x "mariadbd|mysqld"'
    t db-create 0 M db.create --set engine=mysql --set database=shop --set user=shop
    ok_if db-local-only bash -c '! ss -lnt | grep 3306 | grep -vE "127.0.0.1|\[::1\]" | grep -q 3306'
    (mariadb -e 'create table shop.t(i int); insert into shop.t values(7)' || mysql -e 'create table shop.t(i int); insert into shop.t values(7)') >/dev/null 2>&1
    t db-backup 0 M db.backup --set database=all; D=$(ls /var/backups/allset-vps/db/*shop*.gz 2>/dev/null | tail -n1); (mariadb -e 'drop table shop.t' || mysql -e 'drop table shop.t') >/dev/null 2>&1
    t restore-needs-phrase 4 M db.restore --set "file=$D" --set engine=mysql --set database=shop
    M db.restore --set "file=$D" --set engine=mysql --set database=shop --confirm 'RESTORE shop'; ok_if db-restore bash -c '[[ $( (mariadb -Nse "select i from shop.t" 2>/dev/null || mysql -Nse "select i from shop.t")) == 7 ]]'
    t db-audit 0 M db.audit
  else skip db-tests "${SKIP_DB:-no init system}"; fi
fi
if want user; then
  ok_if no-preexisting-alice bash -c "! id alice"; t user-create 0 M user.create --set user=alice --set admin=no; ok_if user-exists id alice; ok_if user-no-empty-password bash -c "! grep -qE \"^alice::\" /etc/shadow"
  KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGlTqEYvbQ2VVMnlxkPYbpHXQzqGmZDTGMJ8Bfrr0Wsx test@example"
  t user-addkey 0 M user.addkey --set user=alice --set "key=$KEY"; ok_if key-mode-600 bash -c '[[ $(stat -c %a ~alice/.ssh/authorized_keys) == 600 ]]'
  t user-bad-key 2 M user.addkey --set user=alice --set 'key=not a key'
  t user-delete-needs-phrase 4 M user.delete --set user=alice --set keep_home=no
  M user.delete --set user=alice --set keep_home=no --confirm 'DELETE alice'; ok_if user-deleted bash -c '! id alice'
  t root-delete-refused 4 M user.delete --set user=root --set keep_home=yes --confirm 'DELETE root'
fi
if want cron; then
  T=300 M backup.config; ls /var/backups/allset-vps/files/config-*.tar.* >/dev/null 2>&1 && pass backup-config || fail backup-config
  t backup-verify 0 M backup.verify; B=$(ls /var/backups/allset-vps/files/config-*.tar.* | grep -v sha256 | tail -n1)
  t backup-restore-newdir 0 M backup.restore --set "file=$B" --set target=/var/tmp/r1; ok_if backup-restored-content bash -c "[[ \$(sha256sum </etc/passwd) == \"\$(sha256sum </var/tmp/r1/etc/passwd)\" ]]"
  t restore-over-existing-refused 1 M backup.restore --set "file=$B" --set target=/var/tmp/r1
  echo x >>"$B"; t corrupted-backup-detected 1 M backup.verify; rm -f "$B" "$B.sha256"
  if have_init; then t cron-schedule 0 M cron.schedule --set job=cert-check --set time=03:30 --set frequency=daily; ok_if cron-command-installed test -x /usr/local/sbin/allset-vps; else skip cron-schedule "no init"; fi
fi
if want fw; then
  if have nft || have ufw || have firewall-cmd || have iptables || [[ ${FW_INSTALL:-1} == 1 ]]; then
    have nft || have firewall-cmd || have ufw || T=300 M pkg.install --set packages=nftables
    if nft list ruleset >/dev/null 2>&1 || have firewall-cmd; then
      t fw-enable 0 A --non-interactive --yes --module fw.enable --set ports=tcp/80; id=$(ls /var/backups/allset-vps/ops | sort | tail -n1); t fw-commit 0 A --non-interactive --yes --commit "$id"
      t fw-allow 0 M fw.allow --set port=8443 --set proto=tcp --set source=any; M fw.status; has_out fw-allow-visible 8443
      t fw-remove-ssh-refused 4 M fw.remove --set port=22 --set proto=tcp --set source=any
      t fw-remove 0 M fw.remove --set port=8443 --set proto=tcp --set source=any; M fw.status; if grep -q 8443 "$O"; then fail fw-removed; else pass fw-removed; fi
      M fw.allow --set port=9443 --set proto=tcp --set source=any; id=$(ls /var/backups/allset-vps/ops | sort | tail -n1); A --non-interactive --yes --rollback "$id"; M fw.status; if grep -q 9443 "$O"; then fail fw-rollback; else pass fw-rollback; fi
    else skip fw-tests "no nftables in this kernel namespace"; fi
  fi
fi
if want ssh; then
  if have_init; then
    have sshd || [[ -x /usr/sbin/sshd ]] || T=300 M pkg.install --set packages="${SSH_PKG:-openssh-server}"; { systemctl enable --now ssh || systemctl enable --now sshd || { ssh-keygen -A; rc-service sshd start; }; } >/dev/null 2>&1
    sleep 1; before=$(sshd -T 2>/dev/null | grep -iE "^(maxauthtries|x11forwarding|passwordauth)")
    # no admin key: password login must stay on / tanpa key admin: login password tetap aktif
    A --non-interactive --yes --module hard.ssh --set level=standard; [[ $(sshd -T | grep -i '^passwordauth') == "$(grep -i '^passwordauth' <<<"$before")" ]] && pass ssh-password-setting-unchanged-without-key || fail ssh-password-setting-unchanged-without-key
    ok_if ssh-hardened bash -c "sshd -T | grep -qi 'maxauthtries 4'" ; id=$(ls /var/backups/allset-vps/ops | sort | tail -n1); t ssh-commit 0 A --non-interactive --yes --commit "$id"
    t ssh-rollback 0 A --non-interactive --yes --rollback "$id"; [[ $(sshd -T 2>/dev/null | grep -iE "^(maxauthtries|x11forwarding|passwordauth)") == "$before" ]] && pass ssh-rollback-exact || fail ssh-rollback-exact
    # timer without commit must restore on its own / timer tanpa commit harus memulihkan sendiri
    M set.change --set key=rollback_seconds --set value=60; M hard.ssh --set level=basic; sleep 75; [[ $(sshd -T 2>/dev/null | grep -iE "^(maxauthtries|x11forwarding|passwordauth)") == "$before" ]] && pass ssh-timer-auto-rollback || fail ssh-timer-auto-rollback
    ok_if sshd-still-listening bash -c 'exec 3<>/dev/tcp/127.0.0.1/22'
  else skip ssh-tests "no init system"; fi
fi
echo "RESULT pass=$P fail=$F skip=$K"
((F == 0))
