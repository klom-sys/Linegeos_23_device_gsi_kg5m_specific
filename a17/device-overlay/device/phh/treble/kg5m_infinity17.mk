# KG5m A17: адаптер Infinity-X (ветка 17) поверх дерева TrebleDroid android-17.0.
# Проводка vendor/infinity сверена с ProjectInfinity-X/manifest@17 (vendor_infinity@17:
# config/common.mk, common_full_phone.mk, BoardConfigSoong.mk, BoardConfigLineage.mk)
# и device/lineage/sepolicy (device_infinity_sepolicy@17). Прокидывается в
# generate.sh как rom_script — попадает во все сгенерированные таргеты.
$(call inherit-product, vendor/infinity/config/common.mk)
$(call inherit-product, vendor/infinity/config/common_full_phone.mk)
$(call inherit-product, vendor/infinity/config/BoardConfigSoong.mk)
$(call inherit-product, vendor/infinity/config/BoardConfigLineage.mk)
$(call inherit-product, device/lineage/sepolicy/common/sepolicy.mk)
-include vendor/infinity/build/core/config.mk

TARGET_BOOT_ANIMATION_RES := 720
TARGET_SUPPORTS_BLUR := true
TARGET_SHIPS_FULL_GAPPS := false
TARGET_HAS_UDFPS := false
BYPASS_CHARGE_SUPPORTED := false
TARGET_DISABLE_EPPE := true

INFINITY_MAINTAINER := klom-sys
INFINITY_BUILD_TYPE := UNOFFICIAL

# KG5m: RAM-менеджмент, game-mode, perf, без dexpreopt
$(call inherit-product, device/phh/treble/kg5m_common.mk)

# VNDK: вендор KG5m = v30. Финальный inherit — перекрывает gsi_release.mk
# (:= 31 32 33 34) и base.mk TD (+= 28 29). Оставляем только 30 (вендор) и 31.
PRODUCT_EXTRA_VNDK_VERSIONS := 30 31

# Ваниль по умолчанию: vendor common.mk выставляет WITH_GAPPS ?= true — гасим,
# GMS накатывается LiteGapps-модулем (gapps на a64 сломаны по определению)
WITH_GAPPS := false
WITH_GMS := false
