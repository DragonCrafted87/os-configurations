# k3s installer rewrites the unit

- Finding: `get.k3s.io` rewrites `/etc/systemd/system/k3s.service`
  to a bare `k3s server` or `k3s agent` ExecStart and drops flags
  already on the unit, including `--node-ip`. A later version bump
  replaces `/usr/local/bin/k3s` and restarts the existing unit.
- Evidence: On 2026-12-22 `get.k3s.io` on hoard-drake wrote a unit
  whose ExecStart was bare `k3s server`. The previous unit was
  restored from a copy. `install-k3s.sh` calls that installer only
  when `install_needed` is true.
- Scope: `setup/modules/compute/install-k3s.sh` and live k3s units.
- Owner: the k3s role.
- Review trigger: a change to `run_installer`, or an upgrade path
  that runs `get.k3s.io` on a node that already has k3s.
