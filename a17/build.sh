#!/bin/bash
# KG5m A17 kit: Infinity-X 4.3 (A17 QPR0) на дереве TrebleDroid android-17.0.
# Полностью отдельный кит: основной A16-кит (scripts/build.sh, patches/, local_manifests/)
# не используется и не изменяется.
# Использование: bash a17/build.sh <a64|arm> <N|S>
#   N — vanilla без phh-su (treble_<arch>_bvN), S — vanilla со встроенным phh-superuser (bvS)
# Переменные: SMOKE=1 — без сборки; FUCKBPF=1 — доп. прогон fuck-bpf (sixteen-qpr2)
set -e

ARCH="${1:-a64}"
SU="${2:-N}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
KG5M_DIR="$(dirname "$SCRIPT_DIR")"
JOBS="$(nproc)"
TREE=device/phh/treble

case "$ARCH" in a64|arm) ;; *) echo "ERROR: архитектура должна быть a64|arm"; exit 1 ;; esac
case "$SU" in N|S) ;; *) echo "ERROR: su-вариант должен быть N|S"; exit 1 ;; esac

TARGET="treble_${ARCH}_bv${SU}"
echo "==> A17-кит | база: Infinity-X 4.3 (manifest 17) | дерево: TD android-17.0 | таргет: $TARGET"
trap 'echo "==> df на выходе:"; df -h . 2>/dev/null || true' EXIT

if [ ! -d .repo ]; then
    repo init --depth=1 -u https://github.com/ProjectInfinity-X/manifest.git -b 17
fi
mkdir -p .repo/local_manifests
cp "$SCRIPT_DIR/local_manifests/infinity-17.xml" .repo/local_manifests/kg5m-a17.xml

echo "==> repo sync"
repo sync -c -j"$JOBS" --no-tags --no-clone-bundle --fail-fast

if [ ! -d "$TREE/tdgsi_a64_ab" ]; then
    echo "ERROR: $TREE/tdgsi_a64_ab не найден — device tree не тот (нужен TD android-17.0)"
    exit 1
fi

echo "==> KG5m-файлы -> $TREE"
cp -v "$KG5M_DIR/device-overlay/device/phh/treble/kg5m.prop" \
      "$KG5M_DIR/device-overlay/device/phh/treble/kg5m.rc" \
      "$KG5M_DIR/device-overlay/device/phh/treble/kg5m_ram.sh" \
      "$KG5M_DIR/device-overlay/device/phh/treble/kg5m_game_mode.sh" \
      "$KG5M_DIR/device-overlay/device/phh/treble/kg5m_game_mode.rc" \
      "$KG5M_DIR/device-overlay/device/phh/treble/kg5m_common.mk" \
      "$SCRIPT_DIR/device-overlay/device/phh/treble/kg5m_infinity17.mk" \
      "$TREE/"

echo "==> VNDK: вендор KG5m = v30, оставляем 30-31 (адаптер перекрывает gsi_release.mk и base.mk TD)"
if [ ! -d prebuilts/vndk/v30 ]; then
    echo "WARN: prebuilts/vndk/v30 не синкнулся (нет на теге A17) — список VNDK урезается до 31"
    echo "      вендор v30 пойдёт на текущем снапшоте через vndk-detect; следи за логами vendor"
    sed -i 's/^PRODUCT_EXTRA_VNDK_VERSIONS.*/PRODUCT_EXTRA_VNDK_VERSIONS := 31/' \
        "$TREE/kg5m_infinity17.mk"
fi

echo "==> RRO-оверлей KG5m -> vendor/hardware_overlay"
mkdir -p vendor/hardware_overlay/Tecno
cp -r "$KG5M_DIR/device-overlay/vendor_hardware_overlay/Tecno/KG5m" vendor/hardware_overlay/Tecno/

echo "==> generate.sh: таргеты treble_{arm64,a64,arm}_{a,b}* с адаптером kg5m_infinity17"
(cd "$TREE" && bash generate.sh kg5m_infinity17)
grep -q "kg5m_infinity17.mk" "$TREE/treble_${ARCH}_bv${SU}.mk" || {
    echo "ERROR: адаптер не попал в сгенерированный $TREE/treble_${ARCH}_bv${SU}.mk"; exit 1;
}

if [ "${FUCKBPF:-0}" = "1" ]; then
    echo "==> fuck-bpf (sixteen-qpr2): опциональный прогон — по умолчанию A17 обходит BPF рантайм-тогглом treble_app"
    [ -d fuck-bpf ] || git clone --depth=1 -b sixteen-qpr2 https://github.com/Doze-off/fuck-bpf.git
    git config --global user.name "KG5m Builder"
    git config --global user.email "kg5m@build.local"
    ROOT="$PWD"
    for MB in $(cd fuck-bpf && find . -name '*.patch' -exec dirname {} \; | sort -u); do
        for P in "$ROOT"/fuck-bpf/"$MB"/*.patch; do
            echo "  -> ${MB}/$(basename "$P")"
            if (cd "$MB" && git apply --reverse --check "$P") 2>/dev/null; then
                echo "     уже применён — пропуск"
                continue
            fi
            if (cd "$MB" && git apply --whitespace=nowarn "$P") 2>/dev/null; then
                (cd "$MB" && git add -A >/dev/null 2>&1 && git commit -qm "kg5m-a17: $(basename "$P")" >/dev/null 2>&1 || true)
                echo "     git apply: OK"
                continue
            fi
            (cd "$MB" && R=$(git remote | head -1) && git fetch --unshallow "$R") || true
            if (cd "$MB" && git am --abort >/dev/null 2>&1 || true; git am "$P") 2>/dev/null; then
                echo "     git am -3: OK"
                continue
            fi
            (cd "$MB" && git am --abort >/dev/null 2>&1 || true; git checkout -- . 2>/dev/null || true)
            if (cd "$MB" && patch -p1 -t -N -l -F3 --no-backup-if-mismatch < "$P"); then
                (cd "$MB" && git add -A >/dev/null 2>&1 && git commit -qm "kg5m-a17: $(basename "$P")" >/dev/null 2>&1 || true)
                echo "     patch -F3: OK"
            else
                echo "PATCH FAILED: $MB/$(basename "$P") — нужен адаптированный вариант (по образцу patches/fuck-bpf-fix основного кита)"
                exit 1
            fi
        done
    done
fi

source build/envsetup.sh
lunch "$TARGET-userdebug"

if [ "${SMOKE:-0}" = "1" ]; then
    echo "SMOKE OK: sync + kg5m-файлы + generate + lunch $TARGET прошли, сборка пропущена"
    exit 0
fi

echo "==> Сборка systemimage"
mka systemimage -j"$JOBS"

OUT_DIR="out/target/product/tdgsi_${ARCH}_ab"
echo "==> Упаковка артефактов"
bash "$KG5M_DIR/scripts/pack_artifacts.sh" "$OUT_DIR/system.img" "kg5m_infinity17_${ARCH}_${SU}"

echo "Готово. Артефакты: $OUT_DIR/kg5m_infinity17_${ARCH}_${SU}.img{,.gz}"
