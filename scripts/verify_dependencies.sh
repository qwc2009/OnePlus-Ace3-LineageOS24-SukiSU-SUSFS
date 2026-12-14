#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${ROOT}/locks/dependencies.json"
SUKISU_LOCK="${ROOT}/locks/sukisu.json"

if ! command -v gh >/dev/null 2>&1; then
  echo "::error::gh CLI is required"
  exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "::error::jq is required"
  exit 2
fi

check_commit() {
  local name="$1"
  local repository="$2"
  local expected="$3"
  local actual
  actual="$(gh api "repos/${repository}/commits/${expected}" --jq '.sha')"
  if [[ "${actual}" != "${expected}" ]]; then
    echo "::error::${name} commit mismatch: expected ${expected}, got ${actual}"
    exit 1
  fi
  printf '%s\t%s\t%s\n' "${name}" "${repository}" "${actual}"
}

kernel_commit="$(jq -er '.kernel.commit' "${LOCK}")"
device_commit="$(jq -er '.device.commit' "${LOCK}")"
common_commit="$(jq -er '.common.commit' "${LOCK}")"
devicetrees_commit="$(jq -er '.devicetrees.commit' "${LOCK}")"
modules_commit="$(jq -er '.modules.commit' "${LOCK}")"
sukisu_commit="$(jq -er '.sukisu.commit' "${LOCK}")"
anykernel_commit="$(jq -er '.anykernel3.commit' "${LOCK}")"

check_commit kernel LineageOS/android_kernel_oneplus_sm8550 "${kernel_commit}"
check_commit device LineageOS/android_device_oneplus_astonc "${device_commit}"
check_commit common LineageOS/android_device_oneplus_sm8550-common "${common_commit}"
check_commit devicetrees LineageOS/android_kernel_oneplus_sm8550-devicetrees "${devicetrees_commit}"
check_commit modules LineageOS/android_kernel_oneplus_sm8550-modules "${modules_commit}"
check_commit sukisu SukiSU-Nova/SukiSU-Nova "${sukisu_commit}"
check_commit anykernel3 osm0sis/AnyKernel3 "${anykernel_commit}"

branch_sha="$(gh api repos/SukiSU-Nova/SukiSU-Nova/git/ref/heads/builtin-new --jq '.object.sha')"
production_sha="$(jq -er '.production.commit' "${SUKISU_LOCK}")"
if [[ "${branch_sha}" != "${production_sha}" ]]; then
  echo "::error::builtin-new moved: expected ${production_sha}, got ${branch_sha}"
  exit 1
fi

builtin_sha="$(gh api repos/SukiSU-Nova/SukiSU-Nova/git/ref/heads/builtin --jq '.object.sha')"
tracking_sha="$(jq -er '.tracking.last_seen_commit' "${SUKISU_LOCK}")"
if [[ "${builtin_sha}" != "${tracking_sha}" ]]; then
  echo "::error::builtin tracking baseline changed: expected ${tracking_sha}, got ${builtin_sha}"
  exit 1
fi

susfs_status="$(jq -er '.susfs.status' "${LOCK}")"
if [[ "${susfs_status}" != "blocked" ]]; then
  echo "::error::SUSFS lock must remain blocked until an official source, patch SHA and 5.15.227 applicability are verified"
  exit 1
fi

clang_status="$(jq -er '.clang.status' "${LOCK}")"
if [[ "${clang_status}" != "blocked" ]]; then
  echo "::error::Clang lock must remain blocked until the exact prebuilt source and binary digest are verified"
  exit 1
fi

build_enabled="$(jq -r '.build_enabled' "${LOCK}")"
if [[ "${build_enabled}" != "false" ]]; then
  echo "::error::Formal build is not enabled"
  exit 1
fi

echo "Dependency preflight passed for source locks; build remains disabled."
