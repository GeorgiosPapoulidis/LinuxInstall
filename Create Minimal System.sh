#!/usr/bin/env bash
set -euo pipefail

if [[ "$EUID" -ne 0 ]]; then
    echo "Error: Run this script as root from the Arch Live ISO." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

source "Config.env"

if [[ "$DISK" =~ [0-9]$ ]]; then
    PART1="${DISK}p1"
    PART2="${DISK}p2"
    PART3="${DISK}p3"
else
    PART1="${DISK}1"
    PART2="${DISK}2"
    PART3="${DISK}3"
fi

# ==============================================================================
# 2. Formatting encrypted disk
# ==============================================================================

wipefs -af "$PART1" "$PART2" "$PART3" 2>/dev/null || true
wipefs -af "$DISK"
sgdisk --zap-all "$DISK"

if [[ "$DISK_TYPE" == "nvme" || "$DISK_TYPE" == "ssd" ]]; then
    blkdiscard -f "$DISK"
elif [[ "$DISK_TYPE" == "hdd" || "$DISK_TYPE" == "usb-ssd" || "$DISK_TYPE" == "usb-hdd" ]]; then
    echo "Skipping blkdiscard for DISK_TYPE=$DISK_TYPE."
else
    echo "Error: Unknown DISK_TYPE='$DISK_TYPE' in Config.env" >&2
    exit 1
fi

sgdisk -n 1:0:+"$EFI_SIZE" -t 1:ef00 -c 1:"$PARTNAME_EFI" "$DISK"
sgdisk -n 2:0:+"$BOOT_SIZE" -t 2:ea00 -c 2:"$PARTNAME_BOOT" "$DISK"
sgdisk -n 3:0:0 -t 3:8309 -c 3:"$PARTNAME_LUKS" "$DISK"

partprobe "$DISK"
udevadm settle

mkfs.fat -F 32 -n "$LABEL_EFI" "$PART1"
mkfs.ext4 -F -L "$LABEL_BOOT" "$PART2"

cryptsetup luksFormat --type luks2 "$PART3"
cryptsetup open "$PART3" "$MAPPER_NAME"
mkfs.btrfs -f -L "$LABEL_BTRFS_FS" "/dev/mapper/${MAPPER_NAME}"

if [[ "$DISK_TYPE" == "nvme" || "$DISK_TYPE" == "ssd" ]]; then
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2 "/dev/mapper/${MAPPER_NAME}" /mnt
elif [[ "$DISK_TYPE" == "usb-ssd" ]]; then
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2 "/dev/mapper/${MAPPER_NAME}" /mnt
elif [[ "$DISK_TYPE" == "hdd" || "$DISK_TYPE" == "usb-hdd" ]]; then
    mount -t btrfs -o rw,noatime,space_cache=v2 "/dev/mapper/${MAPPER_NAME}" /mnt
fi

btrfs subvolume create "/mnt/${SUBVOL_ROOT}"
btrfs subvolume create "/mnt/${SUBVOL_ROOT_SNAPS}"
btrfs subvolume create "/mnt/${SUBVOL_HOME}"
btrfs subvolume create "/mnt/${SUBVOL_HOME_SNAPS}"
btrfs subvolume create "/mnt/${SUBVOL_SWAP}"
btrfs subvolume create "/mnt/${SUBVOL_VAR_LOG}"
btrfs subvolume create "/mnt/${SUBVOL_VAR_CACHE}"
umount /mnt

if [[ "$DISK_TYPE" == "nvme" || "$DISK_TYPE" == "ssd" ]]; then
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_ROOT}" "/dev/mapper/${MAPPER_NAME}" /mnt

    mkdir -p /mnt/.snapshots /mnt/home /mnt/swap /mnt/boot /mnt/var/log /mnt/var/cache

    mount -t ext4 -o rw,noatime "$PART2" /mnt/boot
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_HOME}" "/dev/mapper/${MAPPER_NAME}" /mnt/home
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_ROOT_SNAPS}" "/dev/mapper/${MAPPER_NAME}" /mnt/.snapshots
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_VAR_LOG}" "/dev/mapper/${MAPPER_NAME}" /mnt/var/log
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_VAR_CACHE}" "/dev/mapper/${MAPPER_NAME}" /mnt/var/cache
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_SWAP}" "/dev/mapper/${MAPPER_NAME}" /mnt/swap

    mkdir -p /mnt/home/.snapshots
    mount -t btrfs -o rw,noatime,ssd,discard=async,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_HOME_SNAPS}" "/dev/mapper/${MAPPER_NAME}" /mnt/home/.snapshots
elif [[ "$DISK_TYPE" == "usb-ssd" ]]; then
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_ROOT}" "/dev/mapper/${MAPPER_NAME}" /mnt

    mkdir -p /mnt/.snapshots /mnt/home /mnt/swap /mnt/boot /mnt/var/log /mnt/var/cache

    mount -t ext4 -o rw,noatime "$PART2" /mnt/boot
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_HOME}" "/dev/mapper/${MAPPER_NAME}" /mnt/home
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_ROOT_SNAPS}" "/dev/mapper/${MAPPER_NAME}" /mnt/.snapshots
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_VAR_LOG}" "/dev/mapper/${MAPPER_NAME}" /mnt/var/log
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_VAR_CACHE}" "/dev/mapper/${MAPPER_NAME}" /mnt/var/cache
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_SWAP}" "/dev/mapper/${MAPPER_NAME}" /mnt/swap

    mkdir -p /mnt/home/.snapshots
    mount -t btrfs -o rw,noatime,ssd,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_HOME_SNAPS}" "/dev/mapper/${MAPPER_NAME}" /mnt/home/.snapshots
elif [[ "$DISK_TYPE" == "hdd" || "$DISK_TYPE" == "usb-hdd" ]]; then
    mount -t btrfs -o rw,noatime,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_ROOT}" "/dev/mapper/${MAPPER_NAME}" /mnt

    mkdir -p /mnt/.snapshots /mnt/home /mnt/swap /mnt/boot /mnt/var/log /mnt/var/cache

    mount -t ext4 -o rw,noatime "$PART2" /mnt/boot
    mount -t btrfs -o rw,noatime,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_HOME}" "/dev/mapper/${MAPPER_NAME}" /mnt/home
    mount -t btrfs -o rw,noatime,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_ROOT_SNAPS}" "/dev/mapper/${MAPPER_NAME}" /mnt/.snapshots
    mount -t btrfs -o rw,noatime,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_VAR_LOG}" "/dev/mapper/${MAPPER_NAME}" /mnt/var/log
    mount -t btrfs -o rw,noatime,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_VAR_CACHE}" "/dev/mapper/${MAPPER_NAME}" /mnt/var/cache
    mount -t btrfs -o rw,noatime,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_SWAP}" "/dev/mapper/${MAPPER_NAME}" /mnt/swap

    mkdir -p /mnt/home/.snapshots
    mount -t btrfs -o rw,noatime,space_cache=v2,compress=zstd:1,subvol="${SUBVOL_HOME_SNAPS}" "/dev/mapper/${MAPPER_NAME}" /mnt/home/.snapshots
fi

mkdir -p /mnt/boot/efi
mount -t vfat -o rw,noatime,fmask=0077,dmask=0077 "$PART1" /mnt/boot/efi

btrfs filesystem mkswapfile --size "${SWAP_SIZE}g" /mnt/swap/swapfile

# ==============================================================================
# 3. Setting up minimal system
# ==============================================================================

if [[ "$MACHINE_TYPE" == "any" ]]; then
    pacstrap -K /mnt \
        base \
        linux \
        linux-firmware \
        linux-headers \
        amd-ucode \
        intel-ucode \
        btrfs-progs \
        cryptsetup \
        vim \
        grub \
        efibootmgr \
        plymouth \
        os-prober \
        networkmanager \
        git \
        sudo
elif grep -qm1 'AuthenticAMD' /proc/cpuinfo; then
    pacstrap -K /mnt \
        base \
        linux \
        linux-firmware \
        linux-headers \
        amd-ucode \
        btrfs-progs \
        cryptsetup \
        vim \
        grub \
        efibootmgr \
        plymouth \
        os-prober \
        networkmanager \
        git \
        sudo
elif grep -qm1 'GenuineIntel' /proc/cpuinfo; then
    pacstrap -K /mnt \
        base \
        linux \
        linux-firmware \
        linux-headers \
        intel-ucode \
        btrfs-progs \
        cryptsetup \
        vim \
        grub \
        efibootmgr \
        plymouth \
        os-prober \
        networkmanager \
        git \
        sudo
else
    echo "Error: Unsupported CPU vendor (expected AMD or Intel)." >&2
    exit 1
fi

swapon /mnt/swap/swapfile
genfstab -U /mnt >> /mnt/etc/fstab
sed -i -E 's/subvolid=[0-9]+,//g; s/,subvolid=[0-9]+//g' /mnt/etc/fstab

while true; do
    read -rsp "Enter password for root: " ROOT_PASSWORD
    echo
    read -rsp "Confirm password for root: " ROOT_PASSWORD_CONFIRM
    echo
    if [[ -n "$ROOT_PASSWORD" && "$ROOT_PASSWORD" == "$ROOT_PASSWORD_CONFIRM" ]]; then
        break
    fi
    echo "Passwords did not match or were empty. Please try again."
done

while true; do
    read -rsp "Enter password for $USERNAME: " USER_PASSWORD
    echo
    read -rsp "Confirm password for $USERNAME: " USER_PASSWORD_CONFIRM
    echo
    if [[ -n "$USER_PASSWORD" && "$USER_PASSWORD" == "$USER_PASSWORD_CONFIRM" ]]; then
        break
    fi
    echo "Passwords did not match or were empty. Please try again."
done

arch-chroot -S /mnt /bin/bash << CHROOT
set -euo pipefail

sed -i '/^#en_GB.UTF-8 UTF-8/s/^#//' /etc/locale.gen
sed -i '/^#el_GR.UTF-8 UTF-8/s/^#//' /etc/locale.gen
locale-gen
echo "LANG=en_GB.UTF-8" > /etc/locale.conf
echo "$HOSTNAME" > /etc/hostname
echo "KEYMAP=us" > /etc/vconsole.conf

cat << HOSTSEOF > /etc/hosts
127.0.0.1 localhost
::1 localhost
127.0.1.1 $HOSTNAME.localdomain $HOSTNAME
HOSTSEOF

echo "EDITOR=vim" >> /etc/environment
echo "VISUAL=vim" >> /etc/environment

ln -sf /usr/share/zoneinfo/Europe/Athens /etc/localtime
hwclock --systohc

if grep -q '^#COMPRESSION="zstd"' /etc/mkinitcpio.conf; then
    sed -i 's|^#COMPRESSION="zstd".*|# Uncompressed initramfs for boot-speed benchmarking (uses more /boot space).\n# To switch to zstd compression later:\n#   1. Delete or comment out COMPRESSION="cat" below\n#   2. Uncomment COMPRESSION="zstd" below\n#   3. On an already-installed system, rebuild with: sudo mkinitcpio -P\nCOMPRESSION="cat"\n#COMPRESSION="zstd"|' /etc/mkinitcpio.conf
else
    cat << 'COMPEOF' >> /etc/mkinitcpio.conf
# Uncompressed initramfs for boot-speed benchmarking (uses more /boot space).
# To switch to zstd compression later:
#   1. Delete or comment out COMPRESSION="cat" below
#   2. Uncomment COMPRESSION="zstd" below
#   3. On an already-installed system, rebuild with: sudo mkinitcpio -P
COMPRESSION="cat"
#COMPRESSION="zstd"
COMPEOF
fi

if [[ "$MACHINE_TYPE" == "any" ]]; then
    sed -i 's/^MODULES=(.*/MODULES=(nvme ahci usb_storage uas xhci_pci)/' /etc/mkinitcpio.conf
    sed -i 's/^HOOKS=.*/HOOKS=(base systemd plymouth microcode modconf kms keyboard sd-vconsole block sd-encrypt btrfs filesystems fsck)/' /etc/mkinitcpio.conf
elif [[ "$DISK_TYPE" == "nvme" ]]; then
    sed -i 's/^MODULES=(.*/MODULES=(nvme)/' /etc/mkinitcpio.conf
    sed -i 's/^HOOKS=.*/HOOKS=(base systemd plymouth autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt btrfs filesystems fsck)/' /etc/mkinitcpio.conf
elif [[ "$DISK_TYPE" == "ssd" || "$DISK_TYPE" == "hdd" ]]; then
    sed -i 's/^MODULES=(.*/MODULES=()/' /etc/mkinitcpio.conf
    sed -i 's/^HOOKS=.*/HOOKS=(base systemd plymouth autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt btrfs filesystems fsck)/' /etc/mkinitcpio.conf
elif [[ "$DISK_TYPE" == "usb-ssd" || "$DISK_TYPE" == "usb-hdd" ]]; then
    sed -i 's/^MODULES=(.*/MODULES=(usb_storage uas)/' /etc/mkinitcpio.conf
    sed -i 's/^HOOKS=.*/HOOKS=(base systemd plymouth autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt btrfs filesystems fsck)/' /etc/mkinitcpio.conf
fi

plymouth-set-default-theme -R bgrt

useradd -m -s /bin/bash "$USERNAME"
usermod -aG wheel "$USERNAME"

echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/00-wheel
chmod 0440 /etc/sudoers.d/00-wheel
visudo -c

UUID=\$(blkid -s UUID -o value "$PART3")

sed -i "s|^GRUB_DEFAULT=.*|GRUB_DEFAULT=saved|" /etc/default/grub
sed -i "s|^#GRUB_SAVEDEFAULT=.*|GRUB_SAVEDEFAULT=true|" /etc/default/grub
sed -i "s|^GRUB_TIMEOUT=.*|GRUB_TIMEOUT=3|" /etc/default/grub
sed -i "s|^#GRUB_DISABLE_OS_PROBER=.*|GRUB_DISABLE_OS_PROBER=false|" /etc/default/grub
sed -i "s|^GRUB_DISTRIBUTOR=.*|GRUB_DISTRIBUTOR=\"$BOOTLOADER_ID\"|" /etc/default/grub
if grep -q '^#\?GRUB_TOP_LEVEL=' /etc/default/grub; then
    sed -i 's|^#\?GRUB_TOP_LEVEL=.*|GRUB_TOP_LEVEL="/boot/vmlinuz-linux"|' /etc/default/grub
else
    echo 'GRUB_TOP_LEVEL="/boot/vmlinuz-linux"' >> /etc/default/grub
fi

if [[ ( "$GPU_DRIVER" == "nvidia-580xx" || "$GPU_DRIVER" == "nvidia-open" ) && ( "$DISK_TYPE" == "nvme" || "$DISK_TYPE" == "ssd" ) ]]; then
    sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"quiet splash loglevel=3 rd.udev.log_priority=3 rd.luks.name=\${UUID}=${MAPPER_NAME} root=/dev/mapper/${MAPPER_NAME} rootflags=subvol=${SUBVOL_ROOT} rd.luks.options=discard nvidia_drm.modeset=1 nvidia_drm.fbdev=1\"|" /etc/default/grub
elif [[ ( "$GPU_DRIVER" == "nvidia-580xx" || "$GPU_DRIVER" == "nvidia-open" ) && ( "$DISK_TYPE" == "hdd" || "$DISK_TYPE" == "usb-ssd" || "$DISK_TYPE" == "usb-hdd" ) ]]; then
    sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"quiet splash loglevel=3 rd.udev.log_priority=3 rd.luks.name=\${UUID}=${MAPPER_NAME} root=/dev/mapper/${MAPPER_NAME} rootflags=subvol=${SUBVOL_ROOT} nvidia_drm.modeset=1 nvidia_drm.fbdev=1\"|" /etc/default/grub
elif [[ ( "$GPU_DRIVER" == "amd" || "$GPU_DRIVER" == "intel" ) && ( "$DISK_TYPE" == "nvme" || "$DISK_TYPE" == "ssd" ) ]]; then
    sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"quiet splash loglevel=3 rd.udev.log_priority=3 rd.luks.name=\${UUID}=${MAPPER_NAME} root=/dev/mapper/${MAPPER_NAME} rootflags=subvol=${SUBVOL_ROOT} rd.luks.options=discard\"|" /etc/default/grub
elif [[ ( "$GPU_DRIVER" == "amd" || "$GPU_DRIVER" == "intel" ) && ( "$DISK_TYPE" == "hdd" || "$DISK_TYPE" == "usb-ssd" || "$DISK_TYPE" == "usb-hdd" ) ]]; then
    sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"quiet splash loglevel=3 rd.udev.log_priority=3 rd.luks.name=\${UUID}=${MAPPER_NAME} root=/dev/mapper/${MAPPER_NAME} rootflags=subvol=${SUBVOL_ROOT}\"|" /etc/default/grub
else
    echo "Error: Unsupported GPU_DRIVER='$GPU_DRIVER' or DISK_TYPE='$DISK_TYPE' in Config.env" >&2
    exit 1
fi

if [[ "$MACHINE_TYPE" == "any" || "$DISK_TYPE" == "usb-ssd" || "$DISK_TYPE" == "usb-hdd" ]]; then
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id="$BOOTLOADER_ID" --modules="tpm" --disable-shim-lock
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id="$BOOTLOADER_ID" --modules="tpm" --disable-shim-lock --removable
else
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id="$BOOTLOADER_ID" --modules="tpm" --disable-shim-lock
fi

grub-mkconfig -o /boot/grub/grub.cfg

systemctl enable NetworkManager.service
systemctl enable systemd-timesyncd.service
if [[ "$DISK_TYPE" == "nvme" || "$DISK_TYPE" == "ssd" ]]; then
    systemctl enable fstrim.timer
fi

CHROOT

printf 'root:%s\n' "$ROOT_PASSWORD" | arch-chroot -S /mnt chpasswd
printf '%s:%s\n' "$USERNAME" "$USER_PASSWORD" | arch-chroot -S /mnt chpasswd
unset ROOT_PASSWORD ROOT_PASSWORD_CONFIRM USER_PASSWORD USER_PASSWORD_CONFIRM

cp -a "$SCRIPT_DIR" "/mnt/home/${USERNAME}/LinuxInstall"
chmod +x "/mnt/home/${USERNAME}/LinuxInstall/Basic Setup.sh"
arch-chroot -S /mnt chown -R "${USERNAME}:${USERNAME}" "/home/${USERNAME}/LinuxInstall"

swapoff /mnt/swap/swapfile
umount -R /mnt
cryptsetup close "$MAPPER_NAME"

cat << EOF

================================================================================
 Minimal System Installed Successfully!
================================================================================
 The repository has been copied to your new user's home directory:
   /home/${USERNAME}/LinuxInstall

 1. Shut down or reboot manually now:
      poweroff    (shut down so you can unplug the Live USB)
      reboot      (restart immediately)

 2. Boot into your new Arch system and log in as '${USERNAME}'.
    - Wired Ethernet connects automatically via NetworkManager.
    - If using Wi-Fi, connect first with:  nmtui

 3. Continue the installation from your new system:
      cd ~/LinuxInstall && "./Basic Setup.sh"
================================================================================
EOF
