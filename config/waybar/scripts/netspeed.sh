#!/usr/bin/env bash
# Network speed monitor for Waybar (custom/netspeed)
# Auto-detects the active interface, shows ↓/↑ speeds in human-readable units.

get_iface() {
    # Prefer the default-route interface; fall back to first non-lo UP iface
    local iface
    iface=$(ip route show default 2>/dev/null | awk '/default/{print $5; exit}')
    if [[ -z "$iface" ]]; then
        iface=$(ip -o link show up 2>/dev/null | awk -F': ' '$2 != "lo" {print $2; exit}')
    fi
    echo "$iface"
}

human() {
    local bytes=$1
    if (( bytes >= 1073741824 )); then
        printf "%.1f G" "$(echo "$bytes / 1073741824" | bc -l)"
    elif (( bytes >= 1048576 )); then
        printf "%.1f M" "$(echo "$bytes / 1048576" | bc -l)"
    elif (( bytes >= 1024 )); then
        printf "%.0f K" "$(echo "$bytes / 1024" | bc -l)"
    else
        printf "%d B" "$bytes"
    fi
}

prev_rx=0
prev_tx=0

while true; do
    iface=$(get_iface)

    if [[ -z "$iface" || ! -d "/sys/class/net/$iface" ]]; then
        echo '{"text": "󰲛 —", "tooltip": "No network", "class": "disconnected"}'
        sleep 2
        continue
    fi

    rx=$(< "/sys/class/net/$iface/statistics/rx_bytes")
    tx=$(< "/sys/class/net/$iface/statistics/tx_bytes")

    if (( prev_rx > 0 )); then
        drx=$(( rx - prev_rx ))
        dtx=$(( tx - prev_tx ))
        # Negative means interface changed — skip
        if (( drx < 0 )) || (( dtx < 0 )); then
            drx=0; dtx=0
        fi
        down=$(human "$drx")
        up=$(human "$dtx")
        tooltip="$iface  ↓ $down/s  ↑ $up/s"
        printf '{"text": "↓ %s ↑ %s", "tooltip": "%s", "class": "connected"}\n' "$down" "$up" "$tooltip"
    fi

    prev_rx=$rx
    prev_tx=$tx
    sleep 1
done
