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

susfs_status="$(jq -er '.susfs.status' "${LOCK}")"
if [[ "${susfs_status}" != "verified" && "${susfs_status}" != "blocked" ]]; then
  echo "::error::Unsupported SUSFS status: ${susfs_status}"
  exit 1
fi
if [[ "${susfs_status}" == "verified" ]]; then
  susfs_source_commit="$(jq -er '.susfs.patch_commit' "${LOCK}")"
else
  if [[ "$(jq -r '.susfs.candidate == null' "${LOCK}")" == "true" ]]; then
    echo "::error::SUSFS is blocked and has no candidate source to integrate"
    exit 1
  fi
  susfs_source_commit="$(jq -er '.susfs.candidate.source_commit' "${LOCK}")"
fi

clang_status="$(jq -er '.clang.status' "${LOCK}")"
if [[ "${clang_status}" != "verified" ]]; then
  echo "::error::clang is not verified; refusing source preparation"
  exit 1
fi
if [[ "$(jq -er '.clang.target_version' "${LOCK}")" != "$(jq -er '.clang.name' "${LOCK}")" ]]; then
  echo "::error::The selected Clang target and dependency name differ"
  exit 1
fi
if [[ "$(jq -er '.sukisu.branch' "${LOCK}")" != "builtin-new" ]]; then
  echo "::error::The approved SukiSU integration must remain on builtin-new"
  exit 1
fi
if [[ "$(jq -er '.sukisu.commit' "${LOCK}")" != "$(jq -er '.production.commit' "${ROOT}/locks/sukisu.json")" ]]; then
  echo "::error::SukiSU production commit differs between locks"
  exit 1
fi
for tool in git jq sha256sum python3 curl tar; do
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

# Layout mirrors the LineageOS tree so the kernel's dts/vendor symlink
# (arch/arm64/boot/dts/vendor -> ../../../../../sm8550-devicetrees) resolves.
clone_locked kernel/oneplus/sm8550 \
  "$(jq -er '.kernel.repository' "${LOCK}")" \
  "$(jq -er '.kernel.commit' "${LOCK}")"
clone_locked device/oneplus/astonc \
  "$(jq -er '.device.repository' "${LOCK}")" \
  "$(jq -er '.device.commit' "${LOCK}")"
clone_locked device/oneplus/sm8550-common \
  "$(jq -er '.common.repository' "${LOCK}")" \
  "$(jq -er '.common.commit' "${LOCK}")"
clone_locked kernel/oneplus/sm8550-devicetrees \
  "$(jq -er '.devicetrees.repository' "${LOCK}")" \
  "$(jq -er '.devicetrees.commit' "${LOCK}")"
clone_locked kernel/oneplus/sm8550-modules \
  "$(jq -er '.modules.repository' "${LOCK}")" \
  "$(jq -er '.modules.commit' "${LOCK}")"
clone_locked SukiSU-Nova \
  "$(jq -er '.sukisu.repository' "${LOCK}")" \
  "$(jq -er '.sukisu.commit' "${LOCK}")"
clone_locked SUSFS \
  "$(jq -er '.susfs.official_repository' "${LOCK}")" \
  "${susfs_source_commit}"
clone_locked AnyKernel3 \
  "$(jq -er '.anykernel3.repository' "${LOCK}")" \
  "$(jq -er '.anykernel3.commit' "${LOCK}")"

# Fetch and verify the pinned Clang prebuilt into WORKDIR/clang/clang-r596125.
bash "${ROOT}/scripts/fetch_clang.sh" "${WORKDIR}"

kernel_source="${WORKDIR}/kernel/oneplus/sm8550"
susfs_source="${WORKDIR}/SUSFS"
sukisu_source="${WORKDIR}/SukiSU-Nova"
driver_dir="${kernel_source}/drivers"
ksu_link="${driver_dir}/kernelsu"
ksu_target_rel="$(python3 - "${sukisu_source}/kernel" "${driver_dir}" <<'PY'
import os, sys
print(os.path.relpath(sys.argv[1], sys.argv[2]))
PY
)"
if [[ -e "${ksu_link}" || -L "${ksu_link}" ]]; then
  if [[ ! -L "${ksu_link}" || "$(readlink "${ksu_link}")" != "${ksu_target_rel}" ]]; then
    echo "::error::Refusing to replace existing ${ksu_link}"
    exit 1
  fi
else
  ln -s "${ksu_target_rel}" "${ksu_link}"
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

bash "${ROOT}/scripts/integrate_susfs.sh" \
  "${kernel_source}" \
  "${susfs_source}" \
  "${WORKDIR}/susfs.config" \
  "${sukisu_source}"

test -f "${sukisu_source}/kernel/Kconfig"
test "$(git -C "${sukisu_source}" rev-parse HEAD)" = "$(jq -er '.sukisu.commit' "${LOCK}")"

clang_binary="$(jq -er '.clang.binary_path' "${LOCK}")"
clang_sha256="$(jq -er '.clang.binary_sha256' "${LOCK}")"
clang_driver_binary="$(jq -er '.clang.driver_binary_path' "${LOCK}")"
clang_driver_sha256="$(jq -er '.clang.driver_sha256' "${LOCK}")"
clang_target="$(jq -er '.clang.target_version' "${LOCK}")"
if [[ "${clang_binary}" == /* || "/${clang_binary}/" == *"/../"* ||
  "${clang_binary}" != "${clang_target}/bin/clang" ||
  ! "${clang_sha256}" =~ ^[0-9a-f]{64}$ || ! -x "${WORKDIR}/clang/${clang_binary}" ]]; then
  echo "::error::Locked Clang binary path or digest is invalid"
  exit 1
fi
actual_clang_sha256="$(sha256sum "${WORKDIR}/clang/${clang_binary}" | cut -d ' ' -f 1)"
if [[ "${actual_clang_sha256}" != "${clang_sha256}" ]]; then
  echo "::error::Clang binary digest mismatch: expected ${clang_sha256}, got ${actual_clang_sha256}"
  exit 1
fi
actual_driver_sha256="$(sha256sum "${WORKDIR}/clang/${clang_driver_binary}" | cut -d ' ' -f 1)"
if [[ "${actual_driver_sha256}" != "${clang_driver_sha256}" ]]; then
  echo "::error::Clang driver digest mismatch: expected ${clang_driver_sha256}, got ${actual_driver_sha256}"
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
susfs = lock["susfs"]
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
        "status": susfs["status"],
        "commit": susfs.get("patch_commit") or susfs["candidate"]["source_commit"],
        "patch_path": susfs.get("patch_path") or susfs["candidate"]["patch_path"],
        "patch_sha256": susfs.get("patch_sha256") or susfs["candidate"]["patch_sha256"],
        "susfs_version": susfs.get("susfs_version"),
        "ksu_side_mode": susfs.get("ksu_side_mode")
        or susfs.get("candidate", {}).get("ksu_side_mode"),
        "applied": True,
        "config_fragment": str(workdir / "susfs.config"),
        "config_fragment_merged": False,
    },
    "clang": lock["clang"],
    "clang_target_version": lock["clang"]["target_version"],
    "clang_toolchain_root": str(workdir / "clang" / lock["clang"]["target_version"]),
    "clang_binary": str(workdir / "clang" / lock["clang"]["binary_path"]),
    "clang_version_output": clang_version_output,
    "anykernel3": lock["anykernel3"],
    "kernel_build": lock["kernel_build"],
    "workdir": str(workdir),
    "layout": {
        "kernel_source": str(workdir / "kernel/oneplus/sm8550"),
        "devicetrees": str(workdir / "kernel/oneplus/sm8550-devicetrees"),
        "modules": str(workdir / "kernel/oneplus/sm8550-modules"),
        "sukisu_source": str(workdir / "SukiSU-Nova"),
        "susfs_source": str(workdir / "SUSFS"),
        "anykernel3": str(workdir / "AnyKernel3"),
        "kernel_output": str(workdir / "out"),
    },
}
(workdir / "source-preparation.json").write_text(
    json.dumps(report, indent=2, sort_keys=True) + "\n"
)
PY
echo "Locked source preparation completed; no kernel compilation or device flashing was run."
