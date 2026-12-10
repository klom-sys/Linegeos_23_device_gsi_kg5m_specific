# CHANGELOG — что и зачем менял

Все правки поверх дерева [Doze-off/device_phh_treble-doze](https://github.com/Doze-off/device_phh_treble-doze) (ветка `android-16.0`). Применяются скриптом `patches/apply_kg5m.sh` после `repo sync`.

## 1. Таргеты под KG5m (файлы добавлены)

- `device/phh/treble/kg5m_axion_gsi_a64.mk` / `kg5m_axion_gsi_arm.mk`
- `device/phh/treble/kg5m_infinity_gsi_a64.mk` / `kg5m_infinity_gsi_arm.mk`

Официальные продукты doze-off собираются только под `tdgsi_arm64_ab` (чистый 64-бит). KG5m — 32-бит userspace, поэтому добавлены продукты:
- **a64** = `tdgsi_a64_ab` (arm32 userspace + binder64) — основной таргет по опыту владельца;
- **arm** = `tdgsi_arm_ab` (полностью 32-бит) — страховка: `uname` устройства показывает `armv7l`, т.е. ядро 32-битное; если a64 не взлетит из-за ядра — берётся arm-вариант.

Архитектурная база: `aosp_arm.mk` (+ `core_32_bit.mk` для a64), `TARGET_GAPPS_ARCH := arm`.

## 2. Кастрация VNDK (файл переписан)

- `old-vndk.mk`: `PRODUCT_EXTRA_VNDK_VERSIONS := 28 29` → **пусто**.
- Выкинуты prebuilt VNDK v28/v29 (и не тянутся v27-хвосты адаптера). Оставлены только **v30** (вендор KG5m, A11) и **v31** (собственный снапшот системы).
- Эффект: −100..300MB образа, меньше мусора в памяти.

## 3. Безопасность релизных образов (файл правится sed)

- `flags.mk`: `WITH_ADB_INSECURE := true` → **false** (root-adb без авторизации — дыра; adb теперь с RSA-авторизацией).
- Рут остаётся через встроенный phh-su по запросу.

## 4. RAM-менеджмент (файлы добавлены)

- `kg5m.prop` — системные пропсы:
  - `ro.config.low_ram=false` — **явно и всегда** (решение владельца: не-Go глобальный режим быстрее; явный false, чтобы никакой унаследованный Go-конфиг базы не включил его сам — модуль на девайсе не нужен);
  - lmkd **go-профиль** на PSI (агрессивные пороги убийства фонов, `kill_heaviest_task`, низкий лимит кэша) — при этом глобальный `ro.config.low_ram` **не ставится** (эмпирика владельца: без Go-режима глобально быстрее);
  - лимит кэшируемых процессов `max_cached_processes=10` — приоритет многозадачности: последние приложения живы, старые выгружаются;
  - phantom-процессы не убиваются системой;
  - perf-пропсы для PowerVR GE8300 (набор из gsi-fix-lags doze-off);
  - ART-диета (JIT-пул 1 поток).
- `kg5m_ram.sh` + `kg5m.rc` — сервис загрузки:
  - zram: компрессор **lz4** (выбор владельца: проверенный и быстрый на 4×A53), fallback **lzo-rle/lzo**;
  - vm-тюнинг: swappiness=100 (zram-first), vfs_cache_pressure=50.

## 5. Игровой режим (файлы добавлены)

- `kg5m_game_mode.sh` + `kg5m_game_mode.rc` — включение `setprop sys.kg5m.game 1` (root):
  - cpuset: игре 3 ядра из 4×A53, системе 1;
  - drop_caches + `am kill-all` фоновой мусорки;
  - анимации в 0 (возврат по выключению);
  - GPU-governor в max;
  - пакет цели — пропертя `sys.kg5m.game.pkg` (по умолчанию пакет Blood Strike задаёт владелец).

## 6. Патчи ядра-требований (в build-скрипте)

- [fuck-bpf](https://github.com/Doze-off/fuck-bpf) (34 патча) применяется к исходникам после sync — реверты BPF-требований A16 QPR2, протестировано для ядер 4.19/4.14. Наше ядро 4.19.127 = ровно порог.
- Часть патчей доуз уже влита в саму базу (например epoll_pwait2-fallback в BLASTBufferQueue у Axion): перед применением каждый патч проверяется `git apply --reverse --check` — уже применённые пропускаются; конфликтные — git am -3, в последнюю очередь `patch -p1 -l -F3`.
- Скип-лист `patches/fuck-bpf-skip.txt` — патчи, которые база уже решает иначе: 0003 (netdupdatable abort() Axion вырезал сам), 0007 (BPF-less support — см. ниже).
- `patches/fuck-bpf-fix/packages/modules/Connectivity/0007-*-Axion-adapted.patch` — наш адаптированный вариант доузовского «Support non-working BPF maps»: проверки версии ядра у Axion уже только ALOGW, а bpf_jit/createDir-хунки переписаны в семантику доуза (`failed = true` вместо `return 24–31`), применяется на месте скипа 0007 — фиксы всегда накладываются в позиции своего скипнутого патча).
- Так же адаптирован 0013 (graceful eBPF fallback): в нём исправлен hunk getDataSaverEnabled под наш 0007 (остальное без изменений).
- В скип-лист добавлены: 0010 (проверки версии ядра Axion уже вырезан), system/core/0003 (keyring workaround уже вернут LineageOS).
- Весь fuck-bpf прогонен локально против реальных баз (AxionAOSP / LineageOS lineage-23.2): все 41 патч либо ложатся, либо в скипе, либо заменены адаптированными, либо берутся через patch -F3 (hardware/interfaces 0002).

## 7. Оверлей KG5m (файл добавлен)

- `vendor_hardware_overlay/Tecno/KG5m/` — стартовый RRO-оверлей (шаблон по образцу Tecno/Camon11). Наполняется по логам с устройства (notch, конфиги MTK) — не ломает, пока пустой.

## 8. Обход бага генерации ключей Axion (в build-скрипте)

- У AxionAOSP `envsetup.sh` (lineage-23.2) вызов `setup_keys()` стоит **до** `export ANDROID_KEY_PATH` — на чистом дереве их `gk` генератор падает с `mkdir: cannot create directory ''` (у самих Axion не стреляет: у них `vendor/lineage-priv/keys` уже существует, и `setup_keys` делает no-op).
- Фикс: `build.sh` перед `source build/envsetup.sh` создаёт пустую `vendor/lineage-priv/keys` — `setup_keys` пропускается.
- Вторая мина envsetup (run 47972338987): `setup_ccache` делает `cc_count=$(... | grep -c .)` — `grep -c` на пустом вводе даёт exit 1, а наш `set -e` в build.sh валил весь source молча. У обычных сборщиков envsetup живёт в шелле без `set -e`, поэтому у них не стреляет. Фикс: на время `source build/envsetup.sh` + `lunch` снимаем `set -e`, успех проверяем по коду возврата и непустому `TARGET_PRODUCT`.
- Третья мина (hangs #26/#27, 5.5 часов тишины в логе после ax_help): LineageOS'овский `lunch()` вызывает `vendor/lineage/build/tools/roomservice.py` в обеих ветках (и для найденного, и для ненайденного продукта) — тот ходит в GitHub API без таймаута. Фиксы: (1) roomservice подменяется на no-op — device-autofetch не нужен, все деревья в local_manifest; (2) `lunch` вызывается в трёхчастном формате Axion `product-release-variant` (release из `vendor/lineage/vars/aosp_target_release` = `bp4a`); (3) source envsetup + lunch обёрнуты в `timeout 15m` с выгрузкой окружения через `export -p` — зависание теперь фейл за 15 минут; (4) в их envsetup вживлены MARK-маркеры через sed — точка зависания видна в логе.
- Четвёртая мина (run 48102906753 #29, диагностика сработала идеально: rc=124 через 15 мин сразу после `MARK: ax_help done`): зависает `generate_host_overrides()` из envsetup Axion — там конвейер `cat /dev/urandom | tr -dc 'a-z0-9' | fold -w 4 | head -n 1`, который на GH-раннерах виснет (нет TTY/буферизация stdin). Фикс: sed-правило заменяет сам вызов на статические `export BUILD_USERNAME=kg5m BUILD_HOSTNAME=kg5m-builder` (это чисто косметический fingerprint сборки) + MARK-маркер. Генерация случайностей сборке не нужна.
- Пятая мина (run 48126052410 #30, урандом-ханг подтверждён победой: все MARK прошли, `MARK: lineage envsetup sourced` в логе): `cat vendor/lineage/vars/aosp_target_release` вернул не `bp4a`, а шелл-фрагмент `# Updated manually\naosp_target_release=bp4a` → `Invalid lunch combo: kg5m_axion_gsi_a64-# Updated manually...`. Фикс: значение парсится sed'ом (`s/^aosp_target_release=//p`) + fallback `bp4a`.
- 5b (run 48134494349 #31): `repo sync` упал через 4.5 мин на HTTP 503 от googlesource (`SyncFailFastError` на platform/external/s2-geometry-library-java), `--fail-fast` оборвал всё — транзиентный косяк сервера, не код. Фикс: 3 попытки sync с паузой 30с.
- 5c (run 48136433774 #32): ретрай обнажил вторую проблему — попытка 1 снова упала на 503, а попытки 2–3 на `ENOSPC`: /mnt/build 100% (100G LV — это потолок раннера), забит частичными паками от оборванных фетчей (`tmp_pack_*` остаются в .repo после 503). Фикс: между попытками чистим `tmp_pack_*`/`*.pack.tmp` + df-диагностика, на попытках 2–3 убрали `--fail-fast` (один 503 больше не роняет весь sync, недостающее дофетчится следующей попыткой).
- Шестая мина (run 48146185206 #33): sync OK (72G, ретраи сработали: попытка 1 снова 503 → попытка 2 дофетчила без fail-fast), продукт нашёлся, но `kg5m_axion_gsi_a64.mk:4: error: build/make/target/product/core_32_bit.mk: No such file or directory` — в A16 этого файла нет (удалён ещё в A15). 32-битная база теперь `aosp_arm.mk` (32-bit primary; binder64 выставляет `tdgsi_a64_ab/BoardConfig.mk`), референсы: mad-001/sm-t510-lineageos (LOS 23.2 a64, тоже 32-битный девайс) и Igor1974/device_phh_treble `infinity_a64_vanilla.mk`. Фикс в обоих kg5m_*_gsi_a64.mk.
- Седьмая мина (run 48152531378 #34): `board_config.mk:1020: error: VNDK version 28 not found`. Цепочка: `aosp_arm.mk` → `gsi_release.mk` ставит `PRODUCT_EXTRA_VNDK_VERSIONS := 31 32 33 34`, затем doze `base.mk:269` делает `+= 28 29 30` — а в A16 снапшотов 28/29 не существует (удалены из манифестов AOSP/LOS/Axion; официальный A16 GSI поддерживает вендоры только v31+). Для KG5m (vendor A11 → ro.vndk.version=30) v30 обязателен. Фикс: (1) в local_manifest добавлен снапшот v30 (waydroid/android_prebuilts_vndk_v30, ветка lineage-20 — стандартное зеркало, layout как у AOSP); (2) build.sh sed-ом меняет doze base.mk на `PRODUCT_EXTRA_VNDK_VERSIONS := 30 31` (бюджет владельца: 30-31, 32-34 режем за размер образа; base.mk парсится после gsi_release.mk, поэтому := перебивает его список).
- Восьмая мина (run 48164790776 #36, infinity-смоук): доузовский `fuck-bpf/frameworks/native/0001-BLASTBufferQueue-Add-epoll_pwait2-fallback.patch` не лёг на базу Infinity-X — hunk #2 FAILED (git am не взял, patch -F3 тоже). Причина: в frameworks/native ветки `16` фоллбэк epoll_pwait2→epoll_wait уже влит самой Infinity-X (`epoll_wait_with_timeout` в libs/gui/BLASTBufferQueue.cpp, причём версия лучше доузовской: std::atomic<bool> + clamp timeoutMs по INT_MAX), поэтому reverse-check «уже в базе» не срабатывает — код побайтово другой. Фикс: патч в skip-лист `patches/fuck-bpf-skip.txt` (на Axion он и так пропускается reverse-check'ом — прогон #35 зелёный).
- Девятая мина (run 48339188051 #37, infinity-смоук): на lunch таки дошло (fuck-bpf прошёл целиком, скип #36 сработал), но `vendor/infinity/config/common.mk:454: error: vendor/infinity-priv/keys/keys.mk: No such file or directory`. Причина: доузовский `device/phh/treble/infinity.mk` (наш product его наследует) жёстко ставит `INFINITY_BUILD_TYPE := OFFICIAL`, а common.mk при OFFICIAL БЕЗУСЛОВНО включает приватный `vendor/infinity-priv/keys/keys.mk` (при UNOFFICIAL ветка `-include` мягкая). Приватных ключей Infinity нет и не надо — GSI на тесткее. Фикс в build.sh: создаём заглушку `vendor/infinity-priv/keys/keys.mk` с `PRODUCT_DEFAULT_DEV_CERTIFICATE := build/make/target/product/security/testkey` (тот же путь, что и дефолтный fallback config.mk).
- Десятая мина (run 48345476057 #38, infinity-смоук): keys.mk-заглушка сработала, но `build/make/core/envsetup.mk:356: error: must be empty or one of: eng user userdebug` — `bad TARGET_BUILD_VARIANT: bp4a-userdebug`. Причина: трёхчастный формат lunch `product-release-variant` (аксионовский фикс mine #5) применялся к ОБОИМ базам, а у Infinity (LOS envsetup) lunch двухчастный `product-variant` — «bp4a-userdebug» целиком склеился в вариант. Фикс: формат зависит от базы — axion: `$TARGET-$REL-userdebug`, infinity: `$TARGET-userdebug`.
- Одиннадцатая мина (run 48356800605 #40, ПЕРВАЯ дошедшая до компиляции полная сборка): `exit code 127` сразу после «==> Сборка systemimage» — `mka: command not found`. `mka`/`m` — функции envsetup, а envsetup-source живёт в под-оболочке lunch-обёртки; `export -p` переносит только переменные, не функции. Все прежние прогоны падали раньше, мина была латентной. Фикс: обёртка дополнительно выгружает `declare -f` в /tmp/kg5m_funcs.sh, build.sh сорсит его перед mka.
- Двенадцатая мина (run 48363170409 #41, полная сборка): фикс #40 сработал (mka запустился), soong-анализ упал: `prebuilts/vndk/v30/*/Android.bp: unrecognized property "notice"`. Снапшот v30 из waydroid (ветка lineage-20, bp эпохи A13) использует свойство notice, удалённое из soong в пользу licenses-механики. Фикс: build.sh вычищает строки `notice: ...` из всех prebuilts/vndk/v30/*/Android.bp после sync (на прекомпилированные снапшоты лицензионные пути не влияют).
- Тринадцатая мина (run 48369406370 #42, полная сборка): notice-чистка сработала (soong-анализ ушёл дальше), но `device/google/cuttlefish_vmm` и `device/google/trout` ссылаются на модули `cuttlefish_host`/`cuttlefish_guest_only` из удалённого ранее cuttlefish (`depends on undefined module`). Фикс: оба проекта добавлены в trim local_manifest (emulator/virtualization-деревья, GSI не нужны).
- Четырнадцатая мина (run 48375538322 #43): `platform_testing/tools/automotive/proxy: depends on undefined module "cuttlefish_base"` — ещё один зависимый удалённого cuttlefish. Фикс: `platform/platform_testing` целиком в trim local_manifest (тестовая инфраструктура, GSI не нужна).
- Поправка к #43 (run 48381574249 #44): удаление platform_testing целиком было ошибкой — в нём определены `tradefed_defaults`/`tradefed_errorprone_defaults` (libraries/tradefed-error-prone) и `MotionTestDefaults` (libraries/motion), на которые ссылаются AdServices, loganalysis, test/suite_harness и frameworks/libs/systemui (`depends on undefined module`). Откат: platform_testing возвращён в manifest, а единственный зависящий от cuttlefish_base каталог `platform_testing/tools/automotive/proxy` вырезается rm -rf в build.sh.
- Пятнадцатая мина (run 48388106313 #45): `system/logging/liblog: depends on undefined module "libwinpthread"` — модуль определён в выпиленном ранее trim'ом `prebuilts/gcc/linux-x86/host/x86_64-w64-mingw32-4.8`. Возвращён в ОБА local_manifest (у Axion та же мина выстрелила бы при полной сборке; darwin-пребуилты не нужны — включаются только на darwin).
- Шестнадцатая мина (run 48395329344 #46, полная сборка): `build/soong/test_suites/Android.bp:54: "general-tests" depends on undefined module "vts-tradefed"` + `packages/services/Car` → `automotive-general-tests`. Модуль определён в выпиленном ранее trim'ом `platform/test/vts`. Возвращён в ОБА local_manifest (vts-testcase/* хвосты остаются выпиленными — там сами тесты, не определения модулей).
- Семнадцатая мина (run 48401396184 #47, полная сборка): `system/libvintf/Android.bp:189: "libassemblevintf" depends on undefined module "libvts_vintf_test_common"` — модуль определён в `test/vts-testcase/hal/treble/vintf/libvts_vintf_test_common/` (репо hal-testcase'ов выпилено trim'ом целиком). Вместо возврата гигантского hal-репо: три файла модуля (Android.bp, common.cpp, include/common.h) вендорены из AOSP android-16.0.0_r4 в `extras/libvts_vintf_test_common/`, build.sh копирует их в дерево после sync.
- Поправка к #17 (run 48407559922 #48): soong сканирует ВЕСЬ корень дерева, включая наш kg5m/extras — вендоренный Android.bp + его копия в test/vts-testcase/... дали «module already defined». Фикс: в extras файл лежит как Android.bp.in, build.sh кладёт его на место уже под именем Android.bp.
- Восемнадцатая мина (run 48413429760 #49, полная сборка): `test/vts/tests/kernel_proc_file_api_test/Android.bp:22: "vts_kernel_proc_sysrq_trigger_test" depends on undefined module "vts_vndk_utils"` — модуль определён в выпиленном `test/vts-testcase/vndk`. Проверено по клону A16 test/vts: vts_vndk_utils используется ТОЛЬКО в tests/ (тестовые модули, GSI не нужны; vts-tradefed живёт в tools/). Фикс: build.sh вырезает `test/vts/tests` целиком (прецедент — automotive/proxy).
- Девятнадцатая мина (run 48419029020 #50, полная сборка): `device/phh/treble/cmds/Android.bp:317: "agold-cmd" depends on undefined module "vendor.mediatek.hardware.agolddaemon-V1-cpp"` — doze-утилита для MTK-платформ AGOLD, определение HIDL-интерфейса в дереве отсутствует (vendor/interfaces из TrebleDroid в манифест Infinity не входит; остальные vendor-HIDL стабы из cmds/ резолвятся). agold-cmd ни в один PRODUCT_PACKAGES не входит — блок вырезается sed/python-ом в build.sh.
- Двадцатая мина (run 48424394153 #51, полная сборка): `cmds/Android.bp:67: "xiaomi-display-feature" depends on undefined module "vendor.xiaomi.hardware.displayfeature@1.0"` — soong выдаёт undefined-стабы в cmds/ ПО ОДНОМУ за проход (в файле их ~8: samsung light/camera/radio, xiaomi motor/displayfeature, oneplus motorcontrol, huawei light, goodix). Корневая причина: в дереве нет `vendor/interfaces` (TrebleDroid) — в официальном README doze он клонируется вручную. Фикс: `vendor/interfaces` (android-16.0, все нужные стаби на месте кроме agolddaemon — strip agold-cmd из #50 остаётся) + `packages/apps/QcRilAm` (нужен doze base.mk:256) добавлены в ОБА local_manifest.
- Двадцать первая мина (run 48429694502 #52, полная сборка): `vendor/interfaces/vendor/lge/hardware/vibrator/1.0/Android.bp:3: "vendor.lge.hardware.vibrator@1.0_genc++_headers" depends on undefined module "android.hardware.vibrator@1.0_interface"`. Причина: TrebleDroid vendor_interfaces собран под AOSP, где HIDL android.hardware.vibrator@1.0 ещё есть; в LOS hardware/interfaces (lineage-23.2) HIDL vibrator выпилен (остался aidl). Проверено по полному списку зависимостей vendor/interfaces против инвентаря LOS interfaces: не хватает ТОЛЬКО vibrator/1.0 (единственный зависящий — vendor/lge/hardware/vibrator, LGE-стаб, GSI не нужен). Фикс: rm -rf в build.sh.
- Поправка к #21 (run 48434421097 #53): после вырезания lge-стаба его клиент `vibrator-lge` из phh cmds стал undefined — блок вырезается тем же python-ом (утилита ни в PRODUCT_PACKAGES, LGE HAL на KG5m нет).
- Двадцать вторая мина (run 48438131176 #54, полная сборка): `device/generic/car/emulator/Conn/PipeComm/Android.bp:19: "EmulatorPipeComm" depends on undefined module "//device/generic/goldfish:libqemud.ranchu"` — автомобильный эмулятор ссылается на удалённый ранее goldfish. device/generic/car (LineageOS/android_device_generic_car) выпилен из ОБА local_manifest (device-дерево эмулятора, GSI не нужно).
- Двадцать третья мина (run 48442409852 #55, полная сборка): `build/make/target/product/gsi/Android.bp:177: "aosp_system_image" depends on undefined module "Calendar"`. Сверил ВЕСЬ список deps aosp_system_image с манифестами: в дереве Infinity не хватает трёх — Calendar (LOS выкинул репо packages/apps/Calendar), WallpaperCropper (LOS выкинул каталог frameworks/base/packages/WallpaperCropper; AccessibilityMenu живёт в frameworks_base и там есть). Фикс: Calendar возвращён репо (platform/packages/apps/Calendar @ android-16.0.0_r4, remote aosp) в ОБА local_manifest; WallpaperCropper восстанавливается build.sh tarball'ом googlesource (+archive по тегу) — целый frameworks_base ради одного каталога не тянем.
- Двадцать четвёртая мина (run 48447100978 #56, полная сборка): `packages/apps/Etar/app/src/test/Android.bp:1:1: module "CalendarTests" already defined` — так и есть: AOSP Calendar (возвращён в #55 как отдельное репо) объявляет тот же `android_test CalendarTests` в своём `tests/Android.bp`, что и LOS Etar. Сверил ВСЕ модули AOSP Calendar (license, Calendar, CalendarTests) с LOS Etar (Etar, allowlist, initial/preinstalled-package-*) — конфликт ровно один. Приложение AOSP зовётся "Calendar" (его и ждёт aosp_system_image), Etar зовётся "Etar" — коллизия только в тестах, для GSI не нужных. Фикс: build.sh вырезает `packages/apps/Calendar/tests` после sync.
- Двадцать пятая мина (run 48451673895 #57, полная сборка): `platform_testing/Android.bp:21: "platform_tests" depends on undefined module "CuttlefishRilTests"/"CuttlefishWifiTests"` — агрегатор platform_tests в tests-списке тянет два cuttlefish-теста (репо вырезано trim'ом ещё на ранних минах). Проверил весь platform_testing/Android.bp (6 агрегаторов: platform_tests, continuous_native/metric, continuous_instrumentation/metric, cw_continuous_native) — cuttlefish-зависимости ровно эти две строки. Фикс: build.sh sed'ом вырезает обе строки из списка (охраняется grep'ом).
- Двадцать шестая мина (run 48455843183 #58, полная сборка): `trusty/vendor/google/aosp/scripts/Android.bp:21: "trusty_aosp_dirgroups" depends on undefined module "trusty_dirgroup_test_vts-testcase_hal_treble_vintf_aidl"` — dirgroup-механизм trusty: AOSP в android-16.0.0_r3 добавил в вырезанный trim'ом hal-testcase 5-строчный `test/vts-testcase/hal/treble/vintf/aidl/Android.bp` (dirgroup, dirs=["."]), на который ссылается trusty-агрегатор. По диффу r2→r3 (xdevs23/aosp-diffs) проверено — это ЕДИНСТВЕННЫЙ trusty_dirgroup_test_* в списке. Фикс: build.sh воссоздаёт файл дословно (cat > heredoc, охрана по отсутствию).
- Двадцать седьмая мина (run 48461543789 #59, полная сборка): `build/make/tools/otatools_package/Android.bp:100: "otatools_package_dep_bins" depends on undefined module "//device/generic/goldfish:mk_combined_img"` — сборщик otatools-пакета в srcs тянет утилиту из вырезанного trim'ом goldfish. Проверено по файлу LOS lineage-23.2: единственная goldfish-ссылка (строка 162, srcs dep_bins). Фикс: build.sh sed'ом удаляет строку (mk_combined_img нужен только эмуляторам).
- Двадцать восьмая мина (run 48465621375 #60, полная сборка): `com.android.hardware.gatekeeper.nonsecure` и `com.android.hardware.keymint.rust_nonsecure` (hardware/interfaces) зависят от undefined `com.google.cf.apex.certificate`/`com.google.cf.apex.key` — подписные модули apex/keys вырезанного trim'ом cuttlefish (сами nonsecure-apex'ы тестовые, vendor: true, в GSI не входят, но soong резолвит deps всех объявленных модулей). Проверено у CalyxOS/android16: каталог apex/keys = Android.bp + 4 тестовых ключа, ничего лишнего. Фикс: build.sh восстанавливает каталог tarball'ом googlesource по тегу (паттерн WallpaperCropper #23).
- Подпись: `core/config.mk` при не заданном `PRODUCT_DEFAULT_DEV_CERTIFICATES` падает на стоковый `build/make/target/product/security/testkey` — для GSI этого достаточно, кастомные ключи Axion не нужны.

## 9. План релизов (решение владельца)

- **Главный релиз — litegapps, запечённый в образ** (GApps в системе, не модулем): vanilla, `.img` + `.img.gz` (DSU).
- LiteGaps-модуль (.zip) публикуется рядом как fallback: если Magisk отвалится — прошивается через TWRP, Гуглы восстанавливаются.
- «Фишки модуля» (оптимизации GMS/деблоат гугл-сервисов) интегрируются в сам образ на этапе инъекции LiteGaps (`scripts/inject_litegaps.sh`), а не накатываются модулем сверху.
- База обеих сборок — **LineageOS 23.2** (AxionOS 2.8 beta и Infinity-X 3.12 на ней же).

## Осознанные компромиссы (безопасность)

1. fuck-bpf — реверты BPF: цена загрузки A16 на ядре 4.19.
2. vbmeta с `--disable-verification` при прошивке: dm-verity off.
3. Разблокированный загрузчик.
4. Вендорная часть патчей безопасности = уровень стока 2021 (нечем обновлять), системная — свежая (A16 QPR2).
