#!/bin/sh
set -e

# If DISPLAY is not set, start Xvfb and use :99
if [ -z "$DISPLAY" ]; then
  echo "DISPLAY not set — starting Xvfb on :99"
  Xvfb :99 -screen 0 1024x768x24 &
  export DISPLAY=:99
fi

exec python3 /app/chess_gui.py
