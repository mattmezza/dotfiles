#!/bin/bash
#
# manage.sh — Unified dotfiles manager
#
# Usage:
#   ./manage.sh help                Show this help
#   ./manage.sh install [--replace] [what]  Install components (default: all)
#   ./manage.sh uninstall [what]    Uninstall components (default: all)
#   ./manage.sh upgrade [programs]  Upgrade managed, unpinned programs
#   ./manage.sh status  [programs]  Show installed and pinned versions
#   ./manage.sh pin PROGRAM [tag]   Keep the installed version or install and pin a tag
#   ./manage.sh unpin PROGRAM       Allow future upgrades
#
# Components (what):
#   deps       System packages / brew dependencies
#   pacco      Package manager pacco (lazy-loaded shell pkg mgr)
#   stow       GNU stow symlinks (dotfiles + system bins/config)
#   suckless   Build & install st
#   programs   GitHub releases of launch, view, clip, undocked, desktop, mwm, lok, s2, and nod (Linux)
#   all        Every component available on this platform
#
# Examples:
#   ./manage.sh install              # everything
#   ./manage.sh install stow deps    # only stow + dependencies
#   ./manage.sh install suckless     # rebuild suckless tools
#   ./manage.sh install mwm view     # install selected programs with configs
#   ./manage.sh install --replace programs  # back up and replace standalone installs
#   ./manage.sh pin mwm v0.5.0       # install and pin this release
#   ./manage.sh upgrade              # upgrade all managed, unpinned programs
#   ./manage.sh uninstall deps       # remove system packages
#   ./manage.sh uninstall stow       # tear down symlinks
#
# ────────────────────────────────────────────────────────────

set -euo pipefail
DOTFILES_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
cd -- "$DOTFILES_DIR"
source "$DOTFILES_DIR/manage-programs.sh"

# ── Help ──────────────────────────────────────────────────────
show_help() {
    sed -n '/^# Usage:/,/^set -/{ /^set -/d; s/^# \{0,1\}//; p; }' "$DOTFILES_DIR/manage.sh"
}

# ── Dependencies ──────────────────────────────────────────────
deps_linux_install() {
    sudo pacman -Sy "$(cat .arch-pacman)"
    yay -Sy "$(cat .arch-aur)"
}

deps_macos_install() {
    echo "Installing brew packages..."
    xargs brew install < brew.txt
}

deps_linux_uninstall() {
    sudo pacman --noconfirm -Rns "$(cat .arch-pacman)"
    yay --noconfirm -Rns "$(cat .arch-aur)"
}

deps_macos_uninstall() {
    echo "Uninstalling brew packages..."
    xargs brew uninstall < brew.txt
}

run_deps() {
    local action=$1
    if [[ $OSTYPE == darwin* ]]; then
        "deps_macos_${action}"
    else
        "deps_linux_${action}"
    fi
}

# ── pacco ─────────────────────────────────────────────────────
run_pacco() {
    local action=$1   # install | uninstall
    if [[ $action == install ]]; then
        echo "Installing pacco..."
        curl -s https://raw.githubusercontent.com/mattmezza/pacco/master/pacco.sh > /tmp/pacco \
            && source /tmp/pacco \
            && pacco i pacco https://github.com/mattmezza/pacco.git 1.0.0 \
            && echo "Installed pacco v$(pacco -v) in $(pacco -d)."
        pacco I
    else
        echo "Uninstalling pacco..."
        pacco U
    fi
}

# ── Stow ──────────────────────────────────────────────────────
declare -a ALL_PACKAGES=(
    bookmarker cast fonts git gnupg hop
    nvim picom pipewire portals screenkey screenlayout spl sxhkd tmux
    wallpapers wallust wireplumber xorg zsh
)

run_stow() {
    local action=$1 app config_home
    local -a flags=(-D)
    if [[ $action == install ]]; then
        flags=(-S)
    fi
    stow "${flags[@]}" --target="$HOME" "${ALL_PACKAGES[@]}"
    config_home=$(xdg_path "${XDG_CONFIG_HOME:-}" "$HOME/.config")
    for app in "${PROGRAMS[@]}"; do
        stow_program_config "$config_home" "$app" "${flags[@]}"
    done
    sudo stow "${flags[@]}" --target=/usr/local/bin bin
    sudo stow "${flags[@]}" --target=/etc/keyd keyd
    if [[ $OSTYPE == darwin* ]]; then
        stow "${flags[@]}" --target="$HOME" hammerspoon
    fi
}

# ── Suckless ──────────────────────────────────────────────────
run_suckless() (
    local action=$1   # install | uninstall
    cd st
    if [[ $action == install ]]; then
        rm -f config.h
        sudo make clean
    fi
    sudo make "$action"
)

# ── Dispatch ──────────────────────────────────────────────────
do_install() {
    local replace_programs=${replace_programs:-false}
    if [[ ${1:-} == --replace ]]; then
        replace_programs=true
        shift
    fi
    local what
    local components=("$@")
    (( ${#components[@]} == 0 )) && components=(all)

    for what in "${components[@]}"; do
        case "$what" in
            all)
                do_install deps pacco stow suckless
                if [[ $OSTYPE == linux* ]]; then run_programs install programs; fi
                ;;
            deps)      run_deps install ;;
            pacco)     run_pacco install ;;
            stow|stowed|stow*) run_stow install ;;
            suckless)  run_suckless install ;;
            programs)  run_programs install "$what" ;;
            *)
                if is_program "$what"; then
                    run_programs install "$what"
                else
                    program_error "Unknown component: $what"
                fi
                ;;
        esac
    done
}

do_uninstall() {
    local what
    local components=("$@")
    (( ${#components[@]} == 0 )) && components=(all)

    for what in "${components[@]}"; do
        case "$what" in
            all)
                if [[ $OSTYPE == linux* ]]; then run_programs uninstall programs; fi
                do_uninstall suckless stow pacco deps
                ;;
            deps)      run_deps uninstall ;;
            pacco)     run_pacco uninstall ;;
            stow|stowed|stow*) run_stow uninstall ;;
            suckless)  run_suckless uninstall ;;
            programs)  run_programs uninstall "$what" ;;
            *)
                if is_program "$what"; then
                    run_programs uninstall "$what"
                else
                    program_error "Unknown component: $what"
                fi
                ;;
        esac
    done
}

# ── Main ──────────────────────────────────────────────────────
main() {
    local cmd=${1:-}
    if [[ -z $cmd ]]; then
        echo "Error: missing command. Use 'help' for available commands." >&2
        show_help
        exit 1
    fi
    shift

    case "$cmd" in
        help|--help|-h)
            show_help
            ;;
        install|i)
            do_install "$@"
            ;;
        uninstall|remove|rm|u)
            do_uninstall "$@"
            ;;
        upgrade|status|pin|unpin)
            run_programs "$cmd" "$@"
            ;;
        *)
            echo "Unknown command: $cmd" >&2
            show_help
            exit 1
            ;;
    esac
}

main "$@"
