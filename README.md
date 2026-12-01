# dotfiles

Arch Linux + i3 setup: neovim, i3wm, i3status, ghostty.

Clone it on a new machine, install the packages, run `install.sh`, and the
configs are linked into place.

## What's here

```
.config/nvim/        neovim (kickstart.nvim fork, single init.lua)
.config/i3/          i3wm config + lock.sh + sticky.sh + budget.sh + booknote.sh
                     + wallpaper.sh (also autorandr's postswitch hook)
.config/i3status/    status bar
.config/ghostty/     terminal
.xinitrc             starts i3 on the systemd user bus (no dbus-launch)
packages/            package lists captured from a working machine
system/              root-owned files to apply by hand (keyring PAM lines)
install.sh           symlinks the configs and .xinitrc into place
```

## Fresh machine

```sh
# 1. packages
sudo pacman -S --needed - < packages/pacman-explicit.txt
sudo pacman -S --needed - < packages/extra-required.txt

# 2. an AUR helper, then the AUR packages
#    (yay is itself in the AUR list, so bootstrap it first)
git clone https://aur.archlinux.org/yay.git /tmp/yay && (cd /tmp/yay && makepkg -si)
yay -S --needed - < packages/aur-explicit.txt

# 3. link the configs
git clone https://github.com/shivasaiadithiyan-arch/dotfiles.git ~/dotfiles
~/dotfiles/install.sh

# 4. enable display hotplug switching
sudo systemctl enable --now autorandr.service

# 5. keyring unlock at login -- see system/keyring-pam.md, applied by hand
#    (not symlinked: PAM must not read config from a user-writable repo)
```

Then start i3 and launch `nvim` once: lazy.nvim bootstraps itself and installs
every plugin, and mason pulls the language servers, formatters, linters and
debug adapters listed in `init.lua`. Give it a minute and check `:Lazy` and
`:Mason` are clean.

## Not portable — redo these per machine

- **autorandr profiles** are matched by monitor EDID, so they are deliberately
  not committed. Recreate them: arrange your screens, then
  `autorandr --save docked`, and `autorandr --save undocked` with nothing
  plugged in.
- **Output names** in `.config/i3/config` (`HDMI-1`, `eDP-1`) are specific to
  this laptop. Run `xrandr --query` on the new machine and fix the
  `workspace N output ...` lines to match.
- **Wallpaper**: `.config/i3/wallpaper.sh` defaults to
  `~/Documents/wallpapers/greek.jpg`, which is not in this repo. Drop any
  image there and run `wallpaper.sh <name>`; see Wallpaper below.
- **GPU**: this machine is an ASUS laptop with Intel + NVIDIA hybrid graphics
  (`supergfxctl`, `nvidia-open-dkms`). On different hardware, drop
  `supergfxctl` and `rog-control-center-x11` from the AUR list.
- **Video decode**: `intel-media-driver` is for Intel iGPUs. On AMD use
  `libva-mesa-driver`; on pure NVIDIA use `libva-nvidia-driver`.

## Keys worth knowing

`$mod` is Super.

| Key | Does |
| --- | --- |
| `$mod+n` | sticky note -- asks today or browse-by-date; press again to save and hide |
| `$mod+minus` | cycle windows parked in the i3 scratchpad |
| `$mod+Shift+minus` | park the focused window in the scratchpad |
| `$mod+e` | budget sheet (nvim scratchpad, same toggle as the note) |
| `$mod+t` | reading notes -- asks new or existing, then drops you at the end; press again to save and hide |
| `<space>e` / `\` (nvim) | file explorer / reveal current file |
| `<space>g...` (nvim) | git hunks: `gd` diff, `gp` preview, `gs` stage, `gr` reset |
| `<space>d...` (nvim) | debugger: `db` breakpoint, `dc` start/continue, `du` UI |
| `<space>b...` (budget) | `ba` add one, `bi` add many, `bs` month summary, `by` year, `br` repeat today |
| `<space>n...` (notes) | `nn` new, `no` open, `nf` search all notes, `nt` dated heading, `nr` rename, `nd` delete |
| `<space>j...` (sticky) | `jj` today, `jb` browse by date, `jl` list days, `jf` search, `jx` toggle checkbox, `jc` carry over unfinished |
| `[d` / `]d` (sticky) | jump to the previous / next day that has a note |
| `<space>u` (nvim) | undo tree |
| `<space>rn` (nvim) | LSP rename across the project |

## Wallpaper

`feh` paints the X root pixmap, and that pixmap is sized to the screen as it
was when feh ran. This machine docks to a monitor stacked *above* the built-in
panel, so the screen grows from 1920x1080 to 1920x2160 -- and a pixmap painted
before that only covers the top strip, leaving every workspace pinned to
`eDP-1` black.

So the wallpaper is set by `.config/i3/wallpaper.sh`, after the layout settles,
from both places that can change it: i3's autostart (startup and reload, where
it is sequenced after `autorandr` with `&&` rather than racing it) and
`~/.config/autorandr/postswitch.d/10-wallpaper`, which is a symlink to the same
script and fires on every dock, undock and hotplug.

```
wallpaper.sh                 repaint the current one
wallpaper.sh cutecat         switch, by bare name
wallpaper.sh ~/pics/foo.png  switch, by path
```

The choice is remembered in `~/.local/state/wallpaper`, so a bare call after
docking keeps what you picked. Images live in `~/Documents/wallpapers`
(override with `$WALLPAPER_DIR`).

## Where the notes live

The scratchpad windows above are only editors. What you write with them stays
in `~/notes`, which is **not** part of this repo and is never pushed anywhere:

```
~/notes/
  sticky/          one markdown file per day, named dd-mm-yy
    23-11-26.md
    archive/       whole past months, one .tar.gz each
  books/           one file per book
  budget/ledger.md the expense ledger
```

A day's sticky is a few hundred bytes of text, but a filesystem hands out
space in 4 KiB blocks, so each one costs a block no matter how short it is --
compressing a single note would save nothing. `:StickyArchive` rolls whole
months older than two into one `.tar.gz` apiece, which turns a year from about
1.4 MB into tens of kilobytes. Browsing to an archived date pulls that single
day back out on demand, so nothing becomes unreachable. `:StickyStats` prints
what the notes actually cost.

Set `$STICKY_DIR`, `$BOOK_NOTES_DIR` or `$BUDGET_FILE` to keep them elsewhere.
