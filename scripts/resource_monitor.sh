#!/usr/bin/env bash
set -uo pipefail

if [[ "$#" -lt 1 ]]; then
  echo "Usage: $0 <logfile> [interval-seconds] [watch-dir]" >&2
  exit 2
fi

logfile="$1"
interval="${2:-10}"
watch_dir="${3:-/}"
mkdir -p "$(dirname "${logfile}")"

while true; do
  {
    echo "=== $(date -u +%FT%TZ) ==="
    uptime
    free -m
    swapon --show --bytes 2>/dev/null || true
    df -h "${watch_dir}" / 2>/dev/null || true
    echo "-- top memory processes --"
    ps -eo pid,ppid,rss,vsz,pmem,comm --sort=-rss 2>/dev/null | head -n 12 || true
    if [[ -r /sys/fs/cgroup/memory.current ]]; then
      echo "cgroup.memory.current=$(cat /sys/fs/cgroup/memory.current 2>/dev/null || true)"
      echo "cgroup.memory.max=$(cat /sys/fs/cgroup/memory.max 2>/dev/null || true)"
      echo "cgroup.memory.swap.current=$(cat /sys/fs/cgroup/memory.swap.current 2>/dev/null || true)"
    fi
    echo
  } >> "${logfile}" 2>&1
  sleep "${interval}"
done