#!/usr/bin/env bash
set -euo pipefail

if [[ "$EUID" -eq 0 ]]; then
    echo "Error: Run this script as a regular user (not root / sudo)." >&2
    exit 1
fi

cd "$(dirname "${BASH_SOURCE[0]}")"

source "Config.env"

# Boot from the new system and continue with the rest of the commands
# ==============================================================================
# 4. Configuring package managers and downloading packages
# ============================================================================== 

cat << UpdateConfigFile >> Config.env

export USER_UID=\$(id -u "$USERNAME")
export USER_GID=\$(id -g "$USERNAME")
export KEY_DIR="\$(getent passwd "$USERNAME" | cut -d: -f6)/Security"
UpdateConfigFile

source Config.env

sudo sed -i "/\[multilib\]/,/Include/"'s/^#//' /etc/pacman.conf
sudo sed -i \
  -e 's/^#Color/Color/' \
  -e 's/^#VerbosePkgLists/VerbosePkgLists/' \
  -e "s/^#\?ParallelDownloads.*/ParallelDownloads = ${PARALLEL_DOWNLOADS}\nILoveCandy/" \
  /etc/pacman.conf
sudo sed -i 's/^#MAKEFLAGS=.*/MAKEFLAGS="-j$(nproc)"/' /etc/makepkg.conf

sudo pacman -Syu --needed --noconfirm base-devel git
git clone https://aur.archlinux.org/yay-bin.git /tmp/yay-bin
(cd /tmp/yay-bin && makepkg -si --noconfirm)
rm -rf /tmp/yay-bin
yay --sudoloop --save

sudo pacman -S --needed --noconfirm flatpak
sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

if [[ "$GPU_DRIVER" == "nvidia-580xx" ]]; then
    yay -S --needed --noconfirm \
        nvidia-580xx-dkms \
        nvidia-580xx-utils \
        lib32-nvidia-580xx-utils \
        nvidia-580xx-settings \
        libva-nvidia-driver
    sudo pacman -S --needed --noconfirm egl-wayland
elif [[ "$GPU_DRIVER" == "nvidia-open" ]]; then
    sudo pacman -S --needed --noconfirm \
        nvidia-open-dkms \
        nvidia-utils \
        lib32-nvidia-utils \
        nvidia-settings \
        libva-nvidia-driver \
        egl-wayland
elif [[ "$GPU_DRIVER" == "amd" ]]; then
    sudo pacman -S --needed --noconfirm \
        mesa \
        lib32-mesa \
        vulkan-radeon \
        lib32-vulkan-radeon
elif [[ "$GPU_DRIVER" == "intel" ]]; then
    sudo pacman -S --needed --noconfirm \
        mesa \
        lib32-mesa \
        vulkan-intel \
        lib32-vulkan-intel \
        intel-media-driver \
        libva-intel-driver
else
    echo "Error: Unknown GPU_DRIVER='$GPU_DRIVER' in Config.env" >&2
    exit 1
fi

sudo pacman -S --needed --noconfirm \
tmux \
openbsd-netcat \
socat \
jq \
mpv \
vulkan-icd-loader \
lib32-vulkan-icd-loader \
libva-utils \
v4l2loopback-dkms \
v4l2loopback-utils \
lm_sensors \
pipewire \
wireplumber \
pipewire-audio \
pipewire-pulse \
pipewire-alsa \
pipewire-jack \
alsa-utils \
libfreeaptx \
pavucontrol \
easyeffects \
bluez \
bluez-utils \
blueman \
cups \
hplip \
system-config-printer \
cups-pk-helper \
brightnessctl \
network-manager-applet \
udiskie \
xdg-user-dirs \
man-db \
man-pages \
dosfstools \
e2fsprogs \
ntfs-3g \
exfatprogs \
parted \
gparted \
bash-completion \
snapper \
snap-pac \
grub-btrfs \
inotify-tools \
pacman-contrib \
informant \
reflector \
zram-generator \
cmake \
ninja \
nasm \
gdb \
valgrind \
perf \
jdk-openjdk \
lua \
python \
python-pip \
nodejs \
npm \
ripgrep \
fd \
neovim \
hyprland \
hyprlock \
hypridle \
hyprpicker \
hyprcursor \
hyprpolkitagent \
qt5-wayland \
qt6-wayland \
qt5ct \
qt6ct \
adw-gtk-theme \
xorg-xrdb \
swayosd \
playerctl \
pamixer \
swappy \
imagemagick \
waybar \
kitty \
rofi \
dunst \
zenity \
xdg-desktop-portal-hyprland \
xdg-desktop-portal-gtk \
grim \
slurp \
satty \
obs-studio \
wl-clipboard \
cliphist \
breeze-cursors \
ttf-liberation \
ttf-jetbrains-mono-nerd \
noto-fonts \
noto-fonts-cjk \
noto-fonts-emoji \
papirus-icon-theme \
thunar \
thunar-archive-plugin \
thunar-volman \
xarchiver \
gvfs \
gvfs-mtp \
gvfs-smb \
tumbler \
ffmpegthumbnailer \
webp-pixbuf-loader \
7zip \
unrar \
tar \
unzip \
zip \
galculator \
btop \
nvtop \
smartmontools \
baobab \
ncdu \
zathura \
zathura-pdf-mupdf \
fastfetch \
pkgfile \
firefox \
chromium \
qbittorrent \
handbrake \
ffmpeg \
vlc \
vlc-plugins-all \
libdvdcss \
amberol \
gst-plugins-good \
gst-plugins-bad \
gst-plugins-ugly \
gst-libav \
steam \
gamescope \
mangohud \
lib32-mangohud \
gamemode \
lib32-gamemode \
prismlauncher \
wine-staging \
winetricks \
wine-mono \
giflib \
loupe \
gimp \
keepassxc \
obsidian \
qemu-full \
virt-manager \
virt-viewer \
dnsmasq \
vde2 \
libguestfs \
wireshark-qt \
docker \
docker-compose \
nginx \
openssh \
lynis \
tpm2-tools \
wireless-regdb \
lazygit \
github-cli \
clang \
lldb \
luarocks \
stylua \
shellcheck \
libusbmuxd \
android-tools \
shfmt

sudo informant read --all

yay -S --needed --noconfirm \
mpvpaper \
wallust \
hyprshot \
hyprsunset \
wayfreeze-git \
lib32-giflib \
droidcam \
v4l2loopback-dc-dkms \
bambustudio-bin \
wl-clip-persist \
notepadqq \
flutter-bin \
android-studio \
mkinitcpio-sd-numlock \
vscodium-bin \
rustdesk-bin \
grayjay-bin \
betterdiscordctl

if [[ "$MACHINE_TYPE" == "desktop" ]]; then
    sudo pacman -S --needed --noconfirm \
        solaar \
        piper \
        libratbag \
        openrgb \
        lact \
        liquidctl
    yay -S --needed --noconfirm \
        openrazer-meta \
        polychromatic \
        coolercontrol-bin
elif [[ "$MACHINE_TYPE" == "laptop" ]]; then
    sudo pacman -S --needed --noconfirm power-profiles-daemon
elif [[ "$MACHINE_TYPE" == "any" ]]; then
    sudo pacman -S --needed --noconfirm \
        solaar \
        piper \
        libratbag \
        openrgb \
        lact \
        liquidctl \
        power-profiles-daemon
    yay -S --needed --noconfirm \
        openrazer-meta \
        polychromatic \
        coolercontrol-bin
else
    echo "Error: Unknown MACHINE_TYPE='$MACHINE_TYPE' in Config.env" >&2
    exit 1
fi

flatpak install -y flathub \
com.heroicgameslauncher.hgl \
com.discordapp.Discord \
dev.vencord.Vesktop \
com.stremio.Stremio \
com.github.tchx84.Flatseal \
com.github.iwalton3.jellyfin-media-player \
org.onlyoffice.desktopeditors \
org.signal.Signal \
com.viber.Viber \
us.zoom.Zoom

sudo tee /etc/xdg/reflector/reflector.conf << 'EOF'
--save /etc/pacman.d/mirrorlist
--protocol https
--country Greece,Germany,Bulgaria
--latest 15
--sort rate
EOF

echo "v4l2loopback_dc" | sudo tee /etc/modules-load.d/droidcam.conf >/dev/null
echo "options v4l2loopback_dc width=1920 height=1080" | sudo tee /etc/modprobe.d/droidcam.conf >/dev/null

echo "v4l2loopback" | sudo tee /etc/modules-load.d/v4l2loopback.conf >/dev/null
echo 'options v4l2loopback devices=1 video_nr=10 card_label="Virtual Camera" exclusive_caps=1 max_width=1920 max_height=1080' | sudo tee /etc/modprobe.d/v4l2loopback.conf >/dev/null

mkdir -p "/home/${USERNAME}/.config"
cat << 'EOF' > "/home/${USERNAME}/.config/droidcam"
ip=192.168.1.10
port=4747
audio=0
video=1
size=1920x1080
fps=60
EOF
chown "${USERNAME}:${USERNAME}" "/home/${USERNAME}/.config/droidcam"

sudo mkdir -p /etc/systemd/system/getty@tty1.service.d
sudo tee /etc/systemd/system/getty@tty1.service.d/autologin.conf >/dev/null << EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \\u' --noclear --autologin ${USERNAME} %I \$TERM
EOF

sudo mkdir -p /etc/systemd/system/paccache.service.d
sudo tee /etc/systemd/system/paccache.service.d/override.conf << 'EOF'
[Service]
ExecStart=
ExecStart=/usr/bin/paccache -rk2
ExecStart=/usr/bin/paccache -ruk0
EOF
sudo systemctl enable --now paccache.timer

sudo sed -i 's/^#WIRELESS_REGDOM="GR"/WIRELESS_REGDOM="GR"/' /etc/conf.d/wireless-regdom

# ==============================================================================
# 5. Enabling services and setting user groups
# ============================================================================== 

sudo tee /etc/systemd/zram-generator.conf << 'EOF'
[zram0]
zram-size = ram
compression-algorithm = zstd
EOF

sudo systemctl daemon-reload
sudo systemctl start systemd-zram-setup@zram0.service
sudo systemctl enable bluetooth.service
sudo systemctl enable cups.service
sudo systemctl enable sshd.service
sudo systemctl enable --now systemd-oomd.service
sudo systemctl enable --now reflector.timer
sudo systemctl enable --now btrfs-scrub@-.timer
sudo systemctl enable --now libvirtd.service
sudo virsh net-autostart default
sudo systemctl enable --now docker.service
sudo systemctl enable --now swayosd-libinput-backend.service

if [[ "$MACHINE_TYPE" == "desktop" ]]; then
    if grep -qm1 'AuthenticAMD' /proc/cpuinfo; then
        sudo tee /etc/modules-load.d/openrgb.conf << 'EOF'
i2c-dev
i2c-piix4
EOF
    elif grep -qm1 'GenuineIntel' /proc/cpuinfo; then
        sudo tee /etc/modules-load.d/openrgb.conf << 'EOF'
i2c-dev
i2c-i801
EOF
    fi
    sudo systemctl enable --now coolercontrold.service
    sudo systemctl enable --now openrgb.service
    sudo systemctl enable --now lactd.service
    systemctl --user enable openrazer-daemon.service
    sudo usermod -aG libvirt,kvm,docker,wireshark,openrazer,gamemode,informant "$USERNAME"
elif [[ "$MACHINE_TYPE" == "laptop" ]]; then
    sudo systemctl enable --now power-profiles-daemon.service
    sudo usermod -aG libvirt,kvm,docker,wireshark,gamemode,informant "$USERNAME"
elif [[ "$MACHINE_TYPE" == "any" ]]; then
    sudo tee /etc/modules-load.d/openrgb.conf << 'EOF'
i2c-dev
i2c-piix4
i2c-i801
EOF
    sudo systemctl enable --now coolercontrold.service
    sudo systemctl enable --now openrgb.service
    sudo systemctl enable --now lactd.service
    sudo systemctl enable --now power-profiles-daemon.service
    systemctl --user enable openrazer-daemon.service
    sudo usermod -aG libvirt,kvm,docker,wireshark,openrazer,gamemode,informant "$USERNAME"
fi

sudo useradd -m -s /bin/bash -G docker "$SERVER_USERNAME"
sudo loginctl enable-linger "$SERVER_USERNAME"

xdg-user-dirs-update
sudo pkgfile --update

sudo sed -i 's/keyboard sd-vconsole/keyboard sd-vconsole sd-numlock/' /etc/mkinitcpio.conf

if [[ "$GPU_DRIVER" == "nvidia-580xx" || "$GPU_DRIVER" == "nvidia-open" ]]; then
    sudo systemctl enable nvidia-persistenced.service
    sudo systemctl enable nvidia-suspend.service nvidia-resume.service
    sudo tee /etc/modprobe.d/nvidia-power-management.conf << 'EOF'
options nvidia NVreg_PreserveVideoMemoryAllocations=1
options nvidia NVreg_TemporaryFilePath=/var/tmp
EOF
    sudo sed -i -E 's|^MODULES=\(([^)]*)\)|MODULES=(\1 nvidia nvidia_modeset nvidia_uvm nvidia_drm)|; s|^MODULES=\( |MODULES=(|' /etc/mkinitcpio.conf
    sudo sed -i 's/modconf kms keyboard/modconf keyboard/' /etc/mkinitcpio.conf
elif [[ "$GPU_DRIVER" == "amd" ]]; then
    sudo sed -i -E 's|^MODULES=\(([^)]*)\)|MODULES=(\1 amdgpu)|; s|^MODULES=\( |MODULES=(|' /etc/mkinitcpio.conf
elif [[ "$GPU_DRIVER" == "intel" ]]; then
    :
fi

sudo mkinitcpio -P

# ==============================================================================
# 6. Setting colors in the terminal
# ============================================================================== 

sudo chown -R "$USERNAME:$USERNAME" /opt/flutter
cat << 'EOF' >> ~/.bashrc

export PATH="$PATH:/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin"
EOF

cat << 'EOF' >> ~/.bashrc

if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias dir='dir --color=auto'
    alias vdir='vdir --color=auto'
fi

alias diff='diff --color=auto'

alias ip='ip -color=auto'

export LESS='-R --use-color -Dd+r -Du+b'
export MANPAGER="less -R --use-color -Dd+r -Du+b"
export MANROFFOPT="-P -c"

if [ -f /usr/share/doc/pkgfile/command-not-found.bash ]; then
    source /usr/share/doc/pkgfile/command-not-found.bash
fi

EOF

git config --global color.ui auto

chmod +x "Boot Setup.sh"
"./Boot Setup.sh"
