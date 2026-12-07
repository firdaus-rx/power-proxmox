
#!/bin/bash

set -e

# ==========================================
# PERBAIKAN POWER MANAGEMENT PROXMOX VE
# Monitor boleh blank, server tetap aktif
# ==========================================

if [[ $EUID -ne 0 ]]; then
    echo "Jalankan script sebagai root!"
    exit 1
fi

echo "======================================"
echo " PROXMOX POWER MANAGEMENT FIX"
echo "======================================"

# 1. Nonaktifkan Sleep, Suspend, Hibernate
echo "[1/6] Menonaktifkan mode Sleep..."

systemctl mask sleep.target
systemctl mask suspend.target
systemctl mask hibernate.target
systemctl mask hybrid-sleep.target

# 2. Konfigurasi systemd sleep
echo "[2/6] Mengatur konfigurasi systemd..."

mkdir -p /etc/systemd/sleep.conf.d

cat > /etc/systemd/sleep.conf.d/99-disable-sleep.conf <<'EOF'
[Sleep]
AllowSuspend=no
AllowHibernation=no
AllowSuspendThenHibernate=no
AllowHybridSleep=no
EOF

# 3. Konfigurasi tombol Power
echo "[3/6] Mengatur tombol Power..."

mkdir -p /etc/systemd/logind.conf.d

cat > /etc/systemd/logind.conf.d/99-power-management.conf <<'EOF'
[Login]
HandlePowerKey=ignore
HandlePowerKeyLongPress=ignore
HandleSuspendKey=ignore
HandleHibernateKey=ignore
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
IdleAction=ignore
IdleActionSec=0
EOF

# 4. Pastikan console blank tetap aktif
echo "[4/6] Mempertahankan monitor blank..."

# Tidak mengubah consoleblank.
# Monitor tetap boleh blank setelah waktu yang ditentukan.

# 5. Reload konfigurasi
echo "[5/6] Memuat ulang konfigurasi..."

systemctl daemon-reload
systemctl restart systemd-logind

# 6. Verifikasi
echo "[6/6] Verifikasi konfigurasi..."

echo ""
echo "Status target Sleep:"
systemctl is-enabled sleep.target suspend.target hibernate.target hybrid-sleep.target

echo ""
echo "Waktu console blank:"
cat /sys/module/kernel/parameters/consoleblank

echo ""
echo "======================================"
echo " KONFIGURASI SELESAI"
echo "======================================"
echo "Sleep       : DISABLED"
echo "Suspend     : DISABLED"
echo "Hibernate   : DISABLED"
echo "Power Button: IGNORE"
echo "Monitor     : Tetap boleh blank"
echo ""
echo "Silakan reboot Proxmox:"
echo "reboot"
