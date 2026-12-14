#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${ROOT}/locks/dependencies.json"

if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <workdir>" >&2
  exit 2
fi

WORKDIR="$1"
mkdir -p "${WORKDIR}"

clang_name="$(jq -er '.clang.name' "${LOCK}")"
clang_version="$(jq -er '.clang.target_version' "${LOCK}")"
clang_archive_url="$(jq -er '.clang.reproduction_archive_url' "${LOCK}")"
clang_binary_rel="$(jq -er '.clang.binary_path' "${LOCK}")"
clang_binary_sha="$(jq -er '.clang.binary_sha256' "${LOCK}")"
driver_binary_rel="$(jq -er '.clang.driver_binary_path' "${LOCK}")"
driver_sha="$(jq -er '.clang.driver_sha256' "${LOCK}")"
clang_real_target="$(jq -er '.clang.clang_real_symlink_target' "${LOCK}")"
version_pattern="$(jq -er '.clang.version_output_pattern' "${LOCK}")"

if [[ "${clang_name}" != "${clang_version}" ]]; then
  echo "::error::Clang name and target_version differ" >&2
  exit 1
fi

clang_root="${WORKDIR}/clang/${clang_version}"
clang_bin="${WORKDIR}/clang/${clang_binary_rel}"
driver_bin="${WORKDIR}/clang/${driver_binary_rel}"

download_dir="${WORKDIR}/downloads"
archive="${download_dir}/${clang_version}.tar.gz"

if [[ ! -x "${clang_bin}" || ! -x "${driver_bin}" ]]; then
  mkdir -p "${download_dir}"
  echo "Downloading pinned Clang archive: ${clang_archive_url}"
  rm -f "${archive}.part"
  curl -fL --http1.1 --retry 5 --retry-delay 15 --connect-timeout 30 \
    --speed-time 120 --speed-limit 1024 \
    -o "${archive}.part" "${clang_archive_url}"
  mv -f "${archive}.part" "${archive}"
  if [[ ! -s "${archive}" ]]; then
    echo "::error::Downloaded Clang archive is empty" >&2
    exit 1
  fi
  echo "Archive size: $(stat -c '%s' "${archive}") bytes"
  rm -rf "${WORKDIR}/clang"
  mkdir -p "${WORKDIR}/clang"
  tar -xzf "${archive}" -C "${WORKDIR}/clang"
  # AOSP +archive endpoints may place files directly at archive root or under
  # a top-level clang-<rev>/ directory; normalize to WORKDIR/clang/clang-<rev>.
  if [[ ! -x "${clang_root}/bin/clang" && -x "${WORKDIR}/clang/bin/clang" ]]; then
    mkdir -p "${clang_root}"
    shopt -s dotglob nullglob
    for entry in "${WORKDIR}/clang"/*; do
      base="$(basename "${entry}")"
      if [[ "${base}" != "${clang_version}" ]]; then
        mv "${entry}" "${clang_root}/"
      fi
    done
    shopt -u dotglob nullglob
  fi
  if [[ ! -d "${clang_root}/bin" ]]; then
    nested="${WORKDIR}/clang/${clang_version}/${clang_version}"
    if [[ -d "${nested}/bin" ]]; then
      mv "${nested}"/* "${clang_root}/"
      rmdir "${nested}"
    fi
  fi
  chmod +x "${clang_root}/bin/"* 2>/dev/null || true
  rm -rf "${WORKDIR}/clang/${clang_version}/.git" 2>/dev/null || true
fi

if [[ ! -x "${clang_bin}" ]]; then
  echo "::error::Clang wrapper is missing after extraction: ${clang_bin}" >&2
  exit 1
fi
if [[ ! -x "${driver_bin}" ]]; then
  echo "::error::Clang driver is missing after extraction: ${driver_bin}" >&2
  exit 1
fi
if [[ ! -e "${clang_root}/bin/clang-real" ]]; then
  ln -s "${clang_real_target}" "${clang_root}/bin/clang-real"
fi
if [[ "$(readlink "${clang_root}/bin/clang-real")" != "${clang_real_target}" ]]; then
  echo "::error::Unexpected clang-real symlink target" >&2
  exit 1
fi

actual_clang_sha="$(sha256sum "${clang_bin}" | cut -d' ' -f1)"
actual_driver_sha="$(sha256sum "${driver_bin}" | cut -d' ' -f1)"
if [[ "${actual_clang_sha}" != "${clang_binary_sha}" ]]; then
  echo "::error::Clang wrapper SHA-256 mismatch: expected ${clang_binary_sha}, got ${actual_clang_sha}" >&2
  exit 1
fi
if [[ "${actual_driver_sha}" != "${driver_sha}" ]]; then
  echo "::error::Clang driver SHA-256 mismatch: expected ${driver_sha}, got ${actual_driver_sha}" >&2
  exit 1
fi

for tool in ld.lld llvm-ar llvm-nm llvm-objcopy llvm-objdump llvm-readelf llvm-strip; do
  if [[ ! -x "${clang_root}/bin/${tool}" ]]; then
    echo "::error::Pinned Clang toolchain is incomplete, missing bin/${tool}" >&2
    exit 1
  fi
done

version_output="$("${clang_bin}" --version)"
if ! grep -Eq "${version_pattern}" <<<"${version_output}"; then
  echo "::error::Clang --version output did not match the verified lock pattern" >&2
  printf '%s\n' "${version_output}" >&2
  exit 1
fi
printf '%s\n' "${version_output}"
echo "Clang toolchain verified at ${clang_root}"
