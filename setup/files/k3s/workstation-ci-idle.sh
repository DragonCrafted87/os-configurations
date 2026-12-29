#!/usr/bin/env bash
# Label this workstation idle for Forgeledger CI.
#   workstation-ci-idle idle     hypridle says the session is idle
#   workstation-ci-idle active   someone is at the machine
#   workstation-ci-idle check    boot and session watch
# The helper does not cordon, drain, or delete pods. A CI pod already
# running here is left to finish.

set -euo pipefail

if [[ -n "${WORKSTATION_CI_ROLE_FILE:-}" ]]; then
    role_file="$WORKSTATION_CI_ROLE_FILE"
elif [[ -n "${HOME:-}" ]]; then
    role_file="${HOME}/.config/dot-files/role"
else
    role_file=""
fi
machine_role_file="${WORKSTATION_CI_MACHINE_ROLE_FILE:-/etc/rancher/k3s/machine-role}"
kubeconfig="${WORKSTATION_CI_KUBECONFIG:-/etc/rancher/k3s/workstation.kubeconfig}"
node="${WORKSTATION_CI_NODE_NAME:-$(hostname -s)}"
state_dir="${WORKSTATION_CI_STATE_DIR:-/var/lib/workstation-ci-idle}"
label="homelab.stealthdragonland.net/ci-idle"
action="${1:-check}"
boot_wait="${WORKSTATION_CI_BOOT_WAIT:-300}"

# sudo resets PATH to secure_path, which omits /usr/local/bin where
# install-k3s.sh links kubectl. Call that binary by its install path.
if [[ -n "${WORKSTATION_CI_KUBECTL:-}" ]]; then
    kubectl_bin="$WORKSTATION_CI_KUBECTL"
elif [[ -x /usr/local/bin/kubectl ]]; then
    kubectl_bin="/usr/local/bin/kubectl"
else
    kubectl_bin="$(command -v kubectl || true)"
fi
if [[ -z "$kubectl_bin" || ! -x "$kubectl_bin" ]]; then
    printf 'workstation-ci-idle: kubectl is missing\n' >&2
    exit 1
fi

read_role() {
    local file="$1"
    if [[ -f "$file" ]]; then
        tr -d '[:space:]' <"$file"
    fi
}

role="$(read_role "$role_file")"
if [[ -z "$role" ]]; then
    role="$(read_role "$machine_role_file")"
fi
if [[ "$role" != "workstation" ]]; then
    printf 'workstation-ci-idle: saved role is %s\n' "${role:-unset}" >&2
    exit 1
fi

case "$action" in
    active | idle | check) ;;
    *)
        printf 'usage: %s active|idle|check\n' "${0##*/}" >&2
        exit 2
        ;;
esac

export KUBECONFIG="$kubeconfig"

run_kubectl() {
    if [[ "$(id -u)" -eq 0 ]]; then
        "$kubectl_bin" "$@"
    else
        sudo -n env KUBECONFIG="$kubeconfig" "$kubectl_bin" "$@"
    fi
}

mkdir -p "$state_dir"
state_file="${state_dir}/source"
idle_source="none"
if [[ -f "$state_file" ]]; then
    idle_source="$(tr -d '[:space:]' <"$state_file")"
fi

write_source() {
    printf '%s\n' "$1" >"$state_file"
}

set_idle() {
    run_kubectl label node "$node" "${label}=true" --overwrite >/dev/null
}

clear_idle() {
    # Removing a label that is already gone is success: a second active
    # tick and a boot-wait check both land here.
    run_kubectl label node "$node" "${label}-" >/dev/null 2>&1 || true
}

graphical_session() {
    if [[ -n "${WORKSTATION_CI_SESSION:-}" ]]; then
        [[ "$WORKSTATION_CI_SESSION" == "1" ]]
        return
    fi
    local id type class
    while read -r id _; do
        [[ -n "$id" ]] || continue
        class="$(loginctl show-session "$id" -p Class --value 2>/dev/null || true)"
        type="$(loginctl show-session "$id" -p Type --value 2>/dev/null || true)"
        if [[ "$class" == "user" && ( "$type" == "wayland" || "$type" == "x11" ) ]]; then
            return 0
        fi
    done < <(loginctl list-sessions --no-legend 2>/dev/null || true)
    return 1
}

uptime_seconds() {
    if [[ -n "${WORKSTATION_CI_UPTIME:-}" ]]; then
        printf '%s\n' "$WORKSTATION_CI_UPTIME"
        return
    fi
    awk '{print int($1)}' /proc/uptime
}

case "$action" in
    idle)
        set_idle
        write_source hypridle
        ;;
    active)
        clear_idle
        write_source none
        ;;
    check)
        if graphical_session; then
            # Hypridle owns the label while a graphical session is logged in.
            # A leftover idle mark from the no-session path is cleared once.
            if [[ "$idle_source" == "check" ]]; then
                clear_idle
                write_source none
            fi
            exit 0
        fi
        if (("$(uptime_seconds)" >= boot_wait)); then
            set_idle
            write_source check
        else
            clear_idle
            write_source none
        fi
        ;;
esac
