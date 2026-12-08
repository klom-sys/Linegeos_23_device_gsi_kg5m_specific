# Порт свежих GSI Doze-off на a64 (KG5m)

Изучение актуальных сборок [Doze-off](https://github.com/Doze-off) и рецепт порта их
последних версий под **a64** (arm32_binder64; `uname` → `armv7l`, ядро 4.19.127).
Дата среза: 2026-12-07.

## 1. Что выпускает Doze-off сейчас

Все GSI-репы Doze-off — release-only (README + релизы), сборочные манифесты живут
в апстримах ROM'ов, device tree — [device_phh_treble-doze](https://github.com/Doze-off/device_phh_treble-doze),
ветка **только `android-16.0`** (A16 QPR2).

Актуальные релизы (свежие сверху):

| ROM | Версия | Android | Дата | Ассеты |
|---|---|---|---|---|
| [PixelOS](https://github.com/Doze-off/PixelOS_GSI_treble) | 17.0 | **A17 QPR2** | 2026-12-07 | только `arm64-ab` GAPPS |
| [Infinity-X](https://github.com/Doze-off/ProjectInfinity-X_gsi) | 4.3 | **A17 QPR0** | 2026-12-05 | `arm64-ab` vanilla+GAPPS |
| [DerpFest](https://github.com/Doze-off/Derpfest_treble) | 17.0 | **A17 QPR0** | 2026-12-04 | `arm64-ab` |
| [crDroid](https://github.com/Doze-off/crdroid_gsi_treble) | 13.1 | **A17 QPR0** | 2026-12-02 | `arm64-ab`; на a64 — **только microG/vanilla** |
| [Evolution X](https://github.com/Doze-off/EvoX_treble) | 12.4 | **A17 QPR0** | 2026-12-01 | `arm64-ab` |
| [Lunaris-AOSP](https://github.com/Doze-off/Lunaris-AOSP_gsi) | 3.12 | A16 QPR2 | 2026-09-20 | `arm64-ab` |
| [WitAqua](https://github.com/Doze-off/WitAqua_treble) | 3.2 | A16 QPR2 | 2026-09-20 | `arm64-ab` |
| [LineageOS](https://github.com/Doze-off/lineage_treble) | 23.2 | A16 QPR2 | 2026-06-03 | `arm64-ab` |

Вывод: **ни один релиз не содержит a64/arm-образа**. Официальные product-таргеты
дерева Doze (`axion_gsi.mk`, `crdroid_gsi.mk`, `evox_gsi.mk`, `infinity_gsi.mk`, …)
жёстко прописаны как `PRODUCT_DEVICE := tdgsi_arm64_ab` + `TARGET_GAPPS_ARCH := arm64`.
Ровно это и закрывают наши `kg5m_*_gsi_{a64,arm}.mk`.

## 2. Ключевые факты, влияющие на порт

### 2.1 Device tree: A16-дерево Doze vs A17-дерево TrebleDroid

- Дерево Doze (`android-16.0`) содержит **весь набор ROM-адаптеров**:
  `axion.mk`, `infinity.mk`, `crdroid.mk`, `evox.mk`, `lunaris.mk`, `mist.mk`,
  `witaqua.mk`, `sakura.mk`, `ayaka.mk`, `circle.mk` + ~30 `*_gsi.mk` в
  `AndroidProducts.mk`. Но оно заточено под A16-базы.
- [TrebleDroid/device_phh_treble](https://github.com/TrebleDroid/device_phh_treble)
  имеет ветку **`android-17.0`** — правильное дерево для A17-баз
  (PixelOS 17.0, Infinity 4.3, crDroid 13.1, EvoX 12.4, DerpFest 17.0).
- Дерево TD `android-17.0` **не содержит** ROM-адаптеров Doze: из готового там
  только `lineage.mk`, `rr.mk`, `havoc.mk`, `carbon.mk`, `aex.mk`, `amyROM.mk`.
  Для A17-баз адаптеры Doze (`*_gsi.mk` + `*.mk`) нужно переносить/переписывать
  руками (см. §4).

Пары «база ↔ дерево»:

| База | Дерево | ROM-адаптер |
|---|---|---|
| A16 QPR2 (Lunaris, WitAqua, Lineage 23.2) | Doze `android-16.0` | есть, из коробки |
| A17 QPR0/QPR2 (PixelOS, Infinity 4.3, crDroid, EvoX, DerpFest) | TD `android-17.0` | **нет** — писать по шаблону §4 |

### 2.2 BPF на A17: внешний fuck-bpf больше не единственный путь

- `fuck-bpf` версионируется ветками: `lineage-23.2`, `sixteen-qpr2`. **Ветки A17 нет.**
- Последние коммиты `sixteen-qpr2` (авг 2026) превратили хардкод-реверты в
  **рантайм-тоггл** `persist.sys.phh.traffic_indicator_fallback` (bpfloader
  рапортует ядро 5.10.239, когда fallback выключен) — этот тоггл уже включён в
  A17-релизы Doze как «Treble app → Misc → Universal legacy-kernel BPF fallback»,
  причём **включён по умолчанию** (в release notes советуют его *выключать* для
  фикса интернета/WiFi на устройствах с BPF-бэкпортами).
- Практический вывод для KG5m (4.19.127, без BPF): на A17-базах сначала пробуем
  собирать **без внешнего fuck-bpf** — обход уже в базе через treble_app. Внешний
  прогон `fuck-bpf` (ветка `sixteen-qpr2`) держим как запасной план, если при
  старте ловим splash-loop/abort от `netbpfload`: наш `build.sh` уже умеет
  накладывать патчи с допуском на дрейф (`git apply` → `git am -3` → `patch -F3`),
  скрипт менять не нужно, только источник патчей.

### 2.3 a64-специфика от Doze

- crDroid: **gapps на arm32_binder64 всегда сломаны** — только vanilla или microG
  (заявлено самим Doze в release notes crdroid_gsi_treble). Для KG5m это не
  потеря: у нас GMS накатывается отдельным LiteGapps-модулем/образом.
- PixelOS 17.0: адаптера `pixelos_gsi.mk` нет даже в дереве Doze (файл заявлен в
  `AndroidProducts.mk`, но в ветке отсутствует) — пишем свой по шаблону §4.
- Release notes A17-релизов рекомендуют резать лишние VNDK (v28–v34 живут в
  `system_ext/apex`) — у нас это уже сделано: `old-vndk.mk` переписан
  (`PRODUCT_EXTRA_VNDK_VERSIONS` пуст), остался v30 (вендор KG5m) + v31.
  На A17-базе следить, чтобы `old-vndk.mk` из TD-дерева не вернул v28/v29.

### 2.4 Суперuser-варианты (N/S)

Все образы Doze собираются с встроенным phh-su; «secure»-варианты без суперюзера
они наружу не отдают. У нас тоже: root остаётся через phh-su, вырезается только
дыра `WITH_ADB_INSECURE` (наш sed в `apply_kg5m.sh`). При порте на TD-дерево
учесть: `flags.mk` — файл дерева Doze, в TD `android-17.0` его нет; sed по
`flags.mk` нужно либо нести с собой (положить свой `flags.mk` поверх), либо
перенести правку в соответствующий place TD-дерева (`base.mk`/`board-base.mk`).

## 3. Источники манифестов для новых баз

| База | repo init | Наш local_manifest |
|---|---|---|
| Infinity-X 4.3 (A17) | `https://github.com/ProjectInfinity-X/manifest.git -b 17` (ветка уже есть; была `16`) | новый `infinity-17.xml` |
| crDroid 13.1 (A17) | `https://github.com/crdroidandroid/android.git` + treble-сниппет (практика naz664/crDroid_gsi) | `crdroid-17.xml` |
| EvoX 12.4 | манифест-репа Doze `EvoX_treble` (AOSP default.xml + snippets), ветки пока `16`/`16.2` | `evox.xml` |
| DerpFest 17.0 | `DerpFest-AOSP/manifest` (ветки `16.0`/`16.2`) | `derpfest.xml` |
| PixelOS 17.0 | манифест PixelOS (см. их org) | `pixelos-17.xml` |
| Lunaris 3.12 / WitAqua 3.2 (A16) | их апстримы; дерево Doze `android-16.0` | по образцу `infinity-16.xml` |

Во всех случаях **device tree подключается нашим local_manifest'ом** — апстрим-манифесты
ROM'ов treble-дерево сами не тянут (проверено на Infinity `17` и EvoX `16.2`).

## 4. Шаблон a64/arm-таргета для новой базы (A17, TD `android-17.0`)

`device/phh/treble/kg5m_<base>_gsi_a64.mk`:

```makefile
# KG5m: <Base> GSI, a64 (arm32_binder64)
TARGET_GAPPS_ARCH := arm
include build/make/target/product/aosp_arm64.mk
include build/make/target/product/core_32_bit.mk
$(call inherit-product, device/phh/treble/base.mk)
$(call inherit-product, device/phh/treble/<rom>.mk)      # если адаптер есть/перенесён
$(call inherit-product, device/phh/treble/kg5m_common.mk)

PRODUCT_NAME := kg5m_<base>_gsi_a64
PRODUCT_DEVICE := tdgsi_a64_ab
PRODUCT_BRAND := google
PRODUCT_SYSTEM_BRAND := google
PRODUCT_MANUFACTURER := google
PRODUCT_SYSTEM_MANUFACTURER := google
PRODUCT_MODEL := <Base> GSI a64 KG5m
LINEAGE_BUILD := GSI-KG5m

PRODUCT_CHARACTERISTICS := device
WITH_GMS := false
```

- `<rom>.mk` для A17-баз берём из дерева Doze `android-16.0` как референс
  (это wiring на `vendor/<rom>/config/*.mk` + `device/lineage/sepolicy`) и правим
  пути под актуальный vendor ROM'а — имена конфигов у ROM'ов меняются между
  мажорами, каждый inherit проверять по факту sync'а.
- `core_32_bit.mk` после `aosp_arm64.mk` — не переставлять: порядок задаёт
  arm32-userspace + 64-бит binder (binder64 остаётся, т.к. база arm64).
- Зарегистрировать оба таргета в `AndroidProducts.mk` дерева (append-патчем в
  `apply_kg5m.sh`) — иначе `lunch` их не увидит.
- Для **arm**-варианта: `aosp_arm.mk` вместо arm64+core_32_bit,
  `PRODUCT_DEVICE := tdgsi_arm_ab` (страховка, если a64 не взлетит).

## 5. Пошаговый рецепт порта очередной A17-базы

1. `local_manifests/<base>.xml`: манифест ROM'а + проект
   `TrebleDroid/device_phh_treble` rev `android-17.0` в `device/phh/treble`,
   `TrebleDroid/vendor_hardware_overlay` rev `main`, `Doze-off/treble_app-doze`
   rev `master` + те же `remove-project`-тримы диска, что в `axion-23.2.xml`.
2. Ром-адаптер `<rom>.mk` (§4) + `kg5m_<base>_gsi_{a64,arm}.mk` +
   регистрация в `AndroidProducts.mk`.
3. `scripts/build.sh`: добавить case `<base>` (URL/ветка манифеста, имя
   local_manifest).
4. fuck-bpf: сначала без него (§2.2 — fallback уже в treble_app A17-баз);
   если boot-блокировка — прогон ветки `sixteen-qpr2` существующим механизмом
   `build.sh`, свежий skip-list составить по факту конфликтов.
5. `old-vndk.mk`/`flags.mk`: проверить после sync, что трим VNDK и
   `WITH_ADB_INSECURE=false` дожили (в TD-дереве это другие файлы — см. §2.3/§2.4).
6. Сборка: `bash scripts/build.sh <base> a64 vanilla`, артефакты —
   `out/target/product/tdgsi_a64_ab/`.
7. Тест **только через DSU Sideloader** сначала; чистая прошивка — по README
   (vbmeta disable-verity/verification, fastbootd, erase system).
8. В CHANGELOG — реестр применённых/проскипанных fuck-bpf патчей и отклонений
   от шаблона (как для axion/infinity).

## 6. Приоритет для KG5m (рекомендация)

> Готовый отдельный кит для первого пункта — в каталоге [`a17/`](a17/README.md)
> (свои `build.sh`, local_manifest и адаптер; основной A16-кит не использует и
> не изменяет). Таргеты A17 берутся нативно из `generate.sh` дерева TD
> `android-17.0` — включая пары N/S (без супера / с phh-superuser).

1. **Infinity-X 4.3** — самый дешёвый порт: манифест уже известен
   (`ProjectInfinity-X/manifest -b 17`), адаптер `infinity.mk` есть в дереве
   Doze как референс, база уже обкатана в варианте 3.12.
2. **Lineage 23.2 напрямую** (`lineage_treble`) — фактически наша Axion-сборка
   без Axion-надстроек; наименее рискованная A16-база.
3. **crDroid 13.1** — интересен, но gapps на a64 сломаны по определению.
4. **PixelOS / EvoX / DerpFest** — после того как на Infinity 4.3 обкатаются
   A17-грабли (дерево TD 17.0, VNDK, treble_app-тогглы).

## 7. Риски

- A17-базы на 4.19-ядре без внешнего fuck-bpf — не проверены публично; запасной
  план описан в §5.4.
- Перенос `*.mk`-адаптеров Doze с A16 на A17-базы может ломаться о сменённые
  vendor-конфиги ROM'ов — каждый `inherit-product` валидировать после sync.
- 2GB RAM: A17 тяжелее A16 — kg5m.prop-профиль lmkd может потребовать пересмотра
  порогов.
