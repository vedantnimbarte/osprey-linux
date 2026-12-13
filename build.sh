#!/bin/bash
# Build the Osprey ISO with Debian live-build.
#
#   sudo ./build.sh                     # release ISO (amd64)
#   sudo ./build.sh --dev KEY.pub       # + SSH server, KEY.pub authorized for the live user (VM testing)
#   sudo ./build.sh --atomic            # Atomic edition: atomic updates and a read-only system from the first boot
#   sudo ./build.sh --secure            # Secure edition: Atomic + encryption required, strict policy, USBGuard,
#                                       # audit log, directory (AD/FreeIPA) join; see docs/security.md
#   sudo ./build.sh --arch arm64        # arm64 ISO (generic UEFI machines; cross-builds with qemu-user-static)
#
# Options combine. Runs on Debian 13 (native or WSL2). Builds in $OSPREY_WORK (default
# /var/tmp/osprey-build, or /var/tmp/osprey-build-arm64), a Linux filesystem: live-build breaks on
# NTFS/OneDrive paths. The ISO ends up in $OSPREY_WORK.
set -euo pipefail
# Reproducible builds: file times in the image and package come from the commit, not from the build.
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-$(git -c safe.directory='*' -C "$(dirname "$0")" log -1 --format=%ct 2>/dev/null || date +%s)}

[ "$(id -u)" = 0 ] || { echo "run as root (sudo)" >&2; exit 1; }
SRC=$(cd "$(dirname "$0")" && pwd)
DEV_KEY="" ATOMIC=0 SECURE=0 ARCH=amd64
while [ $# -gt 0 ]; do
	case "$1" in
	--dev) DEV_KEY=${2:?--dev needs a public key file}; shift ;;
	--atomic) ATOMIC=1 ;;
	--secure) SECURE=1 ATOMIC=1 ;;
	--arch) ARCH=${2:?--arch needs amd64 or arm64}; shift ;;
	*) echo "unknown option: $1" >&2; exit 2 ;;
	esac
	shift
done
case "$ARCH" in amd64|arm64) ;; *) echo "--arch: amd64 or arm64" >&2; exit 2 ;; esac
WORK=${OSPREY_WORK:-/var/tmp/osprey-build$([ "$ARCH" = amd64 ] || echo "-$ARCH")}

for tool in lb debootstrap xorriso mksquashfs; do
	command -v "$tool" >/dev/null || { apt-get update && apt-get install -y live-build xorriso squashfs-tools mtools dosfstools; break; }
done

LB_ARGS=()
if [ "$ARCH" != amd64 ]; then
	LB_ARGS+=(--architecture "$ARCH" --linux-flavours "$ARCH" --bootloaders grub-efi)
	if [ "$(dpkg --print-architecture)" != "$ARCH" ]; then
		# Foreign architecture: run the image's programs through QEMU user emulation (slow, but works).
		command -v qemu-aarch64-static >/dev/null || { apt-get update && apt-get install -y qemu-user-static binfmt-support; }
		LB_ARGS+=(--bootstrap-qemu-arch "$ARCH" --bootstrap-qemu-static /usr/bin/qemu-aarch64-static)
	fi
fi

mkdir -p "$WORK"
cd "$WORK"
lb clean >/dev/null 2>&1 || true   # rebuilds the image; cache/ (debs, bootstrap) is kept between builds

rm -rf config auto
cp -r "$SRC/config/." "$WORK/config/"
mv "$WORK/config/auto" "$WORK/auto"

# Files from a Windows checkout arrive as 0777: reset to sane modes.
find config -type d -exec chmod 755 {} +
find config -type f -exec chmod 644 {} +
chmod 755 auto/config config/hooks/normal/*.hook.chroot config/hooks/normal/*.hook.binary \
	config/includes.chroot/usr/bin/* \
	config/includes.chroot/usr/lib/osprey/* \
	config/includes.chroot/usr/lib/live/config/* \
	config/includes.chroot/etc/initramfs-tools/hooks/* \
	config/includes.chroot/etc/initramfs-tools/scripts/*/* \
	config/includes.chroot/etc/initramfs/post-update.d/* \
	config/includes.chroot/etc/kernel/postrm.d/*
find config -name __pycache__ -prune -exec rm -rf {} +
sed -i 's/\r$//' auto/config config/hooks/normal/* config/includes.chroot/usr/bin/* \
	config/includes.chroot/etc/initramfs-tools/hooks/* config/includes.chroot/etc/initramfs-tools/scripts/*/* \
	config/includes.chroot/etc/initramfs/post-update.d/* config/includes.chroot/etc/kernel/postrm.d/*
find config/includes.chroot/usr/lib/osprey -type f -exec sed -i 's/\r$//' {} +

if [ -n "$DEV_KEY" ]; then
	install -D -m 644 /dev/null config/includes.chroot/etc/osprey/remote-login   # Remote Login on (the hook)
	install -D -m 600 "$DEV_KEY" config/includes.chroot/etc/skel/.ssh/authorized_keys
	chmod 700 config/includes.chroot/etc/skel/.ssh
	echo "dev build: SSH enabled for the live user"
fi
if [ "$SECURE" = 1 ]; then
	install -D -m 644 /dev/stdin config/includes.chroot/etc/osprey/edition <<<"secure"
	# Only in this edition: USBGuard blocks unknown USB devices, which nobody expects on a normal desktop.
	cat > config/package-lists/secure.list.chroot <<-'EOF'
		usbguard
		auditd
		audispd-plugins
		systemd-journal-remote
		realmd
		sssd
		sssd-tools
		adcli
		libpam-sss
		libnss-sss
		krb5-user
		libpam-pwquality
		openscap-scanner
		ssg-debian
	EOF
	echo "Secure edition"
elif [ "$ATOMIC" = 1 ]; then
	install -D -m 644 /dev/stdin config/includes.chroot/etc/osprey/edition <<<"atomic"
	echo "Atomic edition"
fi

# Hyprland with Osprey's patches (patches/hyprland: title-bar dragging, VM pointer frames), built from
# Debian's source package once per patch set and cached; live-build installs config/packages.chroot.
# With it, the hyprbars plugin (title bars for apps that leave them to the compositor, patches/hyprbars),
# built against the same tree: a plugin must match its Hyprland's headers and version hash exactly.
# ponytail: native builds only (under qemu-user it would take hours: cross-builds keep Debian's) and
# pinned to HYPR_VERSION; a newer backports Hyprland means rebasing the patch (or dropping it once
# upstream handles these), and moving HYPRBARS_COMMIT to the one hyprland-plugins' hyprpm.toml pins for it.
HYPR_VERSION=0.55.2+ds-1~bpo13+1
HYPRBARS_COMMIT=3aa21f2e0ca72412f1b434c3126f8f1fec3c716c
if [ "$(dpkg --print-architecture)" = "$ARCH" ]; then
	HYPR=${OSPREY_HYPR_CACHE:-/var/tmp/osprey-hyprland}/debs-$(cat "$SRC"/patches/hyprland/*.patch "$SRC"/patches/hyprbars/*.patch - <<<"$HYPRBARS_COMMIT" | sha256sum | cut -c1-12)
	if ! ls "$HYPR"/osprey-hyprbars_*.deb "$HYPR"/hyprland_*.deb >/dev/null 2>&1; then
		echo "Building Hyprland with Osprey's patches (first build only, about 20 minutes)"
		# Hyprland 0.55 and its build dependencies (aquamarine, hyprlang, glaze…) are in trixie-backports, which a
		# clean Debian (the release workflow's container) doesn't have.
		cat > /etc/apt/sources.list.d/osprey-src.sources <<-'EOF'
			Types: deb-src
			URIs: https://deb.debian.org/debian
			Suites: trixie trixie-backports
			Components: main
			Signed-By: /usr/share/keyrings/debian-archive-keyring.pgp

			Types: deb
			URIs: https://deb.debian.org/debian
			Suites: trixie-backports
			Components: main
			Signed-By: /usr/share/keyrings/debian-archive-keyring.pgp
		EOF
		apt-get update -q && apt-get install -y -q build-essential dpkg-dev curl ca-certificates python3
		hsrc=$(dirname "$HYPR")/src
		rm -rf "$hsrc" && mkdir -p "$hsrc"
		(
			cd "$hsrc"
			apt-get source -q "hyprland=$HYPR_VERSION"
			apt-get build-dep -y -q -t trixie-backports "hyprland=$HYPR_VERSION"
			# Backports has since moved hyprutils/aquamarine on and 0.55.2 no longer compiles against
			# their headers: use the -dev versions Debian built it with (snapshot.debian.org).
			for dep in hyprutils/0.13.1-2~bpo13+1/libhyprutils-dev aquamarine/0.11.0-2~bpo13+1/libaquamarine-dev; do
				IFS=/ read -r srcpkg ver bin <<<"$dep"
				read -r url name < <(curl -fsS "https://snapshot.debian.org/mr/package/$srcpkg/$ver/binfiles/$bin/$ver?fileinfo=1" |
					python3 -c 'import json,sys; d=json.load(sys.stdin); r=[r for r in d["result"] if r["architecture"]==sys.argv[1]][0]; print("https://snapshot.debian.org/file/"+r["hash"], d["fileinfo"][r["hash"]][0]["name"])' "$ARCH")
				curl -fsSL -o "$name" "$url"
				apt-get install -y -q --allow-downgrades "./$name"
			done
			cd hyprland-*/
			for p in "$SRC"/patches/hyprland/*.patch; do patch -p1 < "$p"; done
			# A version above Debian's, so apt keeps this build.
			{ printf 'hyprland (%s+osprey1) trixie-backports; urgency=medium\n\n  * Osprey patches (patches/hyprland).\n\n -- Osprey <osprey@localhost>  %s\n\n' \
				"$HYPR_VERSION" "$(date -R)"; cat debian/changelog; } > debian/changelog.new
			mv debian/changelog.new debian/changelog
			DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -b -uc -us
			# hyprbars against the hyprland-dev just built (Osprey's patches change class layouts), with the
			# libraries it was built with still installed; hyprland-plugins' Makefile finds it through hyprland.pc.
			cd "$hsrc"
			ma=$(dpkg-architecture -qDEB_HOST_MULTIARCH)
			dpkg-deb -x hyprland-dev_*.deb dev
			sed -i "s|^prefix=|prefix=$hsrc/dev|" "dev/usr/lib/$ma/pkgconfig/hyprland.pc"
			curl -fsSL -o plugins.tar.gz "https://codeload.github.com/hyprwm/hyprland-plugins/tar.gz/$HYPRBARS_COMMIT"
			echo "8c93cd4be1be9c13227c404c0e7da0c4b16f6e482e63d61f822c8f5e6da2cc9d  plugins.tar.gz" | sha256sum -c -
			mkdir plugins && tar -xzf plugins.tar.gz -C plugins --strip-components=1
			cd plugins
			for p in "$SRC"/patches/hyprbars/*.patch; do patch -p1 < "$p"; done
			PKG_CONFIG_PATH="$hsrc/dev/usr/lib/$ma/pkgconfig" make -C hyprbars
		)
		mkdir -p "$HYPR" && mv "$hsrc"/hyprland_*.deb "$HYPR"/
		# The plugin as a package of its own, tied to this exact Hyprland build: both go to Osprey's apt
		# repository (iso.yml), so an installed system updates them together and never loads a plugin built
		# for another Hyprland. osprey.lua loads it when it is there.
		hver=$(dpkg-deb -f "$HYPR"/hyprland_*.deb Version)
		pkg=$hsrc/osprey-hyprbars
		rm -rf "$pkg" && mkdir -p "$pkg/DEBIAN" "$pkg/usr/lib/osprey/hyprland"
		install -m 644 "$hsrc"/plugins/hyprbars/hyprbars.so "$pkg/usr/lib/osprey/hyprland/hyprbars.so"
		cat > "$pkg/DEBIAN/control" <<-EOF
			Package: osprey-hyprbars
			Version: $hver
			Architecture: $ARCH
			Maintainer: Osprey <osprey@localhost>
			Depends: hyprland (= $hver)
			Section: x11
			Priority: optional
			Homepage: https://github.com/vedantnimbarte/osprey-linux
			Description: Osprey: title bars for apps that leave them to the compositor
			 The hyprbars plugin from hyprland-plugins ($HYPRBARS_COMMIT), with Osprey's patches, built against
			 Osprey's Hyprland $hver.
		EOF
		dpkg-deb --root-owner-group -Zxz --build "$pkg" "$HYPR/osprey-hyprbars_${hver}_$ARCH.deb" >/dev/null
	fi
	mkdir -p config/packages.chroot
	cp "$HYPR"/hyprland_*.deb "$HYPR"/osprey-hyprbars_*.deb config/packages.chroot/
	echo osprey-hyprbars > config/package-lists/hyprbars.list.chroot
fi

# Osprey's own files as a package (package.sh), so installed systems update them through apt.
mkdir -p config/packages.chroot
bash "$SRC/package.sh" config/packages.chroot

# Bigger squashfs blocks and xz's x86 filter: about 18% smaller (2.0 GB to 1.64 GB measured), which keeps the
# ISO under GitHub's 2 GiB limit for a release file. live-build adds its own options to these.
MKSQUASHFS_OPTIONS="-b 1M"
[ "$ARCH" = amd64 ] && MKSQUASHFS_OPTIONS+=" -Xbcj x86"
export MKSQUASHFS_OPTIONS
lb config "${LB_ARGS[@]}"
lb build 2>&1 | tee build.log
iso=$(ls -t "$WORK"/*.iso | head -1)
echo
echo "ISO: $iso ($(du -h "$iso" | cut -f1))"
