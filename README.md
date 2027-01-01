# Battery Alert

Critical fullscreen Omarchy shell overlay that appears when the battery drops
below **5%** while discharging. It shows an Omarchy-style animation of a USA
NEMA 5-15 plug approaching a wall outlet, and clears as soon as charging
starts.

Works above fullscreen video and games via a Wayland overlay-layer surface.
The session lock screen still owns the locked display.

**Author:** dharin
**Plugin ID:** `io.github.dharin.battery-alert`
**License:** MIT

## Requirements

- [Omarchy](https://omarchy.org/) 4.5+ with Omarchy shell / Quickshell
- A battery reported by UPower (`Quickshell.Services.UPower`)

No extra packages, network access, or privileged helpers.

## Install

```bash
omarchy plugin add https://github.com/dharin/omarchy-battery-alert.git --enable
```

## Usage

Once enabled, the overlay watches UPower automatically:

- **Show** when charge is under 5% and the battery is discharging
- **Hide** when charging begins
- **Notify** once when the battery reaches the critical range, and again when charging starts

Preview without draining the pack:

```bash
omarchy-shell io.github.dharin.battery-alert show
omarchy-shell io.github.dharin.battery-alert hide
omarchy-shell io.github.dharin.battery-alert state
```

## Update

```bash
omarchy plugin update io.github.dharin.battery-alert
```

## Remove

```bash
omarchy plugin remove io.github.dharin.battery-alert
```

## Development

```bash
omarchy plugin validate .
qmllint -I "$OMARCHY_PATH/shell" ./*.qml
```

## Marketplace metadata

- **Category:** Hardware
- **Tags:** power-management, system, quickshell
