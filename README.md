dotfiles
===

This repository contains my personal configuration for my system. It is designed to work with a macOS system but it should be compatible with UNIX too (I used to have it on a Arch Linux machine before adapting it for my mac).

It contains configuration for:

- brew|cask and pacman|yay
- zsh
- tmux
- Neovim
- bookmarker
- git
- OSX (macOS)
- xorg (X11)
- cast (screen casting and recording)

Symlinks are managed by `stow`.

The Vim and i3 configurations and dmenu source live in `archive/`. To stow
the Vim or i3 config manually, run `stow -d archive -t "$HOME" vim` or
`stow -d archive -t "$HOME" i3` from the repo root.

## my prompt

I like a very simple and short prompt.

Here's the shortest prompt you can get (from the home dir):
```
~ $
```

Here's instead the full prompt:

```
(venv) ~/dev/dir-a 127 a-very-looooooo...oooooong-branch+5 4s $
```

1. virtual environment, if active between parenthesis, colored
2. directory, colored
3. return code, if != 0, colored
4. git branch, length adjustable, shortened in the middle, colored
5. dirty files counter, colored
6. time that the previous command took, if greater than a customizable threshold, colored
7. prompt char (I like the $ sign for it, you can change it to > if you want)

## the bookmarker

This is a special html page with a bit of javascript in it. It serves me to speed up the process of opening web pages I access frequently for which only one part of the URL is dynamic (think about JIRA issues for instance "https://jira.company.tld/browse/1002").

#### How does it work?

- Add a bookmark on your browser pointing to: `file:///Users/matt/bookmarker.html#https://jira.company.tld/browse/PROJECT-$`
  1. link to `bookmarker.html` via `file://` protocol
  2. add destination URL as an anchor
  3. in the destination URL, you can use `$` as a placeholder for the substitution
- Visit the page with the particular anchor
- `bookmarker.html` will prompt the variable part in a dialog
- the variable part will be subsituted in the destination URL and you'll be redirected to it

# Installation

Run `./manage.sh stow` to link the dotfiles and system configs, and
`./manage.sh unstow` to remove those links. The `install all` and `uninstall all`
commands also apply and remove the links as part of the full setup and teardown.

### Desktop programs on Linux

`manage.sh` uses the tagged GitHub installers for Launch, View, Clip, Undocked,
Desktop, Nod, mwm, lok, s2, and Pinpass. The installers verify the release checksums.
User-local commands are linked into `~/.local/bin`. Repo configs are stowed under
`${XDG_CONFIG_HOME:-~/.config}`. Graphical launchers and icons use
`${XDG_DATA_HOME:-~/.local/share}`.

The repo includes `lok/config.ini`, `nod/config.ini`, and `s2/config.ini` under
that config directory. These files are read starting with lok v0.2.0, nod v0.3.0,
and s2 v0.2.0. Pinpass uses `pinpass/config.ini` under the same directory.

```sh
./manage.sh install programs         # Install the desktop programs and their configs
./manage.sh install mwm view         # Install individual programs
./manage.sh status                   # Show managed releases and pins
./manage.sh pin mwm v0.5.0            # Install and pin this tag
./manage.sh upgrade                  # Upgrade managed programs, skipping pins
./manage.sh unpin mwm
./manage.sh upgrade mwm
./manage.sh uninstall view           # Remove managed files and config links
```

`pin mwm` pins the installed version. Pins survive uninstall and apply on
reinstall. `install` keeps the version already installed, and `upgrade`
selects the latest published release. Restart running programs from your normal
desktop session when you want them to pick up the installed release.

mwm uses Nod for its Notifications applet and Undocked for its Displays applet.
Installing or pinning mwm, or upgrading an unpinned mwm, reuses available
executables and installs either helper if missing. To upgrade all three managed
programs, run `./manage.sh upgrade nod undocked mwm`.
Uninstalling mwm leaves both helpers installed. Use
`./manage.sh uninstall mwm nod undocked` to remove all three.

NetworkManager and BlueZ are in the Arch package list. For requirements by
applet, see the [mwm runtime dependency table](https://github.com/mattmezza/mwm#runtime-dependencies).

For existing user-local installs, run `./manage.sh install --replace programs`
or name only the programs you want to migrate. Existing files at release
destinations are backed up under
`${XDG_STATE_HOME:-~/.local/state}/dotfiles/programs/<program>/backup.*`.
If Stow reports a config conflict, move your local config aside or merge it into
the repo before retrying. The mwm Stow package is `mwm`.

Lok uses its upstream installer with `sudo` to install the setuid locker and
PAM helper under `/usr/local`. Its installer preserves the PAM policy at
`/etc/pam.d/lok-fingerprint`, including on uninstall.

### Cast

Cast's configuration is managed in `cast/.config/cast/cast.conf` and linked to
`~/.config/cast/cast.conf`. To install or remove only this package, run `stow cast`
or `stow -D cast` from this directory.

`dmcast` (in the `bin` Stow package) opens cascading Cast controls in Launch.
Choose `blurred` or `solid pause` to enter a title and subtitle and activate that
live-screen style. Text suggestions are remembered per style: Enter accepts,
Tab edits, `Clear text` removes, and Escape cancels before applying changes.
`dmcast layout` opens the layout chooser directly.
The menu can start the daemon with recordings in `~/screenshots`; startup output
is logged to `${XDG_CACHE_HOME:-~/.cache}/dmcast/daemon.log`. It also covers split
geometry, camera placement/shape/aspect, zoom, recording effects, overlays, audio
gains/sources, capture, named presets, preview, status, config reload, and quitting.
