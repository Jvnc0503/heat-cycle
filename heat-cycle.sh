#!/usr/bin/env bash
set -euo pipefail

# --- Configuration ---
CYCLES=5              # Number of hot/cool cycles
HEAT_SECONDS=120      # 2 minutes under load
COOL_SECONDS=120      # 2 minutes idle cooldown
MPRIME_DIR="${HOME}/.local/share/mprime"

# --- Cleanup child processes on exit / Ctrl+C ---
MPRIME_PID=""
VKMARK_PID=""

cleanup() {
    if [[ -n "$MPRIME_PID" ]] && kill -0 "$MPRIME_PID" 2>/dev/null; then
        kill "$MPRIME_PID" 2>/dev/null || true
    fi
    if [[ -n "$VKMARK_PID" ]] && kill -0 "$VKMARK_PID" 2>/dev/null; then
        kill "$VKMARK_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

# --- Mode Selection (CLI arg or interactive menu) ---
MODE="${1:-}"
if [[ -z "$MODE" ]]; then
    echo "Select PTM7950 heat-cycling target:"
    echo "  1) CPU only (mprime - Small FFTs)"
    echo "  2) GPU only (vkmark - immediate mode)"
    echo "  3) Both CPU + GPU"
    read -rp "Enter choice [1-3]: " choice
    case "$choice" in
        1) MODE="cpu" ;;
        2) MODE="gpu" ;;
        3) MODE="both" ;;
        *) echo "Invalid choice. Exiting."; exit 1 ;;
    esac
fi

MODE="${MODE,,}" # lowercase
if [[ "$MODE" != "cpu" && "$MODE" != "gpu" && "$MODE" != "both" ]]; then
    echo "Usage: $0 [cpu|gpu|both]"
    exit 1
fi

# --- Dependency Checks ---
MISSING_DEPS=()

if ! command -v sensors >/dev/null 2>&1; then
    MISSING_DEPS+=("lm-sensors (install: sudo apt install lm-sensors)")
fi

if [[ "$MODE" == "cpu" || "$MODE" == "both" ]]; then
    if [[ -x "${MPRIME_DIR}/mprime" ]]; then
        MPRIME_BIN="${MPRIME_DIR}/mprime"
    elif command -v mprime >/dev/null 2>&1; then
        MPRIME_BIN="$(command -v mprime)"
        MPRIME_DIR="$(dirname "$MPRIME_BIN")"
    else
        MISSING_DEPS+=("mprime (run ./install_mprime.sh)")
    fi
fi

if [[ "$MODE" == "gpu" || "$MODE" == "both" ]]; then
    if ! command -v vkmark >/dev/null 2>&1; then
        MISSING_DEPS+=("vkmark (install: sudo apt install vkmark)")
    fi
fi

if (( ${#MISSING_DEPS[@]} > 0 )); then
    echo "Error: Missing required dependencies for mode '${MODE^^}':"
    for dep in "${MISSING_DEPS[@]}"; do
        echo "  - $dep"
    done
    exit 1
fi

# --- Temperature Helpers ---
get_cpu_temp() {
    sensors | awk '/Tctl:|Package id 0:/ {print $2; exit}' || echo "N/A"
}

get_gpu_temp() {
    sensors | awk '/edge:|junction:/ {print $2; exit}' || echo "N/A"
}

show_temps() {
    case "$MODE" in
        cpu)  echo "CPU: $(get_cpu_temp)" ;;
        gpu)  echo "GPU: $(get_gpu_temp)" ;;
        both) echo "CPU: $(get_cpu_temp) | GPU: $(get_gpu_temp)" ;;
    esac
}

# --- Heat Run Helper ---
run_heat_phase() {
    MPRIME_PID=""
    VKMARK_PID=""

    if [[ "$MODE" == "cpu" || "$MODE" == "both" ]]; then
        # Run from MPRIME_DIR so mprime picks up prime.txt and local.txt
        (cd "$MPRIME_DIR" && exec timeout --signal=TERM "${HEAT_SECONDS}s" "$MPRIME_BIN" -t >/dev/null 2>&1) &
        MPRIME_PID=$!
    fi

    if [[ "$MODE" == "gpu" || "$MODE" == "both" ]]; then
        timeout --signal=TERM "${HEAT_SECONDS}s" vkmark --present-mode immediate --run-forever >/dev/null 2>&1 &
        VKMARK_PID=$!
    fi

    wait || true
    MPRIME_PID=""
    VKMARK_PID=""
}

# --- Main Loop ---
echo "Starting PTM7950 heat cycling [Mode: ${MODE^^}]: ${CYCLES} cycles (${HEAT_SECONDS}s heat / ${COOL_SECONDS}s cool)"
echo "Initial Temps -> $(show_temps)"
echo "--------------------------------------------------"

for ((i = 1; i <= CYCLES; i++)); do
    echo "[Cycle $i/$CYCLES] Heating up... ($(show_temps))"
    run_heat_phase
    echo "[Cycle $i/$CYCLES] Load finished. Post-load -> $(show_temps)"

    if (( i < CYCLES )); then
        echo "[Cycle $i/$CYCLES] Cooling down for ${COOL_SECONDS}s..."
        sleep "$COOL_SECONDS"
        echo "[Cycle $i/$CYCLES] Cooldown finished. -> $(show_temps)"
    fi
    echo "--------------------------------------------------"
done

echo "Heat cycling complete! Final Temps -> $(show_temps)"
