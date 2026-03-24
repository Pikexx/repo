#!/bin/bash

# Colors (Gruvbox)
BG="#1d2021"
FG="#bdae93"
ACTIVE_BG="#928374"
ACTIVE_FG="#1d2021"
INACTIVE_FG="#665c54"
SEP_FG="#504945"

# Workspaces
workspaces() {
    current=$(xprop -root _NET_CURRENT_DESKTOP 2>/dev/null | awk '{print $3}')
    [ -z "$current" ] && current=0
    labels=("1" "2" "3" "4" "5" "6" "7" "8" "9'")
    out=""
    for i in "${!labels[@]}"; do
        if [ "$i" -eq "$current" ]; then
            out+="%{B$ACTIVE_BG}%{F$FG}  ${labels[$i]}  %{B-}%{F-}"
        else
            out+="%{F$INACTIVE_FG}  ${labels[$i]}  %{F-}"
        fi
    done
    echo "$out"
}

# Date
datef() { date "+%A, %d %b  %I:%M %p"; }

# Volume
volume() {
    muted=$(pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}')
    vol=$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | grep -o '[0-9]*%' | head -1)
    if [ "$muted" = "yes" ]; then
        echo "%{A4:pactl set-sink-volume @DEFAULT_SINK@ +5%:}%{A5:pactl set-sink-volume @DEFAULT_SINK@ -5%:}vol: muted%{A}%{A}"
    else
        echo "%{A4:pactl set-sink-volume @DEFAULT_SINK@ +5%:}%{A5:pactl set-sink-volume @DEFAULT_SINK@ -5%:}vol: $vol%{A}%{A}"
    fi
}

# CPU
cpu() {
    top -bn1 | grep 'Cpu(s)' | sed 's/.*, *\([0-9.]*\)%* id.*/\1/' | awk '{printf "cpu: %.0f%%", 100-$1}'
}

# Music (truncated to 20 chars)
music() {
    cmus_status=$(cmus-remote -Q 2>/dev/null | grep '^status' | awk '{print $2}')
    spotify_status=$(playerctl --player=spotify status 2>/dev/null)
    mpv_status=$(playerctl --player=mpv status 2>/dev/null)

    if [[ $cmus_status == "playing" || $cmus_status == "paused" ]]; then
        artist=$(cmus-remote -Q 2>/dev/null | grep '^tag artist' | sed 's/tag artist //')
        title=$(cmus-remote -Q 2>/dev/null | grep '^tag title' | sed 's/tag title //')
        full="$artist - $title"
    elif [[ $spotify_status == "Playing" || $spotify_status == "Paused" ]]; then
        artist=$(playerctl --player=spotify metadata artist)
        title=$(playerctl --player=spotify metadata title)
        full="$artist - $title"
    elif [[ $mpv_status == "Playing" || $mpv_status == "Paused" ]]; then
        artist=$(playerctl --player=mpv metadata artist)
        title=$(playerctl --player=mpv metadata title)
        full="$artist - $title"
    else
        echo "No Music"
        return
    fi

    if [ ${#full} -gt 20 ]; then
        echo "${full:0:20}.."
    else
        echo "$full"
    fi
}

# Separator
sep() { echo "%{F$SEP_FG} |%{F-}"; }

while true; do
    LEFT="%{l} $(datef) "
    CENTER="%{c}$(workspaces)"
    RIGHT="%{r} $(music) $(sep) $(volume) $(sep) $(cpu) $(sep) "
    echo "%{B$BG}%{F$FG}${LEFT}${CENTER}${RIGHT}"
    sleep 0.1
done
