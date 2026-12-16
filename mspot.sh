#!/usr/bin/env bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  LiveScript — MSPOT  Terminal Music Module
#  Music player for the terminal  ·  mirrors MSpot web app logic
#  Uses ffplay (headless) or cmus depending on user preference
#  Usage: ./mspot.sh
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/core.sh"

# ── State ─────────────────────────────────────────────────────────────────
ALLOWED_MUSIC_EXT=("mp3" "wav" "flac" "aac" "ogg" "m4a")
CURRENT_PLAYLIST=()
ORIGINAL_PLAYLIST=()
CURRENT_TRACK_IDX=0
FFPLAY_PID=""
QUEUE_FILE="/tmp/livescript_mspot_queue.txt"
STATE_FILE="/tmp/livescript_mspot_state.txt"
SHUFFLE=false
REPEAT=false
VOLUME=80

# ── Collect all tracks ─────────────────────────────────────────────────────
scan_music() {
    local dir="${1:-$MUSIC_DIR}"
    local -a tracks=()
    while IFS= read -r f; do
        local ext="${f##*.}"
        ext="${ext,,}"
        for allowed in "${ALLOWED_MUSIC_EXT[@]}"; do
            if [[ "$ext" == "$allowed" ]]; then
                tracks+=("$f")
                break
            fi
        done
    done < <(find "$dir" -type f | sort)
    echo "${tracks[@]}"
}

# ── Load tracks into global playlist ──────────────────────────────────────
load_playlist() {
    local dir="${1:-$MUSIC_DIR}"
    CURRENT_PLAYLIST=()
    while IFS= read -r f; do
        local ext="${f##*.}"
        ext="${ext,,}"
        for allowed in "${ALLOWED_MUSIC_EXT[@]}"; do
            [[ "$ext" == "$allowed" ]] && { CURRENT_PLAYLIST+=("$f"); break; }
        done
    done < <(find "$dir" -type f | sort)
    ORIGINAL_PLAYLIST=("${CURRENT_PLAYLIST[@]}")
}

# ── Format track name ──────────────────────────────────────────────────────
track_name() {
    local f="$1"
    local name; name=$(basename "$f")
    name="${name%.*}"
    # Strip "(MP3_160K)" etc.
    name=$(echo "$name" | sed 's/(MP3_[0-9]*K)//g; s/_/ /g; s/  / /g' | xargs)
    echo "$name"
}

# ── Duration (seconds) via ffprobe ─────────────────────────────────────────
track_duration() {
    local f="$1"
    ffprobe -v quiet -print_format compact -show_entries format=duration \
        "$f" 2>/dev/null | grep -o 'duration=[0-9.]*' | cut -d= -f2 | cut -d. -f1
}

# ── Format seconds → M:SS ─────────────────────────────────────────────────
fmt_duration() {
    local secs="${1:-0}"
    printf "%d:%02d" "$(( secs / 60 ))" "$(( secs % 60 ))"
}

# ── Stop current playback ──────────────────────────────────────────────────
stop_playback() {
    if [[ -n "$FFPLAY_PID" ]]; then
        kill "$FFPLAY_PID" 2>/dev/null
        wait "$FFPLAY_PID" 2>/dev/null
        FFPLAY_PID=""
    fi
    # Kill any orphan ffplay
    pkill -f "ffplay.*-nodisp" 2>/dev/null
}

# ── Play a track (background ffplay) ──────────────────────────────────────
play_track() {
    local file="$1"
    stop_playback

    ffplay -nodisp -autoexit -volume "$VOLUME" "$file" &>/dev/null &
    FFPLAY_PID=$!

    local name; name=$(track_name "$file")
    echo "$file" > "$STATE_FILE"
    echo "${CURRENT_TRACK_IDX}" >> "$STATE_FILE"
}

# ── Is the process alive? ──────────────────────────────────────────────────
is_alive() {
    [[ -n "$FFPLAY_PID" ]] && kill -0 "$FFPLAY_PID" 2>/dev/null
}

# ── Is the process active (playing and not paused)? ────────────────────────
is_playing() {
    is_alive && ! grep -q 'T (stopped)' "/proc/$FFPLAY_PID/status" 2>/dev/null
}

# ── Shuffle playlist ───────────────────────────────────────────────────────
shuffle_playlist() {
    if [[ ${#CURRENT_PLAYLIST[@]} -eq 0 ]]; then return; fi
    
    local current_track=""
    if [[ $CURRENT_TRACK_IDX -lt ${#CURRENT_PLAYLIST[@]} ]]; then
        current_track="${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}"
    fi

    local tmp=("${CURRENT_PLAYLIST[@]}")
    CURRENT_PLAYLIST=()
    while [[ ${#tmp[@]} -gt 0 ]]; do
        local rand=$(( RANDOM % ${#tmp[@]} ))
        CURRENT_PLAYLIST+=("${tmp[$rand]}")
        unset "tmp[$rand]"
        tmp=("${tmp[@]}")
    done

    if [[ -n "$current_track" ]]; then
        for i in "${!CURRENT_PLAYLIST[@]}"; do
            if [[ "${CURRENT_PLAYLIST[$i]}" == "$current_track" ]]; then
                CURRENT_TRACK_IDX=$i
                break
            fi
        done
    fi
}

# ── Restore playlist order ──────────────────────────────────────────────────
restore_playlist() {
    if [[ ${#ORIGINAL_PLAYLIST[@]} -eq 0 ]]; then return; fi
    
    local current_track=""
    if [[ $CURRENT_TRACK_IDX -lt ${#CURRENT_PLAYLIST[@]} ]]; then
        current_track="${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}"
    fi

    CURRENT_PLAYLIST=("${ORIGINAL_PLAYLIST[@]}")

    if [[ -n "$current_track" ]]; then
        for i in "${!CURRENT_PLAYLIST[@]}"; do
            if [[ "${CURRENT_PLAYLIST[$i]}" == "$current_track" ]]; then
                CURRENT_TRACK_IDX=$i
                break
            fi
        done
    fi
}

# ── Adjust playback volume ──────────────────────────────────────────────────
adjust_volume() {
    local change="$1" # "up" or "down"
    if [[ "$change" == "up" ]]; then
        VOLUME=$(( VOLUME < 100 ? VOLUME + 5 : 100 ))
    else
        VOLUME=$(( VOLUME > 0 ? VOLUME - 5 : 0 ))
    fi

    # Try dynamic volume change via pactl first (smooth, doesn't restart track)
    if command -v pactl &>/dev/null; then
        local sink_ids; sink_ids=$(pactl list sink-inputs | awk '/Sink Input #/ {sink=$3} /application.name = "ffplay"/ {print sink}' | tr -d '#')
        if [[ -n "$sink_ids" ]]; then
            for sid in $sink_ids; do
                pactl set-sink-input-volume "$sid" "${VOLUME}%" &>/dev/null
            done
            return
        fi
    fi

    # Fallback: if music is active, restart with new volume
    if is_alive; then
        play_track "${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}"
    fi
}

# ── Draw player screen ─────────────────────────────────────────────────────
draw_player() {
    local track="${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]:-}"
    local name="Now Playing"
    local dur="?:??"

    if [[ -n "$track" ]]; then
        name=$(track_name "$track")
        local secs; secs=$(track_duration "$track")
        [[ -n "$secs" ]] && dur=$(fmt_duration "$secs")
    fi

    ls_banner "MSPOT · MUSIC PLAYER" "v1.0"

    # Track info
    printf "  ${DIM}Track ${CYAN}$((CURRENT_TRACK_IDX+1))${RESET}${DIM}/${CYAN}${#CURRENT_PLAYLIST[@]}${RESET}\n\n"

    # Cache playing state to avoid heavy process status checking in the loop
    local active_playing=false
    is_playing && active_playing=true

    # Status icon
    local playing_icon
    $active_playing && playing_icon="${GREEN}▶${RESET}" || playing_icon="${YELLOW}⏸${RESET}"

    printf "  $playing_icon  ${BOLD}${WHITE}%s${RESET}\n" "${name:0:$(( TW - 10 ))}"
    printf "  ${DIM}Duration: ${CYAN}%s${RESET}\n\n" "$dur"

    thin_div
    printf "\n"

    # Controls legend
    printf "  ${GRAY}[${RESET}${GREEN}p${RESET}${GRAY}]${RESET} Play/Pause  "
    printf "  ${GRAY}[${RESET}${CYAN}n${RESET}${GRAY}]${RESET} Next  "
    printf "  ${GRAY}[${RESET}${CYAN}b${RESET}${GRAY}]${RESET} Prev  "
    printf "  ${GRAY}[${RESET}${YELLOW}+${RESET}${GRAY}/${RESET}${YELLOW}-${RESET}${GRAY}]${RESET} Vol\n"
    printf "  ${GRAY}[${RESET}${PURPLE}s${RESET}${GRAY}]${RESET} Shuffle "
    printf "  ${GRAY}[${RESET}${ORANGE}r${RESET}${GRAY}]${RESET} Repeat  "
    printf "  ${GRAY}[${RESET}${BLUE}l${RESET}${GRAY}]${RESET} Playlist"
    printf "  ${GRAY}[${RESET}${RED}q${RESET}${GRAY}]${RESET} Back\n\n"

    # Status line
    local shuf_tag; $SHUFFLE && shuf_tag="${GREEN}SHUFFLE${RESET}" || shuf_tag="${DIM}shuffle${RESET}"
    local rep_tag;  $REPEAT  && rep_tag="${ORANGE}REPEAT${RESET}"  || rep_tag="${DIM}repeat${RESET}"
    printf "  Vol: ${YELLOW}%d%%${RESET}   %b   %b\n\n" "$VOLUME" "$shuf_tag" "$rep_tag"
    thin_div
    prompt_arrow
}

# ── Player loop ────────────────────────────────────────────────────────────
player_loop() {
    if [[ ${#CURRENT_PLAYLIST[@]} -eq 0 ]]; then
        warn "Playlist is empty. Scan music first."; pause; return
    fi

    # Start playing first track
    play_track "${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}"

    local need_redraw=true

    while true; do
        # Auto-advance if track finished
        if ! is_alive && [[ -n "$FFPLAY_PID" ]]; then
            if $REPEAT; then
                play_track "${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}"
            else
                CURRENT_TRACK_IDX=$(( (CURRENT_TRACK_IDX + 1) % ${#CURRENT_PLAYLIST[@]} ))
                play_track "${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}"
            fi
            need_redraw=true
        fi

        if $need_redraw; then
            draw_player
            need_redraw=false
        fi

        # 1-second timeout on keypress so we can check if track finished.
        # But we do NOT redraw unless state changed (keypress or auto-advance).
        read -rsn1 -t 1 key || key=""

        if [[ -n "$key" ]]; then
            need_redraw=true
            case "$key" in
                p|P)
                    if is_playing; then
                        kill -STOP "$FFPLAY_PID" 2>/dev/null
                    else
                        kill -CONT "$FFPLAY_PID" 2>/dev/null
                    fi ;;
                n|N)
                    CURRENT_TRACK_IDX=$(( (CURRENT_TRACK_IDX + 1) % ${#CURRENT_PLAYLIST[@]} ))
                    play_track "${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}" ;;
                b|B)
                    CURRENT_TRACK_IDX=$(( (CURRENT_TRACK_IDX - 1 + ${#CURRENT_PLAYLIST[@]}) % ${#CURRENT_PLAYLIST[@]} ))
                    play_track "${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}" ;;
                '+'|'='|'0')
                    adjust_volume "up" ;;
                '-'|'_'|'9')
                    adjust_volume "down" ;;
                s|S)
                    if $SHUFFLE; then
                        SHUFFLE=false
                        restore_playlist
                    else
                        SHUFFLE=true
                        shuffle_playlist
                    fi ;;
                r|R)
                    $REPEAT && REPEAT=false || REPEAT=true ;;
                l|L)
                    playlist_browser ;;
                q|Q|0)
                    stop_playback
                    return ;;
            esac
        fi
    done
}

# ── Browse playlist and pick a track ──────────────────────────────────────
playlist_browser() {
    if [[ ${#CURRENT_PLAYLIST[@]} -eq 0 ]]; then
        warn "No tracks loaded."; pause; return
    fi

    local page_size=20
    local total=${#CURRENT_PLAYLIST[@]}
    local page=$(( CURRENT_TRACK_IDX / page_size ))
    local total_pages=$(( (total + page_size - 1) / page_size ))

    while true; do
        ls_banner "MSPOT · PLAYLIST" "v1.0"
        local start=$(( page * page_size ))
        local end=$(( start + page_size ))
        (( end > total )) && end=$total

        info "${CYAN}$total${RESET} tracks  |  Page ${CYAN}$((page+1))/$total_pages${RESET}"
        printf "\n"

        for ((i=start; i<end; i++)); do
            local f="${CURRENT_PLAYLIST[$i]}"
            local name; name=$(track_name "$f")
            local marker="  "
            local color="$WHITE"
            if (( i == CURRENT_TRACK_IDX )); then
                marker="${GREEN}▶${RESET}"
                color="$GREEN"
            fi
            printf "  ${GRAY}[${RESET}${YELLOW}%3d${RESET}${GRAY}]${RESET}  %b  ${color}%s${RESET}\n" \
                "$((i+1))" "$marker" "${name:0:$(( TW - 16 ))}"
        done

        printf "\n"
        thin_div
        printf "  ${DIM}Number to jump, ${CYAN}n${RESET}${DIM}ext page, ${CYAN}p${RESET}${DIM}rev, ${CYAN}q${RESET}${DIM}=back:${RESET} "
        read -r choice

        case "$choice" in
            n|N) (( page < total_pages - 1 )) && ((page++)) ;;
            p|P) (( page > 0 )) && ((page--)) ;;
            q|Q|0) return ;;
            *[0-9]*)
                local idx=$(( choice - 1 ))
                if (( idx >= 0 && idx < total )); then
                    CURRENT_TRACK_IDX=$idx
                    play_track "${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]}"
                    return
                fi ;;
        esac
    done
}

# ── Scan subfolders for alternative library ───────────────────────────────
pick_folder() {
    ls_banner "MSPOT · SELECT FOLDER" "v1.0"
    printf "  ${DIM}Available folders in Music directory:${RESET}\n\n"

    local -a folders=("$MUSIC_DIR")
    find "$MUSIC_DIR" -mindepth 1 -maxdepth 2 -type d | sort | while read -r d; do
        local rel="${d#$MUSIC_DIR/}"
        local count; count=$(find "$d" -maxdepth 1 \( -name "*.mp3" -o -name "*.flac" -o -name "*.ogg" -o -name "*.wav" \) | wc -l)
        printf "  ${CYAN}  %s${RESET}  ${DIM}(%d tracks)${RESET}\n" "$rel" "$count"
    done

    printf "\n  ${DIM}Enter folder relative path (Enter=all):${RESET} "
    read -r folder_pick

    if [[ -z "$folder_pick" ]]; then
        load_playlist "$MUSIC_DIR"
    else
        local target="$MUSIC_DIR/$folder_pick"
        if [[ -d "$target" ]]; then
            load_playlist "$target"
        else
            warn "Folder not found."; sleep 1; return
        fi
    fi

    ok "Loaded ${#CURRENT_PLAYLIST[@]} tracks"
    sleep 1
}

# ── Now playing status ─────────────────────────────────────────────────────
now_playing_status() {
    ls_banner "MSPOT · NOW PLAYING" "v1.0"
    if is_alive; then
        local f="${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]:-}"
        local name; name=$(track_name "$f")
        printf "\n"
        local status_text; is_playing && status_text="${GREEN}▶  NOW PLAYING${RESET}" || status_text="${YELLOW}⏸  PAUSED${RESET}"
        center "$status_text"
        printf "\n"
        center "${BOLD}${WHITE}$name${RESET}"
        printf "\n"
        info "Track: ${CYAN}$((CURRENT_TRACK_IDX+1))${RESET} / ${#CURRENT_PLAYLIST[@]}"
        info "Volume: ${YELLOW}${VOLUME}%%${RESET}"
    else
        center "${DIM}Nothing playing${RESET}"
    fi
    pause
}

# ── Main menu ──────────────────────────────────────────────────────────────
main_menu() {
    load_playlist "$MUSIC_DIR"

    while true; do
        ls_banner "MSPOT · TERMINAL" "v1.0"
        info "Music dir: ${CYAN}$MUSIC_DIR${RESET}"
        info "Tracks loaded: ${CYAN}${#CURRENT_PLAYLIST[@]}${RESET}"
        if is_alive; then
            local f="${CURRENT_PLAYLIST[$CURRENT_TRACK_IDX]:-}"
            local n; n=$(track_name "$f")
            local status_symbol; is_playing && status_symbol="▶" || status_symbol="⏸"
            info "$status_symbol ${GREEN}$n${RESET}"
        fi
        printf "\n"

        printf "  ${GRAY}[${RESET}${GREEN}1${RESET}${GRAY}]${RESET}  ${WHITE}▶ Open Player${RESET}\n"
        printf "  ${GRAY}[${RESET}${CYAN}2${RESET}${GRAY}]${RESET}  ${WHITE}♫ Browse Playlist${RESET}\n"
        printf "  ${GRAY}[${RESET}${BLUE}3${RESET}${GRAY}]${RESET}  ${WHITE}⊡ Select Folder${RESET}\n"
        printf "  ${GRAY}[${RESET}${YELLOW}4${RESET}${GRAY}]${RESET}  ${WHITE}◎ Now Playing${RESET}\n"
        printf "  ${GRAY}[${RESET}${RED}5${RESET}${GRAY}]${RESET}  ${DIM}Stop Music${RESET}\n"
        printf "  ${GRAY}[${RESET}${RED}0${RESET}${GRAY}]${RESET}  ${DIM}Exit${RESET}\n"
        printf "\n"
        thin_div
        prompt_arrow
        read -r choice

        case "$choice" in
            1) player_loop ;;
            2) playlist_browser ;;
            3) pick_folder ;;
            4) now_playing_status ;;
            5) stop_playback; ok "Music stopped."; sleep 1 ;;
            0|q|Q) stop_playback; ok "Good vibes. Goodbye."; sleep 1; exit 0 ;;
            *) warn "Invalid option"; sleep 1 ;;
        esac
    done
}

# ── Cleanup on exit ────────────────────────────────────────────────────────
trap 'stop_playback' EXIT INT TERM

main_menu
