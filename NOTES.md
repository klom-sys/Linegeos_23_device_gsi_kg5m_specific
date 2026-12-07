# NOTES — факты о железе и дампах

## Устройство

| Параметр | Значение |
|---|---|
| Модель | TECNO Spark Go 2022 (KG5m, плата H6125C) |
| SoC | MediaTek Helio A20 (MT6761), 4×Cortex-A53 (ARMv8 ядра, но ядро собрано 32-бит) |
| RAM / ROM | 2GB / 32GB |
| Userspace | arm32 (armv7l), binder 64 → таргет **a64 (arm32_binder64)**; чистый arm32 — запасной |
| Сток | Android 11 Go (HiOS), последняя линейка RGo-сборок 2022–2024 (A12 для KG5m не выпускался) |

## Ядро (снято с живого устройства, `uname -a`)

```
Linux localhost 4.19.127-00905-gb2d03000d2c1-dirty
#1 SMP PREEMPT Mon Dec 6 21:45:24 CST 2021
armv7l Toybox
```

- `4.19.127` — ровно порог патча fuck-bpf №5 (Lower 4.19 requirements to 4.19.127) → A16 QPR2 грузится.
- PSI и BPF в ядре есть; BPF старый → реверты обязательны для QPR2.
- KernelSU-функции в ядре частичные — рут основной через phh-su.
- Собрано 6 дек 2021 21:45 CST — совпадает с бут-дампом V257 (211206).

## boot-KG5m-RU-211206V257.img (32MB, md5 e71b41cec74613559044525d8811ce50)

- boot image header **v2**, board `CY-KG5M-H6125-A`
- cmdline: `bootopt=64S3,32S1,32S1 buildvariant=user` (32-бит userspace)
- Ядро: несжатый arm32 Image ~10.7MB (старт `mov r0,r0`), ramdisk gzip (`1F8B08`) ~10.1MB, dtb в хвосте
- base 0x40000000 / kernel 0x40008000 — совпадает с TWRP-деревом владельца

## super.img (4.4GB, md5 030277b09eb37a3ca346dc5f78022650)

- LP-метаданные v1.2 → **Virtual A/B** (COW-снапшоты `*_a-cow`)
- Разделы: `system_a`, `system_ext_a`, `vendor_a`, `product_a`
- ФС — **ext4** (не erofs) → собираем образы `bvN`-типа, ext4
- Динамическое пространство ~4.4GiB; GSI льётся в `system` после удаления `product`

## Дампы на Google Drive владельца

- `boot-KG5m-RU-211206V257.img` — стоковый boot (разобран выше)
- `super.img` — стоковый super (разобран выше)
- Полные OTA: `Tecno-Spark-Go-2022-KG5m-H6125C-RGo-RU-230313V597.zip` (A11 Go, RU), `Tecno_Spark_Go_2022_KG5M_MT6761_V258_211206.zip`

## Решения по сборке

1. Таргеты: a64 (основной по опыту владельца) + arm32 (страховка, т.к. uname armv7l).
2. ext4, не erofs (super ext4; erofs на 4.19 — риск).
3. VNDK: только 30 (вендор A11) и 31 (собственный) — v28/v29/v27 вырезаны.
4. RAM: zram **lz4**→lzo-rle/lzo fallback (выбор владельца: zstd — непредсказуем, отброшен; проверить доступные: `cat /sys/block/zram0/comp_algorithm`), lmkd go-профиль на PSI, лимит кэшируемых процессов ~10, БЕЗ глобального `ro.config.low_ram` (эмпирика владельца: без Go-режима глобально быстрее).
5. Игровой режим: init-пропертя `sys.kg5m.game`, cpuset 3+1 на 4×A53, drop_caches, анимации off, GPU max, приоритет сети игры.
