#!/bin/bash
# Применение KG5m-дополнений к дереву device/phh/treble (после repo sync)
# Запуск из корня исходников Android: bash apply_kg5m.sh <путь/к/репо/kg5m-specific>
set -e

KG5M_REPO="${1:-.}"
TREE=device/phh/treble

if [ ! -d "$TREE" ]; then
    echo "ERROR: $TREE не найден — сначала repo sync"
    exit 1
fi

echo "==> Копирование KG5m-файлов в $TREE"
cp -v "$KG5M_REPO/device-overlay/device/phh/treble/"kg5m_* "$TREE/"

echo "==> Регистрация продуктов в AndroidProducts.mk"
for P in kg5m_axion_gsi_a64 kg5m_axion_gsi_arm kg5m_infinity_gsi_a64 kg5m_infinity_gsi_arm; do
    grep -q "$P.mk" "$TREE/AndroidProducts.mk" || \
        sed -i "s|PRODUCT_MAKEFILES := \\\\|PRODUCT_MAKEFILES := \\\\\n\t\$(LOCAL_DIR)/$P.mk \\\\|" "$TREE/AndroidProducts.mk"
done

echo "==> Кастрация VNDK: только 30/31 (см. CHANGELOG п.2)"
if [ -f "$TREE/old-vndk.mk" ]; then
    sed -i 's/^PRODUCT_EXTRA_VNDK_VERSIONS.*/PRODUCT_EXTRA_VNDK_VERSIONS :=/' "$TREE/old-vndk.mk"
fi

echo "==> Безопасность: отключение insecure ADB (см. CHANGELOG п.3)"
if [ -f "$TREE/flags.mk" ]; then
    sed -i 's/^WITH_ADB_INSECURE.*/WITH_ADB_INSECURE := false/' "$TREE/flags.mk"
fi

echo "==> Оверлей KG5m -> vendor/hardware_overlay"
mkdir -p vendor/hardware_overlay/Tecno
cp -r "$KG5M_REPO/device-overlay/vendor_hardware_overlay/Tecno/KG5m" vendor/hardware_overlay/Tecno/

echo "OK. Таргеты: kg5m_axion_gsi_a64|arm, kg5m_infinity_gsi_a64|arm"
