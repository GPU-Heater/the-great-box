#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# CONFIGURATION: Set the directory path where each JSON file is located.
# Downloads will be saved inside that same JSON file's directory
# (./translate for translation models, ./zim_files for ZIM/StackExchange files).
# ==============================================================================
TRANSLATE_JSON_DIR="./translate"
TRANSLATE_JSON_NAME="download.json"

ZIM_JSON_DIR="./zim_files"
ZIM_JSON_NAME="download.json"

STACK_JSON_DIR="./zim_files"
STACK_JSON_NAME="stack-exchange.json"

if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: 'python3' is required to parse JSON files."
    exit 1
fi

if command -v curl >/dev/null 2>&1; then
    DOWNLOADER="curl"
elif command -v wget >/dev/null 2>&1; then
    DOWNLOADER="wget"
else
    echo "ERROR: Neither 'curl' nor 'wget' was found. Please install one of them."
    exit 1
fi

download_file() {
    local url="$1"
    local dest_dir="$2"
    local rename_to="$3"
    local orig_name
    orig_name="$(basename "$url")"
    local target_name="${rename_to:-$orig_name}"
    local temp_path="${dest_dir}/${orig_name}.part"
    local final_path="${dest_dir}/${target_name}"

    mkdir -p "$dest_dir"

    if [ -f "$final_path" ]; then
        echo "[SKIPPED] Already exists: $final_path"
        return 0
    fi

    echo "------------------------------------------------------------"
    echo "[DOWNLOADING] $url"
    if [ -n "$rename_to" ]; then
        echo "[TARGET]      $final_path (Rename to: $rename_to)"
    else
        echo "[TARGET]      $final_path"
    fi

    if [ "$DOWNLOADER" = "curl" ]; then
        curl -fL --retry 3 --retry-delay 5 -C - -o "$temp_path" "$url"
    else
        wget -c -O "$temp_path" "$url"
    fi

    mv -f "$temp_path" "$final_path"
    echo "[COMPLETED]   $final_path"
}

run_translate_menu() {
    local json_path="${TRANSLATE_JSON_DIR}/${TRANSLATE_JSON_NAME}"
    local out_dir="${TRANSLATE_JSON_DIR}/translate"

    if [ ! -f "$json_path" ]; then
        echo "ERROR: Translate JSON not found at '$json_path'!"
        return 1
    fi

    mapfile -t ITEMS < <(python3 -c '
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
for k, v in data.items():
    print(f"{k}|{v.get(\"langname\", k)}|{v[\"to_english_model\"]}|{v[\"from_english_model\"]}")
' "$json_path")

    echo ""
    echo "=== TRANSLATION MODELS (Dir: $out_dir | No rename) ==="
    local i=1
    for item in "${ITEMS[@]}"; do
        IFS='|' read -r code lang to_url from_url <<< "$item"
        printf "%2d) %-4s - %s\n" "$i" "$code" "$lang"
        ((i++))
    done
    echo " A) Download all"
    echo " 0) Back"
    echo ""
    read -rp "Select items (e.g. 1 3 5 or 1-4 or A): " selection

    [ "$selection" = "0" ] && return 0

    local selected_indices=()
    if [[ "$selection" =~ ^[Aa]$ ]]; then
        for ((idx=0; idx<${#ITEMS[@]}; idx++)); do
            selected_indices+=("$idx")
        done
    else
        selection="${selection//,/ }"
        for token in $selection; do
            if [[ "$token" =~ ^([0-9]+)-([0-9]+)$ ]]; then
                for ((n=${BASH_REMATCH[1]}; n<=${BASH_REMATCH[2]}; n++)); do
                    (( n >= 1 && n <= ${#ITEMS[@]} )) && selected_indices+=("$((n-1))")
                done
            elif [[ "$token" =~ ^[0-9]+$ ]]; then
                (( token >= 1 && token <= ${#ITEMS[@]} )) && selected_indices+=("$((token-1))")
            fi
        done
    fi

    if [ ${#selected_indices[@]} -eq 0 ]; then
        echo "Invalid selection."
        return 1
    fi

    for idx in "${selected_indices[@]}"; do
        IFS='|' read -r code lang to_url from_url <<< "${ITEMS[$idx]}"
        echo ""
        echo ">>> Language pack: $lang ($code)"
        download_file "$to_url" "$out_dir" ""
        download_file "$from_url" "$out_dir" ""
    done
}

process_stack_exchange() {
    local se_path="${STACK_JSON_DIR}/${STACK_JSON_NAME}"
    local out_dir="${STACK_JSON_DIR}/zim_files"

    if [ ! -f "$se_path" ]; then
        echo "ERROR: Stack Exchange JSON not found at '$se_path'!"
        return 1
    fi

    mapfile -t SE_ITEMS < <(python3 -c '
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
for k, v in data.items():
    ren = v.get("rename", "")
    if ren == ".zim":
        ren = f"{k}.zim"
    print(f"{k}|{v.get(\"size\", \"?\")}|{v[\"url\"]}|{ren}")
' "$se_path")

    echo ""
    echo "=== STACK EXCHANGE ARCHIVES (Dir: $out_dir | Sequential + Rename) ==="
    echo "1) Download all Stack Exchange archives sequentially (~46 GB)"
    echo "2) Select individual Stack Exchange archives"
    echo "0) Cancel"
    read -rp "Choice: " se_choice

    local se_indices=()
    if [ "$se_choice" = "1" ]; then
        for ((idx=0; idx<${#SE_ITEMS[@]}; idx++)); do
            se_indices+=("$idx")
        done
    elif [ "$se_choice" = "2" ]; then
        local i=1
        for item in "${SE_ITEMS[@]}"; do
            IFS='|' read -r key size url ren <<< "$item"
            printf "%3d) %-38s (%8s) -> %s\n" "$i" "$key" "$size" "$ren"
            ((i++))
        done
        echo ""
        read -rp "Select items (e.g. 1 5 10-15): " sub_sel
        sub_sel="${sub_sel//,/ }"
        for token in $sub_sel; do
            if [[ "$token" =~ ^([0-9]+)-([0-9]+)$ ]]; then
                for ((n=${BASH_REMATCH[1]}; n<=${BASH_REMATCH[2]}; n++)); do
                    (( n >= 1 && n <= ${#SE_ITEMS[@]} )) && se_indices+=("$((n-1))")
                done
            elif [[ "$token" =~ ^[0-9]+$ ]]; then
                (( token >= 1 && token <= ${#SE_ITEMS[@]} )) && se_indices+=("$((token-1))")
            fi
        done
    else
        return 0
    fi

    for idx in "${se_indices[@]}"; do
        IFS='|' read -r key size url ren <<< "${SE_ITEMS[$idx]}"
        download_file "$url" "$out_dir" "$ren"
    done
}

run_zim_menu() {
    local json_path="${ZIM_JSON_DIR}/${ZIM_JSON_NAME}"
    local out_dir="${ZIM_JSON_DIR}/zim_files"

    if [ ! -f "$json_path" ]; then
        echo "ERROR: ZIM JSON not found at '$json_path'!"
        return 1
    fi

    mapfile -t ZIM_ITEMS < <(python3 -c '
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
for k, v in data.items():
    print(f"{k}|{v.get(\"size\", \"?\")}|{v[\"url\"]}|{v.get(\"rename\", \"\")}")
' "$json_path")

    echo ""
    echo "=== ZIM ARCHIVES (Dir: $out_dir | Sequential + Rename) ==="
    local i=1
    for item in "${ZIM_ITEMS[@]}"; do
        IFS='|' read -r key size url ren <<< "$item"
        if [ "$key" = "stack-exchange" ] || [[ "$url" == *"stack-exchange.json"* ]]; then
            printf "%2d) %-20s (%8s) -> [Single option: stack-exchange.json]\n" "$i" "$key" "$size"
        else
            printf "%2d) %-20s (%8s) -> %s\n" "$i" "$key" "$size" "$ren"
        fi
        ((i++))
    done
    echo " A) Download all"
    echo " 0) Back"
    echo ""
    read -rp "Select items (e.g. 2 3 9 or 1-5 or A): " selection

    [ "$selection" = "0" ] && return 0

    local selected_indices=()
    if [[ "$selection" =~ ^[Aa]$ ]]; then
        for ((idx=0; idx<${#ZIM_ITEMS[@]}; idx++)); do
            selected_indices+=("$idx")
        done
    else
        selection="${selection//,/ }"
        for token in $selection; do
            if [[ "$token" =~ ^([0-9]+)-([0-9]+)$ ]]; then
                for ((n=${BASH_REMATCH[1]}; n<=${BASH_REMATCH[2]}; n++)); do
                    (( n >= 1 && n <= ${#ZIM_ITEMS[@]} )) && selected_indices+=("$((n-1))")
                done
            elif [[ "$token" =~ ^[0-9]+$ ]]; then
                (( token >= 1 && token <= ${#ZIM_ITEMS[@]} )) && selected_indices+=("$((token-1))")
            fi
        done
    fi

    if [ ${#selected_indices[@]} -eq 0 ]; then
        echo "Invalid selection."
        return 1
    fi

    for idx in "${selected_indices[@]}"; do
        IFS='|' read -r key size url ren <<< "${ZIM_ITEMS[$idx]}"
        if [ "$key" = "stack-exchange" ] || [[ "$url" == *"stack-exchange.json"* ]]; then
            process_stack_exchange
        else
            download_file "$url" "$out_dir" "$ren"
        fi
    done
}

while true; do
    echo ""
    echo "=========================================="
    echo "      SELECTIVE FILE DOWNLOADER TOOL      "
    echo "=========================================="
    echo "1) Translation Models ($TRANSLATE_JSON_DIR/$TRANSLATE_JSON_NAME -> $TRANSLATE_JSON_DIR/translate)"
    echo "2) ZIM Archives ($ZIM_JSON_DIR/$ZIM_JSON_NAME -> $ZIM_JSON_DIR/zim_files)"
    echo "3) Stack Exchange Archives ($STACK_JSON_DIR/$STACK_JSON_NAME -> $STACK_JSON_DIR/zim_files)"
    echo "0) Exit"
    echo "=========================================="
    read -rp "Select category: " main_choice

    case "$main_choice" in
        1) run_translate_menu ;;
        2) run_zim_menu ;;
        3) process_stack_exchange ;;
        0) echo "Exiting."; exit 0 ;;
        *) echo "Invalid choice!" ;;
    esac
done