#!/bin/sh
# English + Hebrew, switch with Alt+Shift (left or right side, like Windows).
setxkbmap -layout us,il -option '' -option grp:alt_shift_toggle
# The Hebrew layout turns Right Alt into AltGr; make it a plain Alt so Right Alt+Right Shift
# also switches back to English (see ~/.xkb/symbols/photoframe).
setxkbmap -layout us,il -option '' -option grp:alt_shift_toggle -print \
  | sed 's/\(xkb_symbols *{ *include "[^"]*\)"/\1+photoframe(altshift)"/' \
  | xkbcomp -w 0 -I"$HOME/.xkb" - "$DISPLAY"
# Only xscreensaver controls idle; never blank/power off the screen.
xset s off s noblank -dpms
exec openbox-session
