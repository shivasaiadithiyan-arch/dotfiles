#!/usr/bin/env bash
# Toggle the sticky note.
#
# One note per day, so the window is a nvim session that asks which day you
# mean and then lives in i3's scratchpad: hidden from every workspace but
# still running, so it reappears instantly with its cursor position and undo
# history intact.
#
# nvim listens on a known socket, so toggling the window away saves first --
# $mod+n means "stash this, saved" as much as "show me today".

set -euo pipefail

CLASS="com.sticky.note"
SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/sticky.sock"
DIR="${STICKY_DIR:-$HOME/notes/sticky}"

if i3-msg -t get_tree | grep -q "\"class\":\"$CLASS\""; then
	if [ -S "$SOCK" ]; then
		# Call a function rather than sending keys: <C-\><C-n> would cancel an
		# open prompt instead of saving, and the timeout keeps a wedged nvim
		# from blocking the keybinding.
		timeout 2 nvim --server "$SOCK" \
			--remote-expr "luaeval(\"require('sticky').stash()\")" >/dev/null 2>&1 || true
	fi
	i3-msg "[class=\"$CLASS\"] scratchpad show" >/dev/null
else
	mkdir -p "$DIR"
	rm -f "$SOCK"
	# noswapfile: a stale swap from a crashed or orphaned instance would
	# otherwise greet you with a recovery prompt instead of the note.
	# The prompt has to wait for VimEnter: a -c command runs while the UI is
	# still coming up, and a question asked then is discarded before it draws.
	exec ghostty --class="$CLASS" -e \
		nvim --listen "$SOCK" --cmd 'set noswapfile' \
		-c "autocmd VimEnter * ++once lua vim.schedule(function() require('sticky').start() end)"
fi
