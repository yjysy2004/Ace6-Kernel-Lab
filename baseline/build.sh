#!/usr/bin/env bash
# Ace 6 R1 lab only. No device writes, no uploads, no automatic packaging.
set -euo pipefail
export LC_ALL=C PYTHONDONTWRITEBYTECODE=1 OPENBLAS_NUM_THREADS=1
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
MODE=${1:-verify}
case "$MODE" in verify|objects|image|ci-compile) ;; *) echo 'usage: bash build.sh verify|objects|image|ci-compile' >&2; exit 64;; esac
: "${WORK:?set WORK to a private Linux filesystem path}"
[[ $WORK = /* && $WORK != / && $WORK != *[[:space:]]* && $WORK != /storage/* ]] || exit 64
pin=$(python3 "$HERE/upstream.py" pins)
read -r REV SHA <<< "$pin"
PROFILE=${PROFILE:-daily-root}
features=$(python3 "$HERE/features.py" list "$PROFILE")
identity=$(python3 - "$HERE/plq110-identity.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8'))
print('\t'.join(d[k] for k in ('localversion', 'build_timestamp', 'build_version',
                               'build_user', 'build_host', 'manager_name', 'brand_prefix')))
PY
)
IFS=$'\t' read -r STOCK_LOCALVERSION STOCK_BUILD_TIMESTAMP STOCK_BUILD_VERSION \
  STOCK_BUILD_USER STOCK_BUILD_HOST MANAGER_NAME BRAND_PREFIX <<< "$identity"
WITH_FINASU=0
FINASU_BRANCH=
if [[ " $features " == *' finasu '* ]]; then
  WITH_FINASU=1
  read -r FINASU_REF FINASU_TAG FINASU_SIGNER <<< "$(python3 "$HERE/upstream.py" finasu-pins)"
  FINASU_BRANCH="${MANAGER_NAME}-${BRAND_PREFIX}-${PROFILE}-4k"
fi
export ACE6_BTF_DEDUP="$HERE/btf_dedup.py"
patches=(fengchi-ace6 hmbird-idle zone-mark ack-exports ack-io-locks ack-memory ack-task-data plq110-task-layout btf-dedup bbrv3)
for feature in $features; do
  case $feature in droidspaces|ntsync) patches+=("$feature");; esac
done
JOBS=${JOBS:-2}
[[ $JOBS =~ ^[1-9][0-9]?$ ]] || exit 64
SRC="$WORK/common"; OUT="$WORK/out"; LOG="$WORK/reports"
mkdir -p "$LOG"
if [[ -d $WORK/deps/usr/bin ]]; then
  export PATH="$WORK/deps/usr/bin:$PATH" BISON_PKGDATADIR="$WORK/deps/usr/share/bison"
  export C_INCLUDE_PATH="$WORK/deps/usr/include" LIBRARY_PATH="$WORK/deps/usr/lib/aarch64-linux-gnu"
fi
export KBUILD_BUILD_USER="$STOCK_BUILD_USER" KBUILD_BUILD_HOST="$STOCK_BUILD_HOST"
export KBUILD_BUILD_VERSION="$STOCK_BUILD_VERSION"
export KBUILD_BUILD_TIMESTAMP="$STOCK_BUILD_TIMESTAMP"
(cd "$HERE" && sha256sum -c inputs.sha256)
python3 "$HERE/test_abi.py" -v
python3 "$HERE/test_gki_policy.py" -v
python3 "$HERE/test_identity.py" -v
if [[ $MODE == verify ]]; then
  python3 "$HERE/check_sources.py" "$SRC"
  python3 "$HERE/check_objects.py" "$OUT"
  exit 0
fi
# No unguarded compilation on phones. Abort if temperature telemetry is missing there.
if [[ -e /sys/class/power_supply/battery || -d /storage/emulated/0 ]]; then
  [[ $JOBS == 1 ]] || { echo 'Mobile builds require JOBS=1.' >&2; exit 65; }
  python3 "$HERE/guard.py" --check
fi
pin_sha=${ACE6_READER_SHA:-}
if [[ $WITH_FINASU == 1 && $MODE == ci-compile && ! $pin_sha =~ ^[0-9a-f]{64}$ ]]; then
  echo 'Missing paired reader digest' >&2; exit 65
fi
state=$({ printf '%s\n' "$PROFILE" "$FINASU_BRANCH" "$pin_sha"; cat "$HERE/inputs.sha256" "$HERE/upstream.lock.json" "$HERE/features.py" "$HERE/build.sh" "$HERE/plq110-identity.json"; } | sha256sum | cut -d' ' -f1)
if [[ ! -d $SRC ]]; then
  [[ ! -e $OUT ]] || { echo 'Choose a fresh WORK: output directory already exists' >&2; exit 65; }
  ARCHIVE=${ARCHIVE:-$WORK/ace6-$REV.tar.gz}
  if [[ ! -f $ARCHIVE ]]; then
    curl -q -fLSs --retry 2 --connect-timeout 30 --max-time 2400 "https://codeload.github.com/OnePlusOSS/android_kernel_common_oneplus_sm8750/tar.gz/$REV" -o "$ARCHIVE"
  fi
  printf '%s  %s\n' "$SHA" "$ARCHIVE" | sha256sum -c -
  mkdir "$SRC"
  tar --no-same-owner -xzf "$ARCHIVE" --strip-components=1 -C "$SRC"
  for patch in "${patches[@]}"; do
    if [[ $patch == bbrv3 ]]; then
      # BBRv3 backport assumes a slightly newer Android 6.6 base; GNU patch
      # fuzz handles the 6.6.118 Kconfig/rcu/TLP context differences.
      patch -d "$SRC" -p1 --fuzz=3 --batch --forward < "$HERE/bbrv3.patch"
      sed -i 's#/\* Caller made space either from:->#/* Caller made space either from:#' "$SRC/net/ipv4/tcp_input.c"
      if find "$SRC" -name '*.rej' | grep -q .; then echo 'BBRv3 patch has rejects' >&2; exit 1; fi
    else
      git -C "$SRC" apply --check "$HERE/$patch.patch"
      git -C "$SRC" apply --whitespace=nowarn "$HERE/$patch.patch"
    fi
  done
  if [[ $WITH_FINASU == 1 ]]; then
    finasu_dir="$WORK/FinaSU"
    if [[ ! -d $finasu_dir/.git ]]; then
      git clone --branch "$FINASU_TAG" --single-branch https://github.com/LyraVoid/FinaSU.git "$finasu_dir"
    fi
    [[ $(git -C "$finasu_dir" rev-parse HEAD) == "$FINASU_REF" ]] || {
      echo 'FinaSU checkout does not match the locked commit.' >&2; exit 65;
    }
    [[ ! -f $finasu_dir/.git/shallow ]] || {
      echo 'FinaSU clone is shallow; the official version number would be wrong.' >&2; exit 65;
    }
    git -C "$finasu_dir" checkout -B "$FINASU_BRANCH" --no-track
    [[ $(git -C "$finasu_dir" rev-parse --abbrev-ref HEAD) == "$FINASU_BRANCH" ]] || {
      echo 'FinaSU local branch does not match the requested name.' >&2; exit 65;
    }
    git -C "$finasu_dir" apply --check "$HERE/finasu-compat.patch"
    git -C "$finasu_dir" apply --whitespace=nowarn "$HERE/finasu-compat.patch"
    ln -s "$finasu_dir/kernel" "$SRC/drivers/kernelsu"
    for patch in finasu-drivers susfs; do
      git -C "$SRC" apply --check "$HERE/$patch.patch"
      git -C "$SRC" apply --whitespace=nowarn "$HERE/$patch.patch"
    done
    install -m 0644 "$HERE/susfs/fs/susfs.c" "$SRC/fs/susfs.c"
    install -m 0644 "$HERE/susfs/include/linux/susfs.h" "$SRC/include/linux/susfs.h"
    install -m 0644 "$HERE/susfs/include/linux/susfs_def.h" "$SRC/include/linux/susfs_def.h"
    sh "$SRC/drivers/kernelsu/tools/check_susfs_inline.sh" "$SRC"
    if [[ -n $pin_sha ]]; then
      [[ $pin_sha =~ ^[0-9a-f]{64}$ ]] || exit 65
      install -m 0644 "$HERE/ace6_health.c" "$SRC/kernel/ace6_health.c"
      python3 - "$pin_sha" > "$SRC/kernel/ace6_pin.h" <<'PY'
import sys
print('static const u8 ace6_pin[32] = {' + ','.join(map(str, bytes.fromhex(sys.argv[1]))) + '};')
PY
      printf '\nobj-y += ace6_health.o\n' >> "$SRC/kernel/Makefile"
    fi
  fi
  printf '%s\n' "$state" > "$WORK/r2.inputs"
else
  [[ -f $WORK/r2.inputs && $(<"$WORK/r2.inputs") == "$state" ]] || {
    echo 'Old or mismatched profile. Use a fresh WORK for R2.' >&2; exit 65;
  }
fi
if [[ $WITH_FINASU == 1 ]]; then
  [[ -d $SRC/drivers/kernelsu && -f $SRC/fs/susfs.c ]] || {
    echo 'FinaSU/SUSFS tree is incomplete; use a fresh WORK.' >&2; exit 65;
  }
fi
python3 "$HERE/check_sources.py" "$SRC" | tee "$LOG/source-coverage.json"
if [[ " $features " == *' ntsync '* ]]; then
  python3 "$HERE/test_ntsync.py" "$SRC" | tee "$LOG/ntsync-source.txt"
fi
if [[ $MODE == ci-compile && ${GITHUB_ACTIONS:-} == true && ! -d /storage/emulated/0 && ! -e /sys/class/power_supply/battery ]]; then
  python3 "$HERE/test_task.py" "$SRC" | tee "$LOG/task-boundaries.txt"
fi
mkdir -p "$OUT"
python3 "$HERE/gki_policy.py" prepare "$OUT"
if [[ ! -e $OUT/.config ]]; then
  cp "$HERE/stock.config" "$OUT/.config"
  python3 "$HERE/features.py" apply "$PROFILE" "$OUT/.config"
  [[ -f "$HERE/bbrv3.config" ]] && cat "$HERE/bbrv3.config" >> "$OUT/.config"
  "$SRC/scripts/config" --file "$OUT/.config" --disable LOCALVERSION_AUTO --set-str LOCALVERSION "$STOCK_LOCALVERSION" \
    --set-str SYSTEM_TRUSTED_KEYS plq110-stock.pem
  cut -f1 "$HERE/stock-exports.tsv" > "$OUT/abi_symbollist.raw"
fi
cut -f1 "$HERE/stock-exports.tsv" | cmp - "$OUT/abi_symbollist.raw"
cc_args=()
if [[ ${USE_CCACHE:-0} == 1 ]]; then
  ccache --version
  cc_args=('CC=ccache clang')
fi
# The stock Image's 9116 exports drive trimming, not vendor access permissions.
make_args=(ALL_KMI_SYMBOLS=plq110-access.raw ABI_PROTECTED_EXPORTS_FILE=plq110-protected.raw)
if [[ $WITH_FINASU == 1 ]]; then
  # The official v2.2.2 APK's single v2 signer certificate is 716 bytes (0x2cc).
  make_args+=("KSU_REQUIRE_PREINIT=1" "KSU_EXPECTED_SIZE=0x2cc" "KSU_EXPECTED_HASH=$FINASU_SIGNER")
fi
kmake() { python3 "$HERE/guard.py" nice -n 15 make -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 "${cc_args[@]}" "${make_args[@]}" -j"$JOBS" "$@"; }
clang --version | tee "$LOG/toolchain.txt"
kmake olddefconfig
for opt in ARM64_4K_PAGES HMBIRD_SCHED ANDROID_VENDOR_HOOKS CFI_CLANG MODVERSIONS MODULE_SIG MODULE_SIG_PROTECT TRIM_UNUSED_KSYMS SECURITY_SELINUX DEBUG_INFO_BTF ARCH_WANTS_DYNAMIC_TASK_STRUCT GKI_DYNAMIC_TASK_STRUCT_SIZE ANDROID_KABI_RESERVE; do
  grep -Fxq "CONFIG_${opt}=y" "$OUT/.config" || { echo "missing $opt" >&2; exit 66; }
done
grep -Fxq 'CONFIG_UNUSED_KSYMS_WHITELIST="abi_symbollist.raw"' "$OUT/.config"
python3 "$HERE/features.py" config "$PROFILE" "$OUT/.config" | tee "$LOG/requested-config.json"
grep -Fxq 'CONFIG_GKI_TASK_STRUCT_VENDOR_SIZE_MAX=1024' "$OUT/.config"
if grep -Eq '^CONFIG_CFI_PERMISSIVE=[ym]' "$OUT/.config"; then exit 67; fi
if [[ $WITH_FINASU == 0 ]] && grep -Eq '^CONFIG_(KSU|KSU_SUSFS)=[ym]' "$OUT/.config"; then exit 67; fi
"$SRC/scripts/diffconfig" "$HERE/stock.config" "$OUT/.config" > "$LOG/config-delta.txt"
if [[ $WITH_FINASU == 1 && -n $pin_sha ]]; then
  kmake kernel/ace6_health.o 2>&1 | tee "$LOG/bridge.log"
fi
kmake drivers/android/vendor_hooks.o mm/vmscan.o kernel/sched/core.o kernel/sched/build_policy.o 2>&1 | tee "$LOG/objects.log"
python3 "$HERE/check_objects.py" "$OUT" | tee "$LOG/objects.json"
if [[ $MODE == image || $MODE == ci-compile ]]; then
  kmake Image 2>&1 | tee "$LOG/image.log"
  img="$OUT/arch/arm64/boot/Image"
  test -s "$img"
  if [[ $WITH_FINASU == 1 && -n $pin_sha ]]; then
    python3 - "$img" "$pin_sha" <<'PY'
import sys, pathlib
image = pathlib.Path(sys.argv[1]).read_bytes()
if bytes.fromhex(sys.argv[2]) not in image or b'BRIDGE_ABI=1' not in image:
    raise SystemExit('paired bridge missing from Image')
print('Ace6 Bridge v1 reader SHA-256:', sys.argv[2])
PY
  fi
  (cd "$(dirname "$img")" && sha256sum Image) | tee "$LOG/image.sha256"
  # CI runs the checks independently and retains an offline copy on failure.
  if [[ $MODE == ci-compile ]]; then exit 0; fi
  python3 "$HERE/gki_policy.py" audit "$img" | tee "$LOG/gki-policy.json"
  python3 "$HERE/features.py" image "$PROFILE" "$img" | tee "$LOG/features.json"
  python3 "$HERE/check_layout.py" "$OUT/vmlinux" "$PROFILE" | tee "$LOG/task-layout.json"
  # 2: missing scanned dependency; 1: wider stock mismatch. Neither is a release.
  python3 "$HERE/check_abi.py" "$img" | tee "$LOG/image-abi.json"
  echo 'Offline export checks passed. Both recovery environments still need physical testing.'
fi
