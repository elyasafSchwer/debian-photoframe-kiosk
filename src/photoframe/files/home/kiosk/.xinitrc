#!/bin/sh
# English + Hebrew, switch with Ctrl+Shift (like Windows).
setxkbmap -layout us,il -option '' -option grp:ctrl_shift_toggle
# Only xscreensaver controls idle; never blank/power off the screen.
xset s off s noblank -dpms
exec openbox-session
