#!/bin/bash

# Check status for Spotify, mpv and cmus
spotify_status=$(playerctl --player=spotify status 2>/dev/null)
mpv_status=$(playerctl --player=mpv status 2>/dev/null)
cmus_status=$(cmus-remote -Q 2>/dev/null | grep '^status' | awk '{print $2}')

if [[ $spotify_status == "Playing" || $spotify_status == "Paused" ]]; then
    artist=$(playerctl --player=spotify metadata artist)
    title=$(playerctl --player=spotify metadata title)
    echo " $artist - $title"
elif [[ $mpv_status == "Playing" || $mpv_status == "Paused" ]]; then
    artist=$(playerctl --player=mpv metadata artist)
    title=$(playerctl --player=mpv metadata title)
    echo " $artist - $title"
elif [[ $cmus_status == "playing" || $cmus_status == "paused" ]]; then
    artist=$(cmus-remote -Q 2>/dev/null | grep 'tag artist' | sed 's/tag artist //')
    title=$(cmus-remote -Q 2>/dev/null | grep 'tag title' | sed 's/tag title //')
    echo " $artist - $title"
else
    echo "No Myusik"
fi
