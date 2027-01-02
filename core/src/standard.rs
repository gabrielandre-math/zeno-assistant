//! The names that may be told, one by one: the ones that are the same on every computer with Arch and Omarchy, and the ones of programs
//! that everybody knows. A name that is not here stays on this computer. Nothing is added to these lists while the program runs.
use std::collections::HashSet;
use std::sync::OnceLock;

/// Folders of the system. A folder is told when it and every one it is in are here.
const FOLDERS: &str = "\
    bin boot boot/EFI boot/grub boot/loader dev efi etc etc/ImageMagick-7 etc/NetworkManager etc/NetworkManager/conf.d etc/NetworkManager/dispatcher.d etc/NetworkManager/dnsmasq-shared.d etc/NetworkManager/dnsmasq.d \
    etc/NetworkManager/system-connections etc/UPower etc/X11 etc/X11/xinit etc/alsa etc/avahi etc/binfmt.d etc/bluetooth etc/ca-certificates etc/conf.d etc/containers etc/cron.hourly etc/cryptsetup-keys.d etc/cups etc/cupshelpers \
    etc/dbus-1 etc/dbus-1/system.d etc/dconf etc/dconf/db etc/default etc/depmod.d etc/docker etc/fastfetch etc/fonts etc/fonts/conf.d etc/gnupg etc/gnutls etc/greetd etc/gtk-3.0 etc/initcpio etc/iptables etc/kernel \
    etc/kernel/install.d etc/kmscon etc/libinput etc/libreoffice etc/limine-entry-tool.d etc/logrotate.d etc/luarocks etc/makepkg.conf.d etc/makepkg.d etc/mise etc/mise/conf.d etc/mkinitcpio.conf.d etc/mkinitcpio.d etc/modprobe.d \
    etc/modules-load.d etc/openldap etc/pacman.d etc/pacman.d/hooks etc/pam.d etc/pipewire etc/pkcs11 etc/plymouth etc/polkit-1 etc/polkit-1/rules.d etc/profile.d etc/pulse etc/request-key.d etc/security etc/security/pwquality.conf.d \
    etc/sensors.d etc/snapper etc/ssh etc/ssh/ssh_config.d etc/ssh/sshd_config.d etc/ssl etc/ssl/certs etc/ssl/misc etc/ssl/private etc/sudoers.d etc/sway etc/sway/config.d etc/sysctl.d etc/systemd etc/systemd/journald.conf.d \
    etc/systemd/logind.conf.d etc/systemd/network etc/systemd/oomd.conf.d etc/systemd/resolved.conf.d etc/systemd/system etc/systemd/system.conf.d etc/systemd/user etc/systemd/user.conf.d etc/sysusers.d etc/tmpfiles.d \
    etc/tunables.conf.d etc/udev etc/udev/hwdb.d etc/udev/rules.d etc/udisks2 etc/ufw etc/user-tmpfiles.d etc/wireplumber etc/wpa_supplicant etc/xdg etc/xkb home lib lib64 media mnt nix opt opt/google opt/google/chrome proc root run \
    run/media run/systemd run/udev run/user sbin srv sys tmp usr usr/bin usr/include usr/lib usr/lib/chromium usr/lib/dkms usr/lib/electron usr/lib/firmware usr/lib/jvm usr/lib/libreoffice usr/lib/modules usr/lib/node_modules \
    usr/lib/ollama usr/lib/rustlib usr/lib/steam usr/lib/systemd usr/lib/systemd/system usr/lib/systemd/user usr/lib32 usr/local usr/local/bin usr/local/lib usr/local/share usr/sbin usr/share usr/share/applications usr/share/doc \
    usr/share/dotnet usr/share/fonts usr/share/icons usr/share/licenses usr/share/locale usr/share/man usr/share/omarchy usr/share/themes usr/share/wallpapers usr/src var var/cache var/cache/cups var/cache/fontconfig var/cache/pacman \
    var/cache/pacman/pkg var/crash var/lib var/lib/NetworkManager var/lib/alsa var/lib/bluetooth var/lib/containerd var/lib/containers var/lib/containers/storage var/lib/dkms var/lib/docker var/lib/docker/buildkit \
    var/lib/docker/containers var/lib/docker/image var/lib/docker/overlay2 var/lib/docker/volumes var/lib/flatpak var/lib/flatpak/app var/lib/flatpak/repo var/lib/flatpak/runtime var/lib/libvirt var/lib/libvirt/images var/lib/machines \
    var/lib/mysql var/lib/ollama var/lib/pacman var/lib/pacman/local var/lib/pacman/sync var/lib/plocate var/lib/plymouth var/lib/portables var/lib/postgres var/lib/postgres/data var/lib/systemd var/lib/systemd/coredump \
    var/lib/udisks2 var/lib/upower var/lib/waydroid var/log var/log/cups var/log/journal var/run var/spool var/spool/cups var/spool/mail var/tmp var/www";
/// What systemd runs, as the packages of Arch and Omarchy call it. One with an `@` stands for all of its kind.
const UNITS: &str = "\
    alsa-card-wait@.service alsa-restore.service alsa-state.service app-graphical.slice app.slice archlinux-keyring-wkd-sync.service archlinux-keyring-wkd-sync.timer arptables.service at-spi-dbus-bus.service audit-rules.service \
    auditd.service auto-cpufreq.service avahi-daemon.service avahi-daemon.socket avahi-dnsconfd.service background-graphical.slice background.slice basic.target bluetooth.service bluetooth.target bolt.service boot-complete.target \
    bt-agent.service btrfs-scrub@.service btrfs-scrub@.timer caddy.service console-getty.service container-getty@.service containerd.service cronie.service cryptsetup-pre.target cryptsetup.target ctrl-alt-del.target cups-lpd.socket \
    cups-lpd@.service cups.path cups.service cups.socket dbus-broker.service dbus.service dbus.socket dconf.service debug-shell.service default.target dev-hugepages.mount dev-mqueue.mount dm-event.service dm-event.socket \
    docker.service docker.socket dunst.service ebtables.service emergency.service emergency.target exit.target fancontrol.service filter-chain.service final.target firewalld.service foot-server.service foot-server.socket \
    fstrim.service fstrim.timer fumon.service fwupd-refresh.service fwupd-refresh.timer fwupd.service gcr-ssh-agent.service gcr-ssh-agent.socket gdm.service getty-pre.target getty.target getty@.service glib-pacrunner.service \
    gnome-keyring-daemon.service gnome-keyring-daemon.socket gpg-agent-browser.socket gpg-agent-browser@.socket gpg-agent-extra.socket gpg-agent-extra@.socket gpg-agent-ssh.socket gpg-agent-ssh@.socket gpg-agent.service \
    gpg-agent.socket gpg-agent@.service gpg-agent@.socket gpu-screen-recorder.service graphical-session-pre.target graphical-session.target graphical.target greetd.service gvfs-daemon.service gvfs-metadata.service \
    gvfs-mtp-volume-monitor.service gvfs-udisks2-volume-monitor.service halt.target healthd.service hibernate.target httpd.service hybrid-sleep.target hypridle.service hyprland-session.target hyprpaper.service hyprsunset.service \
    init.scope ip6tables.service iptables.service iwd.service kexec.target kmod-static-nodes.service kmscon.service lastlog2-import.service ldconfig.service libvirtd.service libvirtd.socket limine-snapper-sync.service \
    linux-modules-cleanup.service lm_sensors.service local-fs-pre.target local-fs.target machine.slice mako.service man-db.service man-db.timer mariadb.service mkinitcpio-generate-shutdown-ramfs.service modprobe@.service \
    mpris-proxy.service multi-user.target mysqld.service network-online.target network-pre.target network.target NetworkManager-config-initrd.service NetworkManager-dispatcher.service NetworkManager-initrd.service \
    NetworkManager-wait-online-initrd.service NetworkManager-wait-online.service NetworkManager.service nftables.service nginx.service nm-priv-helper.service nvidia-hibernate.service nvidia-persistenced.service nvidia-powerd.service \
    nvidia-resume.service nvidia-suspend.service ollama.service omarchy-boot-confirm.service omarchy-boot-notify.service omarchy-boot-sync.service omarchy-browser-prewarm.service omarchy-clock-resync.service omarchy-clock-resync.timer \
    omarchy-crash-watch.service omarchy-fcitx5.service omarchy-high-memory.service omarchy-migrate-notify.service omarchy-recover-internal-monitor.service omarchy-sleep-lock.service omarchy-tailscale-receive.service \
    omarchy-update-user-notify.service overlayfs-setup.service owed.service p11-kit-server.service p11-kit-server.socket paccache.service paccache.timer pacman-filesdb-refresh.service pacman-filesdb-refresh.timer paths.target \
    pcscd.service pcscd.socket pipewire-pulse.service pipewire-pulse.socket pipewire.service pipewire.socket plocate-updatedb.service plocate-updatedb.timer plymouth-halt.service plymouth-kexec.service plymouth-poweroff.service \
    plymouth-quit-wait.service plymouth-quit.service plymouth-read-write.service plymouth-reboot.service plymouth-start.service plymouth-switch-root-initramfs.service plymouth-switch-root.service podman-auto-update.service \
    podman-auto-update.timer podman-clean-transient.service podman-kube@.service podman-restart.service podman-user-wait-network-online.service podman.service podman.socket polkit-agent-helper.socket polkit-agent-helper@.service \
    polkit.service postgresql.service power-profiles-daemon.service poweroff.target printer.target proc-sys-fs-binfmt_misc.mount reboot.target redis.service reflector.service reflector.timer rescue.service rescue.target \
    rfkill-block@.service rfkill-unblock@.service rpcbind.target rtkit-daemon.service scx.service scx_loader.service sddm.service seatd.service sensord.service serial-getty@.service session-graphical.slice session.slice shadow.service \
    shadow.timer shutdown.target sleep.target slices.target snapper-backup.service snapper-backup.timer snapper-boot.service snapper-boot.timer snapper-cleanup.service snapper-cleanup.timer snapper-sync.service \
    snapper-timeline.service snapper-timeline.timer snapperd.service sockets.target soft-reboot.target sound.target ssh-agent.service ssh-agent.socket sshd.service sshd.socket sshd@.service sshdgenkeys.service sudo_logsrvd.service \
    suspend-then-hibernate.target suspend.target swap.target syncthing.service syncthing@.service sys-fs-fuse-connections.mount sys-kernel-config.mount sys-kernel-debug.mount sys-kernel-tracing.mount sysinit.target syslog.socket \
    system-cups.slice system-install.target system-update-cleanup.service system-update-pre.target system-update.target system.slice systemd-ask-password-console.path systemd-ask-password-console.service \
    systemd-ask-password-plymouth.path systemd-ask-password-plymouth.service systemd-ask-password-wall.path systemd-ask-password-wall.service systemd-ask-password.socket systemd-ask-password@.service systemd-backlight@.service \
    systemd-battery-check.service systemd-binfmt.service systemd-bless-boot.service systemd-boot-check-no-failures.service systemd-boot-clear-sysfail.service systemd-boot-random-seed.service systemd-boot-update.service \
    systemd-bsod.service systemd-confext-initrd.service systemd-confext-sysroot.service systemd-confext.service systemd-coredump-register.service systemd-coredump.socket systemd-coredump@.service systemd-coredumpd.service \
    systemd-exit.service systemd-firstboot.service systemd-fsck-root.service systemd-fsck@.service systemd-growfs-root.service systemd-growfs@.service systemd-halt.service systemd-hibernate-clear.service \
    systemd-hibernate-resume.service systemd-hibernate.service systemd-homed-activate.service systemd-homed-firstboot.service systemd-homed.service systemd-hostnamed.service systemd-hostnamed.socket systemd-hwdb-update.service \
    systemd-hybrid-sleep.service systemd-importd.service systemd-importd.socket systemd-journal-catalog-update.service systemd-journal-flush.service systemd-journal-gatewayd.service systemd-journal-gatewayd.socket \
    systemd-journal-remote.service systemd-journal-remote.socket systemd-journal-upload.service systemd-journald.service systemd-journald.socket systemd-kexec.service systemd-localed.service systemd-logind-varlink.socket \
    systemd-logind.service systemd-loop@.service systemd-machine-id-commit.service systemd-machine-tag@.service systemd-machined.service systemd-machined.socket systemd-modules-load.service systemd-mountfsd.service \
    systemd-mountfsd.socket systemd-network-generator.service systemd-networkd-persistent-storage.service systemd-networkd-resolve-hook.socket systemd-networkd-varlink-metrics.socket systemd-networkd-varlink.socket \
    systemd-networkd-wait-online.service systemd-networkd-wait-online@.service systemd-networkd.service systemd-networkd.socket systemd-nspawn@.service systemd-oomd.service systemd-oomd.socket systemd-portabled.service \
    systemd-poweroff.service systemd-pstore.service systemd-quotacheck-root.service systemd-quotacheck@.service systemd-random-seed.service systemd-reboot.service systemd-remount-fs.service systemd-report-basic.socket \
    systemd-report-basic@.service systemd-report-cgroup.socket systemd-report-cgroup@.service systemd-report-files.socket systemd-report-files@.service systemd-report-sign-plain.socket systemd-report-sign-plain@.service \
    systemd-report-sign-tpm2.socket systemd-report-sign-tpm2@.service systemd-report-sign-tsm.socket systemd-report-sign-tsm@.service systemd-report.socket systemd-report@.service systemd-resolved-monitor.socket \
    systemd-resolved-varlink.socket systemd-resolved.service systemd-rfkill.service systemd-rfkill.socket systemd-soft-reboot.service systemd-storage-block.socket systemd-storage-block@.service systemd-storage-fs.socket \
    systemd-storage-fs@.service systemd-storagetm.service systemd-suspend-then-hibernate.service systemd-suspend.service systemd-sysctl.service systemd-sysext-initrd.service systemd-sysext-sysroot.service systemd-sysext.service \
    systemd-sysext.socket systemd-sysext@.service systemd-sysinstall.service systemd-sysinstall.socket systemd-sysinstall@.service systemd-sysusers.service systemd-time-wait-sync.service systemd-timedated.service \
    systemd-timesyncd.service systemd-tmpfiles-clean.service systemd-tmpfiles-clean.timer systemd-tmpfiles-setup-dev-early.service systemd-tmpfiles-setup-dev.service systemd-tmpfiles-setup.service systemd-udev-load-credentials.service \
    systemd-udev-settle.service systemd-udev-trigger.service systemd-udevd-control.socket systemd-udevd-kernel.socket systemd-udevd-varlink.socket systemd-udevd.service systemd-update-done.service systemd-update-utmp.service \
    systemd-user-sessions.service systemd-userdb-load-credentials.service systemd-userdbd.service systemd-userdbd.socket systemd-validatefs@.service systemd-vconsole-setup.service systemd-volatile-root.service tailscaled.service \
    teamd@.service thermald.service time-set.target time-sync.target timers.target tinysparql-xdg-portal-3.service tlp.service tmp.mount tpm2.target udisks2.service ufw.service umount.target upower.service usb-gadget.target \
    user-runtime-dir@.service user.service user.slice user@.service uuidd.service uuidd.socket valkey.service var-lib-machines.mount veritysetup-pre.target veritysetup.target virtlogd.service waybar.service waydroid-container.service \
    wayland-session-bindpid@.service wayland-session-envelope@.target wayland-session-pre@.target wayland-session-shutdown.target wayland-session-waitenv.service wayland-session-xdg-autostart@.target wayland-session@.target \
    wayland-wm-app-daemon.service wayland-wm-env@.service wayland-wm@.service wireplumber.service wireplumber@.service wpa_supplicant-nl80211@.service wpa_supplicant-wired@.service wpa_supplicant.service wpa_supplicant@.service \
    xdg-desktop-autostart.target xdg-desktop-portal-gtk.service xdg-desktop-portal-hyprland.service xdg-desktop-portal-rewrite-launchers.service xdg-desktop-portal.service xdg-document-portal.service xdg-permission-store.service \
    xdg-user-dirs-update.service xdg-user-dirs.service";
/// Programs and packages.
const NAMES: &str = "\
    adwaita-cursors aether agetty alacritty alsa-utils apache2 asdcontrol at-spi-bus-launcher at-spi2-registryd audacity avahi avahi-daemon baobab base-devel bash bash-completion bat blender bluetoothd bluez bluez-tools bluez-utils \
    bolt boltd brave brightnessctl btop bun bwrap cargo cat catatonit chrome chrome_crashpad_handler chromium clang clangd claude cliamp cmake code codex conmon containerd containerd-shim-runc-v2 cronie crun cups cups-filters \
    cups-pk-helper cupsd curl dart dbus-broker dbus-broker-launch dbus-daemon dconf-service ddcutil deno discord disktree-bin dnsmasq docker docker-buildx docker-compose docker-proxy dockerd dolphin dosfstools dotnet dotnet-runtime \
    dunst easyeffects electron elephant emacs evince evolution exfatprogs expac eza fakeroot fantasi fastfetch fcitx5 fcitx5-chewing fcitx5-chinese-addons fcitx5-gtk fcitx5-hangul fcitx5-mozc fcitx5-qt fcitx5-table-extra fd ffmpeg \
    ffmpegthumbnailer firefox fish flatpak flatpak-portal flowtunes folio fontconfig foot footclient fusermount3 fwupd fzf gamescope gcc gdb gdm ghostscript ghostty gimp git gitui gjs gliff gnome-calculator gnome-disk-utility \
    gnome-disks gnome-keyring gnome-keyring-daemon gnome-shell gnome-software gnome-themes-extra go goa-daemon google-chrome gopls gpg-agent gpu-screen-recorder gradle greetd grim gst-plugin-scanner gum gvfs-mtp gvfs-nfs gvfs-smb \
    gvfsd gvfsd-fuse gvfsd-metadata gvfsd-trash herdr htop hype hypridle Hyprland hyprland hyprland-guiutils hyprland-preview-share-picker hyprlock hyprpaper hyprpicker hyprpolkitagent hyprsunset imagemagick imv inetutils inkscape \
    inotify-tools inxi iwd java journalctl jq kdeconnectd kdenlive kernel kernel-modules-hook kitty kmscon krita kswapd0 kwin_wayland lazygit ld less libreoffice libreoffice-fresh libsecret libvips libyaml limine limine-snapper-sync \
    linux linux-firmware linux-headers linux-lts linux-zen lld localsend lua51 luarocks lutris make mako man-db maplemono-nf-cn-basic mariadb mariadb-libs mariadbd mesa mise mise-bin mold monologue mpd mpv mysqld nautilus ncdu \
    networkmanager NetworkManager nginx ninja node nodejs noto-fonts noto-fonts-cjk-vf noto-fonts-emoji npm nss-mdns nvidia-modeset nvidia-open nvidia-open-dkms nvidia-persistenced nvidia-smi nvidia-utils nvim obs obsidian ollama \
    omacalc omacut omarchy-boot-secure omarchy-hyprland-titlebars omarchy-local-ai omarchy-nvim omarchy-power-profiles-daemon omarchy-screensaver omarchy-themes-intros omarchy-themes-loops omasnap omaview omawrite onlyoffice opencode \
    owe p11-kit-server pacman pacman-contrib pamixer papers paru pavucontrol perl php pi-coding-agent pinta pipewire pipewire-pulse plain playerctld playwright-cli plocate plymouth plymouthd pnpm podman \
    polkit-gnome-authentication-agent-1 polkitd postgres postgresql postgresql-libs power-profiles-daemon python python-gobject python-poetry-core python3 python3.12 python3.13 python3.14 python3.15 qemu-system-x86_64 \
    qemu-user-static-binfmt qrencode qt6-base qt6-declarative qt6-imageformats qt6-multimedia qt6-svg qt6-wayland qtengine quickshell redis-server rg ripgrep rtkit rtkit-daemon ruby runc rust-analyzer rustc rustup scx_bpfland scx_lavd \
    sddm seatd sh signal-desktop signed slack slurp snapper snapperd socat spotify ssh ssh-agent sshd starship steam steamwebhelper sudo superwhisper superwhisper-bin sway swayidle swayosd-server syncthing system-config-printer \
    systemd systemd-coredump systemd-homed systemd-hostnamed systemd-journald systemd-logind systemd-machined systemd-networkd systemd-nsresourced systemd-oomd systemd-resolved systemd-timesyncd systemd-udevd systemd-userdbd \
    systemd-userwork tailscaled telegram-desktop terminus-font tesseract tesseract-data-eng thunar thunderbird tldr tmux tobi-try totem tracker-miner-fs-3 tree-sitter-cli ttf-jetbrains-mono-nerd-basic ttfx typora tzupdate udisks2 \
    udisksd ufw ufw-docker unzip upowerd usage uv uwsm valkey-server vi vim virtiofsd vivaldi-bin vlc voxtype walker warp-terminal waybar waydroid wf-recorder whois wineserver wireless-regdb wireplumber wl-clipboard wl-copy wl-paste \
    wlroots0.20 woff2-font-awesome wpa_supplicant wtype xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-hyprland xdg-document-portal xdg-permission-store xdg-terminal-exec xdg-user-dirs xorg-xrandr Xwayland yarn yay yazi \
    yt-dlp zbar zed zed-editor zellij zoom zoxide zsh zstd";

fn in_list(list: &'static str, kept: &'static OnceLock<HashSet<&'static str>>, name: &str) -> bool { kept.get_or_init(|| list.split_whitespace().collect()).contains(name) }
/// `path` has no `/` at the start.
pub fn folder(path: &str) -> bool { static L: OnceLock<HashSet<&str>> = OnceLock::new(); in_list(FOLDERS, &L, path) }
pub fn unit(name: &str) -> bool { static L: OnceLock<HashSet<&str>> = OnceLock::new(); in_list(UNITS, &L, name) }
pub fn name(name: &str) -> bool { static L: OnceLock<HashSet<&str>> = OnceLock::new(); in_list(NAMES, &L, name) }
