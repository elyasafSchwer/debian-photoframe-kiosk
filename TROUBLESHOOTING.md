# Troubleshooting

Commands below run **on the photo frame PC**, unless marked otherwise. You can reach a terminal on it in two ways:

- **On the PC itself:** press **Ctrl+Alt+F2** and log in as `kiosk`. Press **Ctrl+Alt+F1** to return to Chrome.
- **From another computer on the same network:** run `ssh kiosk@photoframe`, or `ssh kiosk@<ip-address>`. Windows 10/11 has `ssh` built in; use it from PowerShell.

To find the PC's IP address, run `hostname -I` on the PC, or look in your router's device list.

---

## Not all photos were copied

The USB import message says *"Done: N new photos copied"*, and N is lower than expected.

### 1. Compare what's on the disk with what's on the stick

On the PC:

```bash
find /srv/photos/originals -type f | wc -l          # photos on the PC's disk
cat /var/log/photoframe-photos.log                  # copy from the install USB
sudo journalctl -u 'photo-usb-import@*' --no-pager | grep -v pam_unix | tail -20
```

Plug in the USB stick, then mount it read-only:

```bash
lsblk -f                                    # find the stick by size, usually sdb1
sudo mount -o ro /dev/sdb1 /mnt
mount | grep /mnt                           # check that it's mounted
ls /mnt                                     # folders in the stick's root
find /mnt/photos -type f | wc -l            # files in photos/
find /mnt -type f | wc -l                   # files on the whole stick
du -sh /mnt/photos; df -h /mnt              # size of photos/ vs. used space on the stick
sudo dmesg | grep -iE 'fat|exfat|ntfs|sdb' | tail -10   # filesystem errors
```

If `ro` mounting fails with an encoding error, try `sudo mount -o ro,iocharset=utf8 /dev/sdb1 /mnt`.

**On Windows:** right-click the `photos` folder on the stick, then choose **Properties**. It shows how many files Windows sees there.

What the results mean:

- **The stick's `photos/` really has only N files.** The photos are in a different folder on the stick, or the copy to the stick never finished. For example, the stick may have been unplugged before Windows finished writing. Copy them again, or use the network share below.
- **The stick has more files than were copied.** Copy them manually, as in step 2. Any errors are printed on screen.
- **`dmesg` shows filesystem errors.** Run a check on the stick in Windows: right-click the drive → Properties → Tools → Check.

### 2. Copy from the stick manually

```bash
rsync -rt --ignore-existing --info=progress2 /mnt/photos/ /srv/photos/originals/
find /srv/photos/originals -type f | wc -l
sudo umount /mnt                         # now it's safe to unplug the stick
sudo systemctl start photo-resize        # start resizing now instead of waiting
```

- Already copied files are skipped.
- If `rsync` stops, run it again and it continues where it stopped.

---

## Copy photos from a Windows PC over the network (recommended for large amounts)

This needs no USB stick. The photos go straight to the frame's disk.

**Explorer:**

1. Open File Explorer and type `\\photoframe\photos` in the address bar. If the name doesn't work, use `\\<ip-address>\photos`.
2. Log in with user `kiosk` and your password.
3. Drag your photo folders in. If Windows asks about existing files, choose **Skip these files**.

**robocopy:** more robust for thousands of files. It can be resumed and writes a log. Run it in **Command Prompt** (cmd), not PowerShell:

```bat
net use \\photoframe\photos /user:kiosk *
robocopy "C:\path\to\Photos" \\photoframe\photos /E /XO /R:2 /W:5 /NP /LOG:%USERPROFILE%\Desktop\photoframe-copy.log
```

- `/E` copies subfolders and `/XO` skips files that already exist.
- The log on your Desktop lists every file that failed.
- To resume after a break, run the same command again.

**From a Mac or Linux PC:**

```bash
rsync -av --progress ~/Pictures/Photos/ kiosk@photoframe:/srv/photos/originals/
```

---

## Copy photos by booting another OS (Ubuntu live USB)

This is only needed if the frame can't be reached over the network.

- The frame's disk is **ext4**. Windows-based rescue disks (Hiren's, WinPE) can't write to it, so use a Linux live USB, such as Ubuntu → *Try Ubuntu*.
- The photos must be on some other drive. A separate USB disk works.

In a terminal on the live system:

```bash
lsblk -f
```

Find two partitions:

- **The frame's system partition:** the larger `ext4` partition on the internal disk, usually `sda2`, or `nvme0n1p2` on NVMe.
- **The photo source:** usually `sdb1` or `sdc1`. If Ubuntu already mounted it, it shows a path under `/media/ubuntu/...`. Use that path and skip its `mount` line below.

```bash
sudo mkdir -p /mnt/frame /mnt/src
sudo mount /dev/sda2 /mnt/frame                     # the frame's ext4 partition
ls /mnt/frame/srv/photos/originals                  # sanity check: you should see existing photos
sudo mount -o ro /dev/sdb1 /mnt/src                 # the drive with your photos

sudo rsync -rt --ignore-existing --info=progress2 /mnt/src/photos/ /mnt/frame/srv/photos/originals/
sudo chown -R 1000:1000 /mnt/frame/srv/photos/originals   # 1000 = the kiosk user

sync
sudo umount /mnt/src /mnt/frame
```

- Adjust `/mnt/src/photos/` to wherever the photos are on the source drive.
- The `chown` is required. Without it, the network share can't delete or rename these files.

Shut down, remove the live USB and boot the frame. Resizing starts within 2 minutes of booting.

---

## Check resizing progress

```bash
echo "$(find /srv/photos/display -name '*.jpg' | wc -l) ready of $(find /srv/photos/originals -type f | wc -l)"
journalctl -u photo-resize --no-pager | tail -20        # errors, e.g. unreadable files
```

The two numbers can differ a little for good reasons:

- Unsupported files (videos, `.txt`) are skipped.
- Files that can't be read are marked as `*.failed` in `display/`.

To show the slideshow now, without waiting 10 minutes:

```bash
DISPLAY=:0 xscreensaver-command -activate
```

---

## No network / internet

On the PC (Ctrl+Alt+F2):

```bash
hostname -I                       # IP address; empty means no network
ip -br link                       # is the Ethernet interface UP?
ping -c 3 8.8.8.8                 # internet by IP
ping -c 3 deb.debian.org          # DNS
df -h /                           # a full disk causes strange failures
sudo journalctl -b --no-pager | grep -iE 'dhcp|enp|eth|link' | tail -20
```

To restart networking, or the whole PC:

```bash
sudo systemctl restart networking
sudo reboot
```

To power off without a terminal, **short**-press the power button for a clean shutdown. Hold it for 4 seconds only if the PC is completely frozen.

---

## Install didn't finish / shows "Finishing setup..."

Setup retries on every boot until it succeeds. To see what it's doing:

```bash
sudo tail -30 /var/log/photoframe-setup.log
systemctl status photoframe-setup --no-pager
```

---

## Sound is too quiet / comes out of the wrong output

As `kiosk` (SSH or Ctrl+Alt+F2):

```bash
wpctl status                                   # Audio -> Sinks: outputs, * = current, with IDs
wpctl set-volume @DEFAULT_AUDIO_SINK@ 100%
wpctl set-mute @DEFAULT_AUDIO_SINK@ 0
wpctl set-default <ID>                         # e.g. switch from HDMI to the built-in speaker
```

The volume and the chosen output are remembered across reboots. Monitor or external speakers also have their own volume control.

---

## Change the password

```bash
passwd                  # login, SSH, sudo
sudo smbpasswd kiosk    # network share
```

If Windows keeps using the old share password, open Credential Manager → Windows Credentials and remove the `photoframe` entry.
