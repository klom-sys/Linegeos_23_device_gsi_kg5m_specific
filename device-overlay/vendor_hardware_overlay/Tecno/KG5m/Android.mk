LOCAL_PATH := $(call my-dir)

include $(CLEAR_VARS)
LOCAL_MODULE := me.phh.treble.overlay.kg5m
LOCAL_MODULE_TAGS := optional
LOCAL_REQUIRED_MODULES := \
    me.phh.treble.overlay.kg5m.apk
include $(BUILD_PHH_PACKAGE)
