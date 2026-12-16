#!/usr/bin/env bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
#  LiveScript — CANNAI  Terminal AI Module
#  Groq-powered AI assistant  ·  mirrors Cannai web app logic
#  Usage: ./cannai.sh
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/core.sh"

# ── Constants ─────────────────────────────────────────────────────────────
GROQ_URL="https://api.groq.com/openai/v1/chat/completions"
DEFAULT_MODEL="llama-3.3-70b-versatile"
CONVO_HISTORY=()   # flat pairs: role|content
SESSION_TOKENS=0

# ── Load API key ──────────────────────────────────────────────────────────
load_groq_key
if [[ -z "$GROQ_API_KEY" ]]; then
    err "GROQ_API_KEY not found in $GROQ_API_KEY_FILE"
    err "Set it with: echo 'GROQ_API_KEY=your_key' >> $GROQ_API_KEY_FILE"
    exit 1
fi

# ── MODELS ────────────────────────────────────────────────────────────────
MODELS=(
    "llama-3.3-70b-versatile"
    "llama-3.1-8b-instant"
    "gemma2-9b-it"
    "mixtral-8x7b-32768"
    "llama-guard-3-8b"
)
CURRENT_MODEL="$DEFAULT_MODEL"

# ── System prompt ─────────────────────────────────────────────────────────
SYSTEM_PROMPT="You are Cannai, an intelligent AI assistant integrated into the LiveScript terminal suite. You help students study, understand concepts, and solve problems.
Respond using clear paragraphs and bulleted or numbered lists (use '*' or '-' or numbers for lists). Avoid writing single continuous blocks of text.
Keep your sentences relatively concise—avoid overly long, rambling sentences, but ensure they are descriptive enough to remain highly informative.
Use standard capitalization and punctuation. Since this is a terminal environment, avoid heavy markdown, but paragraphs, bold headers, and lists are highly encouraged."

# ── Build JSON messages array ─────────────────────────────────────────────
build_messages_json() {
    local json="["
    local first=true

    # System prompt
    json+=$(printf '{"role":"system","content":%s}' "$(echo -n "$SYSTEM_PROMPT" | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read()))')")
    first=false

    # History
    for ((i=0; i<${#CONVO_HISTORY[@]}; i+=2)); do
        local role="${CONVO_HISTORY[$i]}"
        local content="${CONVO_HISTORY[$((i+1))]}"
        json+=","
        json+=$(printf '{"role":%s,"content":%s}' \
            "$(echo -n "$role" | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read()))')" \
            "$(echo -n "$content" | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read()))')")
    done

    json+="]"
    echo "$json"
}

# ── Stream response from Groq ─────────────────────────────────────────────
ask_groq() {
    local user_msg="$1"
    CONVO_HISTORY+=("user" "$user_msg")

    local messages
    messages=$(build_messages_json)

    local payload
    payload=$(python3 -c "
import json, sys
data = {
    'model': sys.argv[1],
    'messages': json.loads(sys.argv[2]),
    'stream': True,
    'max_tokens': 2048
}
print(json.dumps(data))
" "$CURRENT_MODEL" "$messages")

    printf "\n  ${CYAN}◈${RESET}  ${BOLD}${WHITE}Cannai${RESET}  ${DIM}($CURRENT_MODEL)${RESET}\n"
    thin_div "$GRAY"
    printf "  "

    local tmp_res; tmp_res=$(mktemp)

    curl -s -N "$GROQ_URL" \
        -H "Authorization: Bearer $GROQ_API_KEY" \
        -H "Content-Type: application/json" \
        -d "$payload" 2>/dev/null | python3 -c '
import sys, json
full_response = []
temp_file = sys.argv[1]
error_occurred = False

for line in sys.stdin:
    line_stripped = line.strip()
    if not line_stripped:
        continue
    if line_stripped.startswith("data: "):
        data = line_stripped[6:].strip()
        if data == "[DONE]":
            break
        try:
            d = json.loads(data)
            t = d["choices"][0]["delta"].get("content", "")
            if t:
                sys.stdout.write(t)
                sys.stdout.flush()
                full_response.append(t)
        except Exception:
            pass
    else:
        # Might be a direct JSON error response
        try:
            d = json.loads(line_stripped)
            if "error" in d:
                err_msg = d["error"].get("message", "Unknown error")
                sys.stdout.write(f"\nError from Groq API: {err_msg}\n")
                error_occurred = True
        except Exception:
            pass

if not error_occurred:
    with open(temp_file, "w") as f:
        f.write("".join(full_response))
' "$tmp_res"

    local full_response; full_response=$(cat "$tmp_res")
    rm -f "$tmp_res"

    printf "\n"
    thin_div "$GRAY"

    # Save to history
    CONVO_HISTORY+=("assistant" "$full_response")
    ((SESSION_TOKENS += ${#user_msg} / 4 + ${#full_response} / 4))
}

# ── Model selector ────────────────────────────────────────────────────────
select_model() {
    ls_banner "CANNAI · MODEL SELECT" "v1.0"
    info "Available models:"
    printf "\n"
    for i in "${!MODELS[@]}"; do
        local marker="  "
        if [[ "${MODELS[$i]}" == "$CURRENT_MODEL" ]]; then
            marker="${GREEN}▶${RESET}"
        fi
        printf "  ${GRAY}[${RESET}${CYAN}%d${RESET}${GRAY}]${RESET}  $marker  ${WHITE}%s${RESET}\n" "$((i+1))" "${MODELS[$i]}"
    done
    printf "\n"
    prompt_arrow
    read -r choice
    if [[ "$choice" =~ ^[1-9][0-9]*$ ]] && (( choice >= 1 && choice <= ${#MODELS[@]} )); then
        CURRENT_MODEL="${MODELS[$((choice-1))]}"
        ok "Model set to: ${CYAN}$CURRENT_MODEL${RESET}"
        sleep 1
    else
        warn "Invalid choice, keeping: $CURRENT_MODEL"
        sleep 1
    fi
}

# ── Context / history viewer ──────────────────────────────────────────────
show_history() {
    ls_banner "CANNAI · CHAT HISTORY" "v1.0"
    if [[ ${#CONVO_HISTORY[@]} -eq 0 ]]; then
        center "${DIM}No messages yet in this session${RESET}"
    else
        local total=$(( ${#CONVO_HISTORY[@]} / 2 ))
        info "Messages in session: ${CYAN}$total${RESET}  |  Est. tokens: ${CYAN}~$SESSION_TOKENS${RESET}"
        printf "\n"
        for ((i=0; i<${#CONVO_HISTORY[@]}; i+=2)); do
            local role="${CONVO_HISTORY[$i]}"
            local content="${CONVO_HISTORY[$((i+1))]}"
            if [[ "$role" == "user" ]]; then
                printf "  ${MAGENTA}${BOLD}YOU${RESET}   ${DIM}»${RESET}\n"
            else
                printf "  ${CYAN}${BOLD}AI${RESET}    ${DIM}»${RESET}\n"
            fi
            echo "$content" | fold -s -w $(( TW - 8 )) | while IFS= read -r l; do
                printf "         ${LGRAY}%s${RESET}\n" "$l"
            done
            printf "\n"
        done
    fi
    pause
}

# ── Clear current session ─────────────────────────────────────────────────
clear_session() {
    CONVO_HISTORY=()
    SESSION_TOKENS=0
    ok "Session cleared."
    sleep 1
}

# ── Main chat loop ────────────────────────────────────────────────────────
chat_loop() {
    ls_banner "CANNAI · AI TERMINAL" "v1.0"
    info "Model: ${CYAN}$CURRENT_MODEL${RESET}"
    info "Type your message and press ${BOLD}Enter${RESET}.  Commands: ${DIM}:quit  :model  :history  :clear${RESET}"
    printf "\n"
    thin_div

    while true; do
        printf "\n  ${MAGENTA}${BOLD}YOU${RESET}  ${DIM}›${RESET} "
        IFS= read -r user_input

        [[ -z "$user_input" ]] && continue

        case "$user_input" in
            :quit|:q|:exit)
                ok "Exiting Cannai. Stay sharp."; sleep 1; break ;;
            :model|:m)
                select_model
                ls_banner "CANNAI · AI TERMINAL" "v1.0"
                info "Model: ${CYAN}$CURRENT_MODEL${RESET}"
                thin_div ;;
            :history|:h)
                show_history
                ls_banner "CANNAI · AI TERMINAL" "v1.0"
                thin_div ;;
            :clear|:c)
                clear_session
                ls_banner "CANNAI · AI TERMINAL" "v1.0"
                thin_div ;;
            :help)
                printf "\n"
                info "${CYAN}:model${RESET}    — Switch AI model"
                info "${CYAN}:history${RESET}  — View chat history"
                info "${CYAN}:clear${RESET}    — Clear this session"
                info "${CYAN}:quit${RESET}     — Exit Cannai" ;;
            *)
                ask_groq "$user_input" ;;
        esac
    done
}

# ── Entry ─────────────────────────────────────────────────────────────────
chat_loop
