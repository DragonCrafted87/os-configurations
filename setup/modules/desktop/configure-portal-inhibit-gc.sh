#!/usr/bin/env bash
# Install the user timer that closes portal requests whose clients exited.
set -euo pipefail
# shellcheck disable=SC1091
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/lib.sh"

require_user

script_src="${SETUP_FILES_DIR}/portal/portal-inhibit-gc.sh"
script_dest="${DOTFILES_HOME}/bin/portal-inhibit-gc.sh"
ensure_dir "${DOTFILES_HOME}/bin"
if [[ ! -f "$script_dest" ]] || ! cmp -s "$script_src" "$script_dest"; then
    log "install ${script_dest}"
    run install -m 0755 "$script_src" "$script_dest"
fi

install_user_unit "${SETUP_FILES_DIR}/portal/portal-inhibit-gc.service"
install_user_unit "${SETUP_FILES_DIR}/portal/portal-inhibit-gc.timer"
run systemctl --user daemon-reload || true
enable_user_service portal-inhibit-gc.timer
if ! systemctl --user is-active --quiet portal-inhibit-gc.timer; then
    log "start portal-inhibit-gc.timer"
    run systemctl --user start portal-inhibit-gc.timer || true
fi
