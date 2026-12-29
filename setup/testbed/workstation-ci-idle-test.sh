#!/usr/bin/env bash
# Idle, active, boot wait, and a graphical session drive the CI idle label.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="${repo}/setup/files/k3s/workstation-ci-idle.sh"

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

[[ -x "$script" ]] || fail "workstation-ci-idle is not executable"
grep -q 'kubectl cordon' "$script" && fail "helper cordons the node"
grep -q 'kubectl drain' "$script" && fail "helper drains the node"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "${work}/bin"
printf 'workstation\n' >"${work}/role"
printf 'server\n' >"${work}/server-role"

cat >"${work}/bin/kubectl" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"${KLOG}"
exit 0
EOF
cat >"${work}/bin/sudo" <<'EOF'
#!/bin/bash
[[ "$1" == "-n" ]] && shift
if [[ "$1" == "env" ]]; then
    shift
    export "$1"
    shift
fi
# Match sudo secure_path: /usr/local/bin is absent.
PATH="/usr/sbin:/usr/bin:/sbin:/bin"
export PATH
exec "$@"
EOF
chmod 0755 "${work}/bin/kubectl" "${work}/bin/sudo"

run_helper() {
    PATH="${work}/bin:${PATH}" \
        HOME="${work}" \
        WORKSTATION_CI_ROLE_FILE="${work}/role" \
        WORKSTATION_CI_KUBECONFIG="${work}/kube" \
        WORKSTATION_CI_KUBECTL="${work}/bin/kubectl" \
        WORKSTATION_CI_NODE_NAME="runewyrm" \
        WORKSTATION_CI_SESSION="${SESSION}" \
        WORKSTATION_CI_UPTIME="${UPTIME}" \
        WORKSTATION_CI_STATE_DIR="${work}/state" \
        KLOG="${work}/kubectl.log" \
        "$script" "$1"
}

: >"${work}/kube"
: >"${work}/kubectl.log"
SESSION=0 UPTIME=10 run_helper idle
grep -q 'label node runewyrm homelab.stealthdragonland.net/ci-idle=true --overwrite' \
    "${work}/kubectl.log" || fail "idle did not set the label"

: >"${work}/kubectl.log"
SESSION=1 UPTIME=10 run_helper active
grep -q 'label node runewyrm homelab.stealthdragonland.net/ci-idle-' \
    "${work}/kubectl.log" || fail "active did not clear the label"

: >"${work}/kubectl.log"
SESSION=0 UPTIME=120 run_helper check
grep -q 'ci-idle=true' "${work}/kubectl.log" && fail "check marked idle before five minutes"
grep -q 'ci-idle-' "${work}/kubectl.log" || fail "check did not keep the node unlabeled during boot wait"

: >"${work}/kubectl.log"
SESSION=0 UPTIME=300 run_helper check
grep -q 'label node runewyrm homelab.stealthdragonland.net/ci-idle=true --overwrite' \
    "${work}/kubectl.log" || fail "check did not mark idle after five minutes with no session"

: >"${work}/kubectl.log"
SESSION=0 UPTIME=400 run_helper idle
: >"${work}/kubectl.log"
SESSION=1 UPTIME=400 run_helper check
grep -q 'ci-idle-' "${work}/kubectl.log" && fail "check cleared hypridle idle while a graphical session is logged in"
grep -q 'ci-idle=true' "${work}/kubectl.log" && fail "check rewrote the idle label while hypridle owns it"

rm -rf "${work}/state"
: >"${work}/kubectl.log"
SESSION=0 UPTIME=400 run_helper check
: >"${work}/kubectl.log"
SESSION=1 UPTIME=400 run_helper check
grep -q 'label node runewyrm homelab.stealthdragonland.net/ci-idle-' \
    "${work}/kubectl.log" || fail "check did not clear idle when a graphical session appeared"

if PATH="${work}/bin:${PATH}" HOME="${work}" \
    WORKSTATION_CI_ROLE_FILE="${work}/server-role" \
    WORKSTATION_CI_MACHINE_ROLE_FILE="${work}/missing-role" \
    WORKSTATION_CI_KUBECONFIG="${work}/kube" \
    WORKSTATION_CI_KUBECTL="${work}/bin/kubectl" \
    WORKSTATION_CI_STATE_DIR="${work}/state" \
    KLOG="${work}/kubectl.log" \
    "$script" idle >/dev/null 2>&1; then
    fail "server role ran the helper"
fi

: >"${work}/kubectl.log"
printf 'workstation\n' >"${work}/machine-role"
PATH="${work}/bin:${PATH}" HOME="${work}" \
    WORKSTATION_CI_ROLE_FILE="${work}/missing-user-role" \
    WORKSTATION_CI_MACHINE_ROLE_FILE="${work}/machine-role" \
    WORKSTATION_CI_KUBECONFIG="${work}/kube" \
    WORKSTATION_CI_KUBECTL="${work}/bin/kubectl" \
    WORKSTATION_CI_NODE_NAME="runewyrm" \
    WORKSTATION_CI_STATE_DIR="${work}/state" \
    KLOG="${work}/kubectl.log" \
    "$script" idle
grep -q 'ci-idle=true' "${work}/kubectl.log" \
    || fail "root machine-role did not allow the helper"

grep -Eq 'cordon|drain|delete' "${work}/kubectl.log" && fail "kubectl log has a cordon, drain, or delete"

# systemd starts the helper with no HOME. sudo's PATH also omits
# /usr/local/bin, so the helper has to call kubectl by absolute path.
: >"${work}/kubectl.log"
rm -rf "${work}/state"
env -u HOME PATH="${work}/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    WORKSTATION_CI_ROLE_FILE="${work}/missing-user-role" \
    WORKSTATION_CI_MACHINE_ROLE_FILE="${work}/machine-role" \
    WORKSTATION_CI_KUBECONFIG="${work}/kube" \
    WORKSTATION_CI_KUBECTL="${work}/bin/kubectl" \
    WORKSTATION_CI_NODE_NAME="runewyrm" \
    WORKSTATION_CI_SESSION=0 \
    WORKSTATION_CI_UPTIME=400 \
    WORKSTATION_CI_STATE_DIR="${work}/state" \
    KLOG="${work}/kubectl.log" \
    "$script" check
grep -q 'label node runewyrm homelab.stealthdragonland.net/ci-idle=true --overwrite' \
    "${work}/kubectl.log" \
    || fail "check with no HOME and a sudo PATH did not mark idle"

printf '%s\n' "workstation ci idle ok"
