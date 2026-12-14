#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${ROOT}/locks/dependencies.json"

if [[ "$#" -lt 3 || "$#" -gt 4 ]]; then
  echo "Usage: $0 <kernel-source> <susfs-checkout-or-root> <config-fragment-output> [sukisu-nova-source]" >&2
  exit 2
fi

susfs_status="$(jq -er '.susfs.status' "${LOCK}")"
kernel_source="$(cd "$1" && pwd -P)"
susfs_source="$(cd "$2" && pwd -P)"
config_fragment="$3"
ksu_source=""
if [[ "$#" -eq 4 ]]; then
  ksu_source="$(cd "$4" && pwd -P)"
fi
if [[ "${config_fragment}" != /* ]]; then
  config_fragment="${PWD}/${config_fragment}"
fi
repository="$(jq -er '.susfs.official_repository' "${LOCK}")"
kernel_commit="$(jq -er '.kernel.commit' "${LOCK}")"

integration_mode=""
ksu_side_mode=""
if [[ "${susfs_status}" == "verified" ]]; then
  repository_ref="$(jq -er '.susfs.official_repository_reference' "${LOCK}")"
  patch_commit="$(jq -er '.susfs.patch_commit' "${LOCK}")"
  patch_path="$(jq -er '.susfs.patch_path' "${LOCK}")"
  patch_sha256="$(jq -er '.susfs.patch_sha256' "${LOCK}")"
  integration_mode="production-pin"
  validated_kernel="$(jq -er '.susfs.validated_kernel' "${LOCK}")"
  ksu_side_mode="$(jq -r '.susfs.ksu_side_mode // "patch"' "${LOCK}")"
else
  if [[ "$(jq -r '.susfs.candidate == null' "${LOCK}")" == "true" ]]; then
    echo "::error::SUSFS integration is blocked; no authenticated candidate source or patch is available"
    exit 78
  fi
  repository_ref="$(jq -er '.susfs.candidate.reference' "${LOCK}")"
  patch_commit="$(jq -er '.susfs.candidate.source_commit' "${LOCK}")"
  patch_path="$(jq -er '.susfs.candidate.patch_path' "${LOCK}")"
  patch_sha256="$(jq -er '.susfs.candidate.patch_sha256' "${LOCK}")"
  integration_mode="candidate-validation-only"
  validated_kernel="$(jq -er '.susfs.candidate.target_kernel_version' "${LOCK}")"
  ksu_side_mode="$(jq -er '.susfs.candidate.ksu_side_mode' "${LOCK}")"
fi

for path in "${kernel_source}" "${susfs_source}" "${config_fragment}"; do
  case "${path}/" in
    "${ROOT}/"*)
      echo "::error::Kernel sources, SUSFS checkout, and generated config must stay outside the project repository"
      exit 1
      ;;
  esac
done
if [[ -n "${ksu_source}" ]]; then
  case "${ksu_source}/" in
    "${ROOT}/"*)
      echo "::error::SukiSU-Nova source must stay outside the project repository"
      exit 1
      ;;
  esac
fi

if [[ ! "${patch_commit}" =~ ^[0-9a-f]{40}$ ||
  ! "${patch_sha256}" =~ ^[0-9a-f]{64}$ ||
  ! "${kernel_commit}" =~ ^[0-9a-f]{40}$ ]]; then
  echo "::error::SUSFS or kernel lock contains an invalid commit or digest"
  exit 1
fi
if [[ "${patch_path}" == /* || "/${patch_path}/" == *"/../"* ||
  "${repository_ref}" == "" ]]; then
  echo "::error::SUSFS patch path or official reference is invalid"
  exit 1
fi
jq -e 'all(.susfs.required_configuration[]; test("^CONFIG_[A-Z0-9_]+=y$"))' "${LOCK}" >/dev/null || {
  echo "::error::Invalid SUSFS configuration entry in dependency lock"
  exit 1
}
mkdir -p "$(dirname "${config_fragment}")"
if [[ -e "${config_fragment}" || -L "${config_fragment}" ]]; then
  echo "::error::Refusing to overwrite existing SUSFS config fragment: ${config_fragment}"
  exit 1
fi
if [[ "$(jq -er '.susfs.target_kernel_version' "${LOCK}")" != "$(jq -er '.kernel.version' "${LOCK}")" ||
  "${validated_kernel}" != "$(jq -er '.kernel.version' "${LOCK}")" ]]; then
  echo "::error::SUSFS patch has not been validated against the locked kernel version"
  exit 1
fi

actual_kernel_commit="$(git -C "${kernel_source}" rev-parse HEAD)"
if [[ "${actual_kernel_commit}" != "${kernel_commit}" ]]; then
  echo "::error::Kernel checkout mismatch: expected ${kernel_commit}, got ${actual_kernel_commit}"
  exit 1
fi

normalize_repository() {
  local value="$1"
  value="${value%.git}"
  value="${value%/}"
  printf '%s' "${value}"
}

patch_file="$(mktemp)"
patch_source_mode=""
trap 'rm -f -- "${patch_file}"' EXIT

if [[ "${integration_mode}" == "production-pin" ]]; then
  if git -C "${susfs_source}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    actual_repository="$(git -C "${susfs_source}" remote get-url origin)"
    if [[ "$(normalize_repository "${actual_repository}")" != "$(normalize_repository "${repository}")" ]]; then
      echo "::error::SUSFS checkout is not from the declared official upstream"
      exit 1
    fi
    actual_patch_commit="$(git -C "${susfs_source}" rev-parse HEAD)"
    if [[ "${actual_patch_commit}" != "${patch_commit}" ]]; then
      echo "::error::SUSFS checkout mismatch: expected ${patch_commit}, got ${actual_patch_commit}"
      exit 1
    fi
  fi
  if [[ -f "${ROOT}/${patch_path}" ]]; then
    cp -- "${ROOT}/${patch_path}" "${patch_file}"
    patch_source_mode="repository-rebased-patch"
  else
    if ! git -C "${susfs_source}" cat-file -e "${patch_commit}:${patch_path}" 2>/dev/null; then
      echo "::error::SUSFS patch not found in repository or official checkout: ${patch_path}"
      exit 1
    fi
    git -C "${susfs_source}" show "${patch_commit}:${patch_path}" > "${patch_file}"
    patch_source_mode="official-checkout"
  fi
else
  # Candidate mode: the rebased patch lives inside this repository. When a git
  # checkout of the official susfs4ksu source is provided, verify its commit.
  if git -C "${susfs_source}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    actual_patch_commit="$(git -C "${susfs_source}" rev-parse HEAD)"
    if [[ "${actual_patch_commit}" != "${patch_commit}" ]]; then
      echo "::error::SUSFS checkout mismatch: expected ${patch_commit}, got ${actual_patch_commit}"
      exit 1
    fi
  fi
  candidate_patch="${ROOT}/${patch_path}"
  if [[ ! -f "${candidate_patch}" ]]; then
    echo "::error::Candidate patch is missing from the repository: ${patch_path}"
    exit 1
  fi
  cp -- "${candidate_patch}" "${patch_file}"
  patch_source_mode="repository-candidate-patch"
fi

actual_patch_sha256="$(sha256sum "${patch_file}" | cut -d ' ' -f 1)"
if [[ "${actual_patch_sha256}" != "${patch_sha256}" ]]; then
  echo "::error::SUSFS patch SHA-256 mismatch: expected ${patch_sha256}, got ${actual_patch_sha256}"
  exit 1
fi

git -C "${kernel_source}" apply --check "${patch_file}"
git -C "${kernel_source}" apply "${patch_file}"
git -C "${kernel_source}" diff --check

while IFS= read -r source_path; do
  if [[ "${source_path}" == /* || "/${source_path}/" == *"/../"* ]]; then
    echo "::error::Invalid SUSFS source path in dependency lock: ${source_path}"
    exit 1
  fi
  if [[ ! -f "${kernel_source}/${source_path}" ]]; then
    echo "::error::Expected SUSFS source file is missing after patch application: ${source_path}"
    exit 1
  fi
done < <(jq -er '.susfs.required_source_paths[]' "${LOCK}")

# SukiSU / KernelSU side handling
case "${ksu_side_mode}" in
  builtin)
    if [[ -n "${ksu_source}" ]]; then
      for required in kernel/extension/susfs_extension.c kernel/kernel_includes.h kernel/Kconfig; do
        if [[ ! -f "${ksu_source}/${required}" ]]; then
          echo "::error::SukiSU-Nova source is missing builtin SUSFS support file: ${required}"
          exit 1
        fi
      done
      if ! grep -q '#include <linux/susfs.h>' "${ksu_source}/kernel/kernel_includes.h"; then
        echo "::error::SukiSU-Nova kernel_includes.h does not include linux/susfs.h"
        exit 1
      fi
      if ! grep -q 'config KSU_SUSFS$' "${ksu_source}/kernel/Kconfig"; then
        echo "::error::SukiSU-Nova Kconfig does not declare KSU_SUSFS"
        exit 1
      fi
      echo "SukiSU-Nova builtin SUSFS support verified; no KernelSU-side patch applied"
    else
      echo "SukiSU-Nova source not provided; skipping builtin SUSFS support check"
    fi
    ;;
  patch)
    if [[ "$(jq -r '.susfs.candidate.ksu_patch_path // empty' "${LOCK}")" == "" ]]; then
      echo "::error::ksu_side_mode=patch requires a ksu_patch_path in the dependency lock"
      exit 1
    fi
    if [[ -z "${ksu_source}" ]]; then
      echo "::error::ksu_side_mode=patch requires the SukiSU/KernelSU source as the 4th argument"
      exit 1
    fi
    ksu_patch_rel="$(jq -er '.susfs.candidate.ksu_patch_path' "${LOCK}")"
    ksu_patch_sha256="$(jq -er '.susfs.candidate.ksu_patch_sha256' "${LOCK}")"
    if [[ "${ksu_patch_rel}" == /* || "/${ksu_patch_rel}/" == *"/../"* ]]; then
      echo "::error::Invalid KSU patch path in dependency lock: ${ksu_patch_rel}"
      exit 1
    fi
    ksu_patch_file="${ROOT}/${ksu_patch_rel}"
    if [[ "$(sha256sum "${ksu_patch_file}" | cut -d ' ' -f 1)" != "${ksu_patch_sha256}" ]]; then
      echo "::error::KSU patch SHA-256 mismatch"
      exit 1
    fi
    git -C "${ksu_source}" apply --check "${ksu_patch_file}"
    git -C "${ksu_source}" apply "${ksu_patch_file}"
    echo "KernelSU-side SUSFS patch applied: ${ksu_patch_rel}"
    ;;
  *)
    echo "::error::Unsupported ksu_side_mode: ${ksu_side_mode}"
    exit 1
    ;;
esac

while IFS= read -r config; do
  if [[ ! "${config}" =~ ^CONFIG_[A-Z0-9_]+=y$ ]]; then
    echo "::error::Invalid SUSFS configuration entry in dependency lock: ${config}"
    exit 1
  fi
  printf '%s\n' "${config}"
done < <(jq -er '.susfs.required_configuration[]' "${LOCK}") > "${config_fragment}"

printf 'SUSFS patch applied: %s (%s)\n' "${patch_path}" "${patch_commit}"
printf 'SUSFS patch SHA-256: %s\n' "${actual_patch_sha256}"
printf 'KSU side mode: %s\n' "${ksu_side_mode}"
printf 'Generated config fragment: %s\n' "${config_fragment}"
printf 'Integration mode: %s\n' "${integration_mode}"
printf 'Patch source mode: %s\n' "${patch_source_mode}"
echo "No final kernel configuration was resolved and no compilation or flashing was performed."
