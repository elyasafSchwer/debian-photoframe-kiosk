#!/bin/bash
# Builds photoframe.iso: the official Debian netinst ISO + the files in src/.
#
#   PASSWORD='your-password' ./build.sh
#
# Needs: curl, xorriso, shasum (or sha512sum).
set -euo pipefail
cd "$(dirname "$0")"

if [ -z "${PASSWORD:-}" ]; then
  echo "Set a password for the kiosk user, SSH and the network share:" >&2
  echo "  PASSWORD='your-password' ./build.sh" >&2
  exit 1
fi
case "$PASSWORD" in *[[:space:]\\/\&]*) echo "PASSWORD must not contain spaces, \\, / or &" >&2; exit 1 ;; esac

MIRROR="${DEBIAN_MIRROR:-https://cdimage.debian.org/debian-cd/current/amd64/iso-cd}"
OUT=photoframe.iso
mkdir -p build

# 1. Download the current Debian netinst ISO (cached in build/) and verify its checksum.
curl -fsSL "$MIRROR/SHA512SUMS" -o build/SHA512SUMS
LINE=$(grep -E ' debian-[0-9.]+-amd64-netinst\.iso$' build/SHA512SUMS)
NAME=${LINE##* }
IN="build/$NAME"
if [ ! -f "$IN" ]; then
  echo "Downloading $NAME ..."
  curl -fL --progress-bar "$MIRROR/$NAME" -o "$IN.part" && mv "$IN.part" "$IN"
fi
WANT=${LINE%% *}
GOT=$(shasum -a 512 "$IN" 2>/dev/null || sha512sum "$IN"); GOT=${GOT%% *}
if [ "$GOT" != "$WANT" ]; then
  echo "Checksum mismatch for $IN - deleting it, run again to re-download" >&2; rm -f "$IN"; exit 1
fi
echo "Using $NAME (checksum OK)"

# 2. Stage our files.
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cp -r src/photoframe "$T/photoframe"
printf '%s' "$PASSWORD" > "$T/photoframe/password"
sed "s/@PASSWORD@/$PASSWORD/g" src/preseed.cfg > "$T/preseed.cfg"
ARGS="auto=true priority=critical preseed/file=/cdrom/preseed.cfg locale=en_US.UTF-8 keymap=us netcfg/hostname=photoframe"

# BIOS boot menu: waits for Enter (no timeout) so a forgotten USB never reinstalls by itself.
cat > "$T/isolinux.cfg" <<CFG
path
prompt 0
timeout 0
include photoframe-menu.cfg
default vesamenu.c32
CFG
cat > "$T/photoframe-menu.cfg" <<CFG
menu title Photo frame installer
label photoframe
	menu label ^Install photo frame (ERASES THE DISK)
	menu default
	kernel /install.amd/vmlinuz
	append vga=788 initrd=/install.amd/initrd.gz $ARGS --- quiet
label normal
	menu label Normal Debian installer
	kernel /install.amd/vmlinuz
	append vga=788 initrd=/install.amd/initrd.gz --- quiet
CFG

# UEFI boot menu (same rule: wait for Enter).
cat > "$T/grub.cfg" <<CFG
set timeout=-1
set default=0
insmod all_video
menuentry 'Install photo frame (ERASES THE DISK)' {
    linux  /install.amd/vmlinuz $ARGS --- quiet
    initrd /install.amd/initrd.gz
}
menuentry 'Normal Debian installer' {
    linux  /install.amd/vmlinuz --- quiet
    initrd /install.amd/initrd.gz
}
CFG

# 3. Repack, keeping Debian's BIOS + UEFI boot records.
rm -f "$OUT"
xorriso -indev "$IN" -outdev "$OUT" \
  -map "$T/preseed.cfg" /preseed.cfg \
  -map "$T/photoframe" /photoframe \
  -map "$T/isolinux.cfg" /isolinux/isolinux.cfg \
  -map "$T/photoframe-menu.cfg" /isolinux/photoframe-menu.cfg \
  -map "$T/grub.cfg" /boot/grub/grub.cfg \
  -boot_image any replay 2>&1 | grep -E 'completed successfully|FAILURE|SORRY' || true
ls -lh "$OUT"
