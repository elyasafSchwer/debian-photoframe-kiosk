[ -f ~/.bashrc ] && . ~/.bashrc
# Auto-start the graphical session on the first console.
if [ -z "${DISPLAY:-}" ] && [ "$(tty)" = /dev/tty1 ]; then
  if [ ! -e /var/lib/photoframe/done ]; then
    clear; echo; echo "  Finishing setup (downloading software)... please wait."
    echo "  Check the network cable. It will continue by itself when done."
    until [ -e /var/lib/photoframe/done ]; do sleep 10; done
  fi
  exec startx > ~/.xsession.log 2>&1
fi
