#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${ROOT}/locks/dependencies.json"

if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <workdir>" >&2
  exit 2
fi

WORKDIR="$1"
kernel_source="${WORKDIR}/kernel/oneplus/sm8550"
out="${WORKDIR}/out"
clang_root="${WORKDIR}/clang/$(jq -er '.clang.target_version' "${LOCK}")"
log_file="${WORKDIR}/build.log"
artifacts="${WORKDIR}/artifacts"

for tool in make jq python3 sha256sum file; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "::error::${tool} is required" >&2
    exit 2
  fi
done
if [[ ! -d "${kernel_source}" ]]; then
  echo "::error::Kernel source is missing: ${kernel_source}" >&2
  exit 1
fi
if [[ "$(git -C "${kernel_source}" rev-parse HEAD)" != "$(jq -er '.kernel.commit' "${LOCK}")" ]]; then
  echo "::error::Kernel source is not at the locked commit" >&2
  exit 1
fi
if [[ ! -f "${out}/.config" ]]; then
  echo "::error::Merged .config is missing; run scripts/merge_kernel_config.sh first" >&2
  exit 1
fi
if [[ ! -x "${clang_root}/bin/clang" ]]; then
  echo "::error::Pinned Clang toolchain is missing: ${clang_root}" >&2
  exit 1
fi

mkdir -p "${artifacts}"
export PATH="${clang_root}/bin:${PATH}"
export LD_LIBRARY_PATH="${clang_root}/lib64:${LD_LIBRARY_PATH:-}"

arch="$(jq -er '.kernel_build.arch' "${LOCK}")"
clang_triple="$(jq -er '.kernel_build.clang_triple' "${LOCK}")"
cross_compile="$(jq -er '.kernel_build.cross_compile' "${LOCK}")"
kernel_image_name="$(jq -er '.kernel_build.kernel_image_name' "${LOCK}")"
kernel_image_relative="$(jq -er '.kernel_build.kernel_image_relative' "${LOCK}")"

make_args=(
  -C "${kernel_source}"
  "O=${out}"
  "ARCH=${arch}"
  LLVM=1
  CC="$(jq -er '.kernel_build.cc' "${LOCK}")"
  LD="$(jq -er '.kernel_build.ld' "${LOCK}")"
  "CLANG_TRIPLE=${clang_triple}"
  "CROSS_COMPILE=${cross_compile}"
  -j"$(nproc)"
)
while IFS= read -r flag; do
  make_args+=("${flag}")
done < <(jq -er '.kernel_build.additional_make_flags[]' "${LOCK}")

: > "${log_file}"
set +e
make "${make_args[@]}" "${kernel_image_name}" 2>&1 | tee -a "${log_file}"
make_status="${PIPESTATUS[0]}"
set -e
if [[ "${make_status}" -ne 0 ]]; then
  echo "::error::Kernel build failed with exit code ${make_status}; see ${log_file}" >&2
  exit "${make_status}"
fi

image_path="${out}/${kernel_image_relative}"
if [[ ! -f "${image_path}" ]]; then
  echo "::error::Kernel build finished but image is missing: ${image_path}" >&2
  exit 1
fi
image_size="$(stat -c '%s' "${image_path}")"
if [[ "${image_size}" -lt 1048576 ]]; then
  echo "::error::Kernel image is unexpectedly small (${image_size} bytes); refusing placeholder output" >&2
  exit 1
fi
if ! file "${image_path}" | grep -q 'Linux kernel ARM64'; then
  echo "::error::Output is not an ARM64 Linux kernel Image: $(file "${image_path}")" >&2
  exit 1
fi
if ! strings "${image_path}" | grep -q 'Linux version '; then
  echo "::error::Kernel version string is missing from the built Image" >&2
  exit 1
fi

nm_tool="${clang_root}/bin/llvm-nm"
if [[ ! -x "${nm_tool}" ]]; then
  nm_tool="$(command -v llvm-nm || command -v nm || true)"
fi
if [[ -n "${nm_tool}" && -f "${out}/vmlinux" ]]; then
  "${nm_tool}" "${out}/vmlinux" > "${WORKDIR}/vmlinux.symbols"
  for symbol in susfs_init susfs_add_sus_path kernelsu_init; do
    if ! grep -Eq "[[:space:]]${symbol}$" "${WORKDIR}/vmlinux.symbols"; then
      echo "::error::Expected symbol missing from vmlinux: ${symbol}" >&2
      exit 1
    fi
  done
  echo "Verified SukiSU/SUSFS symbols in vmlinux: susfs_init, susfs_add_sus_path, kernelsu_init"
else
  echo "::warning::vmlinux or nm is unavailable; symbol verification skipped" >&2
fi

cp -f "${image_path}" "${artifacts}/Image"
cp -f "${out}/.config" "${artifacts}/kernel.config"
if [[ -f "${out}/System.map" ]]; then
  cp -f "${out}/System.map" "${artifacts}/System.map"
fi
if [[ -f "${out}/Module.symvers" ]]; then
  cp -f "${out}/Module.symvers" "${artifacts}/Module.symvers"
fi
if [[ -f "${out}/include/config/kernel.release" ]]; then
  cp -f "${out}/include/config/kernel.release" "${artifacts}/kernel-release.txt"
fi
image_sha256="$(sha256sum "${image_path}" | cut -d' ' -f1)"
echo "kernel image: ${image_path}"
echo "kernel image size: ${image_size}"
echo "kernel image sha256: ${image_sha256}"

python3 - "${WORKDIR}" "${image_sha256}" "${image_size}" "${log_file}" "${make_args[@]}" <<'PY'
import json
import subprocess
import sys
from pathlib import Path

workdir = Path(sys.argv[1])
image_sha256 = sys.argv[2]
image_size = int(sys.argv[3])
log_file = sys.argv[4]
make_args = sys.argv[5:]
kernel_release = None
release_file = workdir / "artifacts/kernel-release.txt"
if release_file.exists():
    kernel_release = release_file.read_text().strip()
report = {
    "mode": "kernel-image-build",
    "build_started": True,
    "build_completed": True,
    "make_command": "make " + " ".join(make_args),
    "build_log": log_file,
    "image_path": str(workdir / "artifacts/Image"),
    "image_sha256": image_sha256,
    "image_size": image_size,
    "kernel_release": kernel_release,
    "config_copy": str(workdir / "artifacts/kernel.config"),
    "source_commit": subprocess.check_output(
        ["git", "-C", str(workdir / "kernel/oneplus/sm8550"), "rev-parse", "HEAD"],
        text=True,
    ).strip(),
}
(workdir / "build-report.json").write_text(
    json.dumps(report, indent=2, sort_keys=True) + "\n"
)
PY
echo "Kernel image build completed."