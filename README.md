# Osprey

**A polished, mouse-first desktop on Debian 13**: menu bar, Dock, Search, Overview and one-click themes,
built on Hyprland and fast on modest hardware.

![Osprey switching between the Osprey Dark, Tokyo Night, Arc HUD, Gruvbox, Amber Terminal, Nord, Rosé Pine and Osprey Light themes](docs/screenshots/themes.gif)

**[Download and install](#install)** · [Features](#features) · [Build it yourself](#build-it-yourself) · [Everything in detail](#everything-in-detail)

Osprey is in the spirit of Omarchy, but mouse-first and lean. Hyprland 0.55 (Lua config) draws the windows.
A Quickshell (QML) shell provides the menu bar, Dock, Search, Overview, Quick Settings,
notifications and the login screen, and two apps: System Settings and the App Store.

## Features

### A calm, familiar desktop

![The Osprey desktop: Files, Text Editor and the Terminal with Neovim, the menu bar and the Dock](docs/screenshots/desktop.png)

Soft glass panels with a hairline of light, app icons on Osprey tiles, and window buttons that stay neutral grey until you point at them. Files is Osprey's own file manager, with a
floating glass sidebar, a Columns view with previews, Preview on Space and copy progress in the window, in every theme. Windows float where you put them, or press ⌃⌘T to tile a desktop. The menu bar has File, Edit, View, Window and Help
for every app, and Qt apps show their own menus there. Cmd shortcuts (⌘C, ⌘V, ⌘Q…) work everywhere, and
⌘Tab switches apps.

### Search

![Search looking for "te": apps, system actions and settings](docs/screenshots/spotlight.png)

Press ⌘Space to find apps, files in your home folder, settings and actions. It also does maths, installs apps
from the catalog, searches the web, or asks AI (Claude with your key, or a local model through Ollama).

### Overview

![Overview: every window side by side, with the desktops strip at the top](docs/screenshots/mission-control.png)

Press ⌃↑ or F3, or swipe up with three fingers, to see every window. Drag a window onto another desktop, add
a desktop with +, or remove one with the × on its corner (its windows move to the desktop before it). Swipe left
or right with three fingers to change desktops. With more than one screen, each has its own row of desktops.
An app in full screen (the green button, ⌃⌘F, or a video or game going full screen) stays on its desktop, and
the menu bar shows which desktop you're on: click it for a list of desktops.

### Quick Settings

![Quick Settings: Do Not Disturb, Night Light, tiling, screen recording, sound and energy mode](docs/screenshots/control-center.png)

Wi-Fi, Bluetooth, Do Not Disturb, Night Light, tiling, screen recording, sound, display brightness, energy mode
and what's playing, all one click from the menu bar.

### Install apps

![The App Store's Sets: Gaming, Creative, Office, Chat, Web development, Python and more, each with Get all](docs/screenshots/app-store.png)

Sets install everything for one kind of use in one go: Gaming, Creative, Office, Chat, Web development, Python,
Rust, Go, Java, Local AI and more. Or browse the catalog by category, remove what you don't use, make any website
an app with its own window and Dock icon, or search all of Flathub. ⌥⌘A does the same from the keyboard.

### Ready for developers

System Settings › Developer sets your Git name and email, makes an SSH key and signs you in to GitHub, keeps Git
passwords in the keyring, signs commits and restores your dotfiles. It also shows which ports are in use, and turns
on Developer Mode for debuggers and `perf`. `myapp.osprey` can point at your own computer, with trusted local HTTPS.
The catalog adds virtual machines, Distrobox, .NET, PHP, Flutter, Kubernetes and cloud tools, debugging and network
tools, zsh, fish and Starship. Remote Login (SSH) is one switch in Settings › Sharing.

### Themes

The animation at the top shows eight of them. Ten themes are built in: Osprey Dark, Osprey Light, Tokyo Night,
Catppuccin, Gruvbox, Nord, Rosé Pine, Everforest, and two sci-fi heads-up display looks, Arc HUD (cyan) and
Amber Terminal (a retro spaceship computer), plus Auto
(light by day, dark at night). A theme sets the colours, corners, gaps and blur of the whole desktop, colours the
terminal, GTK apps, Neovim, btop, VS Code and Zed, and brings three wallpapers. Pick one in System Settings › Appearance, or with ⌃⇧⌘Space.

![Arc HUD: cyan HUD panels, a telemetry menu bar, a ring clock, System Settings and btop](docs/screenshots/arc-hud.png)

Arc HUD and Amber Terminal turn the whole desktop into a heads-up display: angled panel corners, a telemetry menu
bar, a ring clock, a live wallpaper, HUD icons and cursor, and a matching lock and login screen. Choosing one plays
a short intro; interface sounds are off until you turn them on.

![Amber Terminal: amber monospace text, a wireframe landscape, Files and Neovim](docs/screenshots/amber.png)

*Screenshots are from a QEMU virtual machine (software rendering) at 1920×1080.*

## Install

You need a 64-bit PC with UEFI (Secure Boot can stay on), a USB stick of 4 GB or more, and at least 20 GB of
free disk space, 4 GB of RAM, and a GPU with a kernel (DRM/KMS) driver, since the desktop is Wayland (Hyprland).
Osprey can replace the whole disk, or install into free space next to Windows.

1. **Download the ISO** from the [latest release](https://github.com/vedantnimbarte/osprey-linux/releases/latest)
   (`osprey-vX.Y-amd64.iso` for most PCs). Check it before writing it: import Osprey's key
   (`curl -fsSL https://raw.githubusercontent.com/vedantnimbarte/osprey-linux/main/config/includes.chroot/usr/share/keyrings/osprey-archive-keyring.asc | gpg --import`,
   fingerprint `A0CB B21D 49CC 35E8 6CCF  D588 26FE 1241 3717 6AF8`), then
   `gpg --verify SHA256SUMS.sig SHA256SUMS` and `sha256sum -c SHA256SUMS --ignore-missing`.
2. **Write it to a USB stick.** This erases the stick.
   - Windows: [Rufus](https://rufus.ie) (choose "DD image mode" when asked) or [balenaEtcher](https://etcher.balena.io).
   - macOS or Linux: balenaEtcher, or `sudo dd if=osprey.iso of=/dev/sdX bs=4M status=progress oflag=sync`
     (replace `osprey.iso` with the downloaded file and `/dev/sdX` with the stick, not your disk).
3. **Boot from the stick.** Restart and open your PC's boot menu (often F12, F11, F10 or Esc while the logo
   shows), pick the USB stick, then **Start Osprey**. The installer opens full-screen; choose **Try Osprey** to look
   around first.
4. **Install.** Pick your language, keyboard, Wi-Fi and disk, then review and install. You can encrypt the disk.
5. **First start.** The Setup Assistant creates your account and asks for your time zone, theme and windows
   (floating or tiling). It can also install apps and developer tools in the background. With **Use a separate
   administrator account** (always on in the Secure edition), your account is a standard one and an
   "Administrator" account (`admin`) with its own password makes changes to the system
   ([docs/security.md](docs/security.md#a-separate-administrator-account)).

## Everything in detail

| Area | Osprey |
|---|---|
| Base | Debian 13 "trixie" + trixie-backports (Linux 7.x, Mesa 26, Hyprland 0.55, Quickshell 0.3, PipeWire 1.6) |
| Windows | Float by default; **Tile This Desktop** (Ctrl+Cmd+T) switches a desktop to tiling. **Layouts**: drag to an edge for a half (near a corner for a quarter), or ⌥⌘U/I/J/K quarters, ⌥⌘D/F/G thirds, ⌥⌘E/T two thirds, ⌥⌘Return fill (also in the Window menu) |
| Menu bar | Osprey menu, app name, File/Edit/View/Window/Help that work in every app — or the app's **own menus** for Qt/KDE apps (D-Bus menus), tray, Wi-Fi, battery, Do Not Disturb, recording, Quick Settings, clock; an orange, green or purple dot while an app uses the microphone, camera or screen (click: which apps) |
| Dock | Pinned + running apps, magnification, minimized windows, right-click menu, Trash |
| Apps | F4, the Dock or Search: every app on one frosted screen; type to filter. Out of the box: Firefox, Files, Terminal, Text Editor, Calendar, Contacts, Mail (Thunderbird), Music (Amberol), Camera, Image Viewer, Video Player, Document Viewer, LibreOffice Writer, Calc and Impress, Passwords (Seahorse), Logs, Fonts, plus Osprey's own apps. Osprey shows what an app is rather than its project's name, and keeps doing so as apps update |
| Desktop widgets | Clock and calendar (on by default), Up Next, weather (wttr.in, opt-in), world clock, alarms & timers, now playing, battery, system monitor, notes, updates & backups and Ask Osprey, on the desktop under your windows. Small or medium, dragged anywhere with Edit Widgets; System Settings > Widgets. **Files on the desktop**: ~/Desktop as icons (double-click opens; right-click: Open, Show in Files, Move to Trash). Right-click the bare desktop: Change Wallpaper, Edit Widgets, New Folder, Open Terminal, Open Files, Desktop & Dock Settings |
| Search | Cmd+Space: apps, calculator, files in ~, system actions, **Install …** (any catalog item), web search, **Ask AI**. **Clipboard history** ⌥⌘V (text you copied, never password-manager copies; `osprey-clip`), **Emoji & Symbols** ⌃⌘Space (typed into the app), **colour picker** ⌃⌘C (copies #rrggbb) |
| Overview | Ctrl+Up / F3 / 3-finger swipe up: live window previews, desktops strip, drag windows between desktops, + adds a desktop, × removes one (its windows move to the one before) |
| Desktops | Each screen has its own row, as on a Mac. Ctrl+Left/Right or a 3-finger swipe, Ctrl+1…9 (by position) act on the screen you're on. Full-screen apps (green button, ⌃⌘F, videos, games) fill the screen on the desktop they're on. Each screen's menu bar shows its desktop number; click for that screen's desktops, New Desktop, Remove This Desktop |
| Keys | Super = Cmd. Cmd+C/V/Z/S/W/Q/T... translated per app (Ctrl+Shift in terminals). **Cmd+Tab app switcher** (hold Cmd; Q quits, H hides). Every shortcut can be changed or turned off in System Settings > Keyboard (defaults: `shortcuts.txt`) |
| Themes | Osprey Dark/Light (or Auto by time of day), Tokyo Night, Catppuccin, Gruvbox, Nord, Rosé Pine, Everforest, and the sci-fi HUD themes **Arc HUD** (cyan) and **Amber Terminal** (retro amber): heads-up display panels, a ring clock, an intro, a HUD lock screen and optional interface sounds; each sets colours, corners, gaps, blur and 3 wallpapers (public-domain photos, credits in `themes/CREDITS.md`; ⌃⌥⌘Space, Search or "next wallpaper" cycles them, or auto-rotate in Settings) for the shell and windows, and colours the terminal (Ptyxis, kitty), GTK, Neovim, btop, VS Code and Zed. Switch in Settings > Appearance, Search (⌃⇧⌘Space) or by voice; `osprey-theme install <git URL>` adds more (format: `/usr/share/osprey/themes/README.md`) |
| System Settings | Wi-Fi (**Personal Hotspot**; **Limit data use** per network, and Osprey's background downloads wait while the connection is metered), Bluetooth, Network (VPN: WireGuard and OpenVPN import, proxy), Phone, Appearance (themes, wallpaper), Accessibility (zoom, screen reader, larger text and increase contrast in the shell, Osprey's apps and GTK apps, on-screen keyboard in the theme's colours (⌃⌘K shows it), **Sticky Keys and Slow Keys**, reduce motion, pointer size), Desktop & Dock (dock size, magnification, position and auto-hide, hot corners), Widgets, Displays (arrange, resolution, refresh, scale, rotation, automatic rotation on 2-in-1s, mirroring, **variable refresh rate**, **HDR**, colour profiles (.icc); reverts in 15 s unless kept; Night Light; **Cast to a TV** over Miracast), Battery (health, energy mode, 80% charge limit, **Hibernate**), Sound (devices, and **volume per app**), Notifications (per app: allow, banners, sound), Focus (Do Not Disturb + schedule), Keyboard (and **Other Languages**: Chinese, Japanese, Korean, Vietnamese and Hindi input with fcitx5, ⌃Space switches), Trackpad & Mouse, Printers & Scanners, Sharing (Screen Sharing over VNC, **Remote Login** over SSH), **Internet Accounts** (Google, Microsoft 365, Nextcloud, CalDAV for Calendar and Contacts), Users (add, admin, delete, automatic login, **guests**: a guest account whose home is wiped at every logout), Fingerprint & Password (and **PIN unlock** of the encrypted disk with the TPM chip), Firewall (ufw), **Privacy** (what uses the camera, microphone or screen now, **Location Services** off until turned on, camera/microphone/location switches per Flatpak app), Date & Time, Language & Region, Default Apps, Login Items, AI, **Developer** (Git name and email, SSH key, GitHub sign-in, Git passwords in the keyring, signed commits, dotfiles with chezmoi, Developer Mode for debuggers and perf, ports in use with Stop), Backups, Snapshots, Software Update (and **firmware updates** through fwupd), About (and **Reset**: Reset All Settings for your account, or **Erase All Content and Settings**: every account and its files, saved networks and snapshots go, Osprey and its apps stay, and the Setup Assistant starts again). `osprey-settings get/set` does the same from a terminal |
| App Store | **Sets** (Gaming, Creative, Office, Chat, Web development, Python, Rust, Go, Java, Local AI…: everything for one kind of use in one click), the Osprey catalog by category (apps, code & terminal, games, creative, work & chat, **web apps** with their own window, **services** like Tailscale and Syncthing, developer tools, AI, GPU, input methods), **Remove** for every catalog app, Flathub search/install (per user, no password), and **Updates**: Osprey, the system and Flathub apps in one list, with Update All. **⌘⌥A** does the same from the keyboard: install by category or set, remove, or type a name. The Setup Assistant and the Welcome tour offer the sets too |
| Activity Monitor | Processes by CPU, memory, energy, disk and network; quit or force quit; live graphs (`osprey-monitor`) |
| Files | Osprey's own file manager: icons, list (sort by name, date, size, kind) or columns with a preview of the selected file; path bar and free space at the bottom (and, in a Git repository, its branch and how many files changed); Go to Folder ⇧⌘G; **tabs** (⌘T, ⌘W, ⌃Tab; Open in New Tab); **Connect to Server** ⌘K (smb, sftp, ftp, WebDAV; asks for a password or an unknown host key, then shows the server under Locations); search in the folder and below it; sidebar with your folders, disks (mount, eject) and the Trash (Put Back, Empty). Drag to move or copy, ⌘C/⌘X/⌘V (shared with other apps), inline rename (F2), Compress/Extract, Open With, Get Info, Preview (Space), Open in Terminal, Set as Desktop Picture. "Show in Folder" in Firefox and other apps opens Files with the file selected. Never overwrites: a taken name gets " 2" (`osprey-files`) |
| Welcome | A short tour at the first login: Search, Overview, windows, the menu bar, themes, Files and the App Store, each with its keys and a Try It button; reopen it from Apps (`osprey-welcome`) |
| Sound Recorder | Records the microphone to ~/Recordings as Opus (about 0.5 MB a minute) with a live level meter; play, show in Files, move to the Trash; Space starts and stops (`osprey-recorder`) |
| Notes | Plain Markdown files in ~/Notes (first line is the title), saved as you type, search through every note, ⌘N new, Delete moves to the Trash (`osprey-notes`, `osprey-notes --new`) |
| Clock | World clock (add any city), alarms (days of the week, label; systemd user timers, so they ring with the Clock closed, with Stop and Snooze), stopwatch with laps, timers; ⌘1–4 switch tabs (`osprey-clock`, `osprey-clock open timers`) |
| Calculator | Basic and scientific keypads (degrees or radians, sin…atan, ln, log, √, !, π, e), type or click, live result, ⌘C copies it (`osprey-calculator`; same maths as Search) |
| Disk Utility | Disks and volumes with usage; mount, eject, rename, check, S.M.A.R.T. health, erase external disks (never the system disk) (`osprey-disks`) |
| Extras | ⌘⇧5 screenshot & **screen recording** toolbar (wf-recorder; ● in the menu bar to stop), **Preview** (Space in Files), **Backups** (hourly btrbk backups of system + home to an external disk; restore files, folders or the whole home folder), **Night Light** (hyprsunset), **hot corners**, **Focus** schedule, **fingerprint** unlock (lock screen, sudo, polkit), **printing** (CUPS, AirPrint/IPP Everywhere, scanners), **Phone Link** (KDE Connect) and **LocalSend** from the App Store, **Report a Problem** (Help menu or Search: writes a system report with your user and computer name left out, and opens a new GitHub issue to attach it to; `osprey-report`) |
| Login / lock | greetd + Quickshell greeter, hyprlock lock screen, in-shell polkit password dialog; **Switch User** (Osprey menu or ⌃⇧⌘Q, also on the lock screen) keeps your session running while someone else logs in |
| Install | Own installer: boots full-screen (or "Try Osprey"), language → keyboard → Wi-Fi → disk → review. Erase a disk, install into free space next to Windows, or assign partitions; optional LUKS2 encryption. Btrfs (@, @home, @snapshots, @log, @cache), zstd, signed shim + GRUB (Secure Boot). UEFI only |
| First start | Setup Assistant: time zone, Wi-Fi, account (optionally a standard one plus a separate administrator), theme, floating/tiling, ⌘ on Super or Alt, natural scrolling, optional apps (Steam, Chromium, VS Code, Zed, Spotify), **Set Up for Development** (tools, coding agents, local AI, dictation, API keys, Git name and email, an SSH key), all installed in the background |
| AI | **Models** in Settings › AI: download, use or remove Ollama models, each marked by whether it fits your graphics card; **Ask** in Search (Claude with your API key, or Ollama on this computer); Cmd+Shift+Space asks about the selected text (Explain, Rewrite, Fix grammar, Summarize, Translate → Copy or Replace); Cmd+Shift+6 asks about a screenshot; **dictation** Cmd+Ctrl+D (Whisper, local); **voice commands** Cmd+Ctrl+V ("open Firefox", "dark mode", "volume 30", or any question); **search by meaning** in Search (local embeddings, `osprey-index`); AI menu in the menu bar (GPU/VRAM, loaded models, running agents with memory use and Stop, sessions with Undo) |
| Coding agents | Claude Code, Codex, Gemini CLI, OpenCode: `a` (default agent) / `c` / `cx` / `gem` / `oc` in a terminal, or Cmd+Ctrl+A in the focused terminal's folder; installed on first use; keys from the keyring; **every session snapshotted** (Btrfs) so `osprey-agent undo` restores the project; `--sandbox` (bubblewrap: only the project is visible; network full, allowlist-only via a filtering proxy, or none), `--yolo`; each session runs in a systemd scope with memory/CPU limits; agents get **`osprey-mcp`** (MCP tools for windows, settings, notifications, screenshots, clipboard, installs, snapshots) and read an Osprey guide (`/usr/share/osprey/agents/AGENTS.md`) |
| Dev tools | **Sets**: `osprey-get set web` (build tools, Node, Docker, PostgreSQL, Redis, lazydocker), `python`, `rust`, `go`, `java`, `ai`, `data`, `terminal`, `mobile` (Flutter, Android Studio, adb), `cloud-native` (kubectl, k9s, kind, Helm) in one go (`osprey-get sets` lists them); `osprey-get remove ID` uninstalls, `osprey-get webapp NAME URL` makes a website an app; `osprey-get install docker / mise / node / uv / lazydocker / db-postgres / db-mysql / db-redis / db-mongodb / ollama / lmstudio / cuda / nvidia-container / rocm / debug-tools / network-tools / bruno / chezmoi …`, virtual machines (`virt-manager` with its NAT network allowed through the firewall, `boxes`), `distrobox` (rootless Podman), `dotnet`, `php`, `aws-cli` / `gcloud` / `azure-cli` (one password prompt, user tools in ~/.local); `zsh` or `fish` becomes your login shell (with Osprey's aliases and mise), `starship` the prompt in all three, `nerd-font` adds prompt icons to every terminal; git, gh, lazygit, neovim, ripgrep, fzf, jq and man pages preinstalled; terminal and editor colours follow the theme; **`.osprey` domains** (myapp.osprey is this computer; off until turned on in Settings, it switches NetworkManager to its dnsmasq) and **trusted local HTTPS** (mkcert: `osprey-dev https`, then `osprey-dev cert myapp` prints a certificate and key); `osprey-doctor` checks GPU, drivers, Docker GPU access, Ollama, agents and keys |
| Snapshots | snapper (snapshot before every apt run) + grub-btrfs (boot old snapshots from GRUB: press Esc). A booted snapshot runs on a RAM overlay (fully usable, changes discarded) and System Settings > Snapshots restores it in one click (the old system is kept) |
| Updates | Daily check, count in the Osprey menu; **Debian security updates install by themselves** (with a snapshot first, or staged for the next restart on atomic systems; off in Software Update). Osprey itself is the `osprey-desktop` package: every change merged to `main` reaches installed systems through Software Update (apt repository in the [`apt` release](https://github.com/vedantnimbarte/osprey-linux/releases/tag/apt), signed once the archive key is in, see `tools/apt-key.sh`; config files you changed are kept), and new default apps arrive with it. **Atomic updates** (optional): prepared in a copy of the system, switched in at the next restart, previous system kept; settings changed meanwhile are carried over. **Read-only system** option on top (installs then also take effect after a restart). **New Debian releases**: once Debian 14 "forky" is released, Software Update offers the upgrade (`osprey-release-upgrade`: checks space and power, takes a snapshot to go back to, switches Debian's sources and upgrades; with atomic updates, in the next system); never to testing unless asked (`--allow-testing`) |
| Editions | `build.sh --atomic`: atomic updates and a read-only system from the first boot. `build.sh --secure`: **Secure edition** for organisations: Atomic plus required encryption, a separate administrator account, a strict policy (`/etc/osprey/policy.json`: no cloud AI, agents, Flathub or outside installs), USBGuard, an audit log, central logging, Active Directory / FreeIPA sign-in and an OpenSCAP compliance scan ([docs/security.md](docs/security.md)). `build.sh --arch arm64`: arm64 ISO for generic UEFI machines. **Game Mode**: Steam Big Picture in gamescope, chosen at the login screen or from the Osprey menu ("Switch to Desktop" in Steam returns) |
| GPUs | AMD/Intel via Mesa; laptops with two GPUs get **Open on Dedicated GPU** in the Dock's right-click menu (`osprey-gpu run CMD`); NVIDIA: driver (picked by `nvidia-detect`) + `nvidia-persistenced` installed on first boot; CUDA toolkit, GPU-in-Docker and ROCm tools via `osprey-get`. Laptops switch to the Performance profile while plugged in (`touch /etc/osprey/no-performance-on-ac` to opt out) |
| Security | Secure Boot (optional **verified boot** of kernel, initramfs and command line, [docs/verified-boot.md](docs/verified-boot.md)), disk encryption on by default, firewall on from the first start, AppArmor, kernel and network hardening (`60-osprey-hardening.conf`), daily security updates, signed updates and release checksums, an SBOM per release, a reproducible `osprey-desktop` package; see [docs/security.md](docs/security.md) and [SECURITY.md](SECURITY.md) |
| Speed | zram (zstd), no swap partition, tuned sysctl (swappiness, BBR, max_map_count), I/O schedulers, `preempt=full`, dbus-broker, trimmed services, gamemode, VRR + direct scanout for games |
| Responsiveness | Hyprland runs real-time (SCHED_RR); the shell runs at nice −5; MGLRU thrashing protection (`min_ttl_ms=1000`); earlyoom ends the biggest offender (browsers/Electron/compilers first, never the desktop) before the system freezes; 2-pass blur; no Btrfs quotas (snapper cleanup by count, no qgroup stalls) |

## Layout

```
build.sh                  build the ISO (run as root in Debian/WSL2)
package.sh                build osprey-desktop_VERSION_all.deb (Osprey's files; in the ISO and the apt release)
packaging/postinst        what the package does on install and update (os-release, diversions, services)
VERSION                   Osprey's version (the package adds the commit time)
test-vm.ps1               boot it in QEMU on Windows
assets/                   SVG sources + render.sh (logo, wallpaper, avatar, grub/ boot menu theme),
                          grade-wallpaper.py (tints a photo into a theme wallpaper)
docs/screenshots/         README images (taken in the VM: test-vm.ps1 -Boot -Headless -Size 1920x1080)
tests/logic.test.js       node tests for the shell's search/calculator/layout logic
tests/test_install_engine.py  python tests for the installer's disk logic (gaps, layouts, fstab, plan checks)
tests/test_voice.py       python tests for voice-command parsing (osprey-voice)
tests/test_*.py           more python tests: theme, backup restore, clipboard, Activity Monitor, Disk Utility, Files, reset
tests/smoke-vm.sh         boots an ISO headless in QEMU and checks the screen isn't blank (CI)
tools/apt-key.sh          makes the apt signing key (once); tools/i18n.py: translation template and checks
docs/hardware.md          computers Osprey runs on (from `osprey-hwtest` reports); docs/release-checklist.md
.github/workflows/        tests on every push; ISO builds, smoke test and releases on v* tags
config/                   live-build tree
  auto/config             lb config options
  package-lists/          packages in the image (*.chroot) and in the ISO pool (*.binary)
  hooks/normal/           chroot hook: services, branding, plymouth, grub-btrfs, dconf
  includes.chroot/        files copied into the image
    usr/share/osprey/hypr/      Hyprland Lua config (osprey.lua), hyprlock, hypridle
    usr/share/osprey/shell/     Quickshell desktop shell
    usr/share/osprey/settings/  System Settings app (Quickshell, app id osprey-settings)
    usr/share/osprey/store/     App Store app (Quickshell, app id osprey-store)
    usr/share/osprey/monitor/   Activity Monitor (app id osprey-monitor)
    usr/share/osprey/disks/     Disk Utility (app id osprey-disks)
    usr/share/osprey/files/     Files (app id osprey-files; its helper is usr/bin/osprey-files serve)
    usr/share/osprey/welcome/   Welcome tour (app id osprey-welcome)
    usr/share/osprey/ui/        controls shared by the apps (linked into each by the chroot hook)
    usr/share/osprey/greeter/   login screen
    usr/share/osprey/installer/ installer (shell.qml) and first-boot Setup Assistant (setup.qml)
    usr/lib/osprey/install-engine   root side of the installer: probe disks, install from a JSON plan
    usr/lib/osprey/setup-helper     root side of Setup Assistant (only while setup is pending)
    usr/bin/osprey-*            firstboot, session, settings, store, screenshot/record, update/atomic, backup,
                              agent/mcp/index/voice/appmenu, app installs
    usr/lib/osprey/             root helpers (pkexec): osprey-get-root, backup-root, snapshots; agent-proxy
    etc/apparmor.d/           AppArmor profiles for the pkexec root helpers (complain mode; tools/apparmor-check.sh)
    etc/initramfs-tools/      overlay for booting read-only snapshots
    etc/skel/                 per-user defaults (hyprland.lua, dock, GTK, kitty)
    usr/bin/osprey-terminal     opens the terminal (Ptyxis; `osprey-settings set terminal kitty` for kitty)
```

## Build it yourself

Needs Debian 13 (a WSL2 "Debian" distro works) and ~15 GB free.

```bash
sudo ./build.sh                       # -> /var/tmp/osprey-build/live-image-amd64.hybrid.iso
sudo ./build.sh --dev ~/.ssh/id.pub   # test build: SSH into the live session on port 22
sudo ./build.sh --atomic              # Atomic edition (atomic updates + read-only system)
sudo ./build.sh --secure              # Secure edition (docs/security.md)
sudo ./build.sh --arch arm64          # arm64 ISO -> /var/tmp/osprey-build-arm64 (cross-builds via qemu-user-static: slow)
```

Rebuild the artwork after editing the SVGs: `bash assets/render.sh` (needs `librsvg2-bin python3-pil
grub-common fonts-inter`). It also renders the boot menu theme (`assets/grub/theme.txt`) into
`/boot/grub/themes/osprey` for installed systems and `config/bootloaders/grub-pc/live-theme` for the ISO.
Run the tests: `node tests/logic.test.js` and `for t in tests/test_*.py; do python3 "$t"; done`. GitHub Actions
runs them on every push (`.github/workflows/tests.yml`); every push to `main` publishes `osprey-desktop` to the
`apt` release (`.github/workflows/apt.yml`); pushing a `v*` tag builds the amd64 and arm64 ISOs,
boots the amd64 one in QEMU as a smoke test (`tests/smoke-vm.sh`) and publishes a release with SHA256SUMS
(`.github/workflows/iso.yml`).

## Translating Osprey

Osprey ships in English, Spanish, Portuguese, German, French and Hindi. The five translations were made by
machine and need a native speaker's read: corrections are very welcome.

Every text in the shell and Osprey's apps goes through `I18n.tr("…")` (`I18n.tr("Erase “%1”?", name)` for a
sentence with a value in it) (`usr/share/osprey/ui/I18n.qml`), which reads
`/usr/share/osprey/i18n/<lang>.json` for the user's language (`pt_BR.json`, then `pt.json`) and falls back to
English. To add a language, copy `config/includes.chroot/usr/share/osprey/i18n/template.json` to `LANG.json` and
fill in the values (an empty one stays English). After changing texts, run `python3 tools/i18n.py template`
(CI checks it's current); `python3 tools/i18n.py check LANG` lists what a translation is missing. The
installer switches language as soon as you pick one.

## Test in a VM (Windows)

```powershell
.\test-vm.ps1                        # live session
.\test-vm.ps1 -Disk osprey.qcow2       # with a 40 GB disk to try the installer
.\test-vm.ps1 -Boot -Disk osprey.qcow2 # boot the installed system
.\test-vm.ps1 -Boot -Disk osprey.qcow2 -Usb usb.qcow2  # + a USB disk (backups)
.\test-vm.ps1 -Boot -Disk osprey.qcow2 -Headless -Size 1920x1080  # fixed 1080p screen (screenshots; grim over ssh)
ssh -p 2222 -i <key> osprey@localhost  # dev builds
```

The VM uses a relative mouse (click to capture, Ctrl+Alt+G to release); `-Tablet` gives an absolute
pointer like Hyper-V's, which Osprey's Hyprland patch makes work (see below). The live password is `live`.

"Restart" at the end of an install pauses the VM: QEMU's WHPX accelerator can't reset the guest
(`failed to get xsave state`). Close QEMU and start `.\test-vm.ps1 -Boot -Disk …` instead; real
hardware reboots normally.

## Customising

- `~/.config/hypr/hyprland.lua` loads Osprey's defaults, then your overrides (monitors, keys, rules).
- `~/.config/osprey/dock.json` pinned Dock apps (or right-click > Keep in Dock).
- System Settings, or `osprey-settings set KEY VALUE` / `osprey-settings get`: everything lives in
  `~/.config/osprey/settings.json` (the shell updates live). `settings.lua` is generated from it for Hyprland.
  The keys are listed in `/usr/share/osprey/agents/AGENTS.md`.
- `~/.config/osprey/wallpaper.jpg` replaces the theme's wallpaper (or pick any picture in Settings > Appearance;
  your own picture stays when you change theme).
- Themes don't recolour Qt apps other than Osprey's own, and GTK apps pick up a new theme when reopened.
- `~/.config/osprey/agent-allow.txt` hosts sandboxed agents may reach (network: allowlist).

## Known limits

- **Title bars**: GTK apps (Text Editor, Ptyxis…) and Osprey's own apps have Osprey window buttons, and are
  dragged by their title bar (dropping on a screen edge fills that half). The green button is full screen; in GTK
  and Qt apps a double-click on the title bar is too (both send the same request), while Osprey's
  own apps maximize on a double-click. Apps that leave
  window frames to the compositor (kitty, Qt apps, Electron apps with the system frame) get a title
  bar from Hyprland's hyprbars plugin: the same buttons on the left (coloured on the focused window, neutral on
  the others; close, minimize, full screen), and a double-click maximizes. X11 apps can't say whether they draw
  their own, so they get none (Steam and most X11 apps do): move those with Cmd+drag. An app that switches its
  frame while open (Chromium's "Use system title bar") keeps what it had until reopened.
- **Patched Hyprland**: `build.sh` builds Debian's Hyprland 0.55.2 with `patches/hyprland` (title-bar
  dragging and minimize, the green button as full screen, frames after absolute pointer motion for VMs such as
  Hyper-V, which windows want a title bar from the compositor), and with it hyprbars from hyprland-plugins (the
  commit pinned for 0.55, with `patches/hyprbars`) against the same headers, as a plugin must match its Hyprland
  exactly; the first build takes about 20 minutes more. Native builds only: an arm64 ISO built on an arm64
  machine (as the release workflow does) gets the patches too, but cross-building arm64 under qemu-user
  (`--arch arm64` on amd64) keeps Debian's Hyprland, without these or hyprbars (those apps then have no title
  bar). If Hyprland is later updated without the plugin (a newer backports version), hyprbars refuses to load
  and says so in a notification at login.

- **Global menu bar**: Qt/KDE apps show their own menus (submenus appear inline, indented). GTK 4 and
  Electron apps don't export menus on Wayland, so they get the generic File/Edit/View, which send
  standard shortcuts.
- **Game Mode** needs a GPU with Vulkan DRM support (AMD, Intel, NVIDIA); it can't run in a VM with
  software rendering, and then says so and returns to the desktop. Steam itself installs from the App Store.
- **arm64** builds target generic UEFI (ACPI) machines and VMs. Snapdragon X laptops need device-tree
  boot entries that aren't there yet; NVIDIA, Steam and gamescope are amd64-only.
- **Files** doesn't connect to phones (MTP) yet. Videos and PDFs show a thumbnail once another app (Loupe,
  Firefox…) has made one; pictures always do.
- **Desktops** belong to the screen they were made on; unplugging a screen moves its desktops to another screen,
  where they join that screen's row (Hyprland's behaviour). They're numbered by position, never by an internal number.
- **Atomic updates** carry over files changed after the update started (`/etc`, `/var/lib`), but not deletions.
  Older systems (`@.before-rollback-*`, `@rolled-back-*`) are deleted automatically once a new system has
  started (the previous one, `@prev`, is kept), or in System Settings › Software Update › Free up space
  (`sudo osprey-atomic cleanup [--keep N]`).
- **Backups** need a disk formatted for them (Btrfs; System Settings can erase one). Restore files and
  folders from any backup in System Settings › Backups › Restore… (or `osprey-backup restore-files`), or your
  whole home folder (a snapshot of /home is taken first, so it can be undone; log out afterwards).
- **Accessibility**: Sticky Keys and Slow Keys come from keyd, below the desktop, so they apply to every
  keyboard, account and the login screen (Backspace+Escape+Enter held together turns them off until restart).
  No Bounce Keys: neither keyd, libinput nor Hyprland 0.55 can ignore a key pressed again quickly. Larger text and increased contrast
  reach the shell, Osprey's apps and GTK apps, but not the installer and login screen, or Qt apps other than
  Osprey's. The on-screen keyboard (wvkbd) doesn't open by itself when a text field is focused: use its menu bar
  button or ⌃⌘K. Orca under Hyprland is untested.
- **Input methods**: Electron and Chromium apps (VS Code, Slack…) need `--enable-wayland-ime` to use them.
- **Hibernate** isn't possible with Secure Boot on (the kernel's lockdown blocks it); System Settings says so.
- **Thunderbolt**: docks that need authorising have no Settings page yet: `boltctl enroll --policy auto UUID`.

## Contributing and license

Bug reports, hardware reports (`osprey-hwtest`), translations and pull requests are welcome: see
[CONTRIBUTING.md](CONTRIBUTING.md). Security problems: [SECURITY.md](SECURITY.md), privately. Osprey's own code is under the [GNU GPL v3 or later](LICENSE); the Debian
packages it installs keep their own licenses, the theme wallpapers are public domain or CC0
(`themes/CREDITS.md`), and Arc HUD's fonts, Orbitron and Rajdhani (from [google/fonts](https://github.com/google/fonts/tree/main/ofl)),
are under the SIL Open Font License (`OFL.txt` next to each in `/usr/share/fonts/truetype/`).
