#!/usr/bin/env bash
# AllSet - VPS distribution matrix (coded by sudo3rs)
# EN: Runs validation/suite.sh in rootless Podman containers. "raw" uses the
#     untouched vendor image; "init" uses an image with a running init system.
# ID: Menjalankan validation/suite.sh di container Podman rootless. "raw" memakai
#     image asli vendor; "init" memakai image dengan init system yang berjalan.
# Usage: validation/matrix.sh [-j JOBS] [-g "groups"] [raw|init|all] [image-filter]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
J=5 G=""; while getopts j:g: o; do case $o in j) J=$OPTARG ;; g) G=$OPTARG ;; *) exit 2 ;; esac; done; shift $((OPTIND - 1))
MODE=${1:-all} FILTER=${2:-.}; R=${ALLSET_RESULTS:-$PWD/validation/results}; mkdir -p "$R"
# id | image | family used to add an init system
IMAGES="debian-11|docker.io/library/debian:11|deb
debian-12|docker.io/library/debian:12|deb
debian-13|docker.io/library/debian:13|deb
ubuntu-20.04|docker.io/library/ubuntu:20.04|deb
ubuntu-22.04|docker.io/library/ubuntu:22.04|deb
ubuntu-24.04|docker.io/library/ubuntu:24.04|deb
ubuntu-26.04|docker.io/library/ubuntu:26.04|deb
rocky-8|docker.io/rockylinux/rockylinux:8|rpm
rocky-9|docker.io/rockylinux/rockylinux:9|rpm
rocky-10|docker.io/rockylinux/rockylinux:10|rpm
alma-8|docker.io/library/almalinux:8|rpm
alma-9|docker.io/library/almalinux:9|rpm
alma-10|docker.io/library/almalinux:10|rpm
oracle-9|docker.io/library/oraclelinux:9|rpm
fedora-43|docker.io/library/fedora:43|rpm
amazon-2023|docker.io/library/amazonlinux:2023|rpm
opensuse-15.6|docker.io/opensuse/leap:15.6|suse
opensuse-16.0|docker.io/opensuse/leap:16.0|suse
opensuse-tumbleweed|docker.io/opensuse/tumbleweed:latest|suse
arch|docker.io/library/archlinux:latest|arch
alpine-3.22|docker.io/library/alpine:3.22|alpine
alpine-latest|docker.io/library/alpine:latest|alpine
void|ghcr.io/void-linux/void-glibc-full:latest|void"
prep() { case $1 in
  deb) echo 'if grep -q bullseye /etc/os-release; then sed -i "/security/d" /etc/apt/sources.list; fi; apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq systemd systemd-sysv dbus iproute2 procps curl python3 cron nftables openssh-server >/dev/null && rm -f /usr/sbin/policy-rc.d' ;;
  rpm) echo '(dnf -y -q install systemd iproute procps-ng python3 cronie nftables openssh-server hostname which findutils diffutils tar gzip || exit 1) && (command -v curl || dnf -y -q install curl)' ;;
  suse) echo 'zypper -q -n install systemd iproute2 procps python3 cron nftables openssh curl tar gzip gawk which' ;;
  arch) echo 'pacman -Syu --noconfirm --needed systemd iproute2 procps-ng python cronie nftables openssh curl which >/dev/null' ;;
  alpine) echo 'apk add -q bash openrc iproute2 procps curl python3 nftables openssh coreutils busybox-openrc && mkdir -p /run/openrc && sed -i "s/^#\?rc_sys=.*/rc_sys=\"podman\"/; s/^#\?rc_provide=.*/rc_provide=\"loopback net\"/" /etc/rc.conf && sed -i "/getty/d" /etc/inittab' ;;
esac; }
one() {
  local id=$1 img=$2 fam=$3 mode=$4 log="$R/$1-$4.log" n="allset-test-$1-$4" g tag; podman rm -f "$n" >/dev/null 2>&1
  if [[ $mode == raw ]]; then
    g=${G:-base menu pkg txn user}; podman run -d --security-opt label=disable --name "$n" --hostname "$id" -v "$PWD:/src:ro" -v "$R:/out" "$img" sleep 3600 >"$log" 2>&1 || { echo "$id $mode START-FAILED"; return 1; }
    case $fam in alpine) podman exec "$n" apk add -q bash >>"$log" 2>&1 ;; suse) podman exec "$n" zypper -q -n install gawk >>"$log" 2>&1 ;; void) podman exec "$n" sh -c "xbps-install -Syu xbps; xbps-install -Sy bash" >>"$log" 2>&1 ;; esac
  else
    [[ $fam == void ]] && { echo "$id $mode SKIPPED(no init test for runit)"; return 0; }; tag="localhost/allset-test:$id"
    podman image exists "$tag" || printf 'FROM %s\nRUN %s\nCMD ["/sbin/init"]\n' "$img" "$(prep "$fam")" | podman build -q -t "$tag" - >"$log" 2>&1 || { echo "$id $mode BUILD-FAILED"; tail -n 5 "$log"; return 1; }
    g=${G:-svc web db cron fw ssh}; podman run -d --security-opt label=disable --name "$n" --hostname "$id" --systemd=always --cap-add SYS_ADMIN,NET_ADMIN,NET_RAW,AUDIT_WRITE,SYS_PTRACE -v "$PWD:/src:ro" -v "$R:/out" "$tag" /sbin/init >"$log" 2>&1 || { echo "$id $mode START-FAILED"; return 1; }; sleep 5
  fi
  podman exec -e ALLSET_TEST_DISPOSABLE=yes "$n" bash /src/validation/suite.sh /src/allset-vps.sh $g >>"$log" 2>&1; echo "$id $mode $(grep '^RESULT' "$log" || echo CRASHED) $(grep '^FAIL' "$log" | awk '{print $2}' | tr '\n' ',' )"; podman rm -f "$n" >/dev/null 2>&1
}
while IFS='|' read -r id img fam; do [[ $id =~ $FILTER ]] || continue; for m in raw init; do [[ $MODE == all || $MODE == "$m" ]] || continue; while (($(jobs -rp | wc -l) >= J)); do wait -n; done; one "$id" "$img" "$fam" "$m" & done; done <<<"$IMAGES"; wait
for f in "$R"/*.json; do [[ -f $f ]] && { python3 -m json.tool "$f" >/dev/null && echo "json-valid $(basename "$f")" || echo "JSON INVALID $(basename "$f")"; }; done
