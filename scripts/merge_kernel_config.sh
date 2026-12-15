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
devicetrees_source="${WORKDIR}/kernel/oneplus/sm8550-devicetrees"
out="${WORKDIR}/out"
clang_root="${WORKDIR}/clang/$(jq -er '.clang.target_version' "${LOCK}")"
log_file="${WORKDIR}/config-merge.log"
artifacts="${WORKDIR}/artifacts"

for tool in make jq python3; do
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
if [[ ! -d "${devicetrees_source}" ]]; then
  echo "::error::devicetrees source is missing: ${devicetrees_source}" >&2
  exit 1
fi
if [[ "$(git -C "${devicetrees_source}" rev-parse HEAD)" != "$(jq -er '.devicetrees.commit' "${LOCK}")" ]]; then
  echo "::error::devicetrees source is not at the locked commit" >&2
  exit 1
fi
if [[ ! -x "${clang_root}/bin/clang" ]]; then
  echo "::error::Pinned Clang toolchain is missing: ${clang_root}" >&2
  exit 1
fi

mkdir -p "${out}" "${artifacts}"
export PATH="${clang_root}/bin:${PATH}"
export LD_LIBRARY_PATH="${clang_root}/lib64:${LD_LIBRARY_PATH:-}"

arch="$(jq -er '.kernel_build.arch' "${LOCK}")"
clang_triple="$(jq -er '.kernel_build.clang_triple' "${LOCK}")"
cross_compile="$(jq -er '.kernel_build.cross_compile' "${LOCK}")"
base_defconfig="$(jq -er '.kernel_build.defconfig_base' "${LOCK}")"
kernel_image_name="$(jq -er '.kernel_build.kernel_image_name' "${LOCK}")"

make_args=(
  -C "${kernel_source}"
  "O=${out}"
  "ARCH=${arch}"
  LLVM=1
  CC="$(jq -er '.kernel_build.cc' "${LOCK}")"
  LD="$(jq -er '.kernel_build.ld' "${LOCK}")"
  "CLANG_TRIPLE=${clang_triple}"
  "CROSS_COMPILE=${cross_compile}"
)
while IFS= read -r flag; do
  make_args+=("${flag}")
done < <(jq -er '.kernel_build.additional_make_flags[]' "${LOCK}")

: > "${log_file}"
exec > >(tee -a "${log_file}") 2>&1

echo "== Kernel config merge =="
echo "kernel_source=${kernel_source}"
echo "output=${out}"
echo "make command: make ${make_args[*]}"
echo "clang: $(command -v clang)"
clang --version | head -1

base_path="${kernel_source}/arch/${arch}/configs/${base_defconfig}"
if [[ ! -f "${base_path}" ]]; then
  echo "::error::Base defconfig not found: ${base_path}" >&2
  exit 1
fi
cp -f "${base_path}" "${out}/.config"
echo "base defconfig: ${base_path}"

make "${make_args[@]}" olddefconfig

merge_fragment() {
  local fragment="$1"
  local fragment_label="$2"
  if [[ ! -f "${fragment}" ]]; then
    echo "::error::Config fragment not found (${fragment_label}): ${fragment}" >&2
    exit 1
  fi
  echo "merging fragment (${fragment_label}): ${fragment}"
  (
    cd "${out}"
    "${kernel_source}/scripts/kconfig/merge_config.sh" -m -O "${out}" "${out}/.config" "${fragment}"
  )
  make "${make_args[@]}" olddefconfig
}

while IFS= read -r fragment_rel; do
  fragment_path="${kernel_source}/arch/${arch}/configs/${fragment_rel}"
  merge_fragment "${fragment_path}" "${fragment_rel}"
done < <(jq -er '.kernel_build.defconfig_fragments[]' "${LOCK}")

susfs_fragment="${WORKDIR}/$(jq -er '.kernel_build.susfs_config_fragment' "${LOCK}")"
merge_fragment "${susfs_fragment}" "SUSFS/SukiSU fragment"
lto_config_tool="${kernel_source}/scripts/config"
if [[ ! -x "${lto_config_tool}" ]]; then
  echo "::error::scripts/config is missing; cannot enforce ThinLTO" >&2
  exit 1
fi
echo "== Setting LTO to ThinLTO (Action-Build FAST_BUILD parity) =="
"${lto_config_tool}" --file "${out}/.config" -e LTO_CLANG -e LTO_CLANG_THIN -d LTO_CLANG_NONE -d LTO_CLANG_FULL
make "${make_args[@]}" olddefconfig
ENABLE_KPM="${ENABLE_KPM:-false}"
if [[ "${ENABLE_KPM}" == "true" ]]; then
  echo "== Enabling KPM (CONFIG_KPM=y) =="
  "${lto_config_tool}" --file "${out}/.config" -e KPM
  make "${make_args[@]}" olddefconfig
  if ! grep -qx 'CONFIG_KPM=y' "${out}/.config"; then
    echo "::error::CONFIG_KPM=y did not survive olddefconfig (unmet Kconfig dependency?)" >&2
    grep -n 'KPM' "${out}/.config" >&2 || true
    exit 1
  fi
  echo "confirmed: CONFIG_KPM=y"
else
  "${lto_config_tool}" --file "${out}/.config" -d KPM
  make "${make_args[@]}" olddefconfig
  echo "KPM not requested"
fi
echo "== Validating merged .config =="
while IFS= read -r required; do
  if ! grep -qx "${required}" "${out}/.config"; then
    echo "::error::Required configuration entry missing after merge: ${required}" >&2
    exit 1
  fi
  echo "confirmed: ${required}"
done < <(jq -er '.susfs.required_configuration[]' "${LOCK}")

if ! grep -qx 'CONFIG_ARM64=y' "${out}/.config"; then
  echo "::error::CONFIG_ARM64=y is missing from the merged config" >&2
  exit 1
fi
if ! grep -qx 'CONFIG_CC_IS_CLANG=y' "${out}/.config"; then
  echo "::error::CONFIG_CC_IS_CLANG=y is missing from the merged config" >&2
  exit 1
fi
if ! grep -qx 'CONFIG_LTO_CLANG_THIN=y' "${out}/.config"; then
  echo "::error::CONFIG_LTO_CLANG_THIN=y is missing from the merged config" >&2
  exit 1
fi
if grep -qx 'CONFIG_LTO_CLANG_FULL=y' "${out}/.config"; then
  echo "::error::CONFIG_LTO_CLANG_FULL=y is still enabled; ThinLTO override failed" >&2
  exit 1
fi
echo "confirmed: CONFIG_LTO_CLANG_THIN=y (CONFIG_LTO_CLANG_FULL disabled)"
cp -f "${out}/.config" "${artifacts}/kernel.config"
config_sha256="$(sha256sum "${out}/.config" | cut -d' ' -f1)"
echo "final .config sha256: ${config_sha256}"

python3 - "${ROOT}" "${WORKDIR}" "${config_sha256}" "${log_file}" <<'PY'
import json
import os
import sys
from pathlib import Path
root = Path(sys.argv[1])
workdir = Path(sys.argv[2])
config_sha256 = sys.argv[3]
log_file = sys.argv[4]
lock = json.loads((root / "locks/dependencies.json").read_text())
config_text = (workdir / "out/.config").read_text()
release = None
for line in config_text.splitlines():
    if line.startswith("CONFIG_LOCALVERSION="):
        release = line.split("=", 1)[1].strip('"')
        break
report = {
    "mode": "kernel-config-merge",
    "build_started": False,
    "config_path": str(workdir / "out/.config"),
    "config_copy": str(workdir / "artifacts/kernel.config"),
    "config_sha256": config_sha256,
    "config_merge_log": log_file,
    "base_defconfig": lock["kernel_build"]["defconfig_base"],
    "defconfig_fragments": lock["kernel_build"]["defconfig_fragments"],
    "susfs_fragment": lock["kernel_build"]["susfs_config_fragment"],
    "additional_make_flags": lock["kernel_build"]["additional_make_flags"],
    "required_configuration": lock["susfs"]["required_configuration"],
    "localversion": release,
    "kernel_image_name": lock["kernel_build"]["kernel_image_name"],
    "lto_mode": "thin",
    "lto_override": "scripts/config -e LTO_CLANG -e LTO_CLANG_THIN -d LTO_CLANG_NONE -d LTO_CLANG_FULL + olddefconfig",
    "kpm_enabled": os.environ.get("ENABLE_KPM", "false") == "true",
    "allowed_entries_verified": True,
}
(workdir / "config-report.json").write_text(
    json.dumps(report, indent=2, sort_keys=True) + "\n"
)
PY
echo "Kernel configuration merged and verified; no kernel compilation was run."