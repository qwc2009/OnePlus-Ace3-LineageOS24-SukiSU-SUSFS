#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <workdir>" >&2
  exit 2
fi

WORKDIR="$1"
mkdir -p "${WORKDIR}"
LOG="${WORKDIR}/swap-setup.log"
SWAP_FILE="/swapfile"
SWAP_SIZE_GB="${SWAP_SIZE_GB:-8}"

log() {
  printf '%s\n' "$*" | tee -a "${LOG}"
}

: > "${LOG}"
chmod 644 "${LOG}"

log "== Build swap setup =="
log "timestamp_utc=$(date -u +%FT%TZ)"
log "requested_swap_size_gb=${SWAP_SIZE_GB}"
log "--- initial memory ---"
free -m | tee -a "${LOG}"
log "--- initial swap ---"
swapon --show --bytes 2>/dev/null | tee -a "${LOG}" || true
log "--- initial disk ---"
df -h / "${WORKDIR}" | tee -a "${LOG}"

if ! [[ "${SWAP_SIZE_GB}" =~ ^[0-9]+$ ]] || [[ "${SWAP_SIZE_GB}" -lt 1 || "${SWAP_SIZE_GB}" -gt 32 ]]; then
  log "WARNING: invalid SWAP_SIZE_GB=${SWAP_SIZE_GB}; skipping swap setup"
  exit 0
fi

swap_total_kb="$(awk '/^SwapTotal:/{print $2}' /proc/meminfo)"
target_kb=$((SWAP_SIZE_GB * 1024 * 1024))
if [[ "${swap_total_kb}" -ge "${target_kb}" ]]; then
  log "Existing swap (${swap_total_kb} kB) already meets target (${target_kb} kB); skipping"
  exit 0
fi

if ! command -v mkswap >/dev/null 2>&1 || ! command -v swapon >/dev/null 2>&1; then
  log "WARNING: mkswap/swapon not available; continuing without extra swap"
  exit 0
fi

avail_kb="$(df -Pk / | awk 'NR==2 {print $4}')"
reserve_kb=$((4 * 1024 * 1024))
if [[ "${avail_kb}" -lt $((target_kb + reserve_kb)) ]]; then
  log "WARNING: insufficient root filesystem space (avail=${avail_kb} kB, need=$((target_kb + reserve_kb)) kB); continuing without extra swap"
  exit 0
fi

if [[ -e "${SWAP_FILE}" ]]; then
  if swapon --show=NAME --noheadings 2>/dev/null | grep -qx "${SWAP_FILE}"; then
    log "Swap file ${SWAP_FILE} is already active; skipping creation"
    exit 0
  fi
  log "Removing stale swap file ${SWAP_FILE}"
  rm -f "${SWAP_FILE}"
fi

log "Creating ${SWAP_SIZE_GB} GiB swap file at ${SWAP_FILE}"
if ! fallocate -l "${SWAP_SIZE_GB}G" "${SWAP_FILE}" 2>>"${LOG}"; then
  log "fallocate failed; falling back to dd"
  if ! dd if=/dev/zero of="${SWAP_FILE}" bs=1M count=$((SWAP_SIZE_GB * 1024)) status=progress 2>>"${LOG}"; then
    log "WARNING: failed to allocate swap file; continuing without extra swap"
    rm -f "${SWAP_FILE}"
    exit 0
  fi
fi
chmod 600 "${SWAP_FILE}"
if ! mkswap "${SWAP_FILE}" >>"${LOG}" 2>&1; then
  log "WARNING: mkswap failed; continuing without extra swap"
  rm -f "${SWAP_FILE}"
  exit 0
fi
if ! swapon "${SWAP_FILE}" >>"${LOG}" 2>&1; then
  log "WARNING: swapon failed; continuing without extra swap"
  rm -f "${SWAP_FILE}"
  exit 0
fi

log "--- swap after setup ---"
swapon --show --bytes | tee -a "${LOG}"
log "--- memory after setup ---"
free -m | tee -a "${LOG}"
log "Build swap setup completed"
chmod 644 "${LOG}" 2>/dev/null || true