#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${ROOT}/locks/dependencies.json"

if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <workdir>" >&2
  exit 2
fi

WORKDIR="$1"
ENABLE_KPM="${ENABLE_KPM:-false}"
artifacts="${WORKDIR}/artifacts"
ak3_source="${WORKDIR}/AnyKernel3"
stage="${WORKDIR}/ak3-stage"
image="${artifacts}/Image"

for tool in jq python3 sha256sum zip unzip; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "::error::${tool} is required" >&2
    exit 2
  fi
done
if [[ ! -f "${image}" ]]; then
  echo "::error::Built kernel Image is missing: ${image}" >&2
  exit 1
fi
if [[ ! -d "${ak3_source}" ]]; then
  echo "::error::AnyKernel3 checkout is missing: ${ak3_source}" >&2
  exit 1
fi
if [[ "$(git -C "${ak3_source}" rev-parse HEAD)" != "$(jq -er '.anykernel3.commit' "${LOCK}")" ]]; then
  echo "::error::AnyKernel3 checkout is not at the locked commit" >&2
  exit 1
fi
for required in anykernel.sh META-INF/com/google/android/update-binary tools/ak3-core.sh tools/magiskboot tools/busybox; do
  if [[ ! -f "${ak3_source}/${required}" ]]; then
    echo "::error::AnyKernel3 base tree is missing ${required}" >&2
    exit 1
  fi
done
if [[ ! -f "${ROOT}/packaging/anykernel.sh" ]]; then
  echo "::error::Repository AnyKernel3 template is missing: packaging/anykernel.sh" >&2
  exit 1
fi

rm -rf "${stage}"
mkdir -p "${stage}"
cp -a "${ak3_source}/META-INF" "${stage}/META-INF"
cp -a "${ak3_source}/tools" "${stage}/tools"
cp -f "${ROOT}/packaging/anykernel.sh" "${stage}/anykernel.sh"
cp -f "${image}" "${stage}/Image"
chmod +x "${stage}/META-INF/com/google/android/update-binary" "${stage}/anykernel.sh" 2>/dev/null || true
if [[ "${ENABLE_KPM}" == "true" ]]; then
  sed -i 's#^kernel\.string=\(.*\) (Linux \([^)]*\))$#kernel.string=\1 + KPM (Linux \2)#' "${stage}/anykernel.sh"
  if ! grep -q '^kernel\.string=.* + KPM (Linux ' "${stage}/anykernel.sh"; then
    echo "::error::Failed to add KPM marker to kernel.string in anykernel.sh" >&2
    exit 1
  fi
  echo "KPM marker enabled in anykernel.sh kernel.string"
fi
kernel_version="$(jq -er '.kernel.version' "${LOCK}")"
kernel_commit="$(jq -er '.kernel.commit' "${LOCK}")"
kernel_short="${kernel_commit:0:8}"
susfs_version="$(jq -er '.susfs.susfs_version' "${LOCK}")"
kpm_tag=""
if [[ "${ENABLE_KPM}" == "true" ]]; then
  kpm_tag="-KPM"
fi
zip_name="OnePlus-Ace3-astonc-LineageOS24-SukiSU-SUSFS-${susfs_version}-${kernel_version}-${kernel_short}${kpm_tag}.zip"
zip_path="${artifacts}/${zip_name}"

rm -f "${zip_path}" "${zip_path}.sha256"
(
  cd "${stage}"
  zip -r -9 -q "${zip_path}" . -x '.git*'
)

for required in anykernel.sh Image META-INF/com/google/android/update-binary tools/ak3-core.sh tools/magiskboot; do
  if ! unzip -Z1 "${zip_path}" | grep -qx "${required}"; then
    echo "::error::Packaged ZIP is missing required entry: ${required}" >&2
    exit 1
  fi
done
if unzip -Z1 "${zip_path}" | grep -Eq '(^|/)(dtb|vendor_ramdisk|vendor_patch)(/|$)'; then
  echo "::error::Packaged ZIP unexpectedly contains vendor_boot/dtb payload" >&2
  exit 1
fi
if ! unzip -p "${zip_path}" anykernel.sh | grep -q '^split_boot;'; then
  echo "::error::Packaged anykernel.sh does not use split_boot/flash_boot flow" >&2
  exit 1
fi
zip_image_sha="$(unzip -p "${zip_path}" Image | sha256sum | cut -d' ' -f1)"
artifact_image_sha="$(sha256sum "${image}" | cut -d' ' -f1)"
if [[ "${zip_image_sha}" != "${artifact_image_sha}" ]]; then
  echo "::error::Image inside ZIP does not match built kernel Image" >&2
  exit 1
fi
zip_sha256="$(sha256sum "${zip_path}" | cut -d' ' -f1)"
printf '%s  %s\n' "${zip_sha256}" "${zip_name}" > "${zip_path}.sha256"
echo "AnyKernel3 ZIP: ${zip_path}"
echo "AnyKernel3 ZIP SHA-256: ${zip_sha256}"

mkdir -p "${artifacts}/evidence"
for file in "${WORKDIR}/source-preparation.json" "${WORKDIR}/config-report.json" \
  "${WORKDIR}/build-report.json" "${WORKDIR}/config-merge.log" "${WORKDIR}/build.log"; do
  if [[ -f "${file}" ]]; then
    cp -f "${file}" "${artifacts}/evidence/$(basename "${file}")"
  fi
done
cp -f "${ROOT}/locks/dependencies.json" "${artifacts}/evidence/dependencies.json"
cp -f "${ROOT}/locks/sukisu.json" "${artifacts}/evidence/sukisu.json"

python3 - "${ROOT}" "${WORKDIR}" "${zip_path}" "${zip_sha256}" "${artifact_image_sha}" "${ENABLE_KPM}" <<'PY'
import json
import sys
from pathlib import Path
root = Path(sys.argv[1])
workdir = Path(sys.argv[2])
zip_path = Path(sys.argv[3])
zip_sha256 = sys.argv[4]
image_sha256 = sys.argv[5]
kpm_enabled = sys.argv[6] == "true"
lock = json.loads((root / "locks/dependencies.json").read_text())
report = {
    "mode": "anykernel3-package",
    "anykernel3_commit": lock["anykernel3"]["commit"],
    "zip_path": str(zip_path),
    "zip_name": zip_path.name,
    "zip_sha256": zip_sha256,
    "zip_size": zip_path.stat().st_size,
    "kernel_image_sha256": image_sha256,
    "kernel_version": lock["kernel"]["version"],
    "kernel_commit": lock["kernel"]["commit"],
    "susfs_version": lock["susfs"]["susfs_version"],
    "kpm_enabled": kpm_enabled,
    "device": "astonc",
    "ota_assert_device": "OP5CF9L1",
    "target_partition": "/dev/block/by-name/boot",
    "is_slot_device": True,
    "patch_scope": lock["kernel_build"]["anykernel3_patch_scope"],
    "init_boot_untouched": True,
    "vendor_boot_untouched": True,
    "dtbo_untouched": True,
    "flash_started": False,
}
(workdir / "package-report.json").write_text(
    json.dumps(report, indent=2, sort_keys=True) + "\n"
)
(workdir / "artifacts/evidence/package-report.json").write_text(
    json.dumps(report, indent=2, sort_keys=True) + "\n"
)
PY

(
  cd "${artifacts}"
  find . -type f ! -name 'SHA256SUMS' -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
)
echo "SHA256SUMS written to ${artifacts}/SHA256SUMS"
echo "No device flashing was performed."