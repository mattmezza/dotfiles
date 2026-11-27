#!/bin/bash
#
# manage.sh — Unified dotfiles manager
#
# Usage:
#   ./manage.sh help                Show this help
#   ./manage.sh install [--replace] [what]  Install components (default: all)
#   ./manage.sh uninstall [what]    Uninstall components (default: all)
#   ./manage.sh stow                Link dotfiles and system configs
#   ./manage.sh unstow              Remove those links
#   ./manage.sh upgrade [programs]  Upgrade managed, unpinned programs
#   ./manage.sh status  [programs]  Show installed and pinned versions
#   ./manage.sh pin PROGRAM [tag]   Keep the installed version or install and pin a tag
#   ./manage.sh unpin PROGRAM       Allow future upgrades
#
# Components (what):
#   deps       System packages / brew dependencies
#   pacco      Package manager pacco (lazy-loaded shell pkg mgr)
#   suckless   Build & install st
#   programs   GitHub releases of launch, view, clip, undocked, desktop, nod, mwm, lok, s2, and pinpass (Linux)
#   all        Every component available on this platform, including dotfile links
#
# Examples:
#   ./manage.sh install              # everything
#   ./manage.sh stow                 # link dotfiles
#   ./manage.sh install suckless     # rebuild suckless tools
#   ./manage.sh install mwm view     # install selected programs with configs (mwm uses nod and undocked)
#   ./manage.sh install --replace programs  # back up and replace standalone installs
#   ./manage.sh pin mwm v0.5.0       # install and pin this release
#   ./manage.sh upgrade              # upgrade all managed, unpinned programs
#   ./manage.sh uninstall deps       # remove system packages
#   ./manage.sh unstow               # remove dotfile links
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
    local flag=$1 app config_home
    stow "$flag" --target="$HOME" "${ALL_PACKAGES[@]}"
    config_home=$(xdg_path "${XDG_CONFIG_HOME:-}" "$HOME/.config")
    for app in "${PROGRAMS[@]}"; do
        stow_program_config "$config_home" "$app" "$flag"
    done
    sudo stow "$flag" --target=/usr/local/bin bin
    sudo stow "$flag" --target=/etc/keyd keyd
    if [[ $OSTYPE == darwin* ]]; then
        stow "$flag" --target="$HOME" hammerspoon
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
run_components() {
    local action=$1 replace_programs=${replace_programs:-false}
    shift
    if [[ $action == install && ${1:-} == --replace ]]; then
        replace_programs=true
        shift
    fi
    local what stow_command=stow
    local -a components=("$@") apps=()
    (( ${#components[@]} == 0 )) && components=(all)
    [[ $action != uninstall ]] || stow_command=unstow

    for what in "${components[@]}"; do
        case "$what" in
            all|deps|pacco|suckless) ;;
            stow) program_error "Use ./manage.sh $stow_command." ;;
            programs) apps+=("$what") ;;
            *)
                if is_program "$what"; then
                    apps+=("$what")
                else
                    program_error "Unknown component: $what"
                fi
                ;;
        esac
    done

    for what in "${components[@]}"; do
        case "$what" in
            all)
                if [[ $action == install ]]; then
                    run_components install deps pacco
                    run_stow -S
                    run_suckless install
                    if [[ $OSTYPE == linux* ]]; then run_programs install programs; fi
                else
                    if [[ $OSTYPE == linux* ]]; then run_programs uninstall programs; fi
                    run_suckless uninstall
                    run_stow -D
                    run_components uninstall pacco deps
                fi
                ;;
            deps)      run_deps "$action" ;;
            pacco)     run_pacco "$action" ;;
            suckless)  run_suckless "$action" ;;
            *)
                if (( ${#apps[@]} > 0 )); then
                    run_programs "$action" "${apps[@]}"
                    apps=()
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
            run_components install "$@"
            ;;
        uninstall|remove|rm|u)
            run_components uninstall "$@"
            ;;
        stow|unstow)
            [[ $# == 0 ]] || program_error "Usage: ./manage.sh $cmd"
            if [[ $cmd == stow ]]; then
                run_stow -S
            else
                run_stow -D
            fi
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
