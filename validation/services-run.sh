#!/usr/bin/env bash
# EN: Runs service cases in parallel containers. / ID: Menjalankan kasus service paralel.
# Usage: validation/services-run.sh [-j N] TAG CASE...
cd "$(dirname "$0")/.." || exit 1; J=4; [[ $1 == -j ]] && { J=$2; shift 2; }; tag=$1; shift; R=${ALLSET_RESULTS:-$PWD/validation/results}; mkdir -p "$R"
one() { local n=allset-svc-$tag-$1; podman rm -f "$n" >/dev/null 2>&1; podman run -d --security-opt label=disable --name "$n" --systemd=always --device /dev/net/tun --sysctl net.ipv4.ip_forward=1 --cap-add SYS_ADMIN,NET_ADMIN,NET_RAW,AUDIT_WRITE,SYS_PTRACE -v "$PWD:/src:ro" "localhost/allset-test:$tag" /sbin/init >/dev/null || return 1; sleep 3; podman exec -e ALLSET_TEST_DISPOSABLE=yes "$n" bash /src/validation/services.sh /src/allset-vps.sh "$1" >"$R/svc-$tag-$1.log" 2>&1; echo "$tag $1 $(grep ^SERVICES "$R/svc-$tag-$1.log") $(awk '/^FAIL/{print $2}' "$R/svc-$tag-$1.log" | tr '\n' ',')"; podman rm -f "$n" >/dev/null 2>&1; }
for k in "$@"; do while (($(jobs -rp | wc -l) >= J)); do wait -n; done; one "$k" & done; wait
