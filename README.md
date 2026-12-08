# KG5m GSI —device-specific сборки

Кастомные TrebleDroid-GSI сборки для **TECNO Spark Go 2022 (KG5m)** — 32-бит, 2GB RAM, ядро 4.19.127.

Основано на дереве [Doze-off/device_phh_treble-doze](https://github.com/Doze-off/device_phh_treble-doze) (`android-16.0`) с нашими добавками. Полный список изменений — в [CHANGELOG.md](CHANGELOG.md), факты о железе — в [NOTES.md](NOTES.md), изучение свежих сборок Doze-off и рецепт порта их последних версий под a64 — в [PORTING.md](PORTING.md).

## Базы

| База | Android | Манифест | Таргеты |
|---|---|---|---|
| AxionOS 2.8 beta | 16 (Lineage 23.2) | `AxionAOSP/android#lineage-23.2` | `kg5m_axion_gsi_a64` / `kg5m_axion_gsi_arm` |
| Infinity-X 3.12 | 16 | `ProjectInfinity-X/manifest#16` | `kg5m_infinity_gsi_a64` / `kg5m_infinity_gsi_arm` |

**Выбор таргета:** устройство работает на **a64** (arm32_binder64) по опыту владельца; но `uname` показывает `armv7l` (32-битное ядро). Если a64-образ не грузится — используй `arm`-вариант (чистый 32-бит). Оба таргета собираются.

## Сборка

### Локально (Linux x86_64, ~350GB свободного места, рекомендовано)

```bash
bash scripts/build.sh axion   # или infinity
```

Скрипт сам: repo init (shallow) → sync → применяет наши файлы и патчи → fuck-bpf → сборка `systemimage`.

### GitHub Actions

Actions → **Build GSI** → выбрать base / variant / arch. ⚠️ Полная сборка A16 на раннере GitHub впритык по диску/времени — workflow помечен как экспериментальный; надёжнее собирать локально.

### Артефакты

На каждую базу: `vanilla.img` (прошивка) + `vanilla.img.gz` (DSU) + `litegapps.img` + `litegapps.img.gz` (+ LiteGapps-модуль zip в релизе).

## Прошивка

⚠️ Сначала тестируй через [DSU Sideloader](https://github.com/VegaBobo/DSU-Sideloader) — без риска для стока.

### Чистая прошивка (fastbootd)

```bash
fastboot --disable-verification flash vbmeta vbmeta.img
fastboot --disable-verity --disable-verification flash vbmeta_system vbmeta_system.img
fastboot reboot fastboot
fastboot erase system
fastboot flash system system.img
```

Если «out of space»:
```bash
fastboot delete-logical-partition product
```
Не помогло:
```bash
fastboot delete-logical-partition system
fastboot create-logical-partition system 0
```

### DSU

`.img.gz` — грузится напрямую в DSU Sideloader.

## Игровой режим

Root (phh-su встроен). Пакет цели задаётся пропертёй:

```bash
su
setprop sys.kg5m.game.pkg com.ваш.пакет.bloodstrike
setprop sys.kg5m.game 1     # включить
setprop sys.kg5m.game 0     # выключить
```

Что делает: cpuset 3 ядра игре / 1 системе, drop_caches + убийство фоновых, анимации в 0, GPU-gov в max, приоритет сети игры.

## Известные ограничения

- **Вендор** остаётся стоковым A11 (VNDK 30) — обновлений для KG5m нет; системные патчи безопасности свежие (A16 QPR2), вендорная часть — уровень 2021.
- **A16 + BPF**: применяются реверты [fuck-bpf](https://github.com/Doze-off/fuck-bpf) (порог опущен до 4.19.127 — ровно наше ядро).
- **Исходящие звонки на A16** — известная IMS-болячка MTK на GSI (входящие работают). Лечится через treble_app/оверлеи, не гарантировано.
- **«Обвести и найти» (Circle to Search)** — только в litegapps-варианте (нужен Google-апп/GMS), в ванилле невозможна.
- Записи флагов сборки и компромиссы — в CHANGELOG.
