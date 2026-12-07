
#!/usr/bin/env bash

# ============================================================
# PROXMOX VE - ULTIMATE POWER MANAGEMENT FIX
# Tujuan:
# - Server tetap aktif 24/7
# - Monitor boleh blank / mati otomatis
# - Tidak boleh suspend, sleep, atau hibernate
# - VM dan CT tetap berjalan
# - Tidak mengubah konfigurasi jaringan
#
# Perintah:
# ./pve-power-fix.sh install
# ./pve-power-fix.sh status
# ./pve-power-fix.sh restore
# ============================================================

set -Eeuo pipefail

VERSI="1.0.0"
DIREKTORI_DATA="/var/lib/pve-power-fix"
DIREKTORI_CADANGAN="$DIREKTORI_DATA/backup"
BERKAS_PENANDA="$DIREKTORI_DATA/backup-location"

BERKAS_LOGIND="/etc/systemd/logind.conf.d/99-pve-power-fix.conf"
BERKAS_SLEEP="/etc/systemd/sleep.conf.d/99-pve-power-fix.conf"

TARGET_SLEEP=(
    sleep.target
    suspend.target
    hibernate.target
    hybrid-sleep.target
)

LAYANAN_PVE=(
    pveproxy
    pvedaemon
    pvestatd
    pve-cluster
    pve-guests
)

# ------------------------------------------------------------
# WARNA TERMINAL
# ------------------------------------------------------------

MERAH='\033[0;31m'
HIJAU='\033[0;32m'
KUNING='\033[1;33m'
BIRU='\033[0;34m'
RESET='\033[0m'

info() {
    echo -e "${BIRU}[INFO]${RESET} $1"
}

berhasil() {
    echo -e "${HIJAU}[OK]${RESET} $1"
}

peringatan() {
    echo -e "${KUNING}[WARNING]${RESET} $1"
}

gagal() {
    echo -e "${MERAH}[ERROR]${RESET} $1"
}

garis() {
    echo "============================================================"
}

# ------------------------------------------------------------
# VALIDASI SISTEM
# ------------------------------------------------------------

validasi() {
    if [[ "$EUID" -ne 0 ]]; then
        gagal "Script harus dijalankan sebagai root."
        exit 1
    fi

    if ! command -v systemctl >/dev/null 2>&1; then
        gagal "systemctl tidak ditemukan."
        exit 1
    fi

    if [[ ! -d /etc/systemd ]]; then
        gagal "Sistem systemd tidak ditemukan."
        exit 1
    fi
}

# ------------------------------------------------------------
# BACKUP KONFIGURASI
# ------------------------------------------------------------

cadangkan_berkas() {
    local berkas="$1"
    local nama="$2"

    mkdir -p "$DIREKTORI_CADANGAN"

    if [[ ! -f "$DIREKTORI_CADANGAN/$nama.ada" ]]; then
        if [[ -f "$berkas" ]]; then
            cp -a "$berkas" "$DIREKTORI_CADANGAN/$nama"
            touch "$DIREKTORI_CADANGAN/$nama.ada"
        else
            touch "$DIREKTORI_CADANGAN/$nama.tidak-ada"
        fi
    fi
}

buat_cadangan() {
    mkdir -p "$DIREKTORI_DATA"

    if [[ -f "$BERKAS_PENANDA" ]]; then
        info "Backup sebelumnya masih tersedia."
        return
    fi

    info "Membuat backup konfigurasi..."

    rm -rf "$DIREKTORI_CADANGAN"
    mkdir -p "$DIREKTORI_CADANGAN"

    cadangkan_berkas "$BERKAS_LOGIND" "logind.conf"
    cadangkan_berkas "$BERKAS_SLEEP" "sleep.conf"

    # Catat kondisi awal target systemd.
    for target in "${TARGET_SLEEP[@]}"; do
        status_awal="$(systemctl is-enabled "$target" 2>/dev/null || true)"

        printf '%s=%s\n' "$target" "$status_awal" \
            >> "$DIREKTORI_CADANGAN/status-target.txt"
    done

    printf '%s\n' "$DIREKTORI_CADANGAN" > "$BERKAS_PENANDA"

    berhasil "Backup selesai: $DIREKTORI_CADANGAN"
}

# ------------------------------------------------------------
# INSTALASI POWER MANAGEMENT
# ------------------------------------------------------------

instalasi() {
    garis
    echo " PROXMOX VE ULTIMATE POWER FIX v$VERSI"
    garis

    validasi
    buat_cadangan

    # 1. Konfigurasi systemd sleep
    info "Menonaktifkan seluruh mode sleep..."

    mkdir -p /etc/systemd/sleep.conf.d

    cat > "$BERKAS_SLEEP" <<'EOF'
[Sleep]
AllowSuspend=no
AllowHibernation=no
AllowSuspendThenHibernate=no
AllowHybridSleep=no
EOF

    berhasil "Konfigurasi Sleep dibuat."

    # 2. Konfigurasi systemd logind
    info "Mengatur tombol Power dan aktivitas idle..."

    mkdir -p /etc/systemd/logind.conf.d

    cat > "$BERKAS_LOGIND" <<'EOF'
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

    berhasil "Konfigurasi tombol Power selesai."

    # 3. Mask seluruh target sleep
    info "Melindungi sistem dari suspend dan hibernate..."

    for target in "${TARGET_SLEEP[@]}"; do
        systemctl mask "$target"
        berhasil "$target dinonaktifkan."
    done

    # 4. Reload systemd
    info "Memuat ulang konfigurasi systemd..."

    systemctl daemon-reload

    # 5. Restart logind
    info "Memuat ulang systemd-logind..."

    if systemctl restart systemd-logind; then
        berhasil "systemd-logind berhasil direstart."
    else
        peringatan "Restart logind gagal. Periksa status layanan."
    fi

    # 6. Informasi monitor
    info "Memeriksa konfigurasi monitor..."

    if [[ -f /sys/module/kernel/parameters/consoleblank ]]; then
        waktu_blank="$(cat /sys/module/kernel/parameters/consoleblank)"
        berhasil "Console blank tetap menggunakan nilai: $waktu_blank detik."
    fi

    # 7. Status layanan Proxmox
    info "Memeriksa layanan Proxmox..."

    for layanan in "${LAYANAN_PVE[@]}"; do
        if systemctl is-active --quiet "$layanan"; then
            berhasil "$layanan aktif."
        else
            peringatan "$layanan tidak aktif atau tidak tersedia."
        fi
    done

    garis
    berhasil "INSTALASI SELESAI"
    garis

    echo
    echo "Sleep       : Disabled"
    echo "Suspend     : Disabled"
    echo "Hibernate   : Disabled"
    echo "Hybrid Sleep: Disabled"
    echo "Power Button: Ignore"
    echo "Idle Action : Ignore"
    echo "Monitor     : Tetap boleh blank"
    echo "Network     : Tidak diubah"
    echo "VM / CT     : Tidak dihentikan"
    echo

    peringatan "Disarankan reboot untuk memastikan seluruh konfigurasi berlaku."
    echo "Jalankan: reboot"
}

# ------------------------------------------------------------
# PEMERIKSAAN STATUS
# ------------------------------------------------------------

status() {
    validasi

    garis
    echo " PROXMOX POWER MANAGEMENT STATUS"
    garis

    echo
    echo "[1] Status target Sleep"

    for target in "${TARGET_SLEEP[@]}"; do
        kondisi="$(systemctl is-enabled "$target" 2>/dev/null || true)"

        if [[ "$kondisi" == "masked" ]]; then
            berhasil "$target : MASKED"
        else
            peringatan "$target : $kondisi"
        fi
    done

    echo
    echo "[2] Status layanan systemd-logind"

    systemctl is-active systemd-logind || true

    echo
    echo "[3] Status layanan Proxmox"

    for layanan in "${LAYANAN_PVE[@]}"; do
        if systemctl is-active --quiet "$layanan"; then
            berhasil "$layanan : ACTIVE"
        else
            peringatan "$layanan : INACTIVE / NOT FOUND"
        fi
    done

    echo
    echo "[4] Konfigurasi monitor blank"

    if [[ -f /sys/module/kernel/parameters/consoleblank ]]; then
        echo "Console blank: $(cat /sys/module/kernel/parameters/consoleblank) detik"
    else
        echo "Parameter consoleblank tidak tersedia."
    fi

    echo
    echo "[5] Konfigurasi tombol Power"

    if [[ -f "$BERKAS_LOGIND" ]]; then
        cat "$BERKAS_LOGIND"
    else
        peringatan "Konfigurasi belum diinstal."
    fi

    echo
    echo "[6] Konfigurasi Sleep"

    if [[ -f "$BERKAS_SLEEP" ]]; then
        cat "$BERKAS_SLEEP"
    else
        peringatan "Konfigurasi belum diinstal."
    fi

    echo
    echo "[7] Status inhibitor"

    systemd-inhibit --list --no-pager 2>/dev/null || true

    garis
}

# ------------------------------------------------------------
# RESTORE KONFIGURASI SEBELUMNYA
# ------------------------------------------------------------

pulihkan_berkas() {
    local nama="$1"
    local tujuan="$2"

    if [[ -f "$DIREKTORI_CADANGAN/$nama.ada" ]]; then
        cp -a "$DIREKTORI_CADANGAN/$nama" "$tujuan"
        berhasil "Memulihkan $tujuan"
    elif [[ -f "$DIREKTORI_CADANGAN/$nama.tidak-ada" ]]; then
        rm -f "$tujuan"
        berhasil "Menghapus konfigurasi baru $tujuan"
    fi
}

restore() {
    validasi

    if [[ ! -f "$BERKAS_PENANDA" ]]; then
        gagal "Backup tidak ditemukan. Tidak dapat melakukan restore."
        exit 1
    fi

    DIREKTORI_CADANGAN="$(cat "$BERKAS_PENANDA")"

    if [[ ! -d "$DIREKTORI_CADANGAN" ]]; then
        gagal "Direktori backup tidak ditemukan."
        exit 1
    fi

    garis
    echo " RESTORE PROXMOX POWER MANAGEMENT"
    garis

    read -r -p "Pulihkan konfigurasi sebelumnya? (y/N): " konfirmasi

    if [[ "$konfirmasi" != "y" && "$konfirmasi" != "Y" ]]; then
        info "Restore dibatalkan."
        return
    fi

    pulihkan_berkas "logind.conf" "$BERKAS_LOGIND"
    pulihkan_berkas "sleep.conf" "$BERKAS_SLEEP"

    # Kembalikan kondisi mask sebelum instalasi.
    if [[ -f "$DIREKTORI_CADANGAN/status-target.txt" ]]; then
        while IFS='=' read -r target status_awal; do
            [[ -n "$target" ]] || continue

            if [[ "$status_awal" == "masked" ]]; then
                systemctl mask "$target"
            else
                systemctl unmask "$target"
            fi

            berhasil "Status awal $target dipulihkan."
        done < "$DIREKTORI_CADANGAN/status-target.txt"
    fi

    systemctl daemon-reload
    systemctl restart systemd-logind || true

    rm -f "$BERKAS_PENANDA"

    garis
    berhasil "RESTORE SELESAI"
    garis

    echo "Disarankan reboot setelah restore."
}

# ------------------------------------------------------------
# MENU UTAMA
# ------------------------------------------------------------

menu() {
    garis
    echo " PROXMOX VE POWER MANAGEMENT FIX v$VERSI"
    garis
    echo "1. Install / Terapkan konfigurasi"
    echo "2. Periksa status"
    echo "3. Restore konfigurasi awal"
    echo "4. Keluar"
    garis

    read -r -p "Pilih menu [1-4]: " pilihan

    case "$pilihan" in
        1) instalasi ;;
        2) status ;;
        3) restore ;;
        4) exit 0 ;;
        *) gagal "Pilihan tidak valid."; exit 1 ;;
    esac
}

# ------------------------------------------------------------
# EKSEKUSI
# ------------------------------------------------------------

perintah="${1:-menu}"

case "$perintah" in
    install|apply)
        instalasi
        ;;
    status|check)
        status
        ;;
    restore|rollback)
        restore
        ;;
    menu)
        validasi
        menu
        ;;
    *)
        echo "Penggunaan:"
        echo "  $0 install"
        echo "  $0 status"
        echo "  $0 restore"
        exit 1
        ;;
esac
