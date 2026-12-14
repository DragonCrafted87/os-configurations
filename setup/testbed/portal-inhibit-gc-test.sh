#!/usr/bin/env bash
# portal-inhibit-gc closes a request only when its client name is gone.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
script="${HERE}/../files/portal/portal-inhibit-gc.sh"

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

trees="${work}/trees"
mkdir -p "$trees"
printf '%s\n' ':1.23' >"${work}/owners"
: >"${work}/closed"

gtk="${trees}/org.freedesktop.impl.portal.desktop.gtk"
cat >"$gtk" <<'EOF'
└─ /org/freedesktop/portal/desktop/request
  ├─ /org/freedesktop/portal/desktop/request/1_23
  │ └─ /org/freedesktop/portal/desktop/request/1_23/live
  ├─ /org/freedesktop/portal/desktop/request/1_157434
  │ └─ /org/freedesktop/portal/desktop/request/1_157434/t
  └─ /org/freedesktop/portal/desktop/request/1_160269/nested/nope
EOF

desktop="${trees}/org.freedesktop.portal.Desktop"
printf '%s\n' '/org/freedesktop/portal/desktop/request/1_9/chooser' >"$desktop"

export PORTAL_GC_BUSCTL="${work}/busctl-must-not-run"
export PORTAL_GC_TREE_DIR="$trees"
export PORTAL_GC_OWNERS="${work}/owners"
export PORTAL_GC_CLOSE_LOG="${work}/closed"
export PORTAL_GC_SERVICES="org.freedesktop.impl.portal.desktop.gtk org.freedesktop.portal.Desktop org.freedesktop.impl.portal.desktop.hyprland"

printf '#!/bin/sh\nprintf "busctl called\\n" >&2\nexit 99\n' >"$PORTAL_GC_BUSCTL"
chmod 0755 "$PORTAL_GC_BUSCTL"

"$script"

grep -qxF 'org.freedesktop.impl.portal.desktop.gtk /org/freedesktop/portal/desktop/request/1_157434/t org.freedesktop.impl.portal.Request' "${work}/closed" \
    || fail "dead gtk request was not closed: $(cat "${work}/closed")"
grep -qxF 'org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop/request/1_9/chooser org.freedesktop.portal.Request' "${work}/closed" \
    || fail "dead desktop request was not closed: $(cat "${work}/closed")"
if grep -q '1_23/live' "${work}/closed"; then
    fail "live client request was closed"
fi
if grep -q 'nested/nope' "${work}/closed"; then
    fail "deeper than a request object was closed"
fi
[[ "$(wc -l <"${work}/closed")" -eq 2 ]] || fail "closed $(wc -l <"${work}/closed") requests"

printf '%s\n' "portal-inhibit-gc-test: ok"
