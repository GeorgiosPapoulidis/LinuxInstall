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

 2. UEFI / BIOS Secure Boot Setup (via sbctl, when ready):
    - Reboot into UEFI/BIOS settings:  systemctl reboot --firmware-setup
    - Disable CSM / Legacy Boot
    - Enable TPM 2.0 (AMD fTPM / Intel PTT) and IOMMU (AMD-Vi / Intel VT-d)
    - Put Secure Boot into Setup Mode (clear/reset Secure Boot keys) and keep
      Secure Boot disabled for now, then save & boot back into Arch
    - Enroll your sbctl keys + Microsoft keys (keeps Windows & option ROMs working):
        sudo sbctl enroll-keys --microsoft
    - Reboot into UEFI/BIOS settings (systemctl reboot --firmware-setup) and
      enable Secure Boot, then boot back into Arch
    - Verify status:
        sudo sbctl status
        mokutil --sb-state
    - Keys live in /var/lib/sbctl/keys/ (root-only backup in ~/Security/sbctl-backup/)

 3. Optional Future CachyOS EACv2 Gaming Kernel Setup:
    - Update system first:  sudo pacman -Syu
    - Add the CachyOS repo/keyring (e.g., cachyos-v3 for Ryzen 5 5600 / Zen 3;
      needs cachyos-settings >= 1.4.5 for GRUB support)
    - Run:  sudo eac-setup
      (Because sbctl manages your keys, eac-setup appends the CachyOS EAC CA
      while Secure Boot stays enabled, installs linux-cachyos-eac,
      systemd-boot-cachyos-signed, matching linux-cachyos-eac-nvidia-* if on
      NVIDIA, and cachyos-eac-grub-hook. Do NOT install linux-cachyos-eac-headers;
      local DKMS modules like v4l2loopback do not load under the EAC kernel.)
    - Boot into EACv2:
        - One-time boot (keeps your daily Arch kernel saved in GRUB):
            sudo eac-setup boot
        - Or pick "CachyOS EAC (EFI BootNext)" in GRUB (with GRUB_SAVEDEFAULT=true
          it stays preselected until you pick Arch within the 3s timeout, or run
          sudo eac-setup to clear the saved entry)
        - Do NOT boot the plain linux-cachyos-eac GRUB entry (fails EAC checks)
    - Verify inside the EAC kernel:  eac-status
================================================================================
EOF
