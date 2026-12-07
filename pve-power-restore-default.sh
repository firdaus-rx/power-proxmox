
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# PROXMOX VE - RESTORE DEFAULT POWER MANAGEMENT
# Menghapus konfigurasi power fix dan mengembalikan
# konfigurasi systemd ke pengaturan bawaan.
# ============================================================

if [[ "$EUID" -ne 0 ]]; then
    echo "Jalankan sebagai root!"
    exit 1
fi

echo "================================================"
echo " PROXMOX VE RESTORE DEFAULT POWER MANAGEMENT"
echo "================================================"

read -r -p "Yakin ingin mengembalikan konfigurasi default? (y/N): " jawab

if [[ "$jawab" != "y" && "$jawab" != "Y" ]]; then
    echo "Dibatalkan."
    exit 0
fi

echo "[1/6] Menghapus konfigurasi power fix..."

rm -f /etc/systemd/logind.conf.d/99-pve-power-fix.conf
rm -f /etc/systemd/sleep.conf.d/99-pve-power-fix.conf

# Menghapus konfigurasi tambahan dari script sebelumnya.
rm -f /etc/systemd/logind.conf.d/99-power-management.conf
rm -f /etc/systemd/sleep.conf.d/99-disable-sleep.conf

echo "[2/6] Membuka kembali target sleep..."

systemctl unmask sleep.target
systemctl unmask suspend.target
systemctl unmask hibernate.target
systemctl unmask hybrid-sleep.target

echo "[3/6] Memuat ulang systemd..."

systemctl daemon-reload

echo "[4/6] Memuat ulang systemd-logind..."

systemctl restart systemd-logind || true

echo "[5/6] Memeriksa konfigurasi..."

for target in \
    sleep.target \
    suspend.target \
    hibernate.target \
    hybrid-sleep.target
do
    echo "$target: $(systemctl is-enabled "$target" 2>/dev/null || true)"
done

echo "[6/6] Selesai."

echo "================================================"
echo " RESTORE DEFAULT SELESAI"
echo "================================================"

echo "Konfigurasi power management tambahan telah dihapus."
echo "Target sleep telah di-unmask."
echo
echo "Disarankan reboot:"
echo "reboot"
