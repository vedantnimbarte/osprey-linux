#!/bin/bash
# Build osprey-desktop_VERSION_all.deb: Osprey's own files from config/includes.chroot, so installed systems get
# Osprey updates through apt (the "apt" release on GitHub, see .github/workflows/apt.yml). build.sh puts the
# same package in the ISO.
#
#   ./package.sh OUTDIR        # -> OUTDIR/osprey-desktop_<version>_all.deb (needs dpkg-deb)
#
# Version: VERSION + the commit's UTC time, so every commit on main is newer than the one before.
# Reproducible: the same commit gives a byte-identical .deb (times are the commit's, order and owners fixed).
set -euo pipefail
export LC_ALL=C
umask 022
SRC=$(cd "$(dirname "$0")" && pwd)
OUT=$(mkdir -p "${1:?usage: package.sh OUTDIR}" && cd "$1" && pwd)
TREE=$SRC/config/includes.chroot

# dpkg-deb dates the archive members from SOURCE_DATE_EPOCH.
SOURCE_DATE_EPOCH=$(git -c safe.directory='*' -C "$SRC" log -1 --format=%ct 2>/dev/null || date +%s)
export SOURCE_DATE_EPOCH
stamp=$(date -u -d "@$SOURCE_DATE_EPOCH" +%Y%m%d%H%M%S)
base=$(tr -d '[:space:]' < "$SRC/VERSION")
version=$base+$stamp

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
pkg=$stage/pkg
mkdir -p "$pkg/DEBIAN"

# Everything except files other Debian packages own (they stay in the image only, via includes.chroot)
# and the live session's own bits (postinstall removes them from installed systems).
tar -C "$TREE" -c \
	--exclude=__pycache__ \
	--exclude=./etc/greetd/config.toml \
	--exclude=./etc/default/earlyoom \
	--exclude=./etc/dconf/profile/user \
	--exclude=./etc/skel/.face \
	--exclude=./usr/lib/live \
	--exclude=./usr/bin/osprey-install \
	--exclude=./usr/bin/osprey-live-session \
	--exclude=./usr/share/applications/osprey-install.desktop \
	. | tar -C "$pkg" -x

# Same modes and line endings as build.sh gives the image (a Windows checkout has 0777 and maybe CRLF).
find "$pkg" -type d -exec chmod 755 {} +
find "$pkg" -type f -exec chmod 644 {} +
chmod 755 "$pkg"/usr/bin/* "$pkg"/usr/lib/osprey/* "$pkg"/etc/initramfs-tools/hooks/* "$pkg"/etc/initramfs-tools/scripts/*/* \
	"$pkg"/etc/initramfs/post-update.d/* "$pkg"/etc/kernel/postrm.d/*
sed -i 's/\r$//' "$pkg"/usr/bin/* "$pkg"/usr/lib/osprey/* "$pkg"/etc/initramfs-tools/hooks/* "$pkg"/etc/initramfs-tools/scripts/*/* \
	"$pkg"/etc/initramfs/post-update.d/* "$pkg"/etc/kernel/postrm.d/*

# The apps share their controls: /usr/share/osprey/ui, linked into the folder of every app that imports "ui".
for app in $(grep -l '^import "ui"$' "$pkg"/usr/share/osprey/*/shell.qml); do ln -sfn ../ui "$(dirname "$app")/ui"; done
# The shell, installer and greeter are Quickshell configs of their own: they get the translations as a link.
for dir in shell installer greeter; do ln -sfn ../ui/I18n.qml "$pkg/usr/share/osprey/$dir/I18n.qml"; done
# The menu bar's microphone/camera/screen dots use the same watcher as Privacy settings.
ln -sfn ../ui/Privacy.qml "$pkg/usr/share/osprey/shell/Privacy.qml"
# Quickshell only loads files inside an app's folder: the Calculator gets the shell's maths as a link.
ln -sfn ../shell/logic.js "$pkg/usr/share/osprey/calculator/logic.js"
echo "$base" > "$pkg/usr/share/osprey/version"

# Where updates come from. Signed once the archive key is in the tree (tools/apt-key.sh makes it; the apt
# workflow then refuses to publish unsigned). Until then: HTTPS from GitHub only.
mkdir -p "$pkg/etc/apt/sources.list.d" "$pkg/etc/apt/apt.conf.d"
if [ -f "$pkg/usr/share/keyrings/osprey-archive-keyring.asc" ]; then
	trust="Signed-By: /usr/share/keyrings/osprey-archive-keyring.asc"
else
	trust="Trusted: yes"
fi
cat > "$pkg/etc/apt/sources.list.d/osprey.sources" <<-EOF
	Types: deb
	URIs: https://github.com/vedantnimbarte/osprey-linux/releases/download/apt/
	Suites: ./
	$trust
EOF
# Updates run unattended (Software Update, atomic updates): keep a config file the user changed rather than ask.
cat > "$pkg/etc/apt/apt.conf.d/50osprey-conffiles" <<-'EOF'
	Dpkg::Options { "--force-confdef"; "--force-confold"; };
EOF

(cd "$pkg" && find etc -type f | sed 's#^#/#' | sort) > "$pkg/DEBIAN/conffiles"

# Recommends, not Depends: removing an app (say Firefox) mustn't remove Osprey, and apt installs a
# Recommends that a newer osprey-desktop adds, so new default apps reach installed systems.
# The live system, firmware and per-architecture lines (#if blocks) stay image-only.
recommends=$(awk '
	/^#if/ { skip = 1; next } /^#endif/ { skip = 0; next } /^#/ || !NF { next }
	!skip && $1 !~ /^(live-|firmware-|user-setup$)/ { print $1 }' "$SRC/config/package-lists/osprey.list.chroot" |
	paste -sd, | sed 's/,/, /g')
# Title bars: built with Osprey's Hyprland (build.sh), published next to it in the apt repository (iso.yml).
recommends="$recommends, osprey-hyprbars"

# In KiB per file, like dpkg-gencontrol: du would depend on the file system the package is built on.
size=$(find "$pkg" -path "$pkg/DEBIAN" -prune -o ! -path "$pkg" -printf '%y %s\n' |
	awk '{ s += $1 == "f" ? int(($2 + 1023) / 1024) : 1 } END { print s }')
cat > "$pkg/DEBIAN/control" <<EOF
Package: osprey-desktop
Version: $version
Architecture: all
Maintainer: Osprey <osprey@localhost>
Installed-Size: $size
Recommends: $recommends
Section: x11
Priority: optional
Homepage: https://github.com/vedantnimbarte/osprey-linux
Description: Osprey desktop: shell, apps, settings and system configuration
 Menu bar, Dock, Search, Overview, System Settings, App Store, Files and the rest of Osprey.
EOF

install -m 755 "$SRC/packaging/postinst" "$pkg/DEBIAN/postinst"
sed -i 's/\r$//' "$pkg/DEBIAN/postinst"
install -m 755 "$SRC/packaging/preinst" "$pkg/DEBIAN/preinst"
sed -i 's/\r$//' "$pkg/DEBIAN/preinst"
# Osprey's live-snapshot overlay is in the initramfs: rebuild it when the package changes.
# …and give apps Osprey's names again whenever a package changes a launcher (postinst); /usr/share/osprey too,
# where the renamed apps' own launchers go (dpkg sees their removal there); and the os-release again when
# base-files changes Debian's (a release upgrade: osprey-release-upgrade).
printf '%s\n' "activate-noawait update-initramfs" "interest-noawait /usr/share/applications" \
	"interest-noawait /usr/share/osprey" "interest-noawait /usr/lib/os-release" "interest-noawait /usr/lib/os-release.debian" > "$pkg/DEBIAN/triggers"

# A checkout's mtimes are when it was cloned: give every file the commit's time.
find "$pkg" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
deb=$OUT/osprey-desktop_${version}_all.deb
# One xz thread: threaded xz splits the stream into blocks, so the bytes would depend on the CPU count.
dpkg-deb --root-owner-group -Zxz --threads-max=1 --build "$pkg" "$deb" >/dev/null
echo "$deb"
