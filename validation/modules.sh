#!/usr/bin/env bash
# AllSet - VPS: run every registered module once (coded by sudo3rs)
# EN: Read-only modules run for real, changing modules run with --dry-run.
#     Looks for internal Bash errors, not for functional results.
# ID: Modul read-only dijalankan sungguhan, modul pengubah dengan --dry-run.
#     Mencari error internal Bash, bukan hasil fungsional.
# Usage: ALLSET_TEST_DISPOSABLE=yes bash modules.sh SCRIPT [shard] [shards]
set -uo pipefail
S=$1 N=${2:-0} M=${3:-1}; [[ ${ALLSET_TEST_DISPOSABLE:-} == yes ]] || { echo "disposable machine only" >&2; exit 2; }
ARGS=(--set domain=test.example.com --set host=127.0.0.1 --set port=22 --set user=root --set packages=tree --set name=demo --set service=cron --set pid=1 --set url=http://127.0.0.1/ --set level=standard --set path=/var/www/demo --set client=10.0.0.0/8 --set to=a@example.com --set database=demo --set workdir=/srv/demo --set 'command=/bin/sleep 1' --set engine=mysql --set address=127.0.0.1 --set key=timeout --set value=7 --set finding=SSH-003 --set email=a@example.com --set timezone=UTC --set hostname=demo --set role=lemp --set app=wordpress --set relayhost=smtp.example.com:587 --set relay_user=none --set mode=relay --set date=never --set users=root --set query=curl --set package=curl --set term=curl --set record=A)
i=0 bad=0 n=0; while read -r id mode _; do [[ $id == MODULE ]] && continue; i=$((i + 1)); ((i % M == N)) || continue; n=$((n + 1)); x=(--non-interactive --yes --module "$id"); [[ $mode == rw ]] && x=(--dry-run "${x[@]}")
  # shellcheck disable=SC2024
  a=("${ARGS[@]}"); out=$(timeout 90 bash "$S" --no-color "${x[@]}" "${a[@]}" 2>&1 </dev/null); rc=$?
  if ((rc == 124)) || grep -qE 'unbound variable|syntax error|command not found|line [0-9]+:|bad substitution|unexpected error|invalid arithmetic|value too great|integer expression|Internal error' <<<"$out"; then bad=$((bad + 1)); echo "BAD $id rc=$rc"; grep -E 'unbound|syntax|not found|line [0-9]+|error|arith|great|integer' <<<"$out" | head -n 4 | sed 's/^/    /'; else echo "RUN $id rc=$rc $(grep -m1 -E '^\[(x|!)\]' <<<"$out" | cut -c1-110)"; fi
done < <(bash "$S" --list-modules); echo "MODULES run=$n bad=$bad"; ((bad == 0))
