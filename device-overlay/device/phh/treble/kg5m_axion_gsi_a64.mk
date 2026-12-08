# KG5m: AxionOS 2.8 beta GSI, a64 (arm32_binder64)
TARGET_GAPPS_ARCH := arm
# A16: core_32_bit.mk удалён (ещё в A15) — 32-битная база теперь это aosp_arm.mk
# (32-bit primary, binder64 задаёт tdgsi_a64_ab/BoardConfig.mk); референс:
# mad-001/sm-t510-lineageos build-23.2, Igor1974 infinity_a64_vanilla
include build/make/target/product/aosp_arm.mk
$(call inherit-product, device/phh/treble/base.mk)
$(call inherit-product, device/phh/treble/axion.mk)
$(call inherit-product, device/phh/treble/kg5m_common.mk)

PRODUCT_NAME := kg5m_axion_gsi_a64
PRODUCT_DEVICE := tdgsi_a64_ab
PRODUCT_BRAND := google
PRODUCT_SYSTEM_BRAND := google
PRODUCT_MANUFACTURER := google
PRODUCT_SYSTEM_MANUFACTURER := google
PRODUCT_MODEL := Axion 2.8 GSI a64 KG5m
LINEAGE_BUILD := GSI-KG5m

PRODUCT_CHARACTERISTICS := device

# Vanilla: без GMS (LiteGaps накатывается отдельным образом/модулем)
WITH_GMS := false
