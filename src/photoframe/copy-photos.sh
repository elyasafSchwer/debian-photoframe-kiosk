#!/bin/sh
# Runs in the Debian installer (busybox sh), before setup.sh.
# Copies a "photos" folder from the install USB into the new system, if there's room.
LOG=/target/var/log/photoframe-photos.log
mkdir -p /target/srv/photos/originals
[ -d /cdrom/photos ] || { echo "no photos folder on the USB" > "$LOG"; exit 0; }
need=$(du -sk /cdrom/photos | cut -f1)
free=$(df -P -k /target | awk 'NR==2 {print $4}')
echo "photos on USB: ${need} KB, free on disk: ${free} KB" > "$LOG"
if [ $((free - need)) -gt 4000000 ]; then
  cp -r /cdrom/photos/. /target/srv/photos/originals/ && echo "copied OK" >> "$LOG"
else
  echo "NOT copied - not enough disk space (keeping 4GB free for the system)" >> "$LOG"
fi
