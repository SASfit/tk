#!/bin/sh
# Starts Xvfb (display :99) and the window manager twm for the tests, and
# sets DISPLAY for the following CI steps (GITHUB_ENV).
#
# The tests need an X server and a window manager: about 20 tests iconify,
# withdraw or restack toplevels, which needs a window manager (without one,
# 'wm iconify' does nothing). twm is small and follows the ICCCM; macOS: twm
# of XQuartz. Its configuration .github/scripts/twmrc places new windows
# automatically (by default twm waits for a mouse click to place each
# window).
# On macOS, XQuartz's Xvfb gets only XQuartz's own X11 fonts (as installed
# on Linux): some font tests depend on the fonts available (e.g.
# unixfont-2.3 fails with the macOS system fonts). The system fonts are
# covered by a separate step in main.yml.

scriptdir="$(cd "$(dirname "$0")" && pwd -P)"

if [ -x /opt/X11/bin/Xvfb ]; then
  xvfb=/opt/X11/bin/Xvfb
  twm=/opt/X11/bin/twm
  f=/opt/X11/share/fonts
  set -- -fp "$f/misc/,$f/Type1/,$f/75dpi/:unscaled,$f/100dpi/:unscaled,$f/75dpi/,$f/100dpi/,built-ins"
else
  xvfb=Xvfb
  twm=twm
  set --
fi
"$xvfb" :99 -screen 0 1280x1024x24 -nolisten tcp "$@" > xvfb.log 2>&1 &
[ -z "$GITHUB_ENV" ] || echo "DISPLAY=:99" >> "$GITHUB_ENV"
sleep 3
cat xvfb.log
DISPLAY=:99 "$twm" -f "$scriptdir/twmrc" > twm.log 2>&1 &
sleep 2
if ! pgrep -x twm > /dev/null; then
  echo "ERROR: twm is not running"; cat twm.log; exit 1
fi
echo "twm running"
