#!/usr/bin/env bash
# The wait exits when the interface has an address that is not the VIP.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="${repo}/setup/files/k3s/k3s-wait-host-addr.sh"

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

[[ -x "$script" ]] || fail "wait script is not executable"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cat >"${work}/ip" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"${WAIT_LOG}"
count="$(wc -l <"${WAIT_LOG}")"
if [[ "$count" -lt "${WAIT_READY_ON:-1}" ]]; then
    if [[ -n "${WAIT_EARLY:-}" ]]; then
        printf '%s\n' "$WAIT_EARLY"
    fi
    exit 0
fi
printf '%s\n' "$WAIT_READY"
exit 0
EOF
chmod 0755 "${work}/ip"

run_wait() {
    PATH="${work}:${PATH}" \
        K3S_VIP=192.168.0.52 \
        K3S_VIP_IFACE=eth0 \
        K3S_WAIT_TRIES="${1}" \
        K3S_WAIT_SLEEP=0 \
        WAIT_LOG="${work}/ip.log" \
        WAIT_READY="${2}" \
        WAIT_READY_ON="${3}" \
        WAIT_EARLY="${4:-}" \
        "$script"
}

: >"${work}/ip.log"
run_wait 3 '2: eth0 inet 192.168.0.54/16 scope global eth0' 1
grep -q 'dev eth0' "${work}/ip.log" || fail "did not look at the interface"

: >"${work}/ip.log"
run_wait 3 '2: eth0 inet 192.168.0.54/16 scope global eth0' 2 \
    '2: eth0 inet 192.168.0.52/16 scope global eth0'

: >"${work}/ip.log"
if run_wait 2 '2: eth0 inet 192.168.0.52/16 scope global eth0' 99; then
    fail "VIP-only interface was accepted"
fi

printf '%s\n' "k3s wait host addr ok"
