#!/usr/bin/env bash
set -euo pipefail
if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <workdir>" >&2
  exit 2
fi
WORKDIR="$1"
mkdir -p "${WORKDIR}"
LOG="${WORKDIR}/swap-setup.log"
SWAP_BASE="/swapfile"
SWAP_EXTRA="/swapfile-ace3-build"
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
need_kb=$((target_kb - swap_total_kb))
need_mb=$(((need_kb + 1023) / 1024))
reserve_kb=$((4 * 1024 * 1024))
avail_kb="$(df -Pk / | awk 'NR==2 {print $4}')"
if [[ "${avail_kb}" -lt $((need_kb + reserve_kb)) ]]; then
  log "WARNING: insufficient root filesystem space (avail=${avail_kb} kB, need=$((need_kb + reserve_kb)) kB); continuing without extra swap"
  exit 0
fi

swap_target="${SWAP_BASE}"
active_swap_names="$(swapon --show=NAME --noheadings 2>/dev/null || true)"
if [[ -e "${SWAP_BASE}" ]]; then
  if printf '%s\n' "${active_swap_names}" | grep -qx "${SWAP_BASE}"; then
    swap_target="${SWAP_EXTRA}"
    log "Swap file ${SWAP_BASE} is already active (${swap_total_kb} kB total); creating supplementary swap file ${SWAP_EXTRA}"
  else
    log "Removing stale swap file ${SWAP_BASE}"
    rm -f "${SWAP_BASE}"
  fi
fi
if [[ "${swap_target}" == "${SWAP_EXTRA}" && -e "${SWAP_EXTRA}" ]]; then
  if printf '%s\n' "${active_swap_names}" | grep -qx "${SWAP_EXTRA}"; then
    log "Supplementary swap file ${SWAP_EXTRA} is already active; skipping"
    exit 0
  fi
  log "Removing stale supplementary swap file ${SWAP_EXTRA}"
  rm -f "${SWAP_EXTRA}"
fi

log "Creating ${need_mb} MiB swap file at ${swap_target} (existing=${swap_total_kb} kB, target=${target_kb} kB)"
if ! fallocate -l "${need_mb}M" "${swap_target}" 2>>"${LOG}"; then
  log "fallocate failed; falling back to dd"
  if ! dd if=/dev/zero of="${swap_target}" bs=1M count="${need_mb}" status=progress 2>>"${LOG}"; then
    log "WARNING: failed to allocate swap file; continuing without extra swap"
    rm -f "${swap_target}"
    exit 0
  fi
fi
chmod 600 "${swap_target}"
if ! mkswap "${swap_target}" >>"${LOG}" 2>&1; then
  log "WARNING: mkswap failed; continuing without extra swap"
  rm -f "${swap_target}"
  exit 0
fi
if ! swapon "${swap_target}" >>"${LOG}" 2>&1; then
  log "WARNING: swapon failed; continuing without extra swap"
  rm -f "${swap_target}"
  exit 0
fi

log "--- swap after setup ---"
swapon --show --bytes | tee -a "${LOG}"
log "--- memory after setup ---"
free -m | tee -a "${LOG}"
swap_total_after_kb="$(awk '/^SwapTotal:/{print $2}' /proc/meminfo)"
if [[ "${swap_total_after_kb}" -lt "${target_kb}" ]]; then
  log "WARNING: swap total after setup (${swap_total_after_kb} kB) is still below target (${target_kb} kB)"
else
  log "Swap total after setup meets target (${swap_total_after_kb} kB >= ${target_kb} kB)"
fi
log "Build swap setup completed"
