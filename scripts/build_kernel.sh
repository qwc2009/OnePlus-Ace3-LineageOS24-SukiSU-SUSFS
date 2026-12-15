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
resource_preflight_log="${WORKDIR}/resource-preflight.log"
monitor_log="${WORKDIR}/resource-monitor.log"
build_plan_json="${WORKDIR}/build-plan.json"

# Conservative fixed parallelism: LTO vmlinux.o linking is memory heavy and the
# previous uncontrolled $(nproc) run was terminated by the runner (exit 143).
BUILD_JOBS=2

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

mkdir -p "${artifacts}" "${WORKDIR}"

# --- Ported from Action-Build SukiSU-Nova FAST_BUILD (LLVM/Clang environment) ---
CCACHE_SETUP_LOG="${WORKDIR}/ccache-setup.log"
CCACHE_AVAILABLE=false
CCACHE_BIN="$(command -v ccache || true)"
if [[ -z "${CCACHE_BIN}" ]] && command -v sudo >/dev/null 2>&1; then
  echo "ccache not found; attempting apt installation" > "${CCACHE_SETUP_LOG}"
  if sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ccache >> "${CCACHE_SETUP_LOG}" 2>&1; then
    CCACHE_BIN="$(command -v ccache || true)"
  else
    echo "WARNING: ccache installation failed; continuing without ccache" >> "${CCACHE_SETUP_LOG}"
  fi
else
  echo "ccache lookup: ${CCACHE_BIN:-not found}" > "${CCACHE_SETUP_LOG}"
fi
if [[ -n "${CCACHE_BIN}" && -x "${CCACHE_BIN}" ]]; then
  CCACHE_AVAILABLE=true
fi
export CCACHE_COMPILERCHECK="none"
export CCACHE_NOHASHDIR="true"
export CCACHE_NOHARDLINK="true"
export CCACHE_IS_KERNEL_COMPILING="true"
export CCACHE_MAXSIZE="5G"
export CCACHE_DIR="${WORKDIR}/ccache"
mkdir -p "${CCACHE_DIR}"
export PATH="/usr/lib/ccache:${clang_root}/bin:${PATH}"
export LD_LIBRARY_PATH="${clang_root}/lib64:${LD_LIBRARY_PATH:-}"
if [[ "${CCACHE_AVAILABLE}" == "true" ]]; then
  "${CCACHE_BIN}" -M "${CCACHE_MAXSIZE}" 2>&1 | tee -a "${CCACHE_SETUP_LOG}" || true
fi

# LLVM/Clang environment (libclang path, clang version stays locked)
if [[ -d "${clang_root}/lib" ]]; then
  export LIBCLANG_PATH="${clang_root}/lib"
elif [[ -d "${clang_root}/lib64" ]]; then
  export LIBCLANG_PATH="${clang_root}/lib64"
else
  export LIBCLANG_PATH="$(clang --print-resource-dir 2>/dev/null | sed 's|/lib/clang/.*||')/lib"
fi
echo "LIBCLANG_PATH=${LIBCLANG_PATH}" | tee -a "${CCACHE_SETUP_LOG}"

# CC wrapper: ccache <locked real clang> "$@" (direct clang fallback if ccache unavailable)
REAL_CLANG_BIN="${clang_root}/bin/clang"
CC_WRAPPER="${WORKDIR}/cc-wrapper"
if [[ "${CCACHE_AVAILABLE}" == "true" ]]; then
  printf '#!/bin/bash\nexec "%s" "%s" "$@"\n' "${CCACHE_BIN}" "${REAL_CLANG_BIN}" > "${CC_WRAPPER}"
else
  printf '#!/bin/bash\nexec "%s" "$@"\n' "${REAL_CLANG_BIN}" > "${CC_WRAPPER}"
fi
chmod +x "${CC_WRAPPER}"
echo "CC_WRAPPER=${CC_WRAPPER} (real_clang=${REAL_CLANG_BIN}, ccache=${CCACHE_AVAILABLE})" | tee -a "${CCACHE_SETUP_LOG}"

# LLD wrapper with ThinLTO cache (3 GiB cache, bounded thinlto jobs)
LLD_BIN="${clang_root}/bin/ld.lld"
if [[ ! -x "${LLD_BIN}" ]]; then
  LLD_BIN="$(command -v ld.lld || true)"
fi
if [[ -z "${LLD_BIN}" || ! -x "${LLD_BIN}" ]]; then
  echo "::error::ld.lld is required for the FAST_BUILD LLD wrapper" >&2
  exit 1
fi
LDCACHE_DIR="${WORKDIR}/.thinlto-cache"
mkdir -p "${LDCACHE_DIR}"
THINLTO_CACHE_POLICY="cache_size_bytes=3g"
LD_WRAPPER="${WORKDIR}/ld-wrapper"
printf '#!/bin/bash\nexec "%s" "$@" --thinlto-cache-dir="%s" --thinlto-cache-policy=%s --thinlto-jobs=%s\n' \
  "${LLD_BIN}" "${LDCACHE_DIR}" "${THINLTO_CACHE_POLICY}" "${BUILD_JOBS}" > "${LD_WRAPPER}"
chmod +x "${LD_WRAPPER}"
echo "LD_WRAPPER=${LD_WRAPPER} (lld=${LLD_BIN}, cache=${LDCACHE_DIR}, policy=${THINLTO_CACHE_POLICY}, thinlto_jobs=${BUILD_JOBS})" | tee -a "${CCACHE_SETUP_LOG}"

PAHOLE_BIN="$(command -v pahole || true)"
if [[ -z "${PAHOLE_BIN}" || ! -x "${PAHOLE_BIN}" ]]; then
  echo "::error::pahole is required (dwarves package) for FAST_BUILD compile" >&2
  exit 13
fi

USE_LLVM_IAS=false
for build_cfg in "${kernel_source}"/build.config*; do
  [[ -f "${build_cfg}" ]] || continue
  if grep -q '^LLVM_IAS=1' "${build_cfg}"; then
    USE_LLVM_IAS=true
  fi
done

kernel_real_path="$(cd "${kernel_source}" && pwd -P)"
DEBUG_PREFIX_MAP="-fdebug-prefix-map=${kernel_real_path}=."
MACRO_PREFIX_MAP="-fmacro-prefix-map=${kernel_real_path}=."
FILE_PREFIX_MAP="-ffile-prefix-map=${kernel_real_path}=."
KCFLAGS_FAST="${DEBUG_PREFIX_MAP} ${FILE_PREFIX_MAP} -no-canonical-prefixes -O2 -pipe -Wno-error -fno-stack-protector -D__ANDROID_COMMON_KERNEL__"
KCPPFLAGS_FAST="${MACRO_PREFIX_MAP}"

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
  "CC=${CC_WRAPPER}"
  "HOSTCC=${CC_WRAPPER}"
  "HOSTLD=ld.lld"
  "LD=${LD_WRAPPER}"
  "PAHOLE=${PAHOLE_BIN}"
  "KCFLAGS=${KCFLAGS_FAST}"
  "KCPPFLAGS=${KCPPFLAGS_FAST}"
  "CLANG_TRIPLE=${clang_triple}"
  "CROSS_COMPILE=${cross_compile}"
  "-j${BUILD_JOBS}"
)
if [[ "${USE_LLVM_IAS}" == "true" ]]; then
  make_args+=(LLVM_IAS=1)
fi
while IFS= read -r flag; do
  make_args+=("${flag}")
done < <(jq -er '.kernel_build.additional_make_flags[]' "${LOCK}")

python3 - "${WORKDIR}/fast-build-env.json" "${CCACHE_AVAILABLE}" "${CCACHE_BIN}" "${CCACHE_DIR}" \
  "${CCACHE_MAXSIZE}" "${CC_WRAPPER}" "${REAL_CLANG_BIN}" "${LD_WRAPPER}" "${LLD_BIN}" \
  "${LDCACHE_DIR}" "${THINLTO_CACHE_POLICY}" "${BUILD_JOBS}" "${PAHOLE_BIN}" "${LIBCLANG_PATH}" \
  "${KCFLAGS_FAST}" "${KCPPFLAGS_FAST}" "${USE_LLVM_IAS}" "${CCACHE_SETUP_LOG}" <<'PY'
import json
import sys
from pathlib import Path

out = Path(sys.argv[1])
keys = [
    "ccache_available",
    "ccache_bin",
    "ccache_dir",
    "ccache_maxsize",
    "cc_wrapper",
    "real_clang_bin",
    "ld_wrapper",
    "lld_bin",
    "thinlto_cache_dir",
    "thinlto_cache_policy",
    "thinlto_jobs",
    "pahole_bin",
    "libclang_path",
    "kcflags",
    "kcppflags",
    "use_llvm_ias",
    "ccache_setup_log",
]
values = sys.argv[2:]
report = {key: value for key, value in zip(keys, values)}
report["ccache_available"] = report["ccache_available"] == "true"
report["use_llvm_ias"] = report["use_llvm_ias"] == "true"
report["source"] = "Action-Build SukiSU-Nova .github/workflows/Build Kernel OnePlus.yml FAST_BUILD (adapted to LineageOS 24 Ace 3 tree)"
out.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
PY

# Capture runner resources and current LTO configuration before compilation.
python3 - "${out}" "${resource_preflight_log}" "${build_plan_json}" "${BUILD_JOBS}" <<'PY'
import json
import os
import platform
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

out = Path(sys.argv[1])
human_log = Path(sys.argv[2])
plan_json = Path(sys.argv[3])
jobs = int(sys.argv[4])

def run(cmd):
    try:
        return subprocess.check_output(cmd, text=True, stderr=subprocess.STDOUT).strip()
    except Exception as exc:
        return f"<unavailable: {exc}>"

meminfo = {}
for line in Path("/proc/meminfo").read_text().splitlines():
    if ":" in line:
        key, value = line.split(":", 1)
        meminfo[key.strip()] = value.strip()

config_text = (out / ".config").read_text()
lto = {}
for line in config_text.splitlines():
    if line.startswith("CONFIG_LTO") or line.startswith("CONFIG_THINLTO"):
        if "=" in line:
            key, value = line.split("=", 1)
            lto[key] = value
# Handle "# CONFIG_... is not set" entries.
for line in config_text.splitlines():
    if line.startswith("# CONFIG_") and line.endswith(" is not set"):
        key = line[2:].split(" ", 1)[0]
        if key.startswith("CONFIG_LTO") or key.startswith("CONFIG_THINLTO"):
            lto[key] = "n"

disk_out = shutil.disk_usage(out)
disk_root = shutil.disk_usage("/")
cpu_count = os.cpu_count()
snapshot = {
    "timestamp_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "hostname": platform.node(),
    "kernel": platform.release(),
    "machine": platform.machine(),
    "cpu_count": cpu_count,
    "build_jobs": jobs,
    "meminfo_kb": meminfo,
    "swap": run(["swapon", "--show", "--bytes"]),
    "free_m": run(["free", "-m"]),
    "disk_out_free_bytes": disk_out.free,
    "disk_out_total_bytes": disk_out.total,
    "disk_root_free_bytes": disk_root.free,
    "disk_root_total_bytes": disk_root.total,
    "cgroup_memory_current": run(["cat", "/sys/fs/cgroup/memory.current"])
    if Path("/sys/fs/cgroup/memory.current").exists()
    else None,
    "cgroup_memory_max": run(["cat", "/sys/fs/cgroup/memory.max"])
    if Path("/sys/fs/cgroup/memory.max").exists()
    else None,
    "lto_config": lto,
}
plan = {
    "mode": "kernel-image-build-plan",
    "jobs": jobs,
    "parallelism_policy": "fixed -j2 to limit LTO vmlinux.o memory peak",
    "lto_config": lto,
    "resource_snapshot": snapshot,
}
human_log.write_text(
    "\n".join(
        [
            "== Resource preflight ==",
            f"timestamp_utc={snapshot['timestamp_utc']}",
            f"host={platform.node()} machine={platform.machine()} kernel={platform.release()}",
            f"cpu_count={cpu_count} build_jobs={jobs}",
            f"disk_root_free={disk_root.free} disk_out_free={disk_out.free}",
            "--- lto_config ---",
            *[f"{k}={v}" for k, v in sorted(lto.items())],
            "--- free -m ---",
            snapshot["free_m"],
            "--- swapon --show --bytes ---",
            snapshot["swap"],
            "--- /proc/meminfo (selected) ---",
            *[
                f"{k}: {v}"
                for k, v in meminfo.items()
                if k
                in {
                    "MemTotal",
                    "MemFree",
                    "MemAvailable",
                    "SwapTotal",
                    "SwapFree",
                    "Committed_AS",
                    "CommitLimit",
                }
            ],
            "",
        ]
    )
)
plan_json.write_text(json.dumps(plan, indent=2, sort_keys=True) + "\n")
print(human_log.read_text(), end="")
PY

: > "${log_file}"
: > "${monitor_log}"
bash "${ROOT}/scripts/resource_monitor.sh" "${monitor_log}" 10 "${out}" &
monitor_pid="$!"

cleanup_monitor() {
  if [[ -n "${monitor_pid:-}" ]]; then
    if kill -0 "${monitor_pid}" 2>/dev/null; then
      kill "${monitor_pid}" 2>/dev/null || true
      wait "${monitor_pid}" 2>/dev/null || true
    fi
    monitor_pid=""
  fi
}
append_final_snapshot() {
  local label="$1"
  {
    echo "=== final snapshot (${label}) $(date -u +%FT%TZ) ==="
    uptime
    free -m
    swapon --show --bytes 2>/dev/null || true
    df -h "${out}" / 2>/dev/null || true
    echo
  } >> "${monitor_log}" 2>&1
}
trap cleanup_monitor EXIT

echo "== Kernel image build ==" | tee -a "${log_file}"
echo "build_jobs=${BUILD_JOBS}" | tee -a "${log_file}"
echo "build command: make ${make_args[*]} ${kernel_image_name}" | tee -a "${log_file}"
echo "resource monitor log: ${monitor_log}" | tee -a "${log_file}"
if [[ "${CCACHE_AVAILABLE}" == "true" ]]; then
  echo "--- ccache stats before build ---" | tee -a "${log_file}"
  "${CCACHE_BIN}" -s 2>&1 | tee -a "${log_file}" || true
fi

set +e
make "${make_args[@]}" "${kernel_image_name}" 2>&1 | tee -a "${log_file}"
make_status="${PIPESTATUS[0]}"
set -e
cleanup_monitor
if [[ "${CCACHE_AVAILABLE}" == "true" ]]; then
  echo "--- ccache stats after build ---" | tee -a "${log_file}"
  "${CCACHE_BIN}" -s 2>&1 | tee -a "${log_file}" || true
fi
if [[ "${make_status}" -ne 0 ]]; then
  append_final_snapshot "failure exit=${make_status}"
  mkdir -p "${artifacts}/evidence"
  cp -f "${log_file}" "${artifacts}/evidence/build.log" 2>/dev/null || true
  cp -f "${monitor_log}" "${artifacts}/evidence/resource-monitor.log" 2>/dev/null || true
  cp -f "${resource_preflight_log}" "${artifacts}/evidence/resource-preflight.log" 2>/dev/null || true
  cp -f "${build_plan_json}" "${artifacts}/evidence/build-plan.json" 2>/dev/null || true
  cp -f "${WORKDIR}/fast-build-env.json" "${artifacts}/evidence/fast-build-env.json" 2>/dev/null || true
  cp -f "${CCACHE_SETUP_LOG}" "${artifacts}/evidence/ccache-setup.log" 2>/dev/null || true
  if [[ "${make_status}" -eq 137 || "${make_status}" -eq 143 ]]; then
    echo "::error::Kernel build was terminated by a signal (exit code ${make_status}); likely memory pressure or runner shutdown. See ${log_file} and ${monitor_log}" >&2
  else
    echo "::error::Kernel build failed with exit code ${make_status}; see ${log_file} and ${monitor_log}" >&2
  fi
  exit "${make_status}"
fi
append_final_snapshot "success"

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
mkdir -p "${artifacts}/evidence"
cp -f "${log_file}" "${artifacts}/evidence/build.log"
cp -f "${monitor_log}" "${artifacts}/evidence/resource-monitor.log"
cp -f "${resource_preflight_log}" "${artifacts}/evidence/resource-preflight.log"
cp -f "${build_plan_json}" "${artifacts}/evidence/build-plan.json"
cp -f "${WORKDIR}/fast-build-env.json" "${artifacts}/evidence/fast-build-env.json"
cp -f "${CCACHE_SETUP_LOG}" "${artifacts}/evidence/ccache-setup.log"
thinlto_cache_size_bytes="$(du -sb "${LDCACHE_DIR}" 2>/dev/null | awk '{print $1}' || echo 0)"
image_sha256="$(sha256sum "${image_path}" | cut -d' ' -f1)"
echo "kernel image: ${image_path}"
echo "kernel image size: ${image_size}"
echo "kernel image sha256: ${image_sha256}"

python3 - "${WORKDIR}" "${image_sha256}" "${image_size}" "${log_file}" "${BUILD_JOBS}" "${build_plan_json}" "${resource_preflight_log}" "${monitor_log}" "${WORKDIR}/fast-build-env.json" "${thinlto_cache_size_bytes}" "${make_args[@]}" <<'PY'
import json
import subprocess
import sys
from pathlib import Path

workdir = Path(sys.argv[1])
image_sha256 = sys.argv[2]
image_size = int(sys.argv[3])
log_file = sys.argv[4]
jobs = int(sys.argv[5])
build_plan_file = Path(sys.argv[6])
resource_preflight_log = sys.argv[7]
monitor_log = sys.argv[8]
fast_build_file = Path(sys.argv[9])
thinlto_cache_size_bytes = int(sys.argv[10] or 0)
make_args = sys.argv[11:]
kernel_release = None
release_file = workdir / "artifacts/kernel-release.txt"
if release_file.exists():
    kernel_release = release_file.read_text().strip()
plan = json.loads(build_plan_file.read_text()) if build_plan_file.exists() else {}
report = {
    "mode": "kernel-image-build",
    "build_started": True,
    "build_completed": True,
    "build_jobs": jobs,
    "parallelism_policy": "fixed -j2",
    "make_command": "make " + " ".join(make_args),
    "build_log": log_file,
    "resource_preflight_log": resource_preflight_log,
    "resource_monitor_log": monitor_log,
    "lto_config": plan.get("lto_config", {}),
    "resource_snapshot": plan.get("resource_snapshot", {}),
    "fast_build_env": json.loads(fast_build_file.read_text()) if fast_build_file.exists() else {},
    "thinlto_cache_size_bytes": thinlto_cache_size_bytes,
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