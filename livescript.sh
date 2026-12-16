#!/usr/bin/env bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  LiveScript — Main Launcher
#  The Mphatic terminal ecosystem hub  ·  sci-fi study terminal suite
#  Usage:  ./livescript.sh
#          ./livescript.sh cannai | notak | qlibrary | mspot
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/core.sh"

VERSION="1.0.0"
BUILD_DATE="2026-06-19"

# ── ASCII Art Logo ─────────────────────────────────────────────────────────
print_logo() {
    clear
    printf "\n"
    printf "  ${CYAN}  ██╗     ██╗██╗   ██╗███████╗███████╗ ██████╗██████╗ ██╗██████╗ ████████╗${RESET}\n"
    printf "  ${CYAN}  ██║     ██║██║   ██║██╔════╝██╔════╝██╔════╝██╔══██╗██║██╔══██╗╚══██╔══╝${RESET}\n"
    printf "  ${MAGENTA}  ██║     ██║██║   ██║█████╗  ███████╗██║     ██████╔╝██║██████╔╝   ██║   ${RESET}\n"
    printf "  ${PURPLE}  ██║     ██║╚██╗ ██╔╝██╔══╝  ╚════██║██║     ██╔══██╗██║██╔═══╝    ██║   ${RESET}\n"
    printf "  ${BLUE}  ███████╗██║ ╚████╔╝ ███████╗███████║╚██████╗██║  ██║██║██║        ██║   ${RESET}\n"
    printf "  ${BLUE}  ╚══════╝╚═╝  ╚═══╝  ╚══════╝╚══════╝ ╚═════╝╚═╝  ╚═╝╚═╝╚═╝        ╚═╝   ${RESET}\n"
    printf "\n"
    center "${DIM}Mphatic Ecosystem  ·  Terminal Suite  ·  v${VERSION}  ·  ${BUILD_DATE}${RESET}"
    printf "\n"
    div "═" "$CYAN"
}

# ── System status check ────────────────────────────────────────────────────
print_status() {
    local groq_status music_status

    # Groq key
    if grep -q 'GROQ_API_KEY' /home/mphatic/Desktop/Cannai/.env 2>/dev/null; then
        groq_status="${GREEN}✔ Connected${RESET}"
    else
        groq_status="${RED}✘ No API key${RESET}"
    fi

    # Music
    local music_count=0
    if [[ -d "$MUSIC_DIR" ]]; then
        music_count=$(find "$MUSIC_DIR" \( -name "*.mp3" -o -name "*.flac" -o -name "*.ogg" -o -name "*.wav" -o -name "*.aac" -o -name "*.m4a" \) 2>/dev/null | wc -l)
        music_status="${GREEN}✔ ${music_count} tracks${RESET}"
    else
        music_status="${YELLOW}⚠ No music dir${RESET}"
    fi

    printf "  ${DIM}Cannai AI   ${RESET}│ %b\n" "$groq_status"
    printf "  ${DIM}Music Lib   ${RESET}│ %b\n" "$music_status"
    printf "\n"
}

# ── Animated intro ─────────────────────────────────────────────────────────
intro_animation() {
    print_logo
    printf "  "
    local init_msgs=(
        "Initializing LiveScript kernel..."
        "Connecting to Mphatic ecosystem..."
        "Loading study modules..."
        "Calibrating AI neural link..."
        "Terminal ready."
    )
    for msg in "${init_msgs[@]}"; do
        printf "\r  ${CYAN}◈${RESET}  ${DIM}$msg${RESET}%*s" 40 ""
        sleep 0.3
    done
    printf "\r%*s\r" "$TW" ""
    printf "\n"
}

# ── Main menu ──────────────────────────────────────────────────────────────
main_menu() {
    while true; do
        print_logo
        print_status

        printf "  ${CYAN}Select a service:${RESET}\n\n"

        printf "  ${BG_DARK}  ${GRAY}[${RESET}${BOLD}${ORANGE}1${RESET}${GRAY}]${RESET}${BG_DARK}  ${BOLD}${ORANGE}◆ CANNAI${RESET}${BG_DARK}      ${DIM}AI Chat · Groq-powered assistant${RESET}${BG_DARK}  ${RESET}\n"
        printf "  ${BG_DARK}  ${GRAY}[${RESET}${BOLD}${MAGENTA}2${RESET}${GRAY}]${RESET}${BG_DARK}  ${BOLD}${MAGENTA}♫ MSPOT${RESET}${BG_DARK}       ${DIM}Music · Terminal music player${RESET}${BG_DARK}   ${RESET}\n"
        printf "\n"
        thin_div
        printf "  ${GRAY}[${RESET}${YELLOW}?${RESET}${GRAY}]${RESET}  Help    ${GRAY}[${RESET}${BLUE}s${RESET}${GRAY}]${RESET}  System Info    ${GRAY}[${RESET}${RED}0${RESET}${GRAY}]${RESET}  Exit\n"
        printf "\n"
        thin_div
        prompt_arrow
        read -r choice

        case "$choice" in
            1|cannai|ai)
                bash "$SCRIPT_DIR/cannai.sh" ;;
            2|mspot|music)
                bash "$SCRIPT_DIR/mspot.sh" ;;
            '?'|help|h)
                show_help ;;
            s|S|info|system)
                show_system_info ;;
            0|q|Q|quit|exit)
                farewell ;;
            *)
                warn "Unknown command: '$choice'"
                sleep 1 ;;
        esac
    done
}

# ── Help screen ────────────────────────────────────────────────────────────
show_help() {
    ls_banner "LIVESCRIPT · HELP" "v$VERSION"
    printf "\n"

    cat <<EOF
  ${BOLD}${CYAN}SERVICES${RESET}
  ${GREEN}cannai${RESET}     Stream AI conversations via Groq API
             Supports multi-turn chat, model switching, session history

  ${GREEN}mspot${RESET}      Terminal music player
             Plays from ~/Music using ffplay, supports shuffle/repeat

  ${BOLD}${CYAN}KEYBOARD SHORTCUTS${RESET} (inside modules)
  Most menus accept ${YELLOW}number keys${RESET} for menu items
  ${YELLOW}q${RESET} or ${YELLOW}0${RESET} — go back / exit module
  ${YELLOW}:quit${RESET}  — exit Cannai chat

  ${BOLD}${CYAN}DIRECT LAUNCH${RESET}
  ${DIM}./livescript.sh cannai${RESET}
  ${DIM}./livescript.sh mspot${RESET}

EOF
    pause
}

# ── System info ────────────────────────────────────────────────────────────
show_system_info() {
    ls_banner "LIVESCRIPT · SYSTEM" "v$VERSION"
    printf "\n"

    local mp3_count
    mp3_count=$(find "$MUSIC_DIR" \( -name "*.mp3" -o -name "*.flac" -o -name "*.ogg" -o -name "*.wav" -o -name "*.aac" -o -name "*.m4a" \) 2>/dev/null | wc -l)

    printf "  ${DIM}┌──────────────────────────────────────┐${RESET}\n"
    printf "  ${DIM}│${RESET}  ${BOLD}${CYAN}LiveScript System Information${RESET}       ${DIM}│${RESET}\n"
    printf "  ${DIM}├──────────────────────────────────────┤${RESET}\n"
    printf "  ${DIM}│${RESET}  Version         ${WHITE}v%-20s${RESET}${DIM}│${RESET}\n" "$VERSION"
    printf "  ${DIM}│${RESET}  Build date      ${WHITE}%-21s${RESET}${DIM}│${RESET}\n" "$BUILD_DATE"
    printf "  ${DIM}│${RESET}  Script dir      ${DIM}%-21s${RESET}${DIM}│${RESET}\n" "${SCRIPT_DIR:0:21}"
    printf "  ${DIM}├──────────────────────────────────────┤${RESET}\n"
    printf "  ${DIM}│${RESET}  Music dir       ${DIM}%-21s${RESET}${DIM}│${RESET}\n" "${MUSIC_DIR:0:21}"
    printf "  ${DIM}│${RESET}  Tracks          ${YELLOW}%-21s${RESET}${DIM}│${RESET}\n" "$mp3_count"
    printf "  ${DIM}├──────────────────────────────────────┤${RESET}\n"
    printf "  ${DIM}│${RESET}  Groq model      ${DIM}llama-3.3-70b      ${RESET}${DIM}│${RESET}\n"
    printf "  ${DIM}│${RESET}  Terminal        ${DIM}%-21s${RESET}${DIM}│${RESET}\n" "${TERM:0:21}"
    printf "  ${DIM}└──────────────────────────────────────┘${RESET}\n\n"

    info "Available tools:"
    command -v ffplay &>/dev/null && ok "ffplay   (music playback)" || warn "ffplay   not found"
    command -v curl &>/dev/null && ok "curl     (AI API calls)" || warn "curl     not found"
    command -v python3 &>/dev/null && ok "python3  (JSON processing)" || warn "python3  not found"

    pause
}

# ── Farewell ───────────────────────────────────────────────────────────────
farewell() {
    clear
    printf "\n\n"
    div "═" "$CYAN"
    center "${BOLD}$(rainbow_title "  ◈ Thank you for using LiveScript  ")"
    printf "\n"
    center "${DIM}Study hard. Read more. Write more. Pass.${RESET}"
    printf "\n"
    div "═" "$CYAN"
    printf "\n\n"
    exit 0
}

# ── Direct module launch via argument ─────────────────────────────────────
if [[ -n "$1" ]]; then
    case "$1" in
        cannai|ai)    exec bash "$SCRIPT_DIR/cannai.sh" ;;
        mspot|music)  exec bash "$SCRIPT_DIR/mspot.sh" ;;
        *)
            err "Unknown module: $1"
            printf "  Usage: %s [cannai|mspot]\n" "$0"
            exit 1 ;;
    esac
fi

# ── Entry ─────────────────────────────────────────────────────────────────
intro_animation
main_menu
