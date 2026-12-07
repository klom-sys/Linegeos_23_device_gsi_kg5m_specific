# KG5m common: RAM-менеджмент, game-mode, perf — наследуется всеми нашими таргетами

# Системные пропсы (lmkd go-профиль, perf, без глобального low_ram)
PRODUCT_SYSTEM_PROP += device/phh/treble/kg5m.prop

# Сервис загрузки: zram (zstd->lz4), vm-тюнинг
PRODUCT_COPY_FILES += \
    device/phh/treble/kg5m.rc:system/etc/init/kg5m.rc \
    device/phh/treble/kg5m_ram.sh:system/bin/kg5m_ram.sh

# Игровой режим
PRODUCT_COPY_FILES += \
    device/phh/treble/kg5m_game_mode.rc:system/etc/init/kg5m_game_mode.rc \
    device/phh/treble/kg5m_game_mode.sh:system/bin/kg5m_game_mode.sh

# Без dexpreopt — образ меньше и не привязан к вендорным odex
WITH_DEXPREOPT := false
