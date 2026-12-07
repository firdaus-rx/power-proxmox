
#!/bin/bash

# ==========================================================
# PROXMOX VE - PERMANENT DISABLE SLEEP
# Monitor tetap boleh blank
# Server, VM, CT, SSH tetap berjalan
# ==========================================================

set -Eeuo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "Jalankan sebagai root!"
    exit 1
fi

echo "=========================================="
echo " PROXMOX PERMANENT SLEEP PROTECTION"
echo "=========================================="

# 1. Backup konfigurasi sebelumnya
mkdir -p /root/pve-power-backup

for f in \
    /etc/systemd/logind.conf.d/99-pve-power-fix.conf \
    /etc/systemd/sleep.conf.d/99-pve-power-fix.conf
do
    if [[ -f "$f" ]]; then
        cp -n "$f" "/root/pve-power-backup/$(basename "$f").bak"
    fi
done

# 2. Nonaktifkan seluruh target sleep
echo "[1/5] Menonaktifkan Sleep..."

systemctl mask sleep.target
systemctl mask suspend.target
systemctl mask hibernate.target
systemctl mask hybrid-sleep.target

# 3. Konfigurasi systemd sleep
echo "[2/5] Mengunci konfigurasi sleep..."

mkdir -p /etc/systemd/sleep.conf.d

cat > /etc/systemd/sleep.conf.d/99-pve-power-fix.conf <<'EOF'
[Sleep]
AllowSuspend=no
AllowHibernation=no
AllowSuspendThenHibernate=no
AllowHybridSleep=no
EOF

# 4. Konfigurasi tombol Power dan idle
echo "[3/5] Mengatur tombol Power..."

mkdir -p /etc/systemd/logind.conf.d

cat > /etc/systemd/logind.conf.d/99-pve-power-fix.conf <<'EOF'
[Login]
HandlePowerKey=ignore
HandlePowerKeyLongPress=ignore
HandleSuspendKey=ignore
HandleSuspendKeyLongPress=ignore
HandleHibernateKey=ignore
HandleHibernateKeyLongPress=ignore
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
IdleAction=ignore
IdleActionSec=0
EOF

# 5. Reload konfigurasi tanpa restart DBus/logind
echo "[4/5] Reload systemd..."

systemctl daemon-reload

echo "[5/5] Verifikasi..."

for target in \
    sleep.target \
    suspend.target \
    hibernate.target \
    hybrid-sleep.target
do
    status=$(systemctl is-enabled "$target" 2>/dev/null || true)
    echo "$target = $status"
done

echo
echo "Console blank:"
cat /sys/module/kernel/parameters/consoleblank 2>/dev/null || true

echo
echo "=========================================="
echo " KONFIGURASI SELESAI"
echo "=========================================="
echo "Sleep       : DISABLED"
echo "Suspend     : DISABLED"
echo "Hibernate   : DISABLED"
echo "Power Button: IGNORE"
echo "Monitor     : BOLEH BLANK"
echo
echo "Restart logind tidak dilakukan."
echo "Silakan reboot pada waktu aman:"
echo "reboot"
