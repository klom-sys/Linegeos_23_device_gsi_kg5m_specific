# KG5m: AxionOS 2.8 beta GSI, чистый arm32 (страховка, если a64 не грузится на 32-битном ядре)
TARGET_GAPPS_ARCH := arm
include build/make/target/product/aosp_arm.mk
$(call inherit-product, device/phh/treble/base.mk)
$(call inherit-product, device/phh/treble/axion.mk)
$(call inherit-product, device/phh/treble/kg5m_common.mk)

PRODUCT_NAME := kg5m_axion_gsi_arm
PRODUCT_DEVICE := tdgsi_arm_ab
PRODUCT_BRAND := google
PRODUCT_SYSTEM_BRAND := google
PRODUCT_MANUFACTURER := google
PRODUCT_SYSTEM_MANUFACTURER := google
PRODUCT_MODEL := Axion 2.8 GSI arm KG5m
LINEAGE_BUILD := GSI-KG5m

PRODUCT_CHARACTERISTICS := device

WITH_GMS := false
