# Contributing

**English** | [Bahasa Indonesia](CONTRIBUTING.id.md)

## Rules

- Everything stays in one file: `allset-vps.sh`. Bash 4.4 is the minimum.
- Comments are bilingual: an `# EN:` line and an `# ID:` line. Documents need both `X.md` and `X.id.md`.
- No placeholders. A module does what its title says, or it does not exist.
- No `eval`, no `curl | bash`, no secrets, no disabled signature checks.

## Adding a module

1. Write a function `act_<area>_<name>`. Order: discover, assess, plan, back up, execute, verify, report.
2. Ask through `ask`, `choose`, `confirm_action` or `confirm_danger`. They also provide `--set`, `--yes` and `--confirm`.
3. Change files only inside a transaction: `txn_begin`, then `put_file` or `backup_file`, `txn_undo` for other steps, then `txn_commit`. Use `run` for commands so that dry-run works.
4. Validate before a restart. For changes that can cut remote access use `txn_arm` and `txn_keep`.
5. Register it in `register_actions`: `act <id> ro|rw <function> "<title>"`.
6. Add a test, then regenerate the matrix with `bash validation/gen-matrix.sh`.

## Tests

```bash
shellcheck -S warning allset-vps.sh
bash validation/unit.sh                                   # no root, no changes
validation/matrix.sh -j 4 all debian-13                   # containers
validation/services-run.sh debian-13 mail dns php         # real services, after matrix.sh built the image
validation/vm.sh debian-13 debian-13-generic-amd64.qcow2  # needs /dev/kvm
```

The suites change the machine they run on. The runners start them only in disposable containers and VMs. `vm.sh` needs a local image `localhost/allset-qemu` with QEMU, xorriso and an SSH client:

```bash
printf 'FROM docker.io/library/alpine\nRUN apk add qemu-system-x86_64 qemu-img openssh-client xorriso bash\n' | podman build -t localhost/allset-qemu -
```

A distribution may be called fully supported only when the tests passed on it. Put the results in [SUPPORTED-PLATFORMS.md](SUPPORTED-PLATFORMS.md).

## Bug reports

Include the output of `--version`, the distribution, the command, and the relevant log lines. Check them for private data first. Report vulnerabilities as described in [SECURITY.md](SECURITY.md).
