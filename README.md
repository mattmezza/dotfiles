# dotfiles

![A compact mechanical keyboard on a slate desk lit in blue](media/keyboard.webp)

My Arch Linux desktop configuration for X11, with [mwm](https://github.com/mattmezza/mwm) for window management, [Launch](https://github.com/mattmezza/launch) for workflows, and a patched [st](https://github.com/mattmezza/st) terminal. The same checkout holds my Zsh, tmux, Neovim, Git, and GnuPG configuration.

## Setup

Clone into `~/dotfiles` and run the commands from the checkout. The X11 startup file references the checkout at `/home/matteo/dotfiles`. Adjust that path for a different location.

```sh
git clone https://github.com/mattmezza/dotfiles.git ~/dotfiles
cd ~/dotfiles
./manage.sh stow
./manage.sh install programs
```

GNU Stow links packages into the home directory. The manager uses `sudo` for the links in `/usr/local/bin` and `/etc/keyd` and for the Lok locker and PAM helper. See `.arch-pacman` and `.arch-aur` for the system package inventories. Use `./manage.sh install pacco` to install the Zsh packages listed in `pacco.txt`.

Git LFS stores the wallpapers and README media. If the checkout contains pointer files for those assets, install Git LFS and run `git lfs pull`.

## Desktop

Start the session with `startx`. The X11 startup file loads mwm, sxhkd, Picom, and the desktop helpers. Desktop applies the wallpaper at login. Wallust generates the colors read through Xresources, including the colors for st.

| Shortcut | Action |
| --- | --- |
| Super+Space | Open Launch |
| Super+C | Open Launch’s calculator |
| Super+B | Choose a browser profile |
| Super+V | Browse clipboard history |
| Super+E | Open the emoji picker |
| Super+Enter | Open st |
| Super+1–9 or Super+0 | Focus an mwm tag |
| Print | Select a region to capture |
| Super+Alt+T | Open Cast controls |

Edit `sxhkd/.config/sxhkd/sxhkdrc` and run `pkill -USR1 -x sxhkd` to reload the hotkeys. Launch reads its custom workflows from `launch/.config/launch/config.ini`.

Launch’s Sound workflow opens the audio controls once Sound is installed. `./manage.sh stow` links its settings into `~/.config/sound` or `$XDG_CONFIG_HOME/sound`. [Sound installation](https://github.com/mattmezza/sound#install)

Undocked has presets for the laptop, the home monitor, and two office docks. Both office presets put two external monitors side by side above the primary laptop panel. Undocked matches each layout by its monitor fingerprints. Run `undocked presets` to see saved layouts and their match status.

## Managed apps

The manager installs tagged GitHub releases for Launch, View, Clip, Undocked, Desktop, Nod, mwm, Lok, s2, Pinpass, and st. Their installers verify SHA-256 checksums. Commands are linked into `~/.local/bin`, app settings go under `${XDG_CONFIG_HOME:-~/.config}`, and desktop entries and icons go under `${XDG_DATA_HOME:-~/.local/share}`. The st release is a statically linked Linux x86_64 binary with terminfo linked into `~/.terminfo`.

The X11 session puts `~/.local/bin` ahead of `/usr/local/bin`, so newly launched terminals use the managed binary even when an older source install is present.

```sh
./manage.sh install st              # Install the terminal
./manage.sh install mwm view        # Install selected apps
./manage.sh status                  # Show versions and pins
./manage.sh pin st v0.1.0            # Install and pin a release
./manage.sh unpin st
./manage.sh upgrade                 # Upgrade installed, unpinned apps
./manage.sh uninstall view
```

`install` keeps a managed app at its installed version. `upgrade` selects the latest published release and skips pins. Pins survive uninstall. Restart an app to use its newly installed version.

For existing user-local files at an install destination, use `./manage.sh install --replace st` or name the apps to migrate. The manager saves the displaced files in `${XDG_STATE_HOME:-~/.local/state}/dotfiles/programs/<app>/backup.*`. If Stow reports a conflict with an app’s config, merge the local config into the checkout or move it aside first.

mwm uses Nod for notifications and Undocked for displays. Installing mwm adds either helper if its executable is missing. Use `./manage.sh upgrade nod undocked mwm` to update all three. For applet dependencies, see the [mwm runtime requirements](https://github.com/mattmezza/mwm#runtime-dependencies).

Lok installs its system helper under `/usr/local` and preserves the PAM policy at `/etc/pam.d/lok-fingerprint` on uninstall. Run `./manage.sh unstow` to remove the dotfile links. Use `./manage.sh uninstall programs` to remove the managed app releases.

## Shell and tools

- **Zsh prompt** shows the current directory, plus the active virtual environment, a failed exit status, the Git branch and dirty-file count, and the duration of long commands. At home with a clean prompt it reads `~ $`.
- **Cast** reads `~/.config/cast/cast.conf`. Run `dmcast` for the Launch menus for layouts, privacy screens, camera and audio, overlays, and recording. `dmcast layout` opens the layout picker directly. When started from the menu, Cast writes recordings to `~/screenshots` and logs to `${XDG_CACHE_HOME:-~/.cache}/dmcast/daemon.log`.
- **Bookmarker** prompts for the variable part of a URL and redirects to it. For example, bookmark `file:///home/matteo/bookmarker.html#https://jira.example.com/browse/PROJECT-$` to open a Jira issue by number.
- **Archive** holds the old Vim, i3, and dmenu setups. To link an archived config, run `stow -d archive -t "$HOME" vim` or substitute `i3`.
