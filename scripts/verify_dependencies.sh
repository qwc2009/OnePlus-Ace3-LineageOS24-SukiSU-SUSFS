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

require_string() {
  local expression="$1"
  local label="$2"
  if ! jq -e "${expression} | type == \"string\" and length > 0" "${LOCK}" >/dev/null; then
    echo "::error::${label} must be a non-empty string"
    exit 1
  fi
}

require_sha() {
  local expression="$1"
  local label="$2"
  if ! jq -e "${expression} | type == \"string\" and test(\"^[0-9a-f]{40}$\")" "${LOCK}" >/dev/null; then
    echo "::error::${label} must be a full 40-character Commit SHA"
    exit 1
  fi
}

require_sha256() {
  local expression="$1"
  local label="$2"
  if ! jq -e "${expression} | type == \"string\" and test(\"^[0-9a-f]{64}$\")" "${LOCK}" >/dev/null; then
    echo "::error::${label} must be a 64-character SHA-256 digest"
    exit 1
  fi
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
check_commit lineage-manifest LineageOS/android \
  "$(jq -er '.clang.lineage_manifest_commit' "${LOCK}")"
check_commit lineage-soong LineageOS/android_build_soong \
  "$(jq -er '.clang.soong_commit' "${LOCK}")"
check_commit lineage-build LineageOS/android_vendor_lineage \
  "$(jq -er '.clang.lineage_build_commit' "${LOCK}")"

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
susfs_field_status="pending"
if [[ "${susfs_status}" == "verified" ]]; then
  susfs_field_status="verified"
fi
for field in official_repository_reference patch_commit patch_path patch_sha256; do
  if [[ "$(jq -er ".susfs.${field}_status" "${LOCK}")" != "${susfs_field_status}" ]]; then
    echo "::error::SUSFS ${field} status must be ${susfs_field_status}"
    exit 1
  fi
done
if [[ "$(jq -er '.susfs.integration_status' "${LOCK}")" != "${susfs_status}" ||
  "$(jq -er '.susfs.target_kernel_version' "${LOCK}")" != "$(jq -er '.kernel.version' "${LOCK}")" ||
  "$(jq -er '.susfs.integration_script' "${LOCK}")" != "scripts/integrate_susfs.sh" ||
  ! -f "${ROOT}/scripts/integrate_susfs.sh" ]]; then
  echo "::error::SUSFS integration metadata does not match the locked kernel or integration script"
  exit 1
fi
susfs_repository="$(jq -er '.susfs.official_repository' "${LOCK}")"
if [[ "${susfs_repository}" != "https://gitlab.com/simonpunk/susfs4ksu" ]]; then
  echo "::error::SUSFS must use the declared official GitLab repository"
  exit 1
fi
for config in CONFIG_KSU=y CONFIG_KSU_SUSFS=y CONFIG_KSU_SUSFS_INLINE_HOOK=y; do
  if ! jq -e --arg config "${config}" '.susfs.required_configuration | index($config) != null' "${LOCK}" >/dev/null; then
    echo "::error::Required SukiSU/SUSFS configuration is missing: ${config}"
    exit 1
  fi
done
if [[ "${susfs_status}" == "blocked" ]]; then
  require_string '.susfs.reason' "blocked SUSFS reason"
  for field in official_repository_reference patch_commit patch_path patch_sha256 validated_kernel validation_log; do
    if [[ "$(jq -r ".susfs.${field} == null" "${LOCK}")" != "true" ]]; then
      echo "::error::Blocked SUSFS dependency must leave ${field} unset"
      exit 1
    fi
  done
  if [[ "$(jq -r '.susfs.candidate != null' "${LOCK}")" == "true" ]]; then
    require_string '.susfs.candidate.reference' "SUSFS candidate reference"
    require_sha '.susfs.candidate.source_commit' "SUSFS candidate source_commit"
    require_string '.susfs.candidate.patch_path' "SUSFS candidate patch_path"
    require_sha256 '.susfs.candidate.patch_sha256' "SUSFS candidate patch_sha256"
    candidate_patch_path="$(jq -r '.susfs.candidate.patch_path' "${LOCK}")"
    if [[ "${candidate_patch_path}" == /* || "/${candidate_patch_path}/" == *"/../"* ]]; then
      echo "::error::SUSFS candidate patch path must remain repository-relative"
      exit 1
    fi
    if [[ "$(jq -er '.susfs.candidate.target_kernel_version' "${LOCK}")" != "$(jq -er '.kernel.version' "${LOCK}")" ]]; then
      echo "::error::SUSFS candidate must target the locked kernel version"
      exit 1
    fi
  fi
else
  require_string '.susfs.official_repository' "SUSFS official_repository"
  require_string '.susfs.official_repository_reference' "SUSFS official_repository_reference"
  require_sha '.susfs.patch_commit' "SUSFS patch_commit"
  require_string '.susfs.patch_path' "SUSFS patch_path"
  require_sha256 '.susfs.patch_sha256' "SUSFS patch_sha256"
  require_string '.susfs.validated_kernel' "SUSFS validated_kernel"
  require_string '.susfs.validation_log' "SUSFS validation_log"
  susfs_path="$(jq -r '.susfs.patch_path' "${LOCK}")"
  susfs_log="$(jq -r '.susfs.validation_log' "${LOCK}")"
  if [[ "${susfs_path}" == /* || "/${susfs_path}/" == *"/../"* ||
    "${susfs_log}" == /* || "/${susfs_log}/" == *"/../"* ]]; then
    echo "::error::SUSFS patch and evidence paths must remain repository-relative"
    exit 1
  fi
  if [[ "$(jq -r '.susfs.validated_kernel' "${LOCK}")" != "$(jq -r '.kernel.version' "${LOCK}")" ]]; then
    echo "::error::SUSFS applicability must be verified against the locked kernel version"
    exit 1
  fi
  if [[ ! -f "${ROOT}/$(jq -r '.susfs.validation_log' "${LOCK}")" ]]; then
    echo "::error::SUSFS validation log is missing"
    exit 1
  fi
  if [[ "$(jq -r '.susfs.ksu_side_mode // empty' "${LOCK}")" != "builtin" ||
    "$(jq -r '.susfs.official_ksu_patch_applicable' "${LOCK}")" != "false" ]]; then
    echo "::error::SUSFS must use SukiSU-Nova builtin SUSFS support without the upstream KernelSU patch"
    exit 1
  fi
  if [[ "${susfs_path}" == patches/* ]]; then
    if [[ ! -f "${ROOT}/${susfs_path}" ]]; then
      echo "::error::Repository SUSFS patch is missing: ${susfs_path}"
      exit 1
    fi
    actual_susfs_sha256="$(sha256sum "${ROOT}/${susfs_path}" | cut -d' ' -f1)"
    if [[ "${actual_susfs_sha256}" != "$(jq -r '.susfs.patch_sha256' "${LOCK}")" ]]; then
      echo "::error::Repository SUSFS patch SHA-256 does not match the lock"
      exit 1
    fi
  fi
fi
require_string '.kernel_build.arch' "kernel_build.arch"
require_string '.kernel_build.defconfig_base' "kernel_build.defconfig_base"
require_string '.kernel_build.kernel_image_name' "kernel_build.kernel_image_name"
require_string '.kernel_build.kernel_image_relative' "kernel_build.kernel_image_relative"
require_string '.kernel_build.clang_triple' "kernel_build.clang_triple"
kernel_build_ok=true
[[ "$(jq -er '.kernel_build.arch' "${LOCK}")" == "arm64" ]] || kernel_build_ok=false
[[ "$(jq -er '.kernel_build.defconfig_base' "${LOCK}")" == "gki_defconfig" ]] || kernel_build_ok=false
[[ "$(jq -er '.kernel_build.kernel_image_name' "${LOCK}")" == "Image" ]] || kernel_build_ok=false
[[ "$(jq -er '.kernel_build.kernel_image_relative' "${LOCK}")" == "arch/arm64/boot/Image" ]] || kernel_build_ok=false
[[ "$(jq -er '.kernel_build.clang_triple' "${LOCK}")" == "aarch64-linux-gnu-" ]] || kernel_build_ok=false
[[ "$(jq -r '.kernel_build.defconfig_fragments | join(",")' "${LOCK}")" == "vendor/kalama_GKI.config,vendor/oplus/kalama_GKI.config,vendor/debugfs.config" ]] || kernel_build_ok=false
[[ "$(jq -r '.kernel_build.additional_make_flags | join(",")' "${LOCK}")" == "CONFIG_OPLUS_DEVICE_DTBS=y,CONFIG_ASTON_DTB=y" ]] || kernel_build_ok=false
[[ "$(jq -r '.kernel_build.anykernel3_target_partition' "${LOCK}")" == "boot" ]] || kernel_build_ok=false
if [[ "${kernel_build_ok}" != "true" ]]; then
  echo "::error::kernel_build profile does not match the verified Ace 3 LineageOS 24 configuration"
  exit 1
fi

clang_status="$(jq -er '.clang.status' "${LOCK}")"
if [[ "${clang_status}" != "blocked" && "${clang_status}" != "verified" ]]; then
  echo "::error::Unsupported Clang dependency status: ${clang_status}"
  exit 1
fi
clang_field_status="pending"
if [[ "${clang_status}" == "verified" ]]; then
  clang_field_status="verified"
fi
for field in source_commit binary_path binary_sha256; do
  if [[ "$(jq -er ".clang.${field}_status" "${LOCK}")" != "${clang_field_status}" ]]; then
    echo "::error::Clang ${field} status must be ${clang_field_status}"
    exit 1
  fi
done
clang_target="$(jq -er '.clang.target_version' "${LOCK}")"
if [[ "${clang_target}" != "$(jq -er '.clang.name' "${LOCK}")" ||
  "${clang_target}" != "$(jq -er '.clang.lineage_release_version' "${LOCK}")" ||
  ! "${clang_target}" =~ ^clang-r[0-9]+$ ||
  "$(jq -er '.clang.lineage_release' "${LOCK}")" != "cp2a" ||
  "$(jq -er '.clang.selected_binary_path' "${LOCK}")" != "prebuilts/clang/host/linux-x86/${clang_target}/bin/clang" ]]; then
  echo "::error::Clang target does not match the verified LineageOS release selection"
  exit 1
fi
if [[ "$(jq -er '.clang.repository' "${LOCK}")" != "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86" ||
  "$(jq -er '.clang.manifest_project_path' "${LOCK}")" != "prebuilts/clang/host/linux-x86" ||
  "$(jq -er '.clang.manifest_remote' "${LOCK}")" != "aosp" ||
  "$(jq -er '.clang.manifest_revision' "${LOCK}")" != "refs/tags/android-17.0.0_r1" ||
  "$(jq -er '.clang.soong_default_version' "${LOCK}")" != "clang-r584948" ||
  "$(jq -er '.clang.kernel_build_entrypoint' "${LOCK}")" != "vendor/lineage/build/tasks/kernel.mk: FULL_KERNEL_BUILD direct Make invocation" ||
  "$(jq -er '.clang.kernel_build_config' "${LOCK}")" != "build.config.constants" ||
  "$(jq -er '.clang.kernel_build_config_branch' "${LOCK}")" != "android13-5.15" ||
  "$(jq -er '.clang.kernel_build_config_commit' "${LOCK}")" != "${kernel_commit}" ||
  "$(jq -er '.clang.kernel_configured_version' "${LOCK}")" != "r450784e" ||
  "$(jq -er '.clang.kernel_config_role' "${LOCK}")" != "Separate Qualcomm build.config path; not used by the LineageOS FULL_KERNEL_BUILD Make entrypoint" ]]; then
  echo "::error::Clang source metadata no longer matches the verified LineageOS and kernel configuration evidence"
  exit 1
fi
if [[ "${clang_status}" == "blocked" ]]; then
  require_string '.clang.reason' "blocked Clang reason"
  clang_candidate="$(jq -r '.clang.candidate_version' "${LOCK}")"
  if [[ "${clang_candidate}" != "null" && ! "${clang_candidate}" =~ ^clang-r[0-9]+$ ]]; then
    echo "::error::Clang candidate version must use the clang-rNNNNNN format"
    exit 1
  fi
  for field in source_commit binary_path binary_sha256 verified_version version_output_pattern validation_log; do
    if [[ "$(jq -r ".clang.${field} == null" "${LOCK}")" != "true" ]]; then
      echo "::error::Blocked Clang dependency must leave ${field} unset"
      exit 1
    fi
  done
else
  require_string '.clang.repository' "Clang repository"
  require_sha '.clang.source_commit' "Clang source_commit"
  require_string '.clang.binary_path' "Clang binary_path"
  require_sha256 '.clang.binary_sha256' "Clang binary_sha256"
  require_string '.clang.verified_version' "Clang verified_version"
  require_string '.clang.version_output_pattern' "Clang version_output_pattern"
  require_string '.clang.validation_log' "Clang validation_log"
  clang_path="$(jq -r '.clang.binary_path' "${LOCK}")"
  clang_log="$(jq -r '.clang.validation_log' "${LOCK}")"
  if [[ "${clang_path}" == /* || "/${clang_path}/" == *"/../"* ||
    "${clang_log}" == /* || "/${clang_log}/" == *"/../"* ]]; then
    echo "::error::Clang binary and evidence paths must remain repository-relative"
    exit 1
  fi
  if [[ "${clang_path}" != "${clang_target}/bin/clang" ]]; then
    echo "::error::Clang binary path does not match the selected release version"
    exit 1
  fi
  if [[ "$(jq -r '.clang.verified_version' "${LOCK}")" != "$(jq -r '.clang.name' "${LOCK}")" ]]; then
    echo "::error::The verified Clang version does not match the requested version"
    exit 1
  fi
  if [[ "$(jq -r '.clang.name' "${LOCK}")" != "${clang_target}" ]]; then
    echo "::error::The verified Clang version does not match the selected LineageOS release version"
    exit 1
  fi
  if [[ ! -f "${ROOT}/$(jq -r '.clang.validation_log' "${LOCK}")" ]]; then
    echo "::error::Clang validation log is missing"
    exit 1
  fi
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
