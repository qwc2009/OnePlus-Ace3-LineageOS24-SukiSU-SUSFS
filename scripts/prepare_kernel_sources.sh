#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${ROOT}/locks/dependencies.json"
WORKDIR="${1:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}/astonc-kernel-work-${UID}}"

build_enabled="$(jq -r '.build_enabled' "${LOCK}")"
if [[ "${build_enabled}" != "true" ]]; then
  echo "::notice::Source preparation stopped safely because build_enabled=false."
  exit 78
fi

for dependency in susfs clang; do
  status="$(jq -er ".${dependency}.status" "${LOCK}")"
  if [[ "${status}" != "verified" ]]; then
    echo "::error::${dependency} is not verified; refusing source preparation"
    exit 1
  fi
done

if [[ "$(jq -er '.sukisu.branch' "${LOCK}")" != "builtin-new" ]]; then
  echo "::error::The approved SukiSU integration must remain on builtin-new"
  exit 1
fi
if [[ "$(jq -er '.sukisu.commit' "${LOCK}")" != "$(jq -er '.production.commit' "${ROOT}/locks/sukisu.json")" ]]; then
  echo "::error::SukiSU production commit differs between locks"
  exit 1
fi

for tool in git jq sha256sum python3; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "::error::${tool} is required"
    exit 2
  fi
done

bash "${ROOT}/scripts/verify_dependencies.sh"

mkdir -p "${WORKDIR}"
clone_locked() {
  local destination="$1"
  local repository="$2"
  local commit="$3"
  local path="${WORKDIR}/${destination}"

  if [[ ! "${commit}" =~ ^[0-9a-f]{40}$ ]]; then
    echo "::error::Invalid locked commit for ${destination}: ${commit}"
    exit 1
  fi
  mkdir -p "$(dirname "${path}")"
  if [[ -e "${path}" ]]; then
    if ! git -C "${path}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      echo "::error::Refusing to overwrite non-git path ${path}"
      exit 1
    fi
    if [[ "$(git -C "${path}" rev-parse HEAD)" != "${commit}" ]]; then
      echo "::error::Existing checkout ${path} is not at locked commit ${commit}"
      exit 1
    fi
    printf 'reused\t%s\t%s\n' "${destination}" "${commit}"
    return
  fi

  git clone --filter=blob:none --no-checkout "${repository}" "${path}"
  git -C "${path}" fetch --no-tags --depth=1 origin "${commit}"
  git -C "${path}" checkout --detach "${commit}"
  if [[ "$(git -C "${path}" rev-parse HEAD)" != "${commit}" ]]; then
    echo "::error::Checkout verification failed for ${destination}"
    exit 1
  fi
  printf 'fetched\t%s\t%s\n' "${destination}" "${commit}"
}

clone_locked kernel \
  "$(jq -er '.kernel.repository' "${LOCK}")" \
  "$(jq -er '.kernel.commit' "${LOCK}")"
clone_locked device/astonc \
  "$(jq -er '.device.repository' "${LOCK}")" \
  "$(jq -er '.device.commit' "${LOCK}")"
clone_locked device/common \
  "$(jq -er '.common.repository' "${LOCK}")" \
  "$(jq -er '.common.commit' "${LOCK}")"
clone_locked devicetrees \
  "$(jq -er '.devicetrees.repository' "${LOCK}")" \
  "$(jq -er '.devicetrees.commit' "${LOCK}")"
clone_locked modules \
  "$(jq -er '.modules.repository' "${LOCK}")" \
  "$(jq -er '.modules.commit' "${LOCK}")"
clone_locked SukiSU-Nova \
  "$(jq -er '.sukisu.repository' "${LOCK}")" \
  "$(jq -er '.sukisu.commit' "${LOCK}")"
clone_locked SUSFS \
  "$(jq -er '.susfs.official_repository' "${LOCK}")" \
  "$(jq -er '.susfs.patch_commit' "${LOCK}")"
clone_locked clang \
  "$(jq -er '.clang.repository' "${LOCK}")" \
  "$(jq -er '.clang.source_commit' "${LOCK}")"
clone_locked AnyKernel3 \
  "$(jq -er '.anykernel3.repository' "${LOCK}")" \
  "$(jq -er '.anykernel3.commit' "${LOCK}")"

susfs_source="${WORKDIR}/SUSFS"
susfs_patch="${WORKDIR}/susfs-5.15.227.patch"
patch_path="$(jq -er '.susfs.patch_path' "${LOCK}")"
patch_sha256="$(jq -er '.susfs.patch_sha256' "${LOCK}")"
if [[ "${patch_path}" == /* || "/${patch_path}/" == *"/../"* ]]; then
  echo "::error::SUSFS patch_path must remain inside its pinned repository"
  exit 1
fi
if [[ ! "${patch_sha256}" =~ ^[0-9a-f]{64}$ ]]; then
  echo "::error::Invalid SUSFS patch SHA-256 in dependency lock"
  exit 1
fi
git -C "${susfs_source}" show \
  "$(jq -er '.susfs.patch_commit' "${LOCK}"):${patch_path}" > "${susfs_patch}"
actual_patch_sha256="$(sha256sum "${susfs_patch}" | cut -d ' ' -f 1)"
if [[ "${actual_patch_sha256}" != "${patch_sha256}" ]]; then
  echo "::error::SUSFS patch digest mismatch: expected ${patch_sha256}, got ${actual_patch_sha256}"
  exit 1
fi

kernel_source="${WORKDIR}/kernel"
git -C "${kernel_source}" apply --check "${susfs_patch}"
git -C "${kernel_source}" apply "${susfs_patch}"

sukisu_source="${WORKDIR}/SukiSU-Nova"
driver_dir="${kernel_source}/drivers"
ksu_link="${driver_dir}/kernelsu"
if [[ -e "${ksu_link}" || -L "${ksu_link}" ]]; then
  if [[ ! -L "${ksu_link}" || "$(readlink "${ksu_link}")" != "../../SukiSU-Nova/kernel" ]]; then
    echo "::error::Refusing to replace existing ${ksu_link}"
    exit 1
  fi
else
  ln -s ../../SukiSU-Nova/kernel "${ksu_link}"
fi

python3 - "${driver_dir}/Makefile" "${driver_dir}/Kconfig" <<'PY'
from pathlib import Path
import sys

makefile = Path(sys.argv[1])
kconfig = Path(sys.argv[2])
make_line = "obj-$(CONFIG_KSU) += kernelsu/"
kconfig_line = 'source "drivers/kernelsu/Kconfig"'

make_text = makefile.read_text()
if make_line not in make_text.splitlines():
    if "kernelsu" in make_text:
        raise SystemExit("Unexpected existing kernelsu Makefile entry")
    makefile.write_text(make_text.rstrip() + "\n\n" + make_line + "\n")

kconfig_text = kconfig.read_text()
if kconfig_text.count(kconfig_line) > 1:
    raise SystemExit("Duplicate KernelSU Kconfig source entries")
if kconfig_line not in kconfig_text.splitlines():
    insertion = kconfig_text.rfind("endmenu")
    if insertion < 0:
        raise SystemExit("Could not locate endmenu in drivers/Kconfig")
    kconfig_text = (
        kconfig_text[:insertion].rstrip()
        + "\n"
        + kconfig_line
        + "\n"
        + kconfig_text[insertion:]
    )
    kconfig.write_text(kconfig_text)
PY

test -f "${sukisu_source}/kernel/Kconfig"
test "$(git -C "${sukisu_source}" rev-parse HEAD)" = "$(jq -er '.sukisu.commit' "${LOCK}")"
clang_binary="$(jq -er '.clang.binary_path' "${LOCK}")"
clang_sha256="$(jq -er '.clang.binary_sha256' "${LOCK}")"
if [[ "${clang_binary}" == /* || "/${clang_binary}/" == *"/../"* ||
  ! "${clang_sha256}" =~ ^[0-9a-f]{64}$ || ! -x "${WORKDIR}/clang/${clang_binary}" ]]; then
  echo "::error::Locked Clang binary path or digest is invalid"
  exit 1
fi
actual_clang_sha256="$(sha256sum "${WORKDIR}/clang/${clang_binary}" | cut -d ' ' -f 1)"
if [[ "${actual_clang_sha256}" != "${clang_sha256}" ]]; then
  echo "::error::Clang binary digest mismatch: expected ${clang_sha256}, got ${actual_clang_sha256}"
  exit 1
fi
clang_version_output="$("${WORKDIR}/clang/${clang_binary}" --version)"
clang_version_pattern="$(jq -er '.clang.version_output_pattern' "${LOCK}")"
if ! grep -Eq "${clang_version_pattern}" <<<"${clang_version_output}"; then
  echo "::error::Clang --version output did not match the verified lock pattern"
  printf '%s\n' "${clang_version_output}"
  exit 1
fi

python3 - "${ROOT}" "${WORKDIR}" "${clang_version_output}" <<'PY'
import json
import sys
from pathlib import Path

root, workdir = map(Path, sys.argv[1:3])
clang_version_output = sys.argv[3]
lock = json.loads((root / "locks/dependencies.json").read_text())
report = {
    "mode": "source-preparation-only",
    "source_preparation_complete": True,
    "build_started": False,
    "flash_started": False,
    "build_enabled": lock["build_enabled"],
    "kernel": lock["kernel"],
    "device": lock["device"],
    "common": lock["common"],
    "devicetrees": lock["devicetrees"],
    "modules": lock["modules"],
    "sukisu": lock["sukisu"],
    "susfs": {
        "commit": lock["susfs"]["patch_commit"],
        "patch_path": lock["susfs"]["patch_path"],
        "patch_sha256": lock["susfs"]["patch_sha256"],
        "applied": True,
    },
    "clang": lock["clang"],
    "clang_version_output": clang_version_output,
    "anykernel3": lock["anykernel3"],
    "workdir": str(workdir),
}
(workdir / "source-preparation.json").write_text(
    json.dumps(report, indent=2, sort_keys=True) + "\n"
)
PY

echo "Locked source preparation completed; no kernel compilation or device flashing was run."
