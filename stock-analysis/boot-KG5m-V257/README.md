# boot-KG5m-RU-211206V257.img — разбор (md5 e71b41cec74613559044525d8811ce50)

- Android boot image header **v2**, page 2048
- kernel 10,710,720 байт @0x40008000 (arm32 Image, 4.19.127)
- ramdisk 10,150,271 байт @0x51b00000, **gzip** (не lz4) — 456 записей cpio
- dtb 125,912 байт @0x47880000
- cmdline: `bootopt=64S3,32S1,32S1 buildvariant=user`
- second: пусто

## Ключевое: fstab ЖИВЁТ В БУТЕ
- `first_stage_ramdisk/fstab.mt6761` — first-stage init читает его из ramdisk бута, НЕ из вендора
- дубль: `system/etc/recovery.fstab` (в ramdisке же)
- vendor_boot **отсутствует** (как и предполагалось: header v2 + recovery в буте), в super его тоже нет

## Флаги /data (userdata)
```
/dev/block/platform/bootdevice/by-name/userdata /data f2fs noatime,nosuid,nodev,discard,
noflush_merge,reserve_root=134217,resgid=1065,inlinecrypt,tran_gc
latemount,wait,check,quota,reservedsize=128M,formattable,resize,checkpoint=fs,
fileencryption=aes-256-xts:aes-256-cts:v2,keydirectory=/metadata/vold/metadata_encryption,
```
- **дата = f2fs** (подтверждено), TranГС `tran_gc` — Transsion-овская сборка мусора
- **FBE включён флагом прямо тут**: `fileencryption=aes-256-xts:aes-256-cts:v2` + `inlinecrypt` + `keydirectory=/metadata/vold/metadata_encryption`
- `checkpoint=fs` — Virtual A/B-чекпоинтинг на fs уровне

## Следствие для отключения FBE (kg5m-disable-fbe)
Вендор трогать НЕ нужно вообще: достаточно перепаковать **boot-образ** с изменённым
`first_stage_ramdisk/fstab.mt6761` (убрать `fileencryption=...`, `inlinecrypt`,
`keydirectory=...`; опционально `checkpoint=fs` оставить — VAB требует). Это делается
magiskboot'ом и может быть испечено прямо в наш TWRP+Magisk merged boot — тогда
никакого отдельного zip-скрипта не надо. Мелкая деталь: после смены флагов data
нужно форматить ( wiping data), иначе f2fs останется с inlinecrypt-раскладкой.

## Динамические разделы (по fstab)
system / system_ext / vendor / product — все `logical`, ext4, `avb` (vbmeta_system/vbmeta_vendor/vbmeta).
GSI-ветка fstab (q-gsi/r-gsi/s-gsi.avbpubkey) уже прописана — фастбутовский флешинг GSI санкционирован стоком.

## Прочее из fstab
- metadata: `md_udc` (ext4) — ключи FBE там
- `tranfs`, `protect1/2`, `nvdata`, `nvcfg`, `persist` — Transsion/MTK обвязка
- `dtbo`, `dtbo1/2` есть; `lk`/`lk2` = fastboot (не трогать!)
- sdcard1/usbotg — voldmanaged
