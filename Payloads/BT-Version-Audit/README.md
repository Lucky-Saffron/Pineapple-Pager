# BT-Version-Audit

A simple Bluetooth security check for the WiFi Pineapple Pager.

It scans for nearby Bluetooth devices, such as mice, keyboards, headsets and USB
Bluetooth adapters, and asks each one which Bluetooth version it runs and who made its
chip. It then compares the answers with a list of known vulnerabilities (CVEs) and
tells you which devices may need a firmware or driver update.

## Install

1. Copy this folder to the Pager:
   `/root/payloads/user/reconnaissance/BT-Version-Audit/`
   (keep `payload.sh` and `vulnerable_versions.txt` together).
2. Make it runnable: `chmod +x payload.sh`
3. On the Pager, open **Payloads > User > reconnaissance > BT-Version-Audit** and run it.

## What you will see

| Screen | Meaning |
|---|---|
| Blue blinking LED + "Scanning Bluetooth" | Looking for devices (about 40 seconds) |
| Cyan blinking LED + "Checking N devices" | Asking each device for its version |
| Green line `OK: <name>` | No known issue for this device |
| Red line `UPDATE NEEDED: <name>` | Device matches a known CVE |
| Red LED + alert | At least one device needs attention |
| Green LED + alert | Nothing known-vulnerable found |

Every run saves a full report to `/root/loot/bt_version_audit/report_<date>.txt`, with
each device's name, address, Bluetooth version, chip maker, firmware build number and
the CVEs it matched.

Example report line:
```
[UPDATE NEEDED] Office Mouse (C4:11:22:33:44:55) - BT 4.2, chip: Telink Semiconductor Co. Ltd, firmware build: 0x0001
      CVE-2020-15802 - BLURtooth: pairing keys can be overwritten. Update firmware or replace device.
      CVE-2019-19194 - SweynTooth zero LTK: pairing security can be bypassed. Update firmware.
```

## Settings

At the top of `payload.sh`:
- `SCAN_SECONDS`: how long to listen (default 20 seconds each for Classic and BLE).
- `QUERY_TIMEOUT`: how long to wait for each device to answer (default 8 seconds).
- `IFACE`: the Bluetooth adapter (default `hci0`, the Pager's built-in radio).

## Updating the CVE list

`vulnerable_versions.txt` is plain text. Each line is one rule:
```
RADIO | CHIP MAKER | BT VERSIONS | CVE | WHAT IT MEANS / WHAT TO DO
le|telink|*|CVE-2019-19194|SweynTooth zero LTK: pairing security can be bypassed. Update firmware.
```
To cover a new advisory, add a line at the bottom. No change to the script is needed.

## Limits

- **A match means the device may be affected.** Over the air a device reports only its
  Bluetooth version, chip maker and a firmware build number, not whether a patch is
  installed. Use the build number in the report to check against the vendor's advisory.
- **Many wireless mice are not Bluetooth.** Mice with a small USB receiver (such as
  Logitech Unifying/Bolt and most "2.4 GHz" mice) use their own radio, which the
  Pager's Bluetooth cannot see or check. Only true Bluetooth mice show up.
- **Devices must be visible.** A device shows up only if it is discoverable or
  advertising. A mouse already connected to a PC often stays silent. Run the scan while
  devices are pairing or just switched on, or close to them. A PC's built-in or USB
  Bluetooth adapter shows up only while its Bluetooth settings are open (discoverable).
- Devices that are seen but don't answer the version request are listed as `NO ANSWER`.
- The scan asks each device for information but does not attack or change it. Only
  audit devices you own or have written permission to test.
