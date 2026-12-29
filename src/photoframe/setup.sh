#!/bin/bash
# Finishes the photo frame setup. Runs at the end of the Debian installer (in chroot) and,
# if anything failed there (e.g. network), again on every boot until it succeeds.
set -euxo pipefail
exec >>/var/log/photoframe-setup.log 2>&1
echo "=== photoframe setup $(date) ==="
export DEBIAN_FRONTEND=noninteractive
HERE=/usr/local/share/photoframe
APT=(apt-get -o Acquire::Retries=10 -o Acquire::http::Timeout=60)

# 1. Install the retry service first, so a failure below heals itself on next boot.
cp "$HERE/files/etc/systemd/system/photoframe-setup.service" /etc/systemd/system/
systemctl enable photoframe-setup.service

# 2. Config files, scripts, kiosk home (plain -r: copied files become root-owned).
cp -r "$HERE/files/." /
chmod 755 /usr/local/bin/*
chown -R kiosk:kiosk /home/kiosk
mkdir -p /srv/photos/originals /srv/photos/display
chown -R kiosk:kiosk /srv/photos
# Default keyboard for X (also used if the keyboard is unplugged and plugged back in).
cat > /etc/default/keyboard <<'KB'
XKBMODEL="pc105"
XKBLAYOUT="us,il"
XKBVARIANT=""
XKBOPTIONS="grp:alt_shift_toggle"
BACKSPACE="guess"
KB
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=1/' /etc/default/grub
update-grub

# 3. Packages.
# The installer still lists the USB stick as a package source at this point; drop it.
sed -i "/^deb cdrom:/s/^/#/" /etc/apt/sources.list
"${APT[@]}" update
"${APT[@]}" install -y \
  xserver-xorg xinit x11-xserver-utils x11-utils x11-xkb-utils libgl1-mesa-dri \
  openbox xscreensaver xscreensaver-data xscreensaver-gl \
  samba rsync libvips-tools mpv \
  fonts-noto-core fonts-noto-color-emoji fonts-culmus \
  pipewire-audio
for p in wsdd2 libheif-plugin-libde265 ntfs-3g exfatprogs xscreensaver-gl-extra; do
  "${APT[@]}" install -y "$p" || echo "WARN: could not install $p"
done

# 4. Google Chrome (also adds Google's apt repo, so it keeps updating).
if ! command -v google-chrome >/dev/null; then
  wget -q --tries=5 -O /tmp/chrome.deb https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
  "${APT[@]}" install -y /tmp/chrome.deb
  rm -f /tmp/chrome.deb
fi

# 5. Network share password = login password.
PW=$(cat "$HERE/password")
printf '%s\n%s\n' "$PW" "$PW" | smbpasswd -s -a kiosk

systemctl enable photo-resize.timer nightly-reboot.timer smbd nmbd
systemctl enable wsdd2 2>/dev/null || true

# Done.
rm -f "$HERE/password"
mkdir -p /var/lib/photoframe && touch /var/lib/photoframe/done
systemctl disable photoframe-setup.service
echo "=== photoframe setup DONE ==="
# When run at boot (not in the installer chroot), start the services right away.
if ! systemd-detect-virt -q --chroot; then systemctl start smbd nmbd photo-resize.timer nightly-reboot.timer wsdd2 || true; fi
