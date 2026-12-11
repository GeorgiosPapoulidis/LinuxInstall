#!/usr/bin/env bash
set -euo pipefail

if [[ "$EUID" -eq 0 ]]; then
    echo "Error: Run this script as a regular user (not root / sudo)." >&2
    exit 1
fi

cd "$(dirname "${BASH_SOURCE[0]}")"

source "Config.env"

sudo pacman -S --noconfirm --needed snapper grub-btrfs inotify-tools snap-pac sbctl mokutil openssl linux-headers

sudo umount /.snapshots 2>/dev/null || true
sudo rm -rf /.snapshots
sudo snapper -c root create-config /
sudo btrfs subvolume delete /.snapshots
sudo mkdir -p /.snapshots
if grep -q "[[:space:]]/\.snapshots[[:space:]]" /etc/fstab; then
    sudo mount /.snapshots
else
    sudo btrfs subvolume create /.snapshots
fi
sudo chmod 750 /.snapshots

sudo umount /home/.snapshots 2>/dev/null || true
sudo rm -rf /home/.snapshots
sudo snapper -c home create-config /home
sudo btrfs subvolume delete /home/.snapshots
sudo mkdir -p /home/.snapshots
if grep -q "[[:space:]]/home/\.snapshots[[:space:]]" /etc/fstab; then
    sudo mount /home/.snapshots
else
    sudo btrfs subvolume create /home/.snapshots
fi
sudo chmod 750 /home/.snapshots

sudo sed -i \
    -e "s|^ALLOW_USERS=.*|ALLOW_USERS=\"${USERNAME}\"|" \
    -e 's|^SPACE_LIMIT=.*|SPACE_LIMIT="0.2"|' \
    -e 's|^NUMBER_CLEANUP=.*|NUMBER_CLEANUP="yes"|' \
    -e 's|^NUMBER_LIMIT=.*|NUMBER_LIMIT="5"|' \
    -e 's|^NUMBER_LIMIT_IMPORTANT=.*|NUMBER_LIMIT_IMPORTANT="10"|' \
    -e 's|^TIMELINE_CREATE=.*|TIMELINE_CREATE="yes"|' \
    -e 's|^TIMELINE_CLEANUP=.*|TIMELINE_CLEANUP="yes"|' \
    -e 's|^TIMELINE_LIMIT_HOURLY=.*|TIMELINE_LIMIT_HOURLY="0"|' \
    -e 's|^TIMELINE_LIMIT_DAILY=.*|TIMELINE_LIMIT_DAILY="5"|' \
    -e 's|^TIMELINE_LIMIT_WEEKLY=.*|TIMELINE_LIMIT_WEEKLY="10"|' \
    -e 's|^TIMELINE_LIMIT_MONTHLY=.*|TIMELINE_LIMIT_MONTHLY="2"|' \
    -e 's|^TIMELINE_LIMIT_YEARLY=.*|TIMELINE_LIMIT_YEARLY="0"|' \
    /etc/snapper/configs/root

sudo sed -i \
    -e "s|^ALLOW_USERS=.*|ALLOW_USERS=\"${USERNAME}\"|" \
    -e 's|^SPACE_LIMIT=.*|SPACE_LIMIT="0.2"|' \
    -e 's|^NUMBER_CLEANUP=.*|NUMBER_CLEANUP="no"|' \
    -e 's|^TIMELINE_CREATE=.*|TIMELINE_CREATE="yes"|' \
    -e 's|^TIMELINE_CLEANUP=.*|TIMELINE_CLEANUP="yes"|' \
    -e 's|^TIMELINE_LIMIT_HOURLY=.*|TIMELINE_LIMIT_HOURLY="0"|' \
    -e 's|^TIMELINE_LIMIT_DAILY=.*|TIMELINE_LIMIT_DAILY="0"|' \
    -e 's|^TIMELINE_LIMIT_WEEKLY=.*|TIMELINE_LIMIT_WEEKLY="4"|' \
    -e 's|^TIMELINE_LIMIT_MONTHLY=.*|TIMELINE_LIMIT_MONTHLY="0"|' \
    -e 's|^TIMELINE_LIMIT_YEARLY=.*|TIMELINE_LIMIT_YEARLY="0"|' \
    /etc/snapper/configs/home

sudo systemctl enable --now snapper-timeline.timer
sudo systemctl enable --now snapper-cleanup.timer
sudo systemctl enable --now grub-btrfsd.service

SBCTL_KEYS_DIR="/var/lib/sbctl/keys"
DKMS_DB_KEY="${SBCTL_KEYS_DIR}/db/db.key"
DKMS_DB_PEM="${SBCTL_KEYS_DIR}/db/db.pem"
DKMS_DB_DER="/etc/dkms/sbctl-db.der"
SBCTL_BACKUP_DIR="/home/${USERNAME}/Security/sbctl-backup"

if sudo test ! -f "$DKMS_DB_KEY"; then
    sudo sbctl create-keys
fi

sudo mkdir -p /etc/dkms/framework.conf.d
sudo openssl x509 -in "$DKMS_DB_PEM" -outform DER -out "$DKMS_DB_DER"
sudo chmod 644 "$DKMS_DB_DER"

mkdir -p "/home/${USERNAME}/Security"
chmod 700 "/home/${USERNAME}/Security"
sudo mkdir -p "$SBCTL_BACKUP_DIR"
sudo cp -a /var/lib/sbctl/keys "$SBCTL_BACKUP_DIR/"
if sudo test -f /var/lib/sbctl/GUID; then
    sudo cp -a /var/lib/sbctl/GUID "$SBCTL_BACKUP_DIR/"
fi
sudo chown -R root:root "$SBCTL_BACKUP_DIR"
sudo find "$SBCTL_BACKUP_DIR" -type d -exec chmod 700 {} +
sudo find "$SBCTL_BACKUP_DIR" -type f -exec chmod 600 {} +

sudo tee /etc/dkms/framework.conf.d/signing.conf >/dev/null << EOF
mok_signing_key="${DKMS_DB_KEY}"
mok_certificate="${DKMS_DB_DER}"
sign_file="/usr/lib/modules/\$kernelver/build/scripts/sign-file"
EOF

sudo tee /usr/local/sbin/sign-modules >/dev/null << EOF
#!/usr/bin/env bash
set -euo pipefail

SIGN_KEY="${DKMS_DB_KEY}"
SIGN_DER="${DKMS_DB_DER}"

[[ -f "\$SIGN_KEY" && -f "\$SIGN_DER" ]] || exit 0

for kdir in /usr/lib/modules/*; do
    [[ -d "\$kdir" ]] || continue
    kver="\${kdir##*/}"
    [[ "\$kver" == ".staging" || "\$kver" == ".archived" || "\$kver" == *-eac* ]] && continue

    SIGN_FILE="\${kdir}/build/scripts/sign-file"
    if [[ -x "\$SIGN_FILE" ]]; then
        while IFS= read -r -d '' mod; do
            if [[ "\$mod" == *.ko ]]; then
                "\$SIGN_FILE" sha512 "\$SIGN_KEY" "\$SIGN_DER" "\$mod"
            elif [[ "\$mod" == *.ko.zst ]]; then
                zstd -dfq "\$mod" -o "\${mod%.zst}"
                "\$SIGN_FILE" sha512 "\$SIGN_KEY" "\$SIGN_DER" "\${mod%.zst}"
                zstd -fq --rm "\${mod%.zst}" -o "\$mod"
            elif [[ "\$mod" == *.ko.xz ]]; then
                xz -dfk "\$mod"
                "\$SIGN_FILE" sha512 "\$SIGN_KEY" "\$SIGN_DER" "\${mod%.xz}"
                xz -fz "\${mod%.xz}"
            fi
        done < <(find "\$kdir/updates" "\$kdir/extramodules" "\$kdir/kernel/drivers/media" -type f \( -name "*.ko" -o -name "*.ko.zst" -o -name "*.ko.xz" \) -print0 2>/dev/null || true)
    fi
done
EOF
sudo chmod 755 /usr/local/sbin/sign-modules

sudo tee /usr/local/sbin/sign-kernel-and-grub >/dev/null << EOF
#!/usr/bin/env bash
set -euo pipefail

[[ -f "${DKMS_DB_KEY}" && -f "${DKMS_DB_PEM}" ]] || exit 0

for vmlinuz in /boot/vmlinuz-*; do
    [[ -f "\$vmlinuz" ]] || continue
    name="\${vmlinuz#/boot/vmlinuz-}"
    [[ "\$name" == *-eac* ]] && continue
    if [[ "\$name" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]]; then
        sbctl sign "\$vmlinuz"
    else
        sbctl sign -s "\$vmlinuz"
    fi
done

for efi_bin in "/boot/efi/EFI/${BOOTLOADER_ID}/grubx64.efi" "/boot/efi/EFI/BOOT/BOOTX64.EFI"; do
    [[ -f "\$efi_bin" ]] || continue
    sbctl sign -s "\$efi_bin"
done
EOF
sudo chmod 755 /usr/local/sbin/sign-kernel-and-grub

sudo touch /etc/kernel-pinned.conf

sudo tee /usr/local/sbin/kernel-archive-pre >/dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

rm -rf /boot/.staging /usr/lib/modules/.staging
mkdir -p /boot/.staging

for vmlinuz in /boot/vmlinuz-*; do
    [[ -e "$vmlinuz" ]] || continue
    name="${vmlinuz#/boot/vmlinuz-}"

    [[ "$name" == *-eac* ]] && continue
    if [[ "$name" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]]; then
        continue
    fi

    kver=$(file -bL "$vmlinuz" | grep -oP 'version \K[^ ]+' || true)
    [[ -n "$kver" ]] || continue

    if [[ -d "/usr/lib/modules/${kver}" ]]; then
        cp -p "$vmlinuz" "/boot/.staging/vmlinuz.tmp"
        echo "$name" > "/boot/.staging/orig-name"
        echo "$kver" > "/boot/.staging/kver"

        if [[ -f "/boot/initramfs-${name}.img" ]]; then
            cp -p "/boot/initramfs-${name}.img" "/boot/.staging/initramfs.img.tmp"
        fi

        if [[ -f "/boot/initramfs-${name}-fallback.img" ]]; then
            cp -p "/boot/initramfs-${name}-fallback.img" "/boot/.staging/initramfs-fallback.img.tmp"
        fi

        cp -a --reflink=auto "/usr/lib/modules/${kver}" "/usr/lib/modules/.staging"
        break
    fi
done
EOF
sudo chmod 755 /usr/local/sbin/kernel-archive-pre

sudo tee /usr/local/sbin/kernel-archive-recover >/dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ -f /boot/.staging/kver ]]; then
    kver=$(cat /boot/.staging/kver)
    orig_name="linux"
    [[ -f /boot/.staging/orig-name ]] && orig_name=$(cat /boot/.staging/orig-name)

    if [[ -d /usr/lib/modules/.staging && ! -d "/usr/lib/modules/${kver}" ]]; then
        cp -a --reflink=auto /usr/lib/modules/.staging "/usr/lib/modules/${kver}"
    fi

    if [[ -f /boot/.staging/vmlinuz.tmp && ! -f "/boot/vmlinuz-${orig_name}" ]]; then
        cp -p /boot/.staging/vmlinuz.tmp "/boot/vmlinuz-${orig_name}"
    fi
    if [[ -f /boot/.staging/initramfs.img.tmp && ! -f "/boot/initramfs-${orig_name}.img" ]]; then
        cp -p /boot/.staging/initramfs.img.tmp "/boot/initramfs-${orig_name}.img"
    fi
    if [[ -f /boot/.staging/initramfs-fallback.img.tmp && ! -f "/boot/initramfs-${orig_name}-fallback.img" ]]; then
        cp -p /boot/.staging/initramfs-fallback.img.tmp "/boot/initramfs-${orig_name}-fallback.img"
    fi
fi
EOF
sudo chmod 755 /usr/local/sbin/kernel-archive-recover

sudo tee /etc/systemd/system/kernel-archive-recover.service >/dev/null << 'EOF'
[Unit]
Description=Recover interrupted kernel upgrade from staging
DefaultDependencies=no
After=local-fs.target
Before=systemd-modules-load.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/kernel-archive-recover

[Install]
WantedBy=sysinit.target
EOF
sudo systemctl enable kernel-archive-recover.service

sudo tee /usr/local/sbin/kernel-archive-post >/dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

/usr/local/sbin/sign-kernel-and-grub

if [[ -f /boot/.staging/vmlinuz.tmp ]]; then
    kver=""
    [[ -f /boot/.staging/kver ]] && kver=$(cat /boot/.staging/kver)
    if [[ -z "$kver" ]]; then
        kver=$(file -bL /boot/.staging/vmlinuz.tmp | grep -oP 'version \K[^ ]+' || true)
    fi

    if [[ -n "$kver" ]]; then
        if [[ -d /usr/lib/modules/.staging ]]; then
            if [[ ! -d "/usr/lib/modules/${kver}" ]]; then
                mv /usr/lib/modules/.staging "/usr/lib/modules/${kver}"
            else
                rm -rf /usr/lib/modules/.staging
            fi
        fi

        mv /boot/.staging/vmlinuz.tmp "/boot/vmlinuz-${kver}"
        if [[ -f /boot/.staging/initramfs.img.tmp ]]; then
            mv /boot/.staging/initramfs.img.tmp "/boot/initramfs-${kver}.img"
        fi
        if [[ -f /boot/.staging/initramfs-fallback.img.tmp ]]; then
            mv /boot/.staging/initramfs-fallback.img.tmp "/boot/initramfs-${kver}-fallback.img"
        fi
    fi
    rm -rf /boot/.staging /usr/lib/modules/.staging
fi

declare -A active_kvers=()
for vmlinuz in /boot/vmlinuz-*; do
    [[ -e "$vmlinuz" ]] || continue
    name="${vmlinuz#/boot/vmlinuz-}"
    [[ "$name" == *-eac* ]] && continue
    if [[ ! "$name" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]]; then
        kver=$(file -bL "$vmlinuz" | grep -oP 'version \K[^ ]+' || true)
        [[ -n "$kver" ]] && active_kvers["$kver"]=1
    fi
done

declare -A pinned_kvers=()
if [[ -f /etc/kernel-pinned.conf ]]; then
    while IFS= read -r line; do
        line="${line%%#*}"
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -n "$line" ]] && pinned_kvers["$line"]=1
    done < /etc/kernel-pinned.conf
fi

now=$(date +%s)
declare -A archive_mtime=()

for vmlinuz in /boot/vmlinuz-*; do
    [[ -e "$vmlinuz" ]] || continue
    kver="${vmlinuz#/boot/vmlinuz-}"
    [[ "$kver" == *-eac* ]] && continue
    if [[ "$kver" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]]; then
        if [[ -n "${active_kvers[$kver]:-}" ]]; then
            rm -f "/boot/vmlinuz-${kver}" "/boot/initramfs-${kver}.img" "/boot/initramfs-${kver}-fallback.img"
            continue
        fi
        archive_mtime["$kver"]=$(stat -c %Y "$vmlinuz")
    fi
done

declare -A keep_kvers=()
for kver in "${!pinned_kvers[@]}"; do
    keep_kvers["$kver"]=1
done

newest_kver=""
newest_mtime=0
for kver in "${!archive_mtime[@]}"; do
    mtime="${archive_mtime[$kver]}"
    if (( mtime > newest_mtime )); then
        newest_mtime=$mtime
        newest_kver="$kver"
    fi
done
[[ -n "$newest_kver" ]] && keep_kvers["$newest_kver"]=1

targets=(604800 1209600 2592000)
for target in "${targets[@]}"; do
    best_kver=""
    best_diff=999999999
    for kver in "${!archive_mtime[@]}"; do
        age=$(( now - archive_mtime[$kver] ))
        diff=$(( age > target ? age - target : target - age ))
        if (( diff < best_diff )); then
            best_diff=$diff
            best_kver="$kver"
        fi
    done
    [[ -n "$best_kver" ]] && keep_kvers["$best_kver"]=1
done

for kver in "${!archive_mtime[@]}"; do
    if [[ -z "${keep_kvers[$kver]:-}" ]]; then
        rm -f "/boot/vmlinuz-${kver}" "/boot/initramfs-${kver}.img" "/boot/initramfs-${kver}-fallback.img"
        rm -rf "/usr/lib/modules/${kver}"
    fi
done

grub-mkconfig -o /boot/grub/grub.cfg
EOF
sudo chmod 755 /usr/local/sbin/kernel-archive-post

sudo mkdir -p /etc/pacman.d/hooks

sudo tee /etc/pacman.d/hooks/05-kernel-archive-pre.hook >/dev/null << 'EOF'
[Trigger]
Operation = Upgrade
Operation = Remove
Type = Package
Target = linux

[Action]
Description = Staging current kernel, initramfs, and modules to single temporary backup...
When = PreTransaction
Exec = /usr/local/sbin/kernel-archive-pre
EOF

sudo tee /etc/pacman.d/hooks/85-sign-modules.hook >/dev/null << 'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Path
Target = usr/lib/modules/*/vmlinuz
Target = usr/src/*/dkms.conf
Target = usr/lib/modules/*/updates/*
Target = usr/lib/modules/*/extramodules/*

[Action]
Description = Signing kernel modules before initramfs generation...
When = PostTransaction
Exec = /usr/local/sbin/sign-modules
EOF

sudo tee /etc/pacman.d/hooks/99-kernel-archive-post.hook >/dev/null << 'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Operation = Remove
Type = Path
Target = usr/lib/modules/*/vmlinuz
Target = usr/src/*/dkms.conf
Target = usr/lib/modules/*/updates/*
Target = usr/lib/modules/*/extramodules/*
Target = usr/lib/grub/*

[Action]
Description = Signing kernels/GRUB, promoting staged backup, and updating GRUB...
When = PostTransaction
Exec = /usr/local/sbin/kernel-archive-post
EOF

sudo /usr/local/sbin/sign-modules
sudo mkinitcpio -P
sudo /usr/local/sbin/sign-kernel-and-grub
sudo grub-mkconfig -o /boot/grub/grub.cfg

chmod +x "Nvim Setup.sh"
echo "Executing Nvim Setup.sh"
"./Nvim Setup.sh"
