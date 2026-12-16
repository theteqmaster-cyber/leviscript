#!/usr/bin/env bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  LiveScript Core Library  —  lib/core.sh
#  Shared colors, UI primitives, and helpers for the full LiveScript suite.
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# ── ANSI Color Palette ────────────────────────────────────────────────────
RESET="\033[0m"
BOLD="\033[1m"
DIM="\033[2m"
ITALIC="\033[3m"
UNDERLINE="\033[4m"

# Foreground
BLACK="\033[38;5;0m"
WHITE="\033[38;5;255m"
GRAY="\033[38;5;242m"
LGRAY="\033[38;5;248m"

# Accent neons
CYAN="\033[38;5;51m"
MAGENTA="\033[38;5;201m"
PINK="\033[38;5;205m"
YELLOW="\033[38;5;226m"
GREEN="\033[38;5;118m"
RED="\033[38;5;196m"
ORANGE="\033[38;5;214m"
BLUE="\033[38;5;39m"
PURPLE="\033[38;5;135m"
TEAL="\033[38;5;80m"

# Background
BG_BLACK="\033[48;5;232m"
BG_DARK="\033[48;5;234m"
BG_PANEL="\033[48;5;236m"

# ── Terminal Width ────────────────────────────────────────────────────────
TW=$(tput cols 2>/dev/null || echo 80)

# ── Divider Lines ─────────────────────────────────────────────────────────
div() {
    local char="${1:-━}" color="${2:-$CYAN}"
    local pad
    printf -v pad '%*s' "$TW" ''
    printf "${color}${pad// /$char}${RESET}\n"
}

thin_div() {
    local color="${1:-$GRAY}"
    local pad
    printf -v pad '%*s' "$TW" ''
    printf "${color}${pad// /─}${RESET}\n"
}

# ── Centered Text ─────────────────────────────────────────────────────────
center() {
    local text="$1" color="${2:-$WHITE}"
    local plain
    # Strip ANSI for length calculation
    plain=$(echo -e "$text" | sed 's/\x1b\[[0-9;]*m//g')
    local len=${#plain}
    local pad=$(( (TW - len) / 2 ))
    printf "%${pad}s${color}${text}${RESET}\n"
}

# ── Boxed Header ──────────────────────────────────────────────────────────
box_header() {
    local title="$1" color="${2:-$CYAN}" accent="${3:-$MAGENTA}"
    local inner=$(( TW - 2 ))
    local pad
    printf -v pad '%*s' "$inner" ''
    printf "${color}┏${pad// /━}┓${RESET}\n"
    center "${accent}${BOLD} $title ${RESET}" ""
    printf "${color}┗${pad// /━}┛${RESET}\n"
}

# ── Status Icons ──────────────────────────────────────────────────────────
ok()   { printf "  ${GREEN}✔${RESET}  $*\n"; }
info() { printf "  ${CYAN}◈${RESET}  $*\n"; }
warn() { printf "  ${YELLOW}⚠${RESET}  $*\n"; }
err()  { printf "  ${RED}✘${RESET}  $*\n"; }
prompt_arrow() { printf "  ${MAGENTA}▶${RESET}  "; }

# ── Animated Spinner ──────────────────────────────────────────────────────
SPINNER_PID=""
spinner_start() {
    local msg="${1:-Processing...}"
    local frames=('⣾' '⣽' '⣻' '⢿' '⡿' '⣟' '⣯' '⣷')
    (
        i=0
        while true; do
            printf "\r  ${CYAN}${frames[$((i % 8))]}${RESET}  ${LGRAY}${msg}${RESET}   "
            sleep 0.08
            ((i++))
        done
    ) &
    SPINNER_PID=$!
}

spinner_stop() {
    if [[ -n "$SPINNER_PID" ]]; then
        kill "$SPINNER_PID" 2>/dev/null
        wait "$SPINNER_PID" 2>/dev/null
        SPINNER_PID=""
        printf "\r%*s\r" "$TW" ""
    fi
}

# ── Typewriter effect ─────────────────────────────────────────────────────
typewrite() {
    local text="$1" color="${2:-$CYAN}" delay="${3:-0.02}"
    printf "${color}"
    echo -e "$text" | while IFS= read -r line; do
        for ((i=0; i<${#line}; i++)); do
            printf "%s" "${line:$i:1}"
            sleep "$delay"
        done
        printf "\n"
    done
    printf "${RESET}"
}

# ── Pulsing Title (static rainbow version) ────────────────────────────────
rainbow_title() {
    local text="$1"
    local colors=($RED $ORANGE $YELLOW $GREEN $CYAN $BLUE $PURPLE $MAGENTA)
    local nc=${#colors[@]}
    local i=0
    for ((c=0; c<${#text}; c++)); do
        printf "${colors[$((i % nc))]}${text:$c:1}"
        ((i++))
    done
    printf "${RESET}"
}

# ── Read a keypress ───────────────────────────────────────────────────────
read_key() {
    IFS= read -rsn1 key
    echo "$key"
}

# ── Confirm prompt ────────────────────────────────────────────────────────
confirm() {
    local msg="${1:-Are you sure?}"
    printf "  ${YELLOW}?${RESET}  ${WHITE}${msg}${RESET} ${DIM}[y/N]${RESET} "
    read -r ans
    [[ "$ans" =~ ^[Yy]$ ]]
}

# ── Pause ─────────────────────────────────────────────────────────────────
pause() {
    printf "\n  ${DIM}Press any key to continue...${RESET}"
    read -rsn1
    printf "\n"
}

# ── Clear + print banner line ─────────────────────────────────────────────
ls_banner() {
    clear
    local tag="${1:-LIVESCRIPT}"
    local ver="${2:-v1.0}"
    printf "\n"
    div "═" "$CYAN"
    center "${BOLD}$(rainbow_title "  ◈ $tag  ")${DIM}  $ver${RESET}"
    div "═" "$CYAN"
    printf "\n"
}

# ── Groq API key path ─────────────────────────────────────────────────────
GROQ_API_KEY_FILE="/home/mphatic/Desktop/Cannai/.env"
GROQ_API_KEY=""
load_groq_key() {
    if [[ -f "$GROQ_API_KEY_FILE" ]]; then
        GROQ_API_KEY=$(grep 'GROQ_API_KEY' "$GROQ_API_KEY_FILE" | cut -d'=' -f2 | tr -d '"' | tr -d "'")
    fi
}

# ── Path constants ────────────────────────────────────────────────────────
MUSIC_DIR="/home/mphatic/Music"
VAULT_DIR="/home/mphatic/StudyVault"
NOTAK_DB="/home/mphatic/StudyVault/.metadata/library.db"
CANNAI_DB="/home/mphatic/Desktop/Cannai/cannai.db"
