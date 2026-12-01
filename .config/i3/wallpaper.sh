#!/usr/bin/env bash
# Set the wallpaper across every connected output.
#
# feh paints the X root pixmap, which is sized to the whole screen as it was
# at the time. On a laptop that docks, the screen grows -- here from 1920x1080
# to 1920x2160, because the external monitor sits above the built-in panel --
# and the old pixmap still only covers the top strip. Everything below it, the
# workspaces pinned to eDP-1 included, is left black.
#
# So the wallpaper has to be set *after* the layout settles, and again every
# time it changes. This script is the one place that does it, called from:
#
#   ~/.config/i3/config                            on startup and reload
#   ~/.config/autorandr/postswitch.d/10-wallpaper  on dock, undock, hotplug
#
# With no argument it repaints the current wallpaper. With one, it switches:
#
#   wallpaper.sh                 repaint whatever is set
#   wallpaper.sh cutecat         ~/Documents/wallpapers/cutecat.jpg
#   wallpaper.sh ~/pics/foo.png  any path

set -euo pipefail

DIR="${WALLPAPER_DIR:-$HOME/Documents/wallpapers}"
DEFAULT="$DIR/greek.jpg"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/wallpaper"

resolve() {
	local want="$1"
	# An explicit path wins.
	if [ -f "$want" ]; then
		printf '%s' "$want"
		return 0
	fi
	# Otherwise a bare name, with or without an extension.
	if [ -f "$DIR/$want" ]; then
		printf '%s' "$DIR/$want"
		return 0
	fi
	local hit
	for ext in jpg jpeg png webp; do
		hit="$DIR/${want%.*}.$ext"
		[ -f "$hit" ] && {
			printf '%s' "$hit"
			return 0
		}
	done
	return 1
}

if [ $# -gt 0 ]; then
	if ! IMG="$(resolve "$1")"; then
		echo "wallpaper.sh: no such wallpaper: $1" >&2
		echo "available in $DIR:" >&2
		find "$DIR" -maxdepth 1 -type f \( -name '*.jpg' -o -name '*.jpeg' -o -name '*.png' -o -name '*.webp' \) \
			-printf '  %f\n' 2>/dev/null | sort >&2
		exit 1
	fi
	mkdir -p "$(dirname "$STATE")"
	printf '%s\n' "$IMG" >"$STATE"
else
	# Remembered choice, falling back to the default if it has gone missing.
	IMG="$DEFAULT"
	[ -r "$STATE" ] && IMG="$(head -n1 "$STATE")"
	[ -f "$IMG" ] || IMG="$DEFAULT"
fi

if [ ! -f "$IMG" ]; then
	echo "wallpaper.sh: $IMG does not exist" >&2
	exit 1
fi

# --no-fehbg: ~/.fehbg would only record the image, not the layout, and this
# script is the thing that knows how to repaint. feh is Xinerama-aware, so one
# --bg-fill covers every output once the screen is the right size.
exec feh --no-fehbg --bg-fill "$IMG"
