# debian-photoframe-kiosk

Turn an old PC into a **Chrome kiosk + photo frame**. It's an unattended Debian 13 installer ISO that sets up:

- **Google Chrome**, maximized and restarted automatically if closed. No Google sign-in required.
- **English + Hebrew keyboard**, switched with **Alt+Shift** (left or right side), like on Windows.
- **Photo slideshow screensaver** after 10 minutes idle: shuffled, still photos (no zoom/pan), 10 seconds each.
- **Photos stored locally** on the PC's disk. They're automatically resized to screen size for a smooth slideshow, and the originals are kept.
- **Three ways to add photos:** put them on the install USB, plug in a USB stick later, or copy them over the network (Windows share).
- **Sound at 100%** by default, with **Alt+= / Alt+-** volume shortcuts.
- **Automatic security updates**, including Chrome, plus a nightly reboot at 04:00.

Built and tested for a Lenovo ThinkCentre (Intel i5, wired Ethernet). It should work on any x86-64 PC that can boot from USB, in BIOS or UEFI mode.

## Build the ISO

Requirements: macOS or Linux with `curl` and `xorriso` (`brew install xorriso` / `apt install xorriso`).

```bash
PASSWORD='choose-a-password' ./build.sh
```

This downloads the current official Debian netinst ISO into `build/`, verifies its SHA-512 checksum and produces `photoframe.iso` (~800 MB).

The password is used for the `kiosk` user (console, SSH, `sudo`) and for the network share. It is baked into the ISO, so don't share the ISO.

## Write the USB stick (Windows, Rufus)

1. Download [Rufus](https://rufus.ie).
2. Select the USB stick and `photoframe.iso`. Set **Partition scheme: MBR** and **File system: FAT32**, then press **START**.
3. When asked, choose **ISO Image mode** (not DD). This keeps the stick writable from Windows.
4. *(Optional)* Create a folder named `photos` in the root of the stick and copy your photos into it. Subfolders are fine. They'll be copied to the PC's disk during installation.
   - The stick must hold the ISO (~800 MB) plus your photos. FAT32 limits single files to 4 GB, which doesn't matter for photos.

## Install

> **Warning:** this erases the PC's internal disk.

1. Connect the Ethernet cable. The installer downloads packages and Chrome.
2. Boot from the USB stick (F12 on Lenovo).
3. At the menu, press **Enter** on **Install photo frame (ERASES THE DISK)**. The menu waits for Enter, so a stick left in the PC never reinstalls by itself.
4. Everything else is automatic: about 15–40 minutes, plus time to copy the photos.
   - Near the end, "Running preseed..." can look stuck while photos are copied. Don't turn the PC off.
5. When the PC reboots, remove the USB stick. It boots straight into Chrome.

If the network was down during installation, the PC shows *"Finishing setup... please wait"* and keeps retrying on every boot until it succeeds.

## Daily use

| | |
|---|---|
| Switch keyboard language | **Alt+Shift** (left or right) |
| Real full screen (hide tabs) | **F11** |
| Volume up / down | **Alt+=** (the =/+ key, no Shift) or **Alt+keypad +** / **Alt+-**, or the keyboard's media keys |
| Screensaver | Starts after 10 min idle; any key or mouse move returns to Chrome |
| Text console | **Ctrl+Alt+F2** (back to Chrome: **Ctrl+Alt+F1**) |

## Adding photos

New photos appear in the slideshow within 2–3 minutes, after they're resized in the background. After installing thousands of photos, resizing them all can take a while; the slideshow shows whatever is ready.

Supported formats: JPG, PNG, HEIC (iPhone), WEBP, TIFF, BMP.

**USB stick:** create a folder named `photos` on the stick and plug it in.
- *"Copying photos..."* appears, then *"Done: N new photos copied. You can remove the USB now."*
- Only new photos are copied, and nothing on the stick is changed.

**Network share:** in Windows Explorer, open `\\photoframe\photos`, or `\\<ip-address>\photos` if the name doesn't resolve.
- From a Mac, use Finder: Go → Connect to Server, then `smb://photoframe/photos`.
- Log in as user `kiosk` with your password.
- Drag photos or folders in. Deleting a photo there also removes it from the slideshow.

**SSH / rsync** (good for large amounts):

```bash
rsync -av --progress ~/Pictures/Family/ kiosk@photoframe:/srv/photos/originals/Family/
```

## How it works

| Path | What |
|---|---|
| `src/preseed.cfg` | Answers for the Debian installer: partitioning, user, and the late command |
| `src/photoframe/setup.sh` | Runs at the end of installation, or on boot until it succeeds: installs Xorg, Openbox, xscreensaver, mpv, Samba, libvips, Chrome |
| `src/photoframe/copy-photos.sh` | Copies `photos/` from the install USB to `/srv/photos/originals` if there's enough disk space |
| `src/photoframe/files/` | Files copied into the installed system, laid out like `/` |

At runtime:

- **Login and desktop:** `tty1` autologins as `kiosk`, then `startx` starts Openbox, which runs Chrome (`kiosk-chrome`) and xscreensaver.
- **Photo storage:** originals live in `/srv/photos/originals`, which is the network share. `photo-resize`, run every 2 minutes by a systemd timer, writes screen-sized JPEGs to `/srv/photos/display`.
- **Slideshow:** xscreensaver runs `photo-slideshow`, which plays a shuffled list from `display/` with `mpv`.
- **USB import:** a udev rule starts `photo-usb-import@<partition>.service`, which runs `rsync` from `<stick>/photos/` into the originals folder.

Logs:

- `/var/log/photoframe-setup.log`: the install-time setup.
- `/var/log/photoframe-photos.log`: copying photos from the install USB.
- `journalctl -u photo-resize -u 'photo-usb-import@*'`: resizing and USB imports.

## Customizing

- **Slideshow speed:** change `--image-display-duration` in `src/photoframe/files/usr/local/bin/photo-slideshow`.
- **Idle time:** change `timeout` in `src/photoframe/files/home/kiosk/.xscreensaver`.
- **Resize target:** change `SIZE` in `src/photoframe/files/usr/local/bin/photo-resize`. The default is 1920x1080.
- **Keyboard:** edit `src/photoframe/files/home/kiosk/.xinitrc`, and `/etc/default/keyboard` in `setup.sh`. For example, use `grp:ctrl_shift_toggle` to switch languages with Ctrl+Shift.
- **Default volume:** `src/photoframe/files/home/kiosk/.config/wireplumber/wireplumber.conf.d/50-photoframe-volume.conf`. It only applies to outputs that have no saved volume yet.
- **Volume shortcuts:** the `<keybind>` entries in `src/photoframe/files/home/kiosk/.config/openbox/rc.xml`.
- **Hostname, timezone, mirror:** edit `src/preseed.cfg`.

Then rebuild the ISO with `PASSWORD=... ./build.sh`.

## Troubleshooting

See [TROUBLESHOOTING.md](TROUBLESHOOTING.md). It covers:

- photos missing after a USB import
- bulk copying from Windows with `robocopy`
- copying photos from an Ubuntu live USB
- network problems
- an install that didn't finish

## Changing the password after install

```bash
passwd                  # login, SSH, sudo
sudo smbpasswd kiosk    # network share
```
