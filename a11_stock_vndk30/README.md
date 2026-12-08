# a11_stock_vndk30 — стоковые дампы KG5m (A11, VNDK 30)

Локальная папка под стоковые дампы для сверки с A17-сборкой. **Сами образы в
гит не коммитятся** (лимит GitHub 100MB и правила репы) — сюда кладутся файлы
локально, а в репу попадает только результат анализа.

## Что сюда класть

- `super.img` (или уже вынутые `vendor.img` / `system_ext.img` / `product.img`)
- рядом — `md5sums.txt` (сверка целостности; в NOTES.md уже есть md5 для
  boot/super билда 211206V257)
- по желанию: логи, скриншоты ошибок

### Полный дамп под проприетарные блобы (вынос вендора)

Если цель — не только GSI, а полный кастом (device tree + вендорные блобы
из дампа, путь extract-files/proprietary-files), то из MT6761-прошивки нужны
супер + **внешние** MTK-партиции (в super их нет):

| Партиция | Что в ней |
|---|---|
| `md1img_a` | модем/радио (RIL-блобы от него зависят) |
| `tee1`/`teeb` | TEE (Keymaster, gatekeeper) |
| `scp_a` / `sspm_a` / `spmfw_a` | сопроцессоры MTK |
| `lk_a` (bootloader) | sec-ro, параметры загрузки |
| `gz_a` | GenieZone (MTK hyp) |
| `boot.img`, `vbmeta.img` | уже в NOTES.md (V257) |
| `nvdata`/`nvcfg` | калибровки — **НЕ дампить из живого телефона с личными данными**, брать из OTA |

Все они мелкие (МБ), тянутся SP Flash Tool readback по списку или из
официального OTA-зипа (полные OTA уже перечислены в NOTES.md — там всё это есть).
**userdata/cache не дампить никогда** — это личные данные.

Для GSI-порта (текущий путь) блобы **не берутся в образ вообще** — вендор
остаётся стоковым; из дампа извлекаются только конфиги/оверлеи/пропсы.
Блобы из дампа нужны только для отдельного проекта «полный ROM на KG5m».

## Что с этим делать

```bash
bash a17/analyze_stock.sh a11_stock_vndk30/super.img
# или
bash a17/analyze_stock.sh a11_stock_vndk30/vendor.img a11_stock_vndk30/system_ext.img
```

Отчёт `kg5m-stock-report.md` (пропсы, VNDK, fstab, vndk-sp-*, linker, init-rc,
sepolicy) переименовывается/переносится сюда как `stock-report.md` и коммитится.

## Что из этого извлекается и куда идёт

| Факт | Куда |
|---|---|
| Точный `ro.vndk.version` / `ro.vndk.lite` живого вендора | подтверждение `PRODUCT_EXTRA_VNDK_VERSIONS := 30 31` в `a17/kg5m_infinity17.mk` |
| Набор `lib*/vndk-sp-*` вендора | сверка покрытия с prebuilts/vndk/v30 (если он не синкнулся — оценить fallback на v31) |
| fstab, sepolicy-версия | NOTES.md + при необходимости правки дерева |
| MTK/нотч/кодек-конфиги | заполнение пустого RRO-оверлея `device-overlay/vendor_hardware_overlay/Tecno/KG5m/` |
| Раскладка 32/64-бит блобов | финальное подтверждение таргета a64 (arm32_binder64) |
