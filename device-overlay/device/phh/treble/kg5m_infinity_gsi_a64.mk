# KG5m: Infinity-X 3.12 GSI, a64 (arm32_binder64)
TARGET_GAPPS_ARCH := arm
include build/make/target/product/aosp_arm64.mk
include build/make/target/product/core_32_bit.mk
$(call inherit-product, device/phh/treble/base.mk)
$(call inherit-product, device/phh/treble/infinity.mk)
$(call inherit-product, device/phh/treble/kg5m_common.mk)

PRODUCT_NAME := kg5m_infinity_gsi_a64
PRODUCT_DEVICE := tdgsi_a64_ab
PRODUCT_BRAND := google
PRODUCT_SYSTEM_BRAND := google
PRODUCT_MANUFACTURER := google
PRODUCT_SYSTEM_MANUFACTURER := google
PRODUCT_MODEL := Infinity-X 3.12 GSI a64 KG5m
LINEAGE_BUILD := GSI-KG5m

PRODUCT_CHARACTERISTICS := device

WITH_GAPPS := false
