#!/bin/bash
# Сборка KG5m GSI. Использование: bash scripts/build.sh <axion|infinity> [a64|arm] [vanilla|litegapps]
set -e

BASE="${1:-axion}"
ARCH="${2:-a64}"
VARIANT="${3:-vanilla}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
KG5M_DIR="$(dirname "$SCRIPT_DIR")"
JOBS="$(nproc)"

case "$BASE" in
    axion)
        MANIFEST_URL="https://github.com/AxionAOSP/android.git"
        MANIFEST_BRANCH="lineage-23.2"
        LMANIFEST="axion-23.2.xml"
        ;;
    infinity)
        MANIFEST_URL="https://github.com/ProjectInfinity-X/manifest.git"
        MANIFEST_BRANCH="16"
        LMANIFEST="infinity-16.xml"
        ;;
    *)
        echo "ERROR: база должна быть axion или infinity"; exit 1 ;;
esac
case "$ARCH" in
    a64|arm) ;;
    *) echo "ERROR: архитектура должна быть a64 или arm"; exit 1 ;;
esac

TARGET="kg5m_${BASE}_gsi_${ARCH}"
echo "==> База: $BASE | Арх: $ARCH | Вариант: $VARIANT | Таргет: $TARGET"
trap 'echo "==> df на выходе:"; df -h / /mnt/build 2>/dev/null || df -h /' EXIT

if [ ! -d .repo ]; then
    repo init --depth=1 -u "$MANIFEST_URL" -b "$MANIFEST_BRANCH"
fi
mkdir -p .repo/local_manifests
cp "$KG5M_DIR/local_manifests/$LMANIFEST" .repo/local_manifests/kg5m.xml

echo "==> $(date -u +%H:%M:%S) repo sync (timeout 45m, 3 попытки — googlesource периодически отдаёт HTTP 503, mine #5b)"
SYNC_OK=0
for ATTEMPT in 1 2 3; do
    if [ "$ATTEMPT" -gt 1 ]; then
        echo "==> чистка tmp_pack_* после провала (ENOSPC-профилактика, mine #5c)"
        find .repo -type f \( -name "tmp_pack_*" -o -name "*.pack.tmp" \) -delete 2>/dev/null || true
        df -h /mnt/build | tail -1 || true
    fi
    FF="--fail-fast"
    [ "$ATTEMPT" -gt 1 ] && FF=""
    if timeout 45m repo sync -c -j"$JOBS" --no-tags --no-clone-bundle $FF; then
        SYNC_OK=1; break
    fi
    echo "==> sync попытка $ATTEMPT провалилась rc=$? (503/сеть?) — повтор через 30с"
    sleep 30
done
[ "$SYNC_OK" = "1" ] || { echo "SYNC FAILED: 3 попытки исчерпаны"; exit 1; }
echo "==> $(date -u +%H:%M:%S) sync OK"

echo "==> Применение KG5m-патчей"
bash "$KG5M_DIR/patches/apply_kg5m.sh" "$KG5M_DIR"

# mine #7: у doze base.mk:269 `PRODUCT_EXTRA_VNDK_VERSIONS += 28 29 30` — в A16 снапшотов 28/29 нет,
# а официальный gsi_release.mk тянет 31-34. Бюджет владельца: только 30-31 (KG5m vendor=A11 → v30 обязателен),
# 32-34 режем за размер. base.mk парсится ПОСЛЕ gsi_release.mk, поэтому := перебивает его список.
BASE_MK=device/phh/treble/base.mk
if [ -f "$BASE_MK" ]; then
    sed -i 's/^PRODUCT_EXTRA_VNDK_VERSIONS += 28 29 30$/PRODUCT_EXTRA_VNDK_VERSIONS := 30 31/' "$BASE_MK"
    echo "==> VNDK EXTRA-версии: $(grep -n 'PRODUCT_EXTRA_VNDK_VERSIONS' "$BASE_MK" | head -1)"
fi

# mine #12 (run 48363170409 #41): снапшот v30 из waydroid собран soong'ом эпохи A13 —
# его Android.bp держат свойство notice, которого в soong A16 больше нет
# (unrecognized property "notice" на генерации ninja). Вычищаем строки notice —
# на прекомпилированные снапшоты лицензионные пути не влияют.
for BP in prebuilts/vndk/v30/*/Android.bp; do
    [ -f "$BP" ] || continue
    sed -i '/^[[:space:]]*notice: /d' "$BP"
done

# mine #14 (runs 48375538322 #43 / 48381574249 #44): platform_testing/tools/automotive/proxy
# зависит от cuttlefish_base из удалённого cuttlefish. Сам platform_testing удалять нельзя —
# в нём tradefed_defaults/tradefed_errorprone_defaults (libraries/tradefed-error-prone) и
# MotionTestDefaults (libraries/motion), на них ссылаются AdServices/loganalysis/suite_harness.
# Вырезаем единственный зависящий каталог.
rm -rf platform_testing/tools/automotive/proxy

# mine #25 (run 48451673895 #57): platform_tests (platform_testing/Android.bp) в списке tests
# тянет CuttlefishRilTests/CuttlefishWifiTests из удалённого trim'ом cuttlefish. Это
# единственные cuttlefish-зависимости во всём файле (остальные агрегаторы резолвятся) —
# вырезаем обе строки из списка.
PT_BP=platform_testing/Android.bp
if [ -f "$PT_BP" ] && grep -q '"CuttlefishRilTests"' "$PT_BP"; then
    sed -i '/"CuttlefishRilTests",/d; /"CuttlefishWifiTests",/d' "$PT_BP"
    echo "==> platform_tests: cuttlefish-тесты вырезаны"
fi

# mine #27 (run 48461543789 #59): otatools_package_dep_bins (build/make/tools/otatools_package)
# в srcs тянет "//device/generic/goldfish:mk_combined_img" — goldfish вырезан trim'ом.
# Проверено: это единственная goldfish-ссылка в файле. Вырезаем строку.
OTA_BP=build/make/tools/otatools_package/Android.bp
if [ -f "$OTA_BP" ] && grep -q 'goldfish:mk_combined_img' "$OTA_BP"; then
    sed -i '/"\/\/device\/generic\/goldfish:mk_combined_img",/d' "$OTA_BP"
    echo "==> otatools_package: mk_combined_img (goldfish) вырезан"
fi

# mine #17 (runs 48401396184 #47 / 48407559922 #48): libassemblevintf/assemble_vintf
# (system/libvintf) зависят от libvts_vintf_test_common — модуль определён в
# test/vts-testcase/hal/treble/vintf (репо выпилено trim'ом целиком ради testcase-хвостов).
# Возвращаем только модуль: три файла из AOSP android-16.0.0_r4 вендорены в extras/
# (bp лежит как .bp.in — soong сканирует ВЕСЬ корень дерева, включая kg5m/extras,
# иначе «already defined»; run 48407559922 #48).
VTSC=test/vts-testcase/hal/treble/vintf/libvts_vintf_test_common
if [ ! -f "$VTSC/Android.bp" ]; then
    mkdir -p "$VTSC/include/libvts_vintf_test_common"
    cp "$KG5M_DIR/extras/libvts_vintf_test_common/Android.bp.in" "$VTSC/Android.bp"
    cp "$KG5M_DIR/extras/libvts_vintf_test_common/common.cpp" "$VTSC/"
    cp -r "$KG5M_DIR/extras/libvts_vintf_test_common/include/." "$VTSC/include/"
    echo "==> восстановлен $VTSC (модуль для libassemblevintf)"
fi

# mine #18 (run 48413429760 #49): test/vts/tests/kernel_proc_file_api_test зависит от
# vts_vndk_utils, определённого в выпиленном test/vts-testcase/vndk. tests/ — только
# тестовые модули, GSI не нужны (vts-tradefed живёт в tools/). Вырезаем каталог целиком.
rm -rf test/vts/tests

# mine #26 (run 48455843183 #58): trusty/vendor/google/aosp/scripts (dirgroup
# trusty_aosp_dirgroups) ссылается на :trusty_dirgroup_test_vts-testcase_hal_treble_vintf_aidl —
# модуль объявлен 5-строчным Android.bp в вырезанном hal-testcase (добавлен AOSP в r3).
# Проверено по диффу r2→r3: это единственный trusty_dirgroup_test_* в списке.
TDIRG=test/vts-testcase/hal/treble/vintf/aidl
if [ ! -f "$TDIRG/Android.bp" ]; then
    mkdir -p "$TDIRG"
    cat > "$TDIRG/Android.bp" <<'BP'
dirgroup {
    name: "trusty_dirgroup_test_vts-testcase_hal_treble_vintf_aidl",
    dirs: ["."],
    visibility: ["//trusty/vendor/google/aosp/scripts"],
}
BP
    echo "==> восстановлен $TDIRG/Android.bp (dirgroup для trusty)"
fi

# mine #30 (run 48477061776 #63): vts-testcase/kernel возвращён (#29) ради gen_ltp_config,
# но его python_test_host vts_kernel_checkpoint_test/vts_kernel_fuse_bpf_test зависят от
# python-lib vts_vndk_utils — она определена в по-прежнему вырезанном test/vts-testcase/vndk
# (см. #18). Проверено по зеркалу: других ссылок на vts_vndk_utils в репо нет. Вырезаем строку
# из libs (тест-хосты в GSI не входят).
for KTEST_BP in test/vts-testcase/kernel/checkpoint/Android.bp test/vts-testcase/kernel/fuse_bpf/Android.bp; do
    if [ -f "$KTEST_BP" ] && grep -q '"vts_vndk_utils"' "$KTEST_BP"; then
        sed -i '/"vts_vndk_utils",/d' "$KTEST_BP"
        echo "==> $KTEST_BP: vts_vndk_utils вырезан"
    fi
done

# mine #31 (run 48480723869 #64): openwrt_rootfs_combined_x86_64 (external/openwrt-prebuilts)
# зависит от append_squashfs_overlay — host-модуль вырезанного cuttlefish. Весь репо — пребилды
# VM-образов openwrt, потребляемые ТОЛЬКО cuttlefish (visibility //device/google/cuttlefish/build).
# Корневой Android.bp — только лицензии. Вырезаем каталог целиком (прецедент device/generic/car).
rm -rf external/openwrt-prebuilts

# mine #32 (run 48484645735 #65): genrule trusty_tee_package (trusty/vendor/google/aosp/scripts)
# включён soong-конфигом trusty_tee и тянет trusty_qemu_system_aarch64 — cc_prebuilt_binary
# qemu-system-aarch64 из prebuilts/android-emulator/trusty-x86_64 (репо вырезано: гигабайтные
# эмуляторные пребилды; в device/generic/trusty его нет — там только конфиги). Genrule —
# dist-only артефакт CI, в образ не входит; других потребителей trusty_qemu_system_aarch64
# в скриптах нет (проверено). Вырезаем блок python-ом (прецедент agold-cmd #50).
TRUSTY_BP=trusty/vendor/google/aosp/scripts/Android.bp
if [ -f "$TRUSTY_BP" ] && grep -q '"trusty_tee_package"' "$TRUSTY_BP"; then
    python3 - "$TRUSTY_BP" <<'PYEOF'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r'genrule \{\n    name: "trusty_tee_package",.*?\n\}\n', '', s, flags=re.S)
open(p, 'w').write(s)
PYEOF
    echo "==> trusty_tee_package вырезан из $TRUSTY_BP"
fi

# mine #34 (run 48493474271 #67): make: `FaceUnlock requires non-existent libFaceDetectCA/
# libMegviiUnlock*/libmegface_faceunlock` — a64 у нас arm32_binder64 (TARGET_ARCH=arm), а эти
# cc_prebuilt в packages/apps/FaceUnlock объявлены ТОЛЬКО под android_arm64: soong их молча
# не регистрирует, make падает на required у FaceUnlock. Биометрия лица с vendor-блобами
# в GSI не нужна. Вырезаем FaceUnlock из всех PRODUCT_PACKAGES в дереве (модуль FaceUnlock
# и его оверлеи остаются определёнными — просто не ставятся).
python3 - <<'PYEOF'
import os, re, sys
root = os.getcwd()
hits = []
for base in ('device', 'vendor', 'build'):
    for dp, _, fns in os.walk(base):
        for fn in fns:
            if not fn.endswith('.mk'):
                continue
            p = os.path.join(dp, fn)
            try:
                s = open(p, encoding='utf-8', errors='replace').read()
            except OSError:
                continue
            if 'FaceUnlock' not in s:
                continue
            n = re.subn(r'(?m)^[ \t]*FaceUnlock[ \t]*\\\r?\n?', '', s)[0]
            n = re.subn(r'((?:PRODUCT_PACKAGES[ \t]*\+?=[ \t]*))FaceUnlock[ \t]+', r'\1', n)[0]
            n = re.subn(r'((?:PRODUCT_PACKAGES[ \t]*\+?=[ \t]*))FaceUnlock(\r?\n)', r'\1\2', n)[0]
            if n != s:
                open(p, 'w').write(n)
                hits.append(p)
for p in hits:
    print('==> FaceUnlock вырезан из', p)
PYEOF

# mine #19 (run 48419029020 #50): doze cmds/Android.bp определяет agold-cmd — MTK-отладочная
# утилита, зависящая от vendor.mediatek.hardware.agolddaemon-V1-cpp. Определения интерфейса в
# дереве нет (vendor/interfaces из TrebleDroid в манифест Infinity не входит), а сам agold-cmd
# ни в один PRODUCT_PACKAGES не входит. Вырезаем блок целиком.
PHH_CMDS=device/phh/treble/cmds/Android.bp
if [ -f "$PHH_CMDS" ] && grep -q '"agold-cmd"' "$PHH_CMDS"; then
    python3 - "$PHH_CMDS" <<'PYEOF'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r'cc_binary \{\n\tname: "agold-cmd",.*?\n\}\n', '', s, flags=re.S)
open(p, 'w').write(s)
PYEOF
    echo "==> agold-cmd вырезан из $PHH_CMDS"
fi

# Поправка к #21 (run 48434421097 #53): phh cmds содержит vibrator-lge, зависящий от
# вырезанного выше lge-стаба. Утилита никуда не входит (LGE HAL на KG5m нет) — вырезаем блок.
if [ -f "$PHH_CMDS" ] && grep -q '"vibrator-lge"' "$PHH_CMDS"; then
    python3 - "$PHH_CMDS" <<'PYEOF'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r'cc_binary \{\n\tname: "vibrator-lge",.*?\n\}\n', '', s, flags=re.S)
open(p, 'w').write(s)
PYEOF
    echo "==> vibrator-lge вырезан из $PHH_CMDS"
fi

# mine #23 (run 48442409852 #55): aosp_system_image (build/make/target/product/gsi) ссылается
# на модуль WallpaperCropper, но LOS выкинул каталог frameworks/base/packages/WallpaperCropper
# из своего frameworks_base. Восстанавливаем каталог из AOSP tarball'ом по тегу
# (Calendar из того же списка — отдельный репо в local_manifest).
WPC=frameworks/base/packages/WallpaperCropper
if [ ! -f "$WPC/Android.bp" ]; then
    mkdir -p "$WPC"
    curl -fsSL "https://android.googlesource.com/platform/frameworks/base/+archive/refs/tags/android-16.0.0_r4/packages/WallpaperCropper.tar.gz" | tar -x -C "$WPC"
    echo "==> WallpaperCropper восстановлен из AOSP android-16.0.0_r4"
fi

# mine #28 (runs 48465621375 #60 / 48469611156 #61): com.android.hardware.gatekeeper.nonsecure и
# com.android.hardware.keymint.rust_nonsecure (hardware/interfaces) ссылаются на
# com.google.cf.apex.key/certificate — подписные модули apex/keys вырезанного trim'ом
# cuttlefish (сами apex'ы — тестовые, vendor: true, в GSI не входят, но soong
# резолвит deps всех объявленных модулей). Tarball-URL googlesource отдал 404 (#61) —
# вендорим файлы из extras (тестовые ключи cf; bp лежит как .bp.in — soong сканирует
# весь корень дерева, включая kg5m/extras, см. #48).
CFKEYS=device/generic/cuttlefish/apex/keys
if [ ! -f "$CFKEYS/Android.bp" ]; then
    mkdir -p "$CFKEYS"
    cp "$KG5M_DIR/extras/cf-apex-keys/Android.bp.in" "$CFKEYS/Android.bp"
    cp "$KG5M_DIR/extras/cf-apex-keys/com.google.cf.apex."* "$CFKEYS/"
    echo "==> cf apex keys (com.google.cf.apex.key/certificate) восстановлены из extras"
fi

# mine #24 (run 48447100978 #56): AOSP Calendar (android-16.0.0_r4) объявляет android_test
# "CalendarTests" в tests/Android.bp — тот же модуль объявляет LOS Etar
# (packages/apps/Etar/app/src/test) => "already defined". Приложение AOSP зовётся "Calendar"
# (его и ждёт aosp_system_image), Etar зовётся "Etar" — конфликт только в тестах. Вырезаем.
rm -rf packages/apps/Calendar/tests

# mine #21 (run 48429694502 #52): vendor/interfaces (TrebleDroid android-16.0) собран под
# AOSP, где android.hardware.vibrator@1.0 (HIDL) ещё есть; в LOS hardware/interfaces
# (lineage-23.2) HIDL vibrator выпилен — остался только aidl. Единственный зависящий —
# vendor/lge/hardware/vibrator (LGE-стаб, GSI не нужен). Вырезаем каталог.
rm -rf vendor/interfaces/vendor/lge/hardware/vibrator
echo "==> $(date -u +%H:%M:%S) fuck-bpf: реверты BPF-требований A16 QPR2 (ядро 4.19.127)"
if [ ! -d fuck-bpf ]; then
    git clone --depth=1 https://github.com/Doze-off/fuck-bpf.git
fi
# apply.sh у доуз uses `git am -3`, а наш sync shallow (depth=1) — blob'ов для 3way нет.
# Сначала пробуем git apply (атомарно, без истории); при конфликте — unshallow репо + git am -3.
git config --global user.name "KG5m Builder"
git config --global user.email "kg5m@build.local"
ROOT="$PWD"
for MB in $(cd fuck-bpf && find . -name '*.patch' -exec dirname {} \; | sort -u); do
    for P in "$ROOT"/fuck-bpf/"$MB"/*.patch; do
        echo "  -> ${MB}/$(basename "$P")"
        # часть патчей доуз уже влита в саму базу (например epoll_pwait2 в Axion) —
        # если патч снялся бы нацело, он уже применён: пропускаем
        if (cd "$MB" && git apply --reverse --check "$P") 2>/dev/null; then
            echo "     уже в базе — пропускаем"
            continue
        fi
        # скип-лист: база уже решила проблему иначе (см. patches/fuck-bpf-skip.txt);
        # если для этого патча есть наш fix с тем же номером — применяем его здесь же
        PL="${P#"$ROOT"/fuck-bpf/}"
        PL="${PL#./}"
        if [ -f "$KG5M_DIR/patches/fuck-bpf-skip.txt" ] \
            && grep -v '^#' "$KG5M_DIR/patches/fuck-bpf-skip.txt" | grep -qxF "$PL"; then
            FIXDIR="$KG5M_DIR/patches/fuck-bpf-fix/$(dirname "$PL")"
            PREFIX="$(basename "$P" | cut -d- -f1)"
            FIXES=""
            [ -d "$FIXDIR" ] && FIXES=$(ls "$FIXDIR"/"$PREFIX"-*.patch 2>/dev/null || true)
            if [ -n "$FIXES" ]; then
                for FP in $FIXES; do
                    echo "     в скип-листе — применяем наш fix: $(basename "$FP")"
                    (cd "$MB" && git apply --whitespace=nowarn "$FP") \
                        || { echo "FIX PATCH FAILED: $FP"; exit 1; }
                    (cd "$MB" && git add -A >/dev/null 2>&1 && git commit -qm "kg5m-fix: $(basename "$FP")" >/dev/null 2>&1 || true)
                done
            else
                echo "     в скип-листе (база уже решила иначе) — пропускаем"
            fi
            continue
        fi
        # патчи-«создатели файлов»: если все create-цели уже есть в базе — патч уже применён
        CREATED=$(git apply --summary "$P" 2>/dev/null | awk '$1=="create" {print $4}')
        if [ -n "$CREATED" ]; then
            MISS=0
            for F in $CREATED; do [ -e "$MB/$F" ] || MISS=1; done
            if [ "$MISS" = 0 ]; then
                echo "     уже в базе (create-файлы существуют) — пропускаем"
                continue
            fi
        fi
        if (cd "$MB" && git apply --whitespace=nowarn "$P") 2>/dev/null; then
            echo "     git apply: OK"
            (cd "$MB" && git add -A >/dev/null 2>&1 && git commit -qm "kg5m: $(basename "$P")" >/dev/null 2>&1 || true)
            continue
        fi
        echo "     конфликт с базой — unshallow + git am -3"
        # у worktrees repo ремоут не origin, а aosp/axion/lineage — берём первый живой
        (cd "$MB" && R=$(git remote | head -1) && timeout 20m git fetch --unshallow "$R") || echo "     unshallow timeout/fail (продолжаем)"
        if (cd "$MB" && git am --abort >/dev/null 2>&1 || true; git am "$P") 2>/dev/null; then
            echo "     git am -3: OK"
            continue
        fi
        echo "     git am не взял — patch -p1 -l -F3 (последний шанс)"
        (cd "$MB" && git am --abort >/dev/null 2>&1 || true; git checkout -- . 2>/dev/null || true)
        if (cd "$MB" && patch -p1 -t -N -l -F3 --no-backup-if-mismatch < "$P"); then
            (cd "$MB" && git add -A >/dev/null 2>&1 && git commit -qm "kg5m: $(basename "$P")" >/dev/null 2>&1 || true)
            echo "     patch -F3: OK"
        else
            echo "PATCH FAILED: $MB/$(basename "$P")"
            exit 1
        fi
    done
done

# BUG Axion: setup_keys() в envsetup.sh вызывается ДО export ANDROID_KEY_PATH,
# поэтому на чистом дереве их gk падает с mkdir '' (run 47968042617).
# Создаём vendor/lineage-priv/keys заранее — setup_keys станет no-op,
# GSI собирается на дефолтном testkey (config.mk: fallback на build/.../testkey).
echo "==> $(date -u +%H:%M:%S) source envsetup.sh + lunch"
mkdir -p vendor/lineage-priv/keys

# BUG Infinity: доузовский device/phh/treble/infinity.mk жёстко ставит
# INFINITY_BUILD_TYPE := OFFICIAL, а vendor/infinity/config/common.mk:454 при OFFICIAL
# безусловно включает vendor/infinity-priv/keys/keys.mk (run 48339188051 #37).
# Приватных ключей Infinity у нас нет и не надо — GSI собирается на тесткее
# (config.mk: fallback на build/.../testkey при не заданном сертификате).
# Создаём заглушку, явно повторяющую этот дефолт.
INFINITY_KEYS=vendor/infinity-priv/keys/keys.mk
if [ ! -f "$INFINITY_KEYS" ]; then
    mkdir -p "$(dirname "$INFINITY_KEYS")"
    printf 'PRODUCT_DEFAULT_DEV_CERTIFICATE := build/make/target/product/security/testkey\n' > "$INFINITY_KEYS"
fi
# envsetup писали под интерактивный шелл БЕЗ set -e: внутри есть benign-падения
# (setup_ccache: grep -c . на пустом вводе = rc 1) — снимаем set -e на время source/lunch.
#
# roomservice.py зовётся из их lunch() в ОБЕИХ ветках и ходит в GitHub API без
# таймаута — hangs #26/#27. Device-autofetch нам не нужен (все деревья в local_manifest):
# превращаем его в no-op.
RS=vendor/lineage/build/tools/roomservice.py
[ -f "$RS" ] && printf '#!/usr/bin/env python3\nimport sys\nsys.exit(0)\n' > "$RS"

# Маркеры внутрь их envsetup — hang #26 был в тишине после ax_help, точное место неясно.
ES=build/envsetup.sh
[ -f "$ES" ] && sed -i \
    -e 's/^setupPerf$/setupPerf; echo "MARK: setupPerf done"/' \
    -e 's/^ax_help$/ax_help; echo "MARK: ax_help done"/' \
    -e 's/^generate_host_overrides$/export BUILD_USERNAME=kg5m BUILD_HOSTNAME=kg5m-builder; echo "MARK: host_overrides replaced (urandom-pipeline hang run26-29)"/' \
    -e 's|^\. \$ANDROID_BUILD_TOP/vendor/lineage/build/envsetup.sh$|. $ANDROID_BUILD_TOP/vendor/lineage/build/envsetup.sh; echo "MARK: lineage envsetup sourced"|' \
    "$ES"

# Формат lunch Axion — трёхчастный: product-release-variant (release = bp4a, см. vendor/lineage/vars).
REL=$(sed -n "s/^aosp_target_release=//p" vendor/lineage/vars/aosp_target_release 2>/dev/null | head -n1 | tr -d "[:space:]")
[ -z "$REL" ] && REL=bp4a
echo "==> release var: REL=$REL"
# Формат lunch зависит от базы: у Axion трёхчастный product-release-variant (mine #5),
# у Infinity (LOS envsetup) двухчастный product-variant — трёхчастный склеивается
# в variant "bp4a-userdebug" и роняет envsetup.mk:356 (run 48345476057 #38).
case "$BASE" in
    axion) LUNCH_TARGET="$TARGET-$REL-userdebug" ;;
    infinity) LUNCH_TARGET="$TARGET-userdebug" ;;
esac
echo "==> lunch target: $LUNCH_TARGET"
export TARGET LUNCH_TARGET
set +e
timeout -k 5 15m bash -c '
    set +e
    source build/envsetup.sh
    lunch "$LUNCH_TARGET"
    echo "LUNCH-INSIDE rc=$?"
    export -p > /tmp/kg5m_lunch.env
    declare -f > /tmp/kg5m_funcs.sh
'
RC=$?
set -e
if [ "$RC" != "0" ] || [ ! -f /tmp/kg5m_lunch.env ]; then
    echo "LUNCH FAILED: wrapper rc=$RC (124=timeout 15m — см. последний MARK в логе)"
    exit 1
fi
source /tmp/kg5m_lunch.env
# mka/m — функции envsetup, export -p их не переносит; без этого mka = command not found (127,
# run 48356800605 #40) — до этой строки прогоны раньше не доходили (все падали раньше).
[ -f /tmp/kg5m_funcs.sh ] && source /tmp/kg5m_funcs.sh
if [ -z "$TARGET_PRODUCT" ]; then
    echo "LUNCH FAILED: TARGET_PRODUCT пустой (lunch rc был $RC — см. LUNCH-INSIDE в логе)"
    exit 1
fi
echo "LUNCH OK: TARGET_PRODUCT=$TARGET_PRODUCT RELEASE=$TARGET_RELEASE VARIANT=$TARGET_BUILD_VARIANT"

if [ "${SMOKE:-0}" = "1" ]; then
    echo "SMOKE OK: sync + патчи + fuck-bpf + lunch $TARGET прошли, сборка пропущена"
    exit 0
fi

echo "==> Сборка systemimage"
mka systemimage -j"$JOBS"

OUT_IMG="out/target/product/tdgsi_${ARCH}_ab/system.img"
if [ "$VARIANT" = "litegapps" ]; then
    echo "==> Внедрение LiteGaps"
    bash "$KG5M_DIR/scripts/inject_litegapps.sh" "$OUT_IMG"
fi

echo "==> Упаковка артефактов"
bash "$KG5M_DIR/scripts/pack_artifacts.sh" "$OUT_IMG" "${TARGET}_${VARIANT}"

echo "Готово. Артефакты: out/target/product/tdgsi_${ARCH}_ab/${TARGET}_${VARIANT}.img{,.gz}"
