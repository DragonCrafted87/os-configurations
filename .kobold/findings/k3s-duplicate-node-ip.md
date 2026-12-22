# Duplicate k3s node-ip

- Finding: When the systemd unit passes `--node-ip` and
  `/etc/rancher/k3s/config.yaml` also sets `node-ip`, kubelet
  receives `--node-ip=IP,IP` and k3s fails to start.
- Evidence: On 2026-12-22 hoard-drake restarted 22 times with
  `bad --node-ip "192.168.4.103,192.168.4.103"` after `node-ip`
  was added to `config.yaml` while the unit still passed
  `--node-ip`. Removing the `config.yaml` key recovered the node.
  Current `write_config` does not write `node-ip`.
- Scope: live k3s units and `/etc/rancher/k3s/config.yaml`.
- Owner: the k3s role.
- Review trigger: writing `node-ip` into `config.yaml`, or adding
  `--node-ip` to the unit.
