# Xbox Elite + wireless dongle

`configure-xbox-controller` installs the dongle stack and then runs
`configure-xbox-bluetooth`:

- `xone` (DKMS) — official Xbox Wireless Adapter and USB GIP devices
- dongle firmware extracted from Microsoft's Windows driver
- `xpadneo` (DKMS) — Bluetooth, including Elite 2 paddles and profiles
- `steam-devices` udev rules when the package exists

Wired USB often already works with in-tree `xpad`. The **dongle does not**.

## Pair the dongle

1. Unplug Xbox devices before the first install, then reboot after DKMS builds.
1. Plug the adapter into a USB-A port on the machine (avoid cheap hubs).
   The role installs `99-xbox-wireless-adapter.rules`, which keeps the
   adapter out of USB autosuspend. A suspended dongle on this hub chain
   does not wake when the pad connects.
1. Hold the button on the dongle until its LED blinks.
1. Hold the pair button on the Elite until the Xbox button blinks.
1. Both LEDs go solid when paired.

Check:

```bash
lsusb | grep -i microsoft
lsmod | grep -E 'xone|xpad'
cat /proc/bus/input/devices | grep -A2 -i xbox
```

Steam should show an Xbox controller under Settings → Controller. Enable
Steam Input for titles that need the paddles remapped; leave it off when
the game already understands an Xbox pad.

## Bluetooth instead of the dongle

`[htpc]` runs `configure-xbox-bluetooth`. That installs `xpadneo` and
does not install the dongle driver. `configure-bluetooth-login` sets
`Privacy=device`, which is what a firmware 5.x pad needs in order to
reconnect after pairing.

Pair in blueman / `bluetoothctl`. `xpadneo` exposes paddles on the
default Elite profile (no profile LED). Profiles copied from the
Windows Xbox Accessories app still apply.

Do not pair the same pad over Bluetooth and the dongle at the same time.

## Skip xpadneo

```bash
XBOX_INSTALL_XPADNEO=0 ./setup/modules/desktop/configure-xbox-controller.sh
```
