#!/bin/env sh
export PATH="/home/matteo/dotfiles/bin:$HOME/.local/bin:$PATH"
export GTK_USE_PORTAL=1
export GDK_DEBUG="${GDK_DEBUG:+$GDK_DEBUG,}portals"

if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -S "$XDG_RUNTIME_DIR/bus" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
fi

WM="mwm"

nod &
setxkb us altgr-intl
xcape -e 'Control_L=Escape'
if command -v mwm-tray >/dev/null 2>&1; then
    mwm-tray wifi &
    mwm-tray bluetooth &
    mwm-tray notifications &
    mwm-tray displays &
else
    nm-applet &
    gsettings set org.blueman.general plugin-list "['!ConnectionNotifier']"
    blueman-applet &
fi
if command -v picom-mwm >/dev/null 2>&1; then
    picom-mwm &
else
    picom &
fi
clip daemon &
sxhkd &

# 1. Lock screen listener
if command -v desktop >/dev/null 2>&1; then
    xss-lock --transfer-sleep-lock -- desktop inhibit -- lok &
else
    xss-lock --transfer-sleep-lock -- lok &
fi

# 2. Dynamic Power Management Loop
(
last=""
while true; do
    ac=$(cat /sys/class/power_supply/AC/online)
    if [[ "$ac" -eq 1 ]]; then
        # AC: 5 min screen off & lock
        xset s 300 300 && xset dpms 300 300 300
    else
        # Battery: 3 min screen off & lock
        xset s 180 180 && xset dpms 180 180 180
    fi

    # Locking/screen-off are handled above. This adds the suspend-then-hibernate layer,
    # restarting xidlehook with a power-appropriate timer only when AC state changes:
    #   AC      -> suspend-then-hibernate after 30 min idle
    #   battery -> suspend-then-hibernate after 15 min idle
    # --not-when-fullscreen / --not-when-audio skip suspending during video/calls.
    if [[ "$ac" != "$last" ]]; then
        pkill -x xidlehook
        if [[ "$ac" -eq 1 ]]; then
            xidlehook --not-when-fullscreen --not-when-audio \
                --timer 600 'systemctl suspend-then-hibernate' '' &
        else
            xidlehook --not-when-fullscreen --not-when-audio \
                --timer 300  'systemctl suspend-then-hibernate' '' &
        fi
        last="$ac"
    fi

    sleep 60
done
) &

if command -v undocked >/dev/null 2>&1; then
    undocked daemon &
fi

(
    # Wait a moment for dwm/dbus to initialize
    sleep 1
    dbus-update-activation-environment --systemd DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP=dwm GTK_USE_PORTAL GDK_DEBUG
    systemctl --user import-environment DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP
    systemctl --user restart xdg-desktop-portal xdg-desktop-portal-gtk
) &
#exec dbus-run-session dwm
# Apply the wallpaper and generate Wallust colors before mwm starts.
if command -v desktop >/dev/null 2>&1; then
    desktop login
else
    wallpaper-set-img
fi
if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    exec "$WM"
fi
exec dbus-run-session "$WM"
