#!/usr/bin/env bash
# Close xdg-desktop-portal requests whose D-Bus clients are gone.
# hypridle records the portal as the ScreenSaver inhibitor, so a
# request that outlives its client blocks idle until logout.
set -euo pipefail

busctl_bin="${PORTAL_GC_BUSCTL:-busctl}"
services="${PORTAL_GC_SERVICES:-org.freedesktop.impl.portal.desktop.gtk org.freedesktop.impl.portal.desktop.hyprland org.freedesktop.portal.Desktop}"

sender_name() {
    local component="$1"
    printf ':%s\n' "${component//_/.}"
}

request_interface() {
    local service="$1"
    case "$service" in
        *.impl.portal.*)
            printf '%s\n' org.freedesktop.impl.portal.Request
            ;;
        *)
            printf '%s\n' org.freedesktop.portal.Request
            ;;
    esac
}

name_is_owned() {
    local name="$1"
    if [[ -n "${PORTAL_GC_OWNERS:-}" ]]; then
        grep -qxF -- "$name" "$PORTAL_GC_OWNERS"
        return
    fi
    "$busctl_bin" --user call org.freedesktop.DBus /org/freedesktop/DBus \
        org.freedesktop.DBus GetNameOwner s "$name" >/dev/null 2>&1
}

tree_of() {
    local service="$1"
    local file
    if [[ -n "${PORTAL_GC_TREE_DIR:-}" ]]; then
        file="${PORTAL_GC_TREE_DIR}/${service}"
        if [[ -f "$file" ]]; then
            cat "$file"
        fi
        return 0
    fi
    "$busctl_bin" --user tree "$service" 2>/dev/null || true
}

close_request() {
    local service="$1"
    local path="$2"
    local iface="$3"
    if [[ -n "${PORTAL_GC_CLOSE_LOG:-}" ]]; then
        printf '%s %s %s\n' "$service" "$path" "$iface" >>"${PORTAL_GC_CLOSE_LOG}"
        return 0
    fi
    "$busctl_bin" --user call "$service" "$path" "$iface" Close >/dev/null
}

declare -A closed=()
read -r -a service_list <<<"$services"
for service in "${service_list[@]}"; do
    tree="$(tree_of "$service")"
    [[ -n "$tree" ]] || continue
    while IFS= read -r path; do
        [[ -n "$path" ]] || continue
        prefix="/org/freedesktop/portal/desktop/request/"
        [[ "$path" == "$prefix"* ]] || continue
        rest="${path#"$prefix"}"
        [[ "$rest" == */* ]] || continue
        sender_component="${rest%%/*}"
        token="${rest#*/}"
        [[ -n "$sender_component" && -n "$token" && "$token" != */* ]] || continue
        name="$(sender_name "$sender_component")"
        if name_is_owned "$name"; then
            continue
        fi
        key="${service} ${path}"
        [[ -n "${closed[$key]:-}" ]] && continue
        closed[$key]=1
        iface="$(request_interface "$service")"
        printf 'portal-inhibit-gc: close %s %s (%s)\n' "$service" "$path" "$name"
        if ! close_request "$service" "$path" "$iface"; then
            printf 'portal-inhibit-gc: close failed for %s\n' "$path" >&2
        fi
    done < <(printf '%s\n' "$tree" | grep -oE '/org/freedesktop/portal/desktop/request/[^[:space:]]+' || true)
done
