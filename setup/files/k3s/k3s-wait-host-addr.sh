#!/bin/sh
# Flannel binds the first address on the keepalived interface. Wait
# until the host address is there so the registration VIP is added
# second and stays a secondary address.
set -eu

vip=${K3S_VIP:-}
iface=${K3S_VIP_IFACE:-}
tries=${K3S_WAIT_TRIES:-90}
pause=${K3S_WAIT_SLEEP:-1}

if [ -z "$vip" ] || [ -z "$iface" ]; then
    echo "k3s-wait-host-addr: set K3S_VIP and K3S_VIP_IFACE" >&2
    exit 1
fi

n=0
while [ "$n" -lt "$tries" ]; do
    n=$((n + 1))
    addrs=$(ip -4 -o addr show dev "$iface" scope global \
        | sed -n 's/.* inet \([^ /]*\)\/.*/\1/p')
    # shellcheck disable=SC2086
    for addr in $addrs; do
        if [ -n "$addr" ] && [ "$addr" != "$vip" ]; then
            exit 0
        fi
    done
    if [ "$n" -ge "$tries" ]; then
        break
    fi
    sleep "$pause"
done

echo "k3s-wait-host-addr: ${iface} has no address other than ${vip}" >&2
exit 1
