#!/bin/bash
# Title: BT-Version-Audit
# Author: Lucky-Saffron
# Description: Scans nearby Bluetooth devices, reads each one's Bluetooth version and chip maker, and flags devices that match known CVEs so they can be updated.
# Version: 1.0
# Category: reconnaissance

# ---------------- SETTINGS (safe to change) ----------------
SCAN_SECONDS=20     # How long to listen for devices (Classic and BLE each)
QUERY_TIMEOUT=8     # Seconds to wait for each device to answer
IFACE=hci0          # Bluetooth adapter (hci0 = Pager's built-in radio)
# -----------------------------------------------------------

SCRIPT_DIR=$(dirname "$0")
CVE_FILE="$SCRIPT_DIR/vulnerable_versions.txt"
LOOT_DIR="/root/loot/bt_version_audit"
REPORT="$LOOT_DIR/report_$(date +%Y%m%d_%H%M%S).txt"
DEVICES=$(mktemp)
trap 'rm -f "$DEVICES"' EXIT

# --- 1. Pre-flight checks ---
for cmd in hciconfig hcitool timeout; do
    command -v "$cmd" >/dev/null 2>&1 || { ERROR_DIALOG "Missing tool: $cmd"; exit 1; }
done
[ -f "$CVE_FILE" ] || { ERROR_DIALOG "Missing vulnerable_versions.txt"; exit 1; }
hciconfig "$IFACE" >/dev/null 2>&1 || { ERROR_DIALOG "No Bluetooth adapter $IFACE"; exit 1; }
hciconfig "$IFACE" down 2>/dev/null; hciconfig "$IFACE" up 2>/dev/null
mkdir -p "$LOOT_DIR"

# --- 2. Scan for devices (Classic first, then BLE) ---
LED BLUE SLOW
spin=$(START_SPINNER "Scanning Bluetooth")
timeout "$((SCAN_SECONDS + 10))" hcitool -i "$IFACE" scan --flush 2>/dev/null |
    awk 'NR>1 && $1 ~ /:/ {mac=$1; $1=""; sub(/^[ \t]+/,""); print "classic|" mac "|" $0}' >> "$DEVICES"
timeout -s INT "$SCAN_SECONDS" hcitool -i "$IFACE" lescan 2>/dev/null |
    awk '$1 ~ /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/ {mac=$1; $1=""; sub(/^[ \t]+/,""); print "le|" mac "|" $0}' >> "$DEVICES"
STOP_SPINNER "$spin"

# One line per device; keep the first entry that has a real name
sort -t'|' -k2,2 -k3,3r "$DEVICES" | awk -F'|' '!seen[$2]++' > "$DEVICES.u" && mv "$DEVICES.u" "$DEVICES"
TOTAL=$(wc -l < "$DEVICES")
if [ "$TOTAL" -eq 0 ]; then
    LED GREEN
    ALERT "No Bluetooth devices found nearby."
    exit 0
fi
LOG "Found $TOTAL devices. Checking each one..."

# --- 3. Helper: list CVEs from vulnerable_versions.txt that match a device ---
# Args: radio maker version
match_cves() {
    local radio=$1 maker version=$3
    maker=$(echo "$2" | tr '[:upper:]' '[:lower:]')
    while IFS='|' read -r r who range cve desc; do
        case "$r" in ''|\#*) continue ;; esac
        [ "$r" = "any" ] || [ "$r" = "$radio" ] || continue
        who=$(echo "$who" | tr '[:upper:]' '[:lower:]')
        [ "$who" = "*" ] || [[ "$maker" == *"$who"* ]] || continue
        if [ "$range" != "*" ]; then
            awk -v v="$version" -v r="$range" 'BEGIN{split(r,a,"-"); exit !(v+0>=a[1]+0 && v+0<=a[2]+0)}' || continue
        fi
        echo "$cve - $desc"
    done < "$CVE_FILE"
}

# --- 4. Ask each device for its Bluetooth version and chip maker ---
LED CYAN SLOW
spin=$(START_SPINNER "Checking $TOTAL devices")
FLAGGED=0; OK=0; SILENT=0
{
    echo "Bluetooth Version Audit - $(date)"
    echo "Devices found: $TOTAL"
    echo "========================================"
} > "$REPORT"

while IFS='|' read -r radio mac name; do
    [ -z "$name" ] || [ "$name" = "(unknown)" ] && name="Unknown device"
    if [ "$radio" = "classic" ]; then
        info=$(timeout "$QUERY_TIMEOUT" hcitool -i "$IFACE" info "$mac" 2>/dev/null </dev/null)
    else
        info=$(timeout "$QUERY_TIMEOUT" hcitool -i "$IFACE" leinfo "$mac" 2>/dev/null </dev/null)
        echo "$info" | grep -q "LMP Version" ||
            info=$(timeout "$QUERY_TIMEOUT" hcitool -i "$IFACE" leinfo --random "$mac" 2>/dev/null </dev/null)
    fi

    version=$(echo "$info" | sed -n 's/.*LMP Version:[[:space:]]*\([0-9.]*\).*/\1/p' | head -n1)
    subver=$(echo "$info" | sed -n 's/.*LMP Subversion:[[:space:]]*\(0x[0-9a-fA-F]*\).*/\1/p' | head -n1)
    maker=$(echo "$info" | sed -n 's/^[[:space:]]*Manufacturer:[[:space:]]*//p' | sed 's/[[:space:]]*([0-9]*)[[:space:]]*$//' | head -n1)

    if [ -z "$version" ]; then
        SILENT=$((SILENT + 1))
        echo "[NO ANSWER] $name ($mac) - did not respond to version request" >> "$REPORT"
        continue
    fi

    summary="$name ($mac) - BT $version, chip: ${maker:-unknown}, firmware build: ${subver:-?}"
    hits=$(match_cves "$radio" "$maker" "$version")
    if [ -n "$hits" ]; then
        FLAGGED=$((FLAGGED + 1))
        LOG red "UPDATE NEEDED: $name"
        { echo "[UPDATE NEEDED] $summary"; echo "$hits" | sed 's/^/      /'; } >> "$REPORT"
    else
        OK=$((OK + 1))
        LOG green "OK: $name (BT $version)"
        echo "[OK] $summary" >> "$REPORT"
    fi
done < "$DEVICES"
STOP_SPINNER "$spin"

# --- 5. Tell the user ---
{
    echo "========================================"
    echo "Needs update: $FLAGGED | OK: $OK | No answer: $SILENT"
} >> "$REPORT"
LOG "Full report saved to $REPORT"

if [ "$FLAGGED" -gt 0 ]; then
    LED RED
    ALERT "$FLAGGED device(s) may need a Bluetooth update! See report in $LOOT_DIR"
else
    LED GREEN
    ALERT "No known-vulnerable devices found. Checked: $OK, no answer: $SILENT"
fi
