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
production_commit="$(jq -er '.production.commit' "${SUKISU_LOCK}")"
tracking_commit="$(jq -er '.tracking.last_seen_commit' "${SUKISU_LOCK}")"

check_commit kernel LineageOS/android_kernel_oneplus_sm8550 "${kernel_commit}"
check_commit device LineageOS/android_device_oneplus_astonc "${device_commit}"
check_commit common LineageOS/android_device_oneplus_sm8550-common "${common_commit}"
check_commit devicetrees LineageOS/android_kernel_oneplus_sm8550-devicetrees "${devicetrees_commit}"
check_commit modules LineageOS/android_kernel_oneplus_sm8550-modules "${modules_commit}"
check_commit sukisu SukiSU-Nova/SukiSU-Nova "${sukisu_commit}"
check_commit anykernel3 osm0sis/AnyKernel3 "${anykernel_commit}"
check_commit sukisu-production SukiSU-Nova/SukiSU-Nova "${production_commit}"
check_commit sukisu-tracking-baseline SukiSU-Nova/SukiSU-Nova "${tracking_commit}"

production_branch="$(jq -er '.production.branch' "${SUKISU_LOCK}")"
locked_branch="$(jq -er '.sukisu.branch' "${LOCK}")"
if [[ "${production_branch}" != "builtin-new" || "${locked_branch}" != "${production_branch}" ]]; then
  echo "::error::Production SukiSU source must remain the locked builtin-new branch"
  exit 1
fi
if [[ "${production_commit}" != "${sukisu_commit}" ]]; then
  echo "::error::SukiSU production pin differs between dependency locks"
  exit 1
fi

susfs_status="$(jq -er '.susfs.status' "${LOCK}")"
if [[ "${susfs_status}" != "blocked" && "${susfs_status}" != "verified" ]]; then
  echo "::error::Unsupported SUSFS dependency status: ${susfs_status}"
  exit 1
fi

clang_status="$(jq -er '.clang.status' "${LOCK}")"
if [[ "${clang_status}" != "blocked" && "${clang_status}" != "verified" ]]; then
  echo "::error::Unsupported Clang dependency status: ${clang_status}"
  exit 1
fi

build_enabled="$(jq -r '.build_enabled' "${LOCK}")"
if [[ "${build_enabled}" != "false" && "${build_enabled}" != "true" ]]; then
  echo "::error::build_enabled must be a boolean"
  exit 1
fi
if [[ "${build_enabled}" == "true" && ( "${susfs_status}" != "verified" || "${clang_status}" != "verified" ) ]]; then
  echo "::error::Formal build requires verified SUSFS and Clang locks"
  exit 1
fi

echo "Dependency preflight passed for locked commits; upstream branch movement does not invalidate pins."
