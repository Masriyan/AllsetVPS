#!/usr/bin/env bash
# AllSet - VPS virtual machine tests (coded by sudo3rs)
# EN: Boots a cloud image with QEMU/KVM inside a rootless container.
# ID: Menjalankan cloud image dengan QEMU/KVM di dalam container rootless.
# Usage: validation/vm.sh NAME IMAGE.qcow2 [docker]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1; N=$1 IMG=$(realpath "$2") X=${3:-}; R=${ALLSET_RESULTS:-$PWD/validation/results}; W=$(mktemp -d "${TMPDIR:-/tmp}/allset-vm.XXXXXX"); mkdir -p "$R"; C=allset-vm-$N${X:+-$X}
trap 'podman rm -f "$C" >/dev/null 2>&1; rm -rf -- "${W:?}"' EXIT
ssh-keygen -q -t ed25519 -N '' -C test -f "$W/key"; printf 'instance-id: %s\nlocal-hostname: %s\n' "$C" "$N" >"$W/meta-data"; printf '#cloud-config\ndisable_root: false\nssh_authorized_keys: ["%s"]\nusers:\n  - name: root\n    ssh_authorized_keys: ["%s"]\n  - name: admin1\n    sudo: "ALL=(ALL) NOPASSWD:ALL"\n    shell: /bin/bash\n    ssh_authorized_keys: ["%s"]\n' "$(cat "$W/key.pub")" "$(cat "$W/key.pub")" "$(cat "$W/key.pub")" >"$W/user-data"
podman run -d --name "$C" --security-opt label=disable --device /dev/kvm -v "$W:/w" -v "$IMG:/base.qcow2:ro" localhost/allset-qemu sh -c 'cd /w && xorriso -as mkisofs -quiet -V cidata -J -r -o seed.iso user-data meta-data && qemu-img create -q -f qcow2 -b /base.qcow2 -F qcow2 disk.qcow2 14G && exec qemu-system-x86_64 -enable-kvm -cpu host -smp 2 -m 2560 -nographic -serial file:/w/console.log -monitor none -drive file=disk.qcow2,if=virtio -drive file=seed.iso,if=virtio,format=raw -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22' >/dev/null || exit 1
v() { podman exec -i "$C" ssh -q -i /w/key -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o BatchMode=yes "$@"; }
up() { local i; for ((i = 0; i < 50; i++)); do v root@127.0.0.1 true && return 0; sleep 2; done; echo "VM not reachable"; tail -n 15 "$W/console.log"; return 1; }
L=$R/vm-$N${X:+-$X}.log; : >"$L"; up >>"$L" 2>&1 || { echo "$N BOOT-FAILED"; exit 1; }
tar -cf - allset-vps.sh validation | v root@127.0.0.1 'mkdir -p /opt/src && tar -xf - -C /opt/src 2>/dev/null'; s() { v root@127.0.0.1 "ALLSET_TEST_DISPOSABLE=yes bash /opt/src/validation/vm-suite.sh /opt/src/allset-vps.sh $1" >>"$L" 2>&1; }
if [[ $X == docker ]]; then s docker; else
  s 1; echo "== remote SSH" >>"$L"; A='bash /opt/src/allset-vps.sh --no-color --non-interactive --yes'
  v root@127.0.0.1 "$A --module set.change --set key=rollback_seconds --set value=60; $A --module hard.ssh --set level=strict" >>"$L" 2>&1
  v admin1@127.0.0.1 true && echo "PASS remote-admin-login-after-hardening" >>"$L" || echo "FAIL remote-admin-login-after-hardening" >>"$L"; v root@127.0.0.1 true && echo "FAIL root-login-blocked" >>"$L" || echo "PASS root-login-blocked" >>"$L"
  sleep 65; v root@127.0.0.1 true && echo "PASS timer-restored-root-login" >>"$L" || echo "FAIL timer-restored-root-login" >>"$L"
  v root@127.0.0.1 reboot >/dev/null 2>&1; sleep 8; up >>"$L" 2>&1 && s 2; fi
echo "$N ${X:-kernel} PASS=$(grep -c ^PASS "$L") FAIL=$(grep -c ^FAIL "$L") $(awk '/^FAIL/{print $2}' "$L" | tr '\n' ',')"
