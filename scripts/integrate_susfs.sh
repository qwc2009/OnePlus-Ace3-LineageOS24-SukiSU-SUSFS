#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${ROOT}/locks/dependencies.json"

if [[ "$#" -ne 3 ]]; then
  echo "Usage: $0 <kernel-source> <official-susfs-checkout> <config-fragment-output>" >&2
  exit 2
fi

susfs_status="$(jq -er '.susfs.status' "${LOCK}")"
kernel_source="$(cd "$1" && pwd -P)"
susfs_source="$(cd "$2" && pwd -P)"
config_fragment="$3"
if [[ "${config_fragment}" != /* ]]; then
  config_fragment="${PWD}/${config_fragment}"
fi
repository="$(jq -er '.susfs.official_repository' "${LOCK}")"
kernel_commit="$(jq -er '.kernel.commit' "${LOCK}")"

if [[ "${susfs_status}" == "verified" ]]; then
  repository_ref="$(jq -er '.susfs.official_repository_reference' "${LOCK}")"
  patch_commit="$(jq -er '.susfs.patch_commit' "${LOCK}")"
  patch_path="$(jq -er '.susfs.patch_path' "${LOCK}")"
  patch_sha256="$(jq -er '.susfs.patch_sha256' "${LOCK}")"
  integration_mode="production-pin"
  validated_kernel="$(jq -er '.susfs.validated_kernel' "${LOCK}")"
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
fi

for path in "${kernel_source}" "${susfs_source}" "${config_fragment}"; do
  case "${path}/" in
    "${ROOT}/"*)
      echo "::error::Kernel sources, SUSFS checkout, and generated config must stay outside the project repository"
      exit 1
      ;;
  esac
done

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

patch_file="$(mktemp)"
trap 'rm -f -- "${patch_file}"' EXIT
git -C "${susfs_source}" show "${patch_commit}:${patch_path}" > "${patch_file}"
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

while IFS= read -r config; do
  if [[ ! "${config}" =~ ^CONFIG_[A-Z0-9_]+=y$ ]]; then
    echo "::error::Invalid SUSFS configuration entry in dependency lock: ${config}"
    exit 1
  fi
  printf '%s\n' "${config}"
done < <(jq -er '.susfs.required_configuration[]' "${LOCK}") > "${config_fragment}"

printf 'SUSFS patch applied: %s (%s)\n' "${patch_path}" "${patch_commit}"
printf 'SUSFS patch SHA-256: %s\n' "${actual_patch_sha256}"
printf 'Generated config fragment: %s\n' "${config_fragment}"
printf 'Integration mode: %s\n' "${integration_mode}"
echo "No final kernel configuration was resolved and no compilation or flashing was performed."
