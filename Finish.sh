#!/usr/bin/env bash
set -euo pipefail

if [[ "$EUID" -eq 0 ]]; then
    echo "Error: Run this script as a regular user (not root / sudo)." >&2
    exit 1
fi

cd "$(dirname "${BASH_SOURCE[0]}")"

source "Config.env"

# ==============================================================================
# X. In new terminal
# ==============================================================================

systemd-analyze
systemd-analyze critical-chain
systemd-analyze blame | head -n 25 || true

cat << 'EOF'

================================================================================
 Setup Complete! Remaining Manual Steps
================================================================================
 1. Reboot into your Hyprland desktop (autostart on tty1):
      reboot

 2. UEFI / BIOS Secure Boot Setup (when ready):
    - Reboot into UEFI/BIOS settings
    - Disable CSM / Legacy Boot
    - Enable TPM 2.0 and IOMMU
    - In Secure Boot Key Management, enroll /boot/efi/MOK.der into UEFI DB
      (keep factory Microsoft keys intact if dual-booting Windows)
    - Enable Secure Boot (Standard Mode), save & boot back into Arch
    - Verify status:  mokutil --sb-state
    - Optional cleanup after enrolling:  sudo rm -f /boot/efi/MOK.der

 3. Optional Future CachyOS EACv2 Gaming Kernel Setup:
    - Add the CachyOS repo/keyring (e.g., cachyos-v3 for Ryzen 5 5600 / Zen 3)
    - Install linux-cachyos-eac (do NOT install linux-cachyos-eac-headers)
    - If using NVIDIA, install the matching prebuilt signed module:
        linux-cachyos-eac-nvidia-580xx  (GTX 900/1000)
        linux-cachyos-eac-nvidia-open   (GTX 1600 / RTX 2000+)
    - Run eac-setup to install CachyOS-signed systemd-boot & enroll its CA
    - Reboot normally for daily GRUB, or run  sudo eac-setup boot  for EACv2
================================================================================
EOF
