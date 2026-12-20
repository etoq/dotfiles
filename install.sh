#!/usr/bin/env bash
# ╔══════════════════════════════════════════════════════════════════╗
# ║  zer0 dotfiles installer · Arch Linux · BSPWM · Black Tiffany          ║
# ║  ThinkPad P50 · AwesomeWM · NVIDIA managed separately             ║
# ╚══════════════════════════════════════════════════════════════════╝
# Usage:
#   git clone https://github.com/etoq/dotfiles ~/dotfiles
#   cd ~/dotfiles && bash install.sh

set -e

# ── Цвета ──────────────────────────────────────────────────────────
R='\033[0m'; BOLD='\033[1m'
PUR='\033[38;2;10;186;181m'
CYN='\033[38;2;77;221;213m'; GRN='\033[38;2;80;250;123m'
YLW='\033[38;2;241;250;140m'; RED='\033[38;2;255;85;85m'
DIM='\033[38;2;126;153;159m'

ok()   { echo -e "${GRN}[✓]${R} $1"; }
warn() { echo -e "${YLW}[!]${R} $1"; }
err()  { echo -e "${RED}[✗]${R} $1"; }
info() { echo -e "${PUR}[*]${R} $1"; }
step() { echo -e "\n${PUR}${BOLD}══ $1 ══${R}"; }
ask()  { echo -e "${CYN}[?]${R} $1 [y/N] "; read -r ans; [[ "$ans" =~ ^[Yy]$ ]]; }

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"
if [[ ${1:-} == --learning ]]; then
    shift
    exec python3 "$DOTFILES_DIR/scripts/maintenance/install-learning.py" "$@"
fi
if [[ ${1:-} == --check ]]; then
    exec python "$DOTFILES_DIR/scripts/maintenance/audit-dotfiles.py"
fi
aur_cache=
if [[ ${1:-} == --aur-cache && $# == 2 ]]; then
    aur_cache=$(realpath -e -- "$2")
    [[ -d $aur_cache && -f $aur_cache/SHA256SUMS ]] || { err "Нет каталога с SHA256SUMS"; exit 2; }
    shift 2
fi
[[ $# == 0 ]] || { echo 'Usage: install.sh [--check | --aur-cache DIR | --learning [--apply] [--data-backup FILE]]'; exit 2; }

# ── Баннер ─────────────────────────────────────────────────────────
clear
echo -e "${PUR}${BOLD}"
cat << 'BANNER'
 ██████╗  ██████╗ ████████╗███████╗██╗██╗     ███████╗███████╗
 ██╔══██╗██╔═══██╗╚══██╔══╝██╔════╝██║██║     ██╔════╝██╔════╝
 ██║  ██║██║   ██║   ██║   █████╗  ██║██║     █████╗  ███████╗
 ██║  ██║██║   ██║   ██║   ██╔══╝  ██║██║     ██╔══╝  ╚════██║
 ██████╔╝╚██████╔╝   ██║   ██║     ██║███████╗███████╗███████║
 ╚═════╝  ╚═════╝    ╚═╝   ╚═╝     ╚═╝╚══════╝╚══════╝╚══════╝
BANNER
echo -e "${R}"
echo -e "${DIM}  zer0@p50 · Arch Linux · AwesomeWM + Polybar · Black Tiffany${R}"
echo -e "${DIM}  ────────────────────────────────────────────${R}\n"

# ── Проверки ───────────────────────────────────────────────────────
step "ПРОВЕРКИ"

if [ "$(id -u)" = "0" ]; then
    err "Не запускай от root. Запусти от обычного пользователя"
    exit 1
fi
ok "Пользователь: $(whoami)"

if ! command -v pacman &>/dev/null; then
    err "Это не Arch Linux. Скрипт только для Arch"
    exit 1
fi
ok "Arch Linux обнаружен"

# ── Меню установки ─────────────────────────────────────────────────
step "ЧТО УСТАНОВИТЬ"
echo -e "  ${PUR}1${R}) Восстановить исходный ThinkPad P50 (только прежний раздел)"
echo -e "  ${CYN}2${R}) Только конфиги (симлинки)"
echo -e "  ${GRN}3${R}) Только пакеты"
echo -e "  ${YLW}4${R}) Только скрипты (~/.local/bin и ~/bin)"
echo -e "  ${DIM}5${R}) Выход"
echo -e "  ${CYN}6${R}) Новый диск или ВМ — рабочий стол Awesome без настроек загрузчика P50"
read -rp "  Выбор [1-6]: " CHOICE

case "$CHOICE" in
    1) DO_PKGS=1; DO_CONFIGS=1; DO_SCRIPTS=1; DO_SERVICES=1 ;;
    2) DO_PKGS=0; DO_CONFIGS=1; DO_SCRIPTS=1; DO_SERVICES=0 ;;
    3) DO_PKGS=1; DO_CONFIGS=0; DO_SCRIPTS=0; DO_SERVICES=0 ;;
    4) DO_PKGS=0; DO_CONFIGS=0; DO_SCRIPTS=1; DO_SERVICES=0 ;;
    5) exit 0 ;;
    6) DO_PKGS=1; DO_CONFIGS=1; DO_SCRIPTS=1; DO_SERVICES=0 ;;
    *) err "Неверный выбор"; exit 1 ;;
esac

# ── Авторизация sudo ───────────────────────────────────────────────
if [[ $DO_SERVICES == 1 ]]; then
    bash "$DOTFILES_DIR/restore-system.sh" --check || {
        err "Для нового диска или ВМ выбери пункт 6. Текущие fstab, EFI и загрузчик сохранятся."
        exit 1
    }
    pacman -Q nvidia-580xx-utils nvidia-580xx-dkms >/dev/null || {
        err "Сначала восстанови драйвер по docs/NVIDIA-RECOVERY.md"; exit 1
    }
fi
sudo_keepalive=
failures=()
failed() { failures+=("$1"); warn "Не установлено: $1"; }
cleanup() { if [[ -n "$sudo_keepalive" ]]; then kill "$sudo_keepalive" 2>/dev/null || true; fi; }
trap cleanup EXIT
if [[ "$DO_PKGS" == 1 || "$DO_SERVICES" == 1 ]]; then
    step "АВТОРИЗАЦИЯ SUDO"
    sudo -v
    while kill -0 "$$" 2>/dev/null; do sudo -n true || exit; sleep 45; done 2>/dev/null &
    sudo_keepalive=$!
fi

# ── Функция симлинка с бэкапом ─────────────────────────────────────
link() {
    local src="$DOTFILES_DIR/$1"
    local dst="$2"
    local dir
    dir="$(dirname "$dst")"

    if [[ ! -e "$src" ]]; then
        warn "Исходник не найден, существующий файл сохранён: $src"
        return
    fi
    if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
        return
    fi

    [ ! -d "$dir" ] && mkdir -p "$dir"

    if [ -e "$dst" ] && [ ! -L "$dst" ]; then
        mkdir -p "$BACKUP_DIR"
        local backup_path="$BACKUP_DIR/${dst#"$HOME"/}"
        mkdir -p "$(dirname "$backup_path")"
        mv "$dst" "$backup_path"
        warn "Бэкап: $dst → $backup_path"
    fi

    if [ -L "$dst" ]; then
        rm "$dst"
    fi

    if [ -e "$src" ]; then
        ln -sf "$src" "$dst"
        ok "Симлинк: $dst"
    else
        warn "Исходник не найден: $src"
    fi
}

# ══════════════════════════════════════════════════════════════════
# ПАКЕТЫ
# ══════════════════════════════════════════════════════════════════
if [ "$DO_PKGS" = "1" ]; then
    step "ПОДГОТОВКА РЕПОЗИТОРИЕВ"

    # RE/malware workstation: use official Arch + reviewed AUR packages.
    # Existing third-party repositories are preserved; none is added automatically.
    info "Профиль: reverse engineering / malware analysis"
    if ! pacman-conf --repo-list | grep -qx multilib; then
        ask "Для lib32-vulkan-intel нужен multilib. Включить стандартную секцию с резервной копией?" || {
            err "Включи multilib в /etc/pacman.conf и повтори установку"; exit 1
        }
        sudo bash "$DOTFILES_DIR/scripts/maintenance/enable-multilib.sh"
    fi
    if pacman -Q nvidia-580xx-utils &>/dev/null && ! pacman-conf IgnorePkg | grep -qx xorg-server; then
        err "Проверь совместимость NVIDIA 580 и Xorg и закрепление пакетов по docs/NVIDIA-RECOVERY.md"
        exit 1
    fi
    sudo pacman -Syu --noconfirm

    step "ПАКЕТЫ PACMAN"
    PACMAN_PKGS=(
        acl sddm keyd firefox discord go xorg-setxkbmap xorg-xauth xorg-xinput xorg-xprop xorg-xrdb xorg-xset xorg-xwininfo
        gammastep papirus-icon-theme woff2-font-awesome polkit-gnome gnome-keyring dex wireguard-tools
        iwd openconnect gthumb xdg-utils libxrender libxcursor libxtst libxi libxinerama libxft
        lua53-lgi python-cairo rofi-calc rofi-emoji btrfs-assistant impala termdown gvfs-mtp alsa-utils
        base base-devel git curl wget sudo nano vim rust nodejs npm python
        man-db man-pages linux linux-headers linux-lts linux-lts-headers
        linux-firmware intel-ucode grub efibootmgr grub-btrfs
        btrfs-progs smartmontools cryptsetup snap-pac snapper
        xorg-server xorg-xinit xorg-xrandr xorg-xsetroot xdotool
        xdg-desktop-portal xdg-desktop-portal-gtk xdg-user-dirs
        bspwm awesome xsettingsd lua53-dkjson xorg-server-xephyr sxhkd picom polybar gjs gtk3 feh flameshot dunst libnotify playerctl
        kitty fish zoxide fzf bat lsd fd duf
        ttf-jetbrains-mono ttf-jetbrains-mono-nerd ttf-fira-code ttf-iosevka-nerd ttf-dejavu
        noto-fonts noto-fonts-cjk noto-fonts-emoji terminus-font
        vulkan-intel lib32-vulkan-intel mesa-utils
        pipewire-alsa pipewire-jack pipewire-pulse wireplumber pamixer pavucontrol pulsemixer easyeffects python-gobject python-yaml
        networkmanager network-manager-applet networkmanager-openvpn openvpn bluez bluez-utils bolt udiskie
        dnsmasq openresolv
        htop btop s-tui fastfetch cpufetch tlp tlp-rdw brightnessctl
        apparmor chrony nftables reflector xss-lock
        qemu-full libvirt virt-manager virt-viewer swtpm
        wireshark-qt tcpdump python-scapy
        radare2 gdb pwndbg binwalk foremost volatility3
        python-pefile python-capstone python-unicorn python-pycryptodome
        strace ltrace elfutils file binutils ripgrep hexyl python-pwntools bpftrace
        neovim python-pip python-pipx python-pynvim lazygit tmux shellcheck jq clang luarocks
        keepassxc obsidian rofi libqalculate tesseract
        mpv libreoffice-fresh zathura zathura-pdf-mupdf
        calcurse veracrypt mat2
        yazi ffmpegthumbnailer poppler unzip zip wimlib 7zip imagemagick gparted gnome-disk-utility
        xclip xsel gpick chafa yt-dlp tldr tree perl-image-exiftool
        pacman-contrib kernel-modules-hook zram-generator
    )

    # nvidia-prime pulls a driver on a clean VM. Never select a driver branch here.
    if pacman -Q nvidia-580xx-utils &>/dev/null; then PACMAN_PKGS+=(nvidia-prime); fi
    info "Устанавливаю pacman пакеты..."
    sudo pacman -S --needed --noconfirm "${PACMAN_PKGS[@]}" || { err "Сбой pacman. См. причину выше."; exit 1; }
    ok "Pacman пакеты установлены"
fi

# ══════════════════════════════════════════════════════════════════
# КОНФИГИ — симлинки
# ══════════════════════════════════════════════════════════════════
if [ "$DO_CONFIGS" = "1" ]; then
    link "configs/applications/imhex.desktop" "$HOME/.local/share/applications/imhex.desktop"
    link "configs/applications/nvim.desktop" "$HOME/.local/share/applications/nvim.desktop"
    link "configs/applications/wireguard-ad.desktop" "$HOME/.local/share/applications/wireguard-ad.desktop"
    link "configs/alsa/asoundrc" "$HOME/.asoundrc"
    link "configs/warpd" "$HOME/.config/warpd"
    link "configs/udiskie/config.yml" "$HOME/.config/udiskie/config.yml"
    link "configs/systemd/user/idle-screen-lock.service" "$HOME/.config/systemd/user/idle-screen-lock.service"
    link "configs/systemd/user/xssproxy.service" "$HOME/.config/systemd/user/xssproxy.service"
    link "configs/systemd/user/study.service" "$HOME/.config/systemd/user/study.service"
    link "configs/systemd/user/wallpaper-rotate.service" "$HOME/.config/systemd/user/wallpaper-rotate.service"
    link "configs/systemd/user/wallpaper-rotate.timer" "$HOME/.config/systemd/user/wallpaper-rotate.timer"
    link "configs/systemd/user/udiskie.service" "$HOME/.config/systemd/user/udiskie.service"
    link "configs/systemd/user/proton-quota.service" "$HOME/.config/systemd/user/proton-quota.service"
    link "configs/systemd/user/proton-quota.timer" "$HOME/.config/systemd/user/proton-quota.timer"
    link "configs/autostart/localsend_app.desktop" "$HOME/.config/autostart/localsend_app.desktop"
    link "configs/autostart/udiskie.desktop" "$HOME/.config/autostart/udiskie.desktop"
    step "СИМЛИНКИ КОНФИГОВ"
    link "configs/applications/tiffany-image.desktop" "$HOME/.local/share/applications/tiffany-image.desktop"
    link "configs/applications/com.ayugram.desktop.desktop" "$HOME/.local/share/applications/com.ayugram.desktop.desktop"
    link "configs/xdg-desktop-portal/portals.conf" "$HOME/.config/xdg-desktop-portal/portals.conf"

    link "configs/bspwm/dual_monitors.sh" "$HOME/.config/bspwm/dual_monitors.sh"
    link "configs/bspwm/picom_configurations" "$HOME/.config/bspwm/picom_configurations"
    link "configs/panel-lab" "$HOME/.config/panel-lab"
    link "configs/awesome" "$HOME/.config/awesome"
    link "configs/kitty/otter.conf" "$HOME/.config/kitty/otter.conf"
    link "configs/otter-launcher/commands.json" "$HOME/.config/otter-launcher/commands.json"
    link "configs/otter-launcher/image.png" "$HOME/.config/otter-launcher/image.png"
    link "configs/gammastep" "$HOME/.config/gammastep"
    link "configs/systemd/user/clean-screenshots.timer" "$HOME/.config/systemd/user/clean-screenshots.timer"
    link "configs/systemd/user/throne.service" "$HOME/.config/systemd/user/throne.service"
    link "configs/systemd/user/wispr-flow.service" "$HOME/.config/systemd/user/wispr-flow.service"
    link "configs/systemd/user/easyeffects.service" "$HOME/.config/systemd/user/easyeffects.service"
    link "configs/systemd/user/wispr-a11y-guard.service" "$HOME/.config/systemd/user/wispr-a11y-guard.service"
    link "configs/systemd/user/wispr-a11y-guard.timer" "$HOME/.config/systemd/user/wispr-a11y-guard.timer"
    for unit in workstation-backup@.service workstation-backup-full.timer workstation-backup-keepass.timer workstation-backup-warning.service; do
        link "configs/systemd/user/$unit" "$HOME/.config/systemd/user/$unit"
    done
    # Retire only our former KeePass workaround; preserve unrelated user files.
    for old in "$HOME/.local/bin/keepassxc" "$HOME/.local/share/applications/org.keepassxc.KeePassXC.desktop"; do
        case "$(readlink "$old" 2>/dev/null || true)" in
            "$DOTFILES_DIR/scripts/local-bin/keepassxc"|"$DOTFILES_DIR/configs/applications/org.keepassxc.KeePassXC.desktop") rm "$old" ;;
        esac
    done
    link "configs/autostart/throne.desktop" "$HOME/.config/autostart/throne.desktop"
    link "configs/tiffany" "$HOME/.config/tiffany"
    mkdir -p "$HOME/.config/workstation-backup"
    chmod 700 "$HOME/.config/workstation-backup"
    link "configs/workstation-backup/proton-cli.json" "$HOME/.config/workstation-backup/proton-cli.json"
    link "configs/environment.d/60-black-tiffany.conf" "$HOME/.config/environment.d/60-black-tiffany.conf"
    link "configs/autostart/easyeffects.desktop" "$HOME/.config/autostart/easyeffects.desktop"
    link "configs/autostart/wispr-flow.desktop" "$HOME/.config/autostart/wispr-flow.desktop"
    link "themes/IDA/Black Silver" "$HOME/.idapro/themes/Black Silver"
    link "themes/Ghidra/BlackTiffany.theme" "$HOME/.local/share/ghidra/BlackTiffany.theme"

    mkdir -p "$HOME/.themes"
    cp -a "$DOTFILES_DIR/themes/Black-Tiffany" "$HOME/.themes/"
    link "configs/systemd/user/clean-screenshots.service" "$HOME/.config/systemd/user/clean-screenshots.service"
    link "configs/xsettingsd" "$HOME/.config/xsettingsd"
    link "configs/fish/tiffany.fish" "$HOME/.config/fish/tiffany.fish"
    link "configs/fish/functions/ssh.fish" "$HOME/.config/fish/functions/ssh.fish"
    link "configs/btop/themes" "$HOME/.config/btop/themes"
    link "configs/gtk-3.0/gtk.css" "$HOME/.config/gtk-3.0/gtk.css"
    link "configs/lsd" "$HOME/.config/lsd"

    link "configs/bspwm/bspwmrc"          "$HOME/.config/bspwm/bspwmrc"
    link "configs/bspwm/autostart.sh"     "$HOME/.config/bspwm/autostart.sh"
    chmod +x "$HOME/.config/bspwm/bspwmrc" 2>/dev/null
    chmod +x "$HOME/.config/bspwm/autostart.sh" 2>/dev/null

    link "configs/sxhkd/sxhkdrc"          "$HOME/.config/sxhkd/sxhkdrc"
    link "configs/polybar/config.ini"     "$HOME/.config/polybar/config.ini"
    link "configs/polybar/launch.sh"      "$HOME/.config/polybar/launch.sh"
    chmod +x "$HOME/.config/polybar/launch.sh" 2>/dev/null

    link "configs/kitty/kitty.conf"       "$HOME/.config/kitty/kitty.conf"
    link "configs/nvim"                   "$HOME/.config/nvim"
    link "configs/yazi/yazi.toml"         "$HOME/.config/yazi/yazi.toml"
    link "configs/yazi/keymap.toml"       "$HOME/.config/yazi/keymap.toml"
    link "configs/yazi/theme.toml"        "$HOME/.config/yazi/theme.toml"
    link "configs/otter-launcher/config.toml" "$HOME/.config/otter-launcher/config.toml"
    link "configs/rofi/config.rasi"       "$HOME/.config/rofi/config.rasi"
    link "configs/rofi/tiffany.rasi"      "$HOME/.config/rofi/tiffany.rasi"
    "$DOTFILES_DIR/scripts/local-bin/desktop-theme" init
    link "configs/picom/picom.conf"       "$HOME/.config/picom/picom.conf"
    link "configs/betterlockscreen/custom-pre.sh" "$HOME/.config/betterlockscreen/custom-pre.sh"
    link "configs/betterlockscreen/custom-post.sh" "$HOME/.config/betterlockscreen/custom-post.sh"
    link "configs/betterlockscreen/betterlockscreenrc" "$HOME/.config/betterlockscreen/betterlockscreenrc"
    link "configs/dunst/dunstrc"          "$HOME/.config/dunst/dunstrc"
    link "configs/fish/config.fish"       "$HOME/.config/fish/config.fish"
    link "configs/colors/tiffany.sh"      "$HOME/.config/colors/tiffany.sh"
    link "configs/gtk-3.0/settings.ini"   "$HOME/.config/gtk-3.0/settings.ini"
    link "configs/zathura/zathurarc"      "$HOME/.config/zathura/zathurarc"
    link "configs/btop/btop.conf"         "$HOME/.config/btop/btop.conf"
    link "configs/Xresources"             "$HOME/.Xresources"
    link "configs/xinitrc"                "$HOME/.xinitrc"
    link "configs/mimeapps.list"          "$HOME/.config/mimeapps.list"
    link "configs/gtk-4.0"                "$HOME/.config/gtk-4.0"
    link "configs/greenclip.toml"         "$HOME/.config/greenclip.toml"
    link "configs/flameshot"              "$HOME/.config/flameshot"
    link "configs/calcurse"               "$HOME/.config/calcurse"
    # Preserve the personal wallpaper collection; install only the selected default.
    link "Images/system/lockscreen.png" "$HOME/Images/system/lockscreen.png"
    link "Images/tiffany-re-37-ghidra-neon-emblem.png" "$HOME/Images/tiffany-re-37-ghidra-neon-emblem.png"
    link "configs/gtkrc-2.0"             "$HOME/.gtkrc-2.0"
    if [[ -n ${DISPLAY:-} ]] && command -v betterlockscreen >/dev/null; then
        betterlockscreen -u "$HOME/Images/system/lockscreen.png" --fx dim,dimblur || warn "Не удалось собрать кэш блокировки; повторите betterlockscreen -u ~/Images/system/lockscreen.png --fx dim,dimblur"
    fi
    mkdir -p "$HOME/Images"
    command -v xdg-user-dirs-update >/dev/null && xdg-user-dirs-update --set PICTURES "$HOME/Images"
    python "$DOTFILES_DIR/scripts/maintenance/apply-codex-theme.py"
    python "$DOTFILES_DIR/scripts/maintenance/otter-aur.py" --prepare >/dev/null || failed otter-aur
    ok "Конфиги подключены"
fi

# ══════════════════════════════════════════════════════════════════
# СКРИПТЫ
# ══════════════════════════════════════════════════════════════════
if [ "$DO_SCRIPTS" = "1" ]; then
    step "СКРИПТЫ"

    mkdir -p "$HOME/.local/bin" "$HOME/bin"

    LOCAL_SCRIPTS=(arch-actions otter-dolphin workstation-power study-hub workstation-net desktop-theme wireguard-menu tiffany-picker yazi-file-action audio-preset portable-status tiffany-weather wispr-context wispr-lock workstation-update tiffany-translator lazyssh lazyssh-install translate desktop-app study tiffany-calculator cheat-data workstation-tools workstation-files fan-toggle wallpaper-rotate workstation-away idle-screen-lock imhex proton-quota workstation-status workstation-backup wispr-flow wispr-a11y-guard proton-drive proton-drive-install workstation-root-audit deck-system tiffany-theme verify-kernel-stack polybar-workspaces disable-middle-click awesome-session-start awesome-preview panel-action panel-data panel-switch panel-dashboard panel-autostart reverse-ghidra AyuGram cheat-fish cheat-sxhkd check-sleep-callback check-nvidia-sleep clean-meta clipmenu.sh fix-ethernet-autoconnect tiffany-calendar otter-apps otter-exec otter-launcher otter-new-note otter-tools otter-install-assets otter-run polybar-temperature sys-update syshealth tiffany-reload tiffany-reload-polybar weekly-clean)
    for s in "${LOCAL_SCRIPTS[@]}"; do
        if [ -f "$DOTFILES_DIR/scripts/local-bin/$s" ]; then
            link "scripts/local-bin/$s" "$HOME/.local/bin/$s"
            chmod +x "$HOME/.local/bin/$s"
        fi
    done

    BIN_SCRIPTS=(calculator temps.sh battery-alert random_wallpaper powermenu brightness volume weather weather2 screen-lock change_language.sh wifimenu toggle-polybar timer xcolor-pick)
    for s in "${BIN_SCRIPTS[@]}"; do
        if [ -f "$DOTFILES_DIR/scripts/bin/$s" ]; then
            link "scripts/bin/$s" "$HOME/bin/$s"
            chmod +x "$HOME/bin/$s"
        fi
    done
fi

if [[ $CHOICE == 6 ]]; then
    # Keep the installed kernel boot setup, local storage, network and existing display manager.
    if [[ ! -e /etc/systemd/system/display-manager.service && ! -L /etc/systemd/system/display-manager.service ]]; then
        sudo systemctl enable sddm.service
    fi
    if [[ ! -e /usr/share/sddm/themes/black-tiffany && ! -L /usr/share/sddm/themes/black-tiffany ]]; then
        sudo install -d /usr/share/sddm/themes
        sudo cp -R --no-preserve=ownership "$DOTFILES_DIR/themes/sddm/black-tiffany" /usr/share/sddm/themes/
        sudo chmod -R a+rX /usr/share/sddm/themes/black-tiffany
    fi
    if [[ ! -e /etc/sddm.conf && ! -L /etc/sddm.conf ]] && ! compgen -G '/etc/sddm.conf.d/*.conf' >/dev/null; then
        sudo install -Dm644 "$DOTFILES_DIR/configs/etc/sddm.conf" /etc/sddm.conf.d/10-workstation.conf
    fi
    if [[ ! -e /etc/keyd/default.conf && ! -L /etc/keyd/default.conf ]]; then
        sudo install -Dm644 "$DOTFILES_DIR/configs/etc/keyd/default.conf" /etc/keyd/default.conf
        sudo systemctl enable keyd.service
    fi
    info "В SDDM выбери Awesome. Fstab, параметры EFI, NVIDIA и настройки сети сохранены."
fi

# Packages-only also includes user packages, but never changes the session.
if [[ "$DO_PKGS" == 1 ]]; then
    python "$DOTFILES_DIR/scripts/maintenance/install-desktop-assets.py" --apply || failed desktop-assets
    # Keep the existing working Ghidra development build on this machine.
    if [[ ! -x "$HOME/Tools/ghidra_12.2_PUBLIC/ghidraRun" && ! -x "$HOME/Tools/ghidra/build/dist/ghidra_12.2_DEV/ghidraRun" ]] && ! command -v ghidra >/dev/null; then
        sudo pacman -S --needed --noconfirm ghidra || failed ghidra
    fi
    step "ПАКЕТЫ AUR"
    AUR_PKGS=(
        chatgpt-desktop throne thronectl-bin google-chrome localsend-bin wispr-flow-appimage
        openai-codex-bin yandex-music incy-bin koreader-bin blue-recorder-git
        thinkfan
        bluetuith rmtrash ptpython hyx snapper-rollback
        ttf-material-symbols-variable-git ttf-symbola
        i3lock-color rofi-greenclip apparmor.d-git
        ayugram-desktop-bin otter-launcher light
        betterlockscreen
        cutter-bin detect-it-easy-bin capa-bin
    )
    if [[ -n $aur_cache ]]; then
        python "$DOTFILES_DIR/scripts/maintenance/install-aur-cache.py" "$aur_cache" "${AUR_PKGS[@]}" || {
            err "Импорт локальных пакетов не завершён. Проверь архивы, подписи и зависимости."
            exit 1
        }
    fi
    # Do not alter package verification. A clean system can finish the desktop first.
    missing_aur=()
    for pkg in "${AUR_PKGS[@]}"; do
        pacman -Q "$pkg" &>/dev/null || missing_aur+=("$pkg")
    done
    if (( ${#missing_aur[@]} == 0 )); then
        ok "Все пакеты AUR уже установлены"
    elif ask "Установить отсутствующие пакеты AUR через yay? Потребуется доверие к их PKGBUILD."; then
        if ! command -v yay &>/dev/null; then
            ( set -e
              tmp=$(mktemp -d) || exit 1
              trap 'rm -rf -- "$tmp"' EXIT
              git clone --depth 1 https://aur.archlinux.org/yay.git "$tmp/yay" &&
                cd "$tmp/yay" && makepkg -si --noconfirm
            ) || failed yay
        fi
        info "Драйвер NVIDIA сохраняется установленный. Переход ветки — отдельной проверенной процедурой."
        info "Устанавливаю AUR пакеты..."
        for pkg in "${missing_aur[@]}"; do
            if command -v yay &>/dev/null && yay -S --needed --noconfirm "$pkg" && pacman -Q "$pkg" &>/dev/null; then
                ok "$pkg"
            else
                failed "$pkg"
            fi
        done
    else
        failures+=("${missing_aur[@]}")
    fi
    # Optional CTF toolkit; never add a third-party repository automatically.
    if ask "Добавить инструменты CTF (сканеры, Burp, Metasploit и другие)?"; then
        CTF_AVAILABLE=()
        while IFS= read -r pkg; do
            if pacman -Si "$pkg" >/dev/null 2>&1; then
                CTF_AVAILABLE+=("$pkg")
            else
                warn "CTF: $pkg отсутствует в подключённых репозиториях; пропускаю"
            fi
        done < "$DOTFILES_DIR/docs/packages-ctf.txt"
        if (( ${#CTF_AVAILABLE[@]} )); then
            sudo pacman -S --needed --noconfirm "${CTF_AVAILABLE[@]}" || failed CTF
        fi
    fi
    step "УСТАНОВКА ДОПОЛНИТЕЛЬНЫХ УТИЛИТ"
    if ! command -v rednotes &>/dev/null && [[ ! -e "$HOME/.local/bin/rednotes" ]]; then
        (
            tmp=$(mktemp -d) || exit 1
            trap 'rm -rf -- "$tmp"' EXIT
            git clone --depth 1 https://github.com/lilaf-sec/rednotes.git "$tmp/src" &&
                install -Dm755 "$tmp/src/rednotes" "$HOME/.local/bin/rednotes"
        ) || failed rednotes
    fi
    if [[ ! -x "$HOME/.local/bin/warpd" ]]; then
        (
            tmp=$(mktemp -d) || exit 1
            trap 'rm -rf -- "$tmp"' EXIT
            git clone --branch v1.3.5 --depth 1 https://github.com/rvaiya/warpd.git "$tmp/src" &&
                cd "$tmp/src" && [[ $(git rev-parse HEAD) == effea40* ]] &&
                git apply "$DOTFILES_DIR/configs/warpd/tiffany-cursor.patch" &&
                env CFLAGS=-O2 make -j2 DISABLE_WAYLAND=1 &&
                install -Dm755 bin/warpd "$HOME/.local/lib/warpd/warpd" &&
                mkdir -p "$HOME/.local/bin" &&
                if [[ ! -e "$HOME/.local/bin/warpd" && ! -L "$HOME/.local/bin/warpd" ]]; then
                    ln -s "$HOME/.local/lib/warpd/warpd" "$HOME/.local/bin/warpd"
                else
                    [[ -x "$HOME/.local/bin/warpd" ]]
                fi
        ) || failed warpd
    fi
    "$DOTFILES_DIR/scripts/local-bin/otter-install-assets" || failed otter-install-assets
    if pacman -Q wispr-flow-appimage &>/dev/null; then
        if ! pacman -Qk wispr-flow-appimage &>/dev/null || [[ ! -x /usr/bin/wispr-flow ]]; then
            info "Восстанавливаю доступ текущего пользователя к каталогам Wispr"
            sudo /usr/bin/python3 -I "$DOTFILES_DIR/scripts/maintenance/wispr-access.py" || failed wispr-access
        fi
        if ! pacman -Qk wispr-flow-appimage &>/dev/null || [[ ! -x /usr/bin/wispr-flow ]]; then
            failed wispr-runtime
        fi
    fi
fi

if [[ "$DO_SCRIPTS" == 1 ]]; then
    if [[ -f /opt/wispr-flow-appimage/usr/lib/wispr-flow/resources/app.asar ]]; then
        python "$DOTFILES_DIR/scripts/maintenance/install-wispr-context.py" || warn "Wispr context: оригинальная сборка сохранена"
    fi
    if [[ "$DO_PKGS" == 1 ]] && command -v go >/dev/null 2>&1; then
        "$HOME/.local/bin/lazyssh-install" || failed lazyssh-install
    fi
    if command -v cargo >/dev/null 2>&1; then
        bash "$DOTFILES_DIR/scripts/maintenance/build-workstation-files.sh" || failed workstation-files
    else
        warn "Для Rust-утилит нужен пакет rust; после установки запусти scripts/maintenance/build-workstation-files.sh"
    fi
    ok "Скрипты установлены"


fi

# ══════════════════════════════════════════════════════════════════
# СЕРВИСЫ И СИСТЕМНЫЕ НАСТРОЙКИ
# ══════════════════════════════════════════════════════════════════
if [ "$DO_SERVICES" = "1" ]; then
    step "ПРОВЕРЕННЫЕ СИСТЕМНЫЕ НАСТРОЙКИ"
    # This payload is machine-specific. It preserves the tested 580 full-VRAM sleep,
    # modular libvirt and EFI hooks and does not replace DNS configuration.
    sudo bash "$DOTFILES_DIR/restore-system.sh" --apply

    for g in wheel audio video storage optical libvirt kvm; do
        sudo groupadd -f "$g"
    done
    sudo usermod -aG wheel,audio,video,storage,optical,libvirt,kvm "$USER"
    systemctl --user daemon-reload
    systemctl --user enable --now proton-quota.timer
    # Screenshots are reviewed manually. No age-based removal.
    if [[ -x /usr/bin/wispr-flow ]]; then
        systemctl --user enable --now wispr-a11y-guard.timer
    fi
    if python3 -c 'import json,sys; from pathlib import Path; p=Path(sys.argv[1]); sys.exit(0 if p.exists() and json.loads(p.read_text()).get("enabled") is True else 1)' "$HOME/.config/workstation-backup/plan.json"; then
        systemctl --user enable --now workstation-backup-full.timer workstation-backup-keepass.timer
    fi
    ok "Системные настройки восстановлены; сеть и графический сеанс не перезапускались"
fi

# ══════════════════════════════════════════════════════════════════
# GTK ТЕМА
# ══════════════════════════════════════════════════════════════════
if [ "$DO_CONFIGS" = "1" ]; then
    step "GTK ТЕМА"
    gsettings set org.gnome.desktop.interface gtk-theme "Black-Tiffany" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface icon-theme "Papirus-Dark" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface font-name "JetBrainsMono Nerd Font 11" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-theme "Bibata-Modern-Classic" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-size 24 2>/dev/null || true
    gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
    ok "GTK: Black Tiffany + Papirus-Dark"

    [ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources" 2>/dev/null && ok "Xresources загружены"
    fc-cache -fv &>/dev/null && ok "Шрифты обновлены"
fi

# ══════════════════════════════════════════════════════════════════
# ФИНАЛ
# ══════════════════════════════════════════════════════════════════
echo ""
echo -e "${PUR}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${R}"
if (( ${#failures[@]} )); then
    warn "Установка частичная. Пропущены или не установлены: ${failures[*]}"
else
    ok "Установка завершена"
fi
echo -e "${PUR}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${R}"
echo ""

if [ -d "$BACKUP_DIR" ]; then
    echo -e "${YLW}  Бэкап старых файлов:${R} $BACKUP_DIR"
fi

echo -e "${DIM}  Следующие шаги:${R}"
echo -e "  ${CYN}1.${R} Проверить соответствие: bash install.sh --check"
echo -e "  ${CYN}2.${R} Восстановление и приватные данные: docs/RECOVERY.md"
echo -e "  ${CYN}3.${R} Если применялась системная часть — сохранить работу и перезагрузиться вручную в LTS"
echo ""

# The EXIT trap stops only this installer's sudo keepalive.

if (( ${#failures[@]} )); then exit 2; fi
