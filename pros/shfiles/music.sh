#!/bin/bash

MUSIC_DIR="/home/veil/music/"
MPRIS_SCRIPT="/usr/lib/mpv-mpris/mpris.so"
LOG="/tmp/music_player.log"

shuffle=false
loop=false
paused=false
current_song=""
player_pid=""
SONG_LIST=()

_AUTOPLAY_PID_FILE=$(mktemp)
_WAIT_PID_FILE=$(mktemp)

# ── Cleanup ────────────────────────────────────────────────────────────────────
cleanup() {
  _kill_player
  _kill_autoplay
  # Hard fallback: kill every mpv this user owns in case PID tracking missed any.
  # This guarantees music stops even if setsid made player_pid stale.
  pkill -TERM -u "$(id -u)" -x mpv 2>/dev/null
  sleep 0.3
  pkill -KILL -u "$(id -u)" -x mpv 2>/dev/null
  rm -f "$_AUTOPLAY_PID_FILE" "$_WAIT_PID_FILE"
}
trap cleanup EXIT INT TERM HUP

# ── Helpers ────────────────────────────────────────────────────────────────────
toggle_bool() { $1 && echo false || echo true; }
log() { echo "$(date '+%H:%M:%S') $*" >> "$LOG"; }

build_song_list() {
  mapfile -t SONG_LIST < <(find "$MUSIC_DIR" -type f -iname "*.mp3" | sort)
}

# ── Kill helpers ───────────────────────────────────────────────────────────────

# Always SIGCONT before SIGTERM so a paused (SIGSTOP'd) process can die.
# Falls back to SIGKILL after 2s.
_kill_pgid() {
  local pid=$1
  [[ -z $pid ]] && return
  kill -0 "$pid" 2>/dev/null || return
  kill -CONT -- -"$pid" 2>/dev/null
  kill -TERM -- -"$pid" 2>/dev/null
  local i=0
  while kill -0 "$pid" 2>/dev/null && (( i++ < 20 )); do sleep 0.1; done
  kill -KILL -- -"$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
}

_kill_wait() {
  local wpid
  wpid=$(cat "$_WAIT_PID_FILE" 2>/dev/null)
  > "$_WAIT_PID_FILE"
  if [[ -n $wpid ]]; then
    kill "$wpid" 2>/dev/null
    wait "$wpid" 2>/dev/null
  fi
}

_kill_player() {
  _kill_wait
  if [[ -n $player_pid ]]; then
    log "Killing player PID=$player_pid"
    _kill_pgid "$player_pid"
    player_pid=""
  fi
  paused=false
}

_kill_autoplay() {
  _kill_wait
  local apid
  apid=$(cat "$_AUTOPLAY_PID_FILE" 2>/dev/null)
  > "$_AUTOPLAY_PID_FILE"
  if [[ -n $apid ]]; then
    log "Killing autoplay PID=$apid"
    _kill_pgid "$apid"
  fi
}

# ── Playback ───────────────────────────────────────────────────────────────────
play_song() {
  local track=$1 loop_mode=$2
  _kill_player

  if [[ ! -f "$track" ]]; then
    log "ERROR: file not found: $track"
    return 1
  fi

  log "Playing: $track (loop=$loop_mode)"

  setsid mpv \
    --no-video \
    --really-quiet \
    --no-terminal \
    --script="$MPRIS_SCRIPT" \
    --loop-file=$([[ $loop_mode == yes ]] && echo inf || echo no) \
    "$track" >> "$LOG" 2>&1 &

  player_pid=$!
  paused=false
  log "mpv PID=$player_pid"
}

start_autoplay() {
  _kill_autoplay
  local music_dir="$MUSIC_DIR"
  local log_file="$LOG"
  local mpris="$MPRIS_SCRIPT"

  setsid bash -c '
    while true; do
      mapfile -t SONGS < <(find "'"$music_dir"'" -type f -iname "*.mp3" | shuf)
      [[ ${#SONGS[@]} -eq 0 ]] && { sleep 5; continue; }
      for song in "${SONGS[@]}"; do
        echo "$(date +%H:%M:%S) autoplay: $song" >> "'"$log_file"'"
        mpv --no-video --really-quiet --no-terminal \
          --script="'"$mpris"'" \
          --loop-file=no "$song" >> "'"$log_file"'" 2>&1
      done
    done
  ' &

  echo $! > "$_AUTOPLAY_PID_FILE"
  log "Autoplay started PID=$(cat "$_AUTOPLAY_PID_FILE")"
}

schedule_autoplay() {
  _kill_wait
  local snap_pid=$player_pid
  {
    while kill -0 "$snap_pid" 2>/dev/null; do sleep 0.5; done
    start_autoplay
  } &
  echo $! > "$_WAIT_PID_FILE"
}

# ── Pause via playerctl (MPRIS) ────────────────────────────────────────────────
toggle_pause() {
  if [[ -z $player_pid ]] || ! kill -0 "$player_pid" 2>/dev/null; then
    log "toggle_pause: no active player"
    return
  fi

  playerctl --player=mpv play-pause 2>/dev/null
  local status
  status=$(playerctl --player=mpv status 2>/dev/null)
  case "$status" in
    Paused)  paused=true  ;;
    Playing) paused=false ;;
  esac
  log "toggle_pause: playerctl status=$status paused=$paused"
}

# ── Main loop ──────────────────────────────────────────────────────────────────
: > "$LOG"
log "Started. MUSIC_DIR=$MUSIC_DIR MPRIS=$MPRIS_SCRIPT"

if [[ ! -f $MPRIS_SCRIPT ]]; then
  log "WARNING: $MPRIS_SCRIPT not found — playerctl will not work"
fi

while true; do
  build_song_list

  if [[ ${#SONG_LIST[@]} -eq 0 ]]; then
    echo "No .mp3 files found in $MUSIC_DIR" >&2
    exit 1
  fi

  pause_label=":pause   [$($paused   && echo 'PAUSED'  || echo 'playing')]"
  loop_label=":loop    [Loop: $($loop    && echo 'ON' || echo 'OFF')]"
  shuffle_label=":shuffle [Shuffle: $($shuffle && echo 'ON' || echo 'OFF')]"

  mapfile -t MENU < <(
    printf "%s\n" "${SONG_LIST[@]}" | sed 's|.*/||; s|\.[^.]*$||'
    printf "%s\n" "$pause_label" "$loop_label" "$shuffle_label" ":stop" ":quit"
  )

  selection=$(printf "%s\n" "${MENU[@]}" | fzf --height 40% --border --prompt="♪ ")

  # Escape = redraw, never quit
  [[ -z $selection ]] && continue

  case "$selection" in

    ":pause"*)
      toggle_pause
      ;;

    ":loop"*)
      loop=$(toggle_bool $loop)
      if $loop; then
        _kill_autoplay
        [[ -n $current_song ]] && play_song "$current_song" yes
      else
        if [[ -n $current_song ]]; then
          play_song "$current_song" no
          $shuffle && schedule_autoplay
        fi
      fi
      ;;

    ":shuffle"*)
      shuffle=$(toggle_bool $shuffle)
      _kill_autoplay
      _kill_player
      current_song=""
      $shuffle && start_autoplay
      ;;

    ":stop")
      _kill_player
      _kill_autoplay
      current_song=""
      ;;

    ":quit")
      exit 0
      ;;

    *)
      found=""
      for path in "${SONG_LIST[@]}"; do
        if [[ "$(basename "${path%.*}")" == "$selection" ]]; then
          current_song="$path"
          found=1
          break
        fi
      done

      if [[ -z $found ]]; then
        log "No path matched: '$selection'"
        continue
      fi

      _kill_autoplay
      if $shuffle && ! $loop; then
        play_song "$current_song" no
        schedule_autoplay
      else
        play_song "$current_song" $($loop && echo yes || echo no)
      fi
      ;;

  esac
done
