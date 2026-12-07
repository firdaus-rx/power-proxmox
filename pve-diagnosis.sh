
#!/bin/bash

# PROXMOX VE - POWER & NETWORK DIAGNOSTIC
# Pemeriksaan read-only, tidak mengubah konfigurasi.

set +e

HASIL="/root/pve-diagnosis-$(date +%Y%m%d-%H%M%S).txt"

{
    echo "================================================"
    echo " PROXMOX POWER & NETWORK DIAGNOSTIC"
    echo "================================================"
    date
    echo

    echo "========== 1. SISTEM =========="
    hostnamectl
    uptime
    who -b
    free -h

    echo
    echo "========== 2. POWER STATE =========="
    cat /sys/power/state
    cat /sys/power/mem_sleep 2>/dev/null
    cat /sys/module/kernel/parameters/consoleblank

    echo
    echo "========== 3. SLEEP TARGET =========="
    systemctl is-enabled sleep.target suspend.target \
        hibernate.target hybrid-sleep.target

    echo
    echo "========== 4. SYSTEMD LOGIND =========="
    systemctl status systemd-logind --no-pager

    echo
    echo "========== 5. NETWORK INTERFACES =========="
    ip -br address
    ip -br link
    ip route

    echo
    echo "========== 6. NETWORK CONFIGURATION =========="
    cat /etc/network/interfaces

    echo
    echo "========== 7. NETWORK DEVICE =========="
    for perangkat in /sys/class/net/*; do
        nama="${perangkat##*/}"

        echo "--- $nama ---"
        cat "$perangkat/operstate" 2>/dev/null
        cat "$perangkat/carrier" 2>/dev/null
        cat "$perangkat/device/power/control" 2>/dev/null
        cat "$perangkat/device/power/runtime_status" 2>/dev/null
    done

    echo
    echo "========== 8. ETHERNET DRIVER =========="
    if command -v ethtool >/dev/null 2>&1; then
        for perangkat in /sys/class/net/*; do
            nama="${perangkat##*/}"
            [[ "$nama" == "lo" ]] && continue

            echo "--- $nama ---"
            ethtool "$nama" 2>&1
            ethtool --show-eee "$nama" 2>&1
        done
    else
        echo "ethtool belum terpasang."
    fi

    echo
    echo "========== 9. PCI NETWORK DEVICE =========="
    lspci -nnk | grep -A4 -Ei 'ethernet|network controller'

    echo
    echo "========== 10. KERNEL POWER LOG =========="
    journalctl -b -k --no-pager | grep -Ei \
        'suspend|hibernate|PM:|ACPI|power|thermal|watchdog' | tail -100

    echo
    echo "========== 11. NETWORK ERROR LOG =========="
    journalctl -b -k --no-pager | grep -Ei \
        'link is down|link is up|NETDEV WATCHDOG|reset adapter|firmware|ethernet|nic|transmit queue|tx timeout' | tail -100

    echo
    echo "========== 12. SYSTEM ERROR =========="
    journalctl -b -p err --no-pager | tail -100

    echo
    echo "========== 13. PREVIOUS BOOT =========="
    journalctl -b -1 -n 80 --no-pager

    echo
    echo "========== 14. PROXMOX SERVICES =========="
    systemctl is-active pveproxy pvedaemon pvestatd \
        pve-cluster networking

    echo
    echo "========== 15. LAST SYSTEM EVENTS =========="
    last -x | head -30

    echo
    echo "========== DIAGNOSTIC COMPLETE =========="

} 2>&1 | tee "$HASIL"

echo
echo "Hasil diagnosis tersimpan:"
echo "$HASIL"
