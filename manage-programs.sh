# Sourced by manage.sh. Each release is installed into a private directory.
PROGRAMS=(launch view clip undocked desktop nod mwm lok s2 pinpass st)
MWM_DEPENDENCIES=(undocked nod)

is_program() {
    local app
    for app in "${PROGRAMS[@]}"; do
        [[ $app != "$1" ]] || return 0
    done
    return 1
}

program_error() {
    printf '%s\n' "$*" >&2
    return 1
}

xdg_path() {
    local path=$1
    [[ $path == /* ]] || path=$2
    while [[ $path != / && $path == */ ]]; do
        path=${path%/}
    done
    printf '%s\n' "$path"
}

stow_program_config() {
    local config_home=$1 app=$2
    shift 2
    local package_config=$DOTFILES_DIR/$app/.config
    [[ -d $package_config/$app ]] || return 0

    # Use the original Stow package for ~/.config, including any folded links.
    if [[ $config_home == "$HOME/.config" ]]; then
        stow --no-folding --dir="$DOTFILES_DIR" --target="$HOME" "$@" "$app"
    else
        local target=$config_home/$app
        if [[ ! -d $target ]]; then
            [[ ${1:-} != -D ]] || return 0
            mkdir -p -- "$target"
        fi
        # Older installs with a custom XDG path used a different Stow root.
        local config=$target/config.ini
        if [[ $app == mwm && -L $config &&
              $(realpath -m -- "$config") == "$DOTFILES_DIR/mwm-config/.config/mwm/config.ini" ]]; then
            case ${1:-} in
                --simulate) return 0 ;;
                -D) rm -- "$config" ;;
                *) ln -srfT -- "$package_config/$app/config.ini" "$config" ;;
            esac
        fi
        stow --no-folding --dir="$package_config" --target="$target" "$@" "$app"
    fi
}

is_release_tag() {
    [[ $1 =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
}

program_download() {
    curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' "$@"
}

latest_program_tag() {
    local url latest tag
    url="https://github.com/mattmezza/$1/releases"
    latest=$(program_download -o /dev/null -w '%{url_effective}' "$url/latest")
    tag=${latest#"$url/tag/"}
    if ! is_release_tag "$tag"; then
        program_error "$1: could not resolve the latest GitHub release"
        return 1
    fi
    printf '%s\n' "$tag"
}

download_program_installer() {
    local app=$1 tag=$2 destination=$3
    program_download -o "$destination" "https://raw.githubusercontent.com/mattmezza/$app/$tag/install.sh" ||
        program_error "$app: could not download the installer for $tag"
}

installed_lok_tag() {
    local binary=/usr/local/bin/lok version tag
    [[ -x $binary && -u $binary && ! -L $binary && $(stat -c %u -- "$binary") == 0 ]] || return 0
    version=$("$binary" -v) || return 0
    [[ $version == lok-* ]] || return 0
    tag=v${version#lok-}
    if is_release_tag "$tag"; then
        printf '%s\n' "$tag"
    fi
}

run_lok_installer() (
    local action=$1 tag=$2 stage
    stage=$(mktemp -d)
    trap 'rm -r -- "$stage"' EXIT
    trap 'exit 1' HUP INT TERM
    download_program_installer lok "$tag" "$stage/install.sh"
    case $action in
        uninstall) sudo sh -s -- uninstall < "$stage/install.sh" ;;
        upgrade)   sudo sh -s -- upgrade "$tag" < "$stage/install.sh" ;;
        *)         sudo sh -s -- install "$tag" < "$stage/install.sh" ;;
    esac
)

stage_program() {
    local app=$1 tag=$2 stage=$3
    mkdir -p -- "$stage/prefix" "$stage/data" "$stage/config"
    download_program_installer "$app" "$tag" "$stage/install.sh"

    # Keep sample configs, desktop files and any installer-triggered restarts
    # away from the live session. Upstream installers verify release checksums.
    if ! (
        export PREFIX="$stage/prefix" XDG_CONFIG_HOME="$stage/config" XDG_DATA_HOME="$stage/data"
        unset DISPLAY WAYLAND_DISPLAY
        case $app in
            launch)   LAUNCH_INSTALL_DIR="$PREFIX/bin" sh "$stage/install.sh" "$tag" ;;
            view)     VIEW_BIN_DIR="$PREFIX/bin" VIEW_VERSION=$tag sh "$stage/install.sh" ;;
            clip)     sh "$stage/install.sh" "$tag" ;;
            undocked) sh "$stage/install.sh" "$tag" ;;
            desktop)  DESKTOP_VERSION=$tag sh "$stage/install.sh" ;;
            mwm)      MWM_BIN_DIR="$PREFIX/bin" sh "$stage/install.sh" "$tag" ;;
            s2)       S2_INSTALL_DIR="$PREFIX/bin" sh "$stage/install.sh" install "$tag" ;;
            nod)      NOD_PREFIX="$stage/nod" sh "$stage/install.sh" install "$tag" ;;
            pinpass)  sh "$stage/install.sh" --version "$tag" --prefix "$PREFIX" ;;
            st)       TERMINFO="$stage/terminfo" sh "$stage/install.sh" "$tag" ;;
        esac
    ) > "$stage/installer.log" 2>&1; then
        cat "$stage/installer.log" >&2
        program_error "$app: installer failed for $tag"
    fi
    case $app in
        view)
            "$stage/prefix/bin/view" --desktop-entry "$program_prefix/bin/view" > "$stage/data/applications/view.desktop"
            # The installer may have built a desktop database in the staging dir.
            rm -f -- "$stage/data/applications/mimeinfo.cache"
            ;;
        desktop)
            mv -- "$stage/prefix/share/applications" "$stage/prefix/share/icons" "$stage/data/"
            ;;
        nod)
            # Import Nod's public files from the installer's private release tree.
            cp -RL -- "$stage/nod/bin" "$stage/nod/share" "$stage/prefix/"
            rm -r -- "$stage/nod"
            ;;
    esac
    [[ -x $stage/prefix/bin/$app ]] || program_error "$app: installer did not produce an executable"
    rm -r -- "$stage/config"
    rm -f -- "$stage/install.sh" "$stage/installer.log"
}

program_link_is() {
    [[ -L $1 && $(readlink -- "$1") == "$2" ]]
}

desktop_database_refresh() {
    if [[ -d $1 ]] && command -v update-desktop-database >/dev/null; then
        update-desktop-database "$1" || printf 'Could not refresh %s\n' "$1" >&2
    fi
}

program_install_cleanup() {
    local file dest
    if program_link_is "$state/current" "${stage##*/}"; then
        return
    fi
    for dest in "${created_links[@]}"; do
        if program_link_is "$dest" "$state/current/${new_links[$dest]}"; then
            rm -f -- "$dest"
        fi
    done
    for dest in "${replaced_files[@]}"; do
        file=$backup/${new_links[$dest]}
        if [[ ! -e $dest && ! -L $dest ]]; then
            mv -T -- "$file" "$dest"
        else
            printf 'Backup retained at %s\n' "$file" >&2
        fi
    done
    rm -r -- "$stage"
}

install_program_release() (
    local app=$1 tag=$2 old=$3 config_home=$4
    local stage file dest backup= old_data
    local -a created_links=() replaced_files=()
    local -A new_links=()

    mkdir -p -- "$state"
    stage=$(mktemp -d "$state/release.XXXXXXXX")
    trap 'program_install_cleanup' EXIT
    trap 'exit 1' HUP INT TERM

    if ! stow_program_config "$config_home" "$app" --simulate > "$stage/stow.log" 2>&1; then
        cat "$stage/stow.log" >&2
        exit 1
    fi
    rm -- "$stage/stow.log"
    printf '%s: installing %s\n' "$app" "$tag"
    stage_program "$app" "$tag" "$stage"
    # mktemp makes the release directory private. Its contents are for this user.
    printf '%s\n' "$tag" > "$stage/version"
    printf '%s\n' "$config_home" > "$stage/config-home"
    printf '%s\n' "$program_data" > "$stage/data-home"
    local -a release_paths=(prefix data)
    if [[ -d $stage/terminfo ]]; then
        release_paths+=(terminfo)
    fi
    (cd "$stage" && find "${release_paths[@]}" \( -type f -o -type l \) -print0) > "$stage/files"
    while IFS= read -r -d '' file; do
        case $file in
            prefix/*)   dest=$program_prefix/${file#prefix/} ;;
            data/*)     dest=$program_data/${file#data/} ;;
            terminfo/*) dest=$HOME/.terminfo/${file#terminfo/} ;;
        esac
        if [[ -n ${new_links[$dest]+set} ]]; then
            program_error "$app: multiple release files map to $dest"
        fi
        new_links[$dest]=$file
        if program_link_is "$dest" "$state/current/$file"; then
            continue
        fi
        if [[ -d $dest && ! -L $dest ]]; then
            program_error "$app: $dest is a directory"
        elif [[ -e $dest || -L $dest ]]; then
            if [[ ${replace_programs:-false} != true ]]; then
                program_error "$app: $dest already exists. Use install --replace $app to back it up."
            fi
        fi
    done < "$stage/files"

    : > "$stage/links"
    for dest in "${!new_links[@]}"; do
        file=${new_links[$dest]}
        printf '%s\0%s\0' "$dest" "$file" >> "$stage/links"
        if program_link_is "$dest" "$state/current/$file"; then
            continue
        fi
        mkdir -p -- "${dest%/*}"
        if [[ -e $dest || -L $dest ]]; then
            if [[ ${replace_programs:-false} != true || ( -d $dest && ! -L $dest ) ]]; then
                program_error "$app: $dest appeared during installation"
            fi
            if [[ -z $backup ]]; then
                backup=$(mktemp -d "$state/backup.XXXXXXXX")
            fi
            mkdir -p -- "$backup/${file%/*}"
            mv -T -- "$dest" "$backup/$file"
            replaced_files+=("$dest")
        fi
        ln -sT -- "$state/current/$file" "$dest"
        created_links+=("$dest")
    done
    rm -f -- "$stage/files"

    stow_program_config "$config_home" "$app"
    # Switch existing links to the new release in a single rename.
    ln -s -- "${stage##*/}" "$stage/activate"
    mv -fT -- "$stage/activate" "$state/current"
    trap - EXIT HUP INT TERM

    if [[ -n $old ]]; then
        old_data=$(< "$old/data-home")
        remove_program_links "$old" true
        rm -r -- "$old"
        if [[ $old_data != "$program_data" && ( $app == view || $app == desktop ) ]]; then
            desktop_database_refresh "$old_data/applications"
        fi
    fi
    if [[ $app == view || $app == desktop ]]; then
        desktop_database_refresh "$program_data/applications"
    fi
    [[ -z $backup ]] || printf '%s: backed up existing files to %s\n' "$app" "$backup"
    printf '%s %s active\n' "$app" "$tag"
)

remove_program_links() {
    local release=$1 keep_new_links=${2:-false} dest file
    while IFS= read -r -d '' dest && IFS= read -r -d '' file; do
        if [[ $keep_new_links == true && ${new_links[$dest]-} == "$file" ]]; then
            continue
        fi
        if program_link_is "$dest" "$state/current/$file"; then
            rm -- "$dest"
        fi
    done < "$release/links"
}

program_links_present() {
    local release=$1 dest file
    while IFS= read -r -d '' dest && IFS= read -r -d '' file; do
        [[ -e $dest ]] && program_link_is "$dest" "$state/current/$file" || return 1
    done < "$release/links"
}

manage_program() {
    local action=$1 app=$2 requested=${3:-}
    local state=$program_root/$app current= release_dir installed= pinned= tag=
    local config_home=$program_config data_home=$program_data dependency pin_file stow_output

    if [[ $app == lok ]]; then
        installed=$(installed_lok_tag)
    elif [[ -L $state/current ]]; then
        release_dir=$(readlink -- "$state/current")
        [[ $release_dir =~ ^release\.[[:alnum:]]{8}$ && -d $state/$release_dir ]] ||
            program_error "$app: invalid active release at $state/current"
        current=$state/$release_dir
        installed=$(< "$current/version")
        config_home=$(< "$current/config-home")
        data_home=$(< "$current/data-home")
    fi
    if [[ -f $state/pin ]]; then
        pinned=$(< "$state/pin")
    fi

    case $action in
        status)
            printf '%-9s %s' "$app" "${installed:-not managed}"
            [[ -z $pinned ]] || printf ' (pinned to %s)' "$pinned"
            printf '\n'
            return
            ;;
        uninstall)
            if [[ $app == lok && -n $installed ]]; then
                run_lok_installer uninstall "$installed"
            fi
            stow_program_config "$config_home" "$app" -D
            if [[ -n $current ]]; then
                remove_program_links "$current"
                rm -- "$state/current"
                rm -r -- "$current"
                if [[ $app == view || $app == desktop ]]; then
                    desktop_database_refresh "$data_home/applications"
                fi
                printf '%s %s removed\n' "$app" "$installed"
            fi
            return
            ;;
        upgrade)
            [[ -n $installed ]] || return 0
            if [[ -n $pinned ]]; then
                printf '%s is pinned to %s\n' "$app" "$pinned"
                return
            fi
            ;;
        install) tag=${pinned:-$installed} ;;
        pin)
            tag=${requested:-$installed}
            is_release_tag "$tag" || program_error "Use pin $app vX.Y.Z, or pin an already managed $app."
            ;;
        unpin)
            rm -f -- "$state/pin"
            printf '%s unpinned\n' "$app"
            return
            ;;
    esac

    [[ -n $tag ]] || tag=$(latest_program_tag "$app")
    if [[ $app == mwm ]]; then
        for dependency in "${MWM_DEPENDENCIES[@]}"; do
            if [[ ! -x $program_prefix/bin/$dependency ]] && ! type -P "$dependency" >/dev/null; then
                manage_program install "$dependency"
            fi
        done
    fi
    if [[ $app == lok ]]; then
        if [[ $tag == "$installed" ]]; then
            printf '%s %s already installed\n' "$app" "$tag"
        else
            if ! stow_output=$(stow_program_config "$config_home" "$app" --simulate 2>&1); then
                program_error "$stow_output"
            fi
            run_lok_installer "$action" "$tag"
        fi
        stow_program_config "$config_home" "$app"
    elif [[ $tag == "$installed" && $data_home == "$program_data" ]] && program_links_present "$current"; then
        stow_program_config "$config_home" "$app"
        printf '%s %s already installed\n' "$app" "$tag"
    else
        install_program_release "$app" "$tag" "$current" "$config_home"
    fi

    if [[ $action == pin ]]; then
        mkdir -p -- "$state"
        pin_file=$(mktemp "$state/.pin.XXXXXXXX")
        printf '%s\n' "$tag" > "$pin_file"
        mv -fT -- "$pin_file" "$state/pin"
        printf '%s pinned to %s\n' "$app" "$tag"
    fi
}

run_programs() (
    local action=$1
    shift
    local program_prefix=$HOME/.local program_config program_data program_root lock_fd app dependency requested=
    local -a apps=()
    program_config=$(xdg_path "${XDG_CONFIG_HOME:-}" "$HOME/.config")
    program_data=$(xdg_path "${XDG_DATA_HOME:-}" "$program_prefix/share")
    program_root=$(xdg_path "${XDG_STATE_HOME:-}" "$program_prefix/state")/dotfiles/programs

    if [[ $action == pin ]]; then
        if [[ $# == 2 ]]; then
            requested=$2
            set -- "$1"
        fi
        [[ $# == 1 && $1 != programs ]] || program_error "Usage: manage.sh pin PROGRAM [vX.Y.Z]"
    elif [[ $action == unpin ]]; then
        [[ $# == 1 && $1 != programs ]] || program_error "Usage: manage.sh unpin PROGRAM"
    fi
    for app in "${@:-programs}"; do
        if [[ $app == programs ]]; then
            apps+=("${PROGRAMS[@]}")
        elif is_program "$app"; then
            apps+=("$app")
        else
            program_error "Unknown program: $app"
        fi
    done

    if [[ $action == status ]]; then
        if [[ -f $program_root/.lock ]] && command -v flock >/dev/null; then
            exec {lock_fd}<"$program_root/.lock"
            flock -s "$lock_fd"
        fi
    else
        [[ $(uname -s) == Linux ]] || program_error "These programs are available for Linux."
        mkdir -p -- "$program_root"
        exec {lock_fd}>"$program_root/.lock"
        flock "$lock_fd"
    fi

    if [[ $action == uninstall ]]; then
        local -a uninstall_order=()
        local -A removing=()
        for app in "${apps[@]}"; do
            removing[$app]=1
            [[ $app != mwm ]] || continue
            uninstall_order+=("$app")
        done
        if [[ -n ${removing[mwm]:-} ]]; then
            apps=(mwm "${uninstall_order[@]}")
        elif [[ -L $program_root/mwm/current ]]; then
            for dependency in "${MWM_DEPENDENCIES[@]}"; do
                if [[ -n ${removing[$dependency]:-} ]]; then
                    program_error "mwm uses $dependency. Run ./manage.sh uninstall mwm $dependency to remove both."
                fi
            done
        fi
    fi

    for app in "${apps[@]}"; do
        manage_program "$action" "$app" "$requested"
    done
)
