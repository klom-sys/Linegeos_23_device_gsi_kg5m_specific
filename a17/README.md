# KG5m A17 kit — отдельный кит порта свежих баз Doze-off/апстримов на a64/arm

Полностью автономный набор: **не использует и не изменяет** основной A16-кит
(`scripts/build.sh`, `patches/`, `local_manifests/`). Первый порт — Infinity-X 4.3
(A17 QPR0) на дереве TrebleDroid `android-17.0`. Подробнее — [PORTING.md](../PORTING.md).

## Ключевое отличие от A16-кита

Дерево TD `android-17.0` само генерирует канонические таргеты через
`device/phh/treble/generate.sh` — **все** архитектуры (arm64/a64/arm), партиции (a/ab),
варианты (vanilla/gapps) и **пары N/S** (без phh-su / со встроенным phh-superuser).
Наш ROM-адаптер `kg5m_infinity17.mk` просто прокидывается в генератор, кастомные
product-файлы не нужны:

- `treble_a64_bvN` — a64 (arm32 userspace + 64-bit binder), vanilla, без супера;
- `treble_a64_bvS` — то же, но с phh-su / me.phh.superuser;
- `treble_arm_bvN` / `treble_arm_bvS` — полностью 32-битная страховка.

В `tdgsi_a64_ab/BoardConfig.mk` дерева стоит `TARGET_USES_64_BIT_BINDER := true` —
это канонический способ TD собирать a64.

## Сборка

Linux x86_64, ~350GB свободного места. Из **пустого** каталога под сорсы:

```bash
bash <путь>/a17/build.sh a64 N          # a64 vanilla, без супера (основной вариант)
bash <путь>/a17/build.sh a64 S          # a64 vanilla, с phh-superuser
bash <путь>/a17/build.sh arm N          # 32-бит страховка
SMOKE=1 bash <путь>/a17/build.sh a64 N  # только sync+патчи+generate+lunch
FUCKBPF=1 bash <путь>/a17/build.sh a64 N  # доп. прогон fuck-bpf (sixteen-qpr2)
```

Готовые образы сорсов (`repo init` уже сделан) — скрипт подхватит сам, `repo init`
запускается только при отсутствии `.repo`.

## Что делает скрипт

1. `repo init` Infinity-X manifest ветка `17` + local_manifest
   (`device/phh/treble` = TD `android-17.0`, TD-оверлеи, treble_app-doze, тримы диска).
2. `repo sync` (shallow).
3. Копирует kg5m-файлы (RAM-менеджмент, game-mode, пропсы) из основного кита
   и ROM-адаптер `kg5m_infinity17.mk` из этого кита в `device/phh/treble`.
4. Трим старых VNDK: `old-vndk.mk` → `PRODUCT_EXTRA_VNDK_VERSIONS` пуст (вендор KG5m — v30).
5. RRO-оверлей KG5m → `vendor/hardware_overlay/Tecno/KG5m`.
6. `generate.sh kg5m_infinity17` — генерация всех таргетов с нашим адаптером.
7. Опционально `FUCKBPF=1` — прогон [fuck-bpf](https://github.com/Doze-off/fuck-bpf)
   ветки `sixteen-qpr2` (та же схема допуска на дрейф, что в основном ките).
8. `lunch treble_<arch>_bv<N|S>-userdebug` → `mka systemimage` → упаковка
   (`scripts/pack_artifacts.sh` основного кита: sparse .img + .img.gz для DSU).

## Анализ стоковых дампов

Для сверки вендора с A17-сборкой (VNDK, сеполиси, раскладка 32/64) —
`a17/analyze_stock.sh`: принимает vendor/system_ext/product .img (sparse или
raw) или super.img, читает их через debugfs **без монтирования и без root**
и пишет `kg5m-stock-report.md` (пропсы, VNDK-версия, fstab, vndk-sp-*,
linker, init-rc, sepolicy). Зависимости: `debugfs`, `simg2img`
(`android-sdk-libsparse-utils`), опционально `lpdump`/`lpunpack`.

```bash
bash <путь>/a17/analyze_stock.sh vendor.img system_ext.img   # или super.img
```

## Заметки по A17

- **BPF**: внешние реверты по умолчанию не нужны — в A17-сборках Doze обход
  legacy-ядер живёт в рантайм-тоггле treble_app (Misc → Universal legacy-kernel
  BPF fallback, включён по умолчанию). `FUCKBPF=1` — только если поймали
  splash-loop/abort от `netbpfload` при старте.
- **GApps**: на a64 (arm32_binder64) gapps сломаны всегда (подтверждено Doze) —
  собирать только vanilla, GMS накатывается LiteGapps-модулем как в A16-ките.
- **VNDK**: вендор KG5m — v30, поэтому оставляем ровно **30-31**: адаптер
  (`kg5m_infinity17.mk`) финальным inherit'ом перекрывает `gsi_release.mk`
  базу A17 (`:= 31 32 33 34`) и добавку TD `base.mk` (`+= 28 29`). Пребилт v30
  в манифесте Infinity-17 отсутствует (там только v31-v34) — он тянется
  optional-проектом в local_manifest; если с тега A17 его нет, build.sh
  урезает список до 31 с предупреждением (вендор v30 тогда живёт на текущем
  снапшоте через vndk-detect).
- **ADB**: TD-таргеты не выставляют `WITH_ADB_INSECURE` — adb с RSA-авторизацией
  по умолчанию, правка флага не требуется (в дереве TD `flags.mk` нет).
- **Тест**: сначала только через [DSU Sideloader](https://github.com/VegaBobo/DSU-Sideloader)
  (артефакт `.img.gz`), чистая прошивка — по README основного кита.
