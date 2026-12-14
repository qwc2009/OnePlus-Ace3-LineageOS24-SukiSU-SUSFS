#!/usr/bin/env bash
set -euo pipefail

# Preparation helper only. It intentionally refuses to run until the SUSFS patch,
# exact Clang prebuilt, and build-enabled lock are all verified.

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
LOCK="$ROOT/locks/dependencies.json"
WORKDIR=${1:-"$ROOT/.build-work"}

if [[ $(jq -r '.build_enabled' "$LOCK") != true ]]; then
  echo "::notice::No source preparation or build is started because build_enabled=false."
  exit 78
fi

if [[ $(jq -r '.susfs.status' "$LOCK") != "verified" ]]; then
  echo "::error::SUSFS is not verified"
  exit 1
fi
if [[ $(jq -r '.clang.status' "$LOCK") != "verified" ]]; then
  echo "::error::Clang is not verified"
  exit 1
fi

mkdir -p "$WORKDIR"
clone_locked() {
  local destination=$1
  local repository=$2
  local commit=$3
  mkdir -p "$(dirname "$WORKDIR/$destination")"
  git -C "$WORKDIR" clone --filter=blob:none --no-checkout "$repository" "$destination"
  git -C "$WORKDIR/$destination" fetch --no-tags --depth=1 origin "$commit"
  git -C "$WORKDIR/$destination" checkout --detach "$commit"
  test "$(git -C "$WORKDIR/$destination" rev-parse HEAD)" = "$commit"
}

clone_locked kernel https://github.com/LineageOS/android_kernel_oneplus_sm8550 \
  "$(jq -er '.kernel.commit' "$LOCK")"
clone_locked device/astonc https://github.com/LineageOS/android_device_oneplus_astonc \
  "$(jq -er '.device.commit' "$LOCK")"
clone_locked device/common https://github.com/LineageOS/android_device_oneplus_sm8550-common \
  "$(jq -er '.common.commit' "$LOCK")"
clone_locked kernel/devicetrees https://github.com/LineageOS/android_kernel_oneplus_sm8550-devicetrees \
  "$(jq -er '.devicetrees.commit' "$LOCK")"
clone_locked kernel/modules https://github.com/LineageOS/android_kernel_oneplus_sm8550-modules \
  "$(jq -er '.modules.commit' "$LOCK")"
clone_locked SukiSU-Nova https://github.com/SukiSU-Nova/SukiSU-Nova \
  "$(jq -er '.sukisu.commit' "$LOCK")"

# SukiSU builtin integration is applied from the pinned source through setup.sh
# only after SUSFS compatibility and the exact kernel context are independently
# verified. This helper intentionally stops before that integration today.
echo "::error::Kernel integration is not enabled in this preparation script."
exit 1
