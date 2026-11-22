#!/usr/bin/env bash
# Toggle the reading-notes window.
#
# Same scratchpad pattern as sticky.sh and budget.sh, with one addition: nvim
# listens on a known socket, so toggling the window away can save first. That
# makes $mod+t mean "stash this, saved" as well as "show me my notes", which
# is the whole point of a quick-capture window -- you should never lose a
# thought because you forgot to :w.

set -euo pipefail

CLASS="com.book.notes"
SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/booknotes.sock"
DIR="${BOOK_NOTES_DIR:-$HOME/notes/books}"

if i3-msg -t get_tree | grep -q "\"class\":\"$CLASS\""; then
	if [ -S "$SOCK" ]; then
		# Call a function rather than sending keys. Sending <C-\><C-n> would
		# cancel an open prompt or picker instead of saving, and the timeout
		# keeps a wedged nvim from blocking the toggle.
		timeout 2 nvim --server "$SOCK" \
			--remote-expr "luaeval(\"require('booknotes').stash()\")" >/dev/null 2>&1 || true
	fi
	i3-msg "[class=\"$CLASS\"] scratchpad show" >/dev/null
else
	mkdir -p "$DIR"
	rm -f "$SOCK"
	# noswapfile: a stale swap from a crashed instance would otherwise open
	# with a recovery prompt instead of the picker.
	# The picker has to wait for VimEnter: a -c command runs while the UI is
	# still coming up, and a prompt issued then is discarded before you see it.
	exec ghostty --class="$CLASS" -e \
		nvim --listen "$SOCK" --cmd 'set noswapfile' \
		-c "autocmd VimEnter * ++once lua vim.schedule(function() require('booknotes').start() end)"
fi
