#!/bin/bash
# Внедрение LiteGaps в готовый system.img (Magisk-модуль с SourceForge).
# Пакет: **a64** (arm32_binder64) под Android 16 (API 36) — ровно наш a64-таргет.
# Для arm-таргета нужен отдельный arm32-пакет LiteGaps.
# Использование: bash inject_litegapps.sh <system.img>
# LITEGAPS_URL=<ссылка на конкретный a64-zip или локальный файл> — иначе latest с SourceForge.
# Требуется root (loop-mount) и simg2img/img2simg (e2fsprogs/libsparse).
set -e

IMG="${1:?usage: inject_litegapps.sh <system.img>}"
WORK="$(mktemp -d /tmp/litegaps.XXXXXX)"
LITEGAPS_URL="${LITEGAPS_URL:-https://sourceforge.net/projects/litegapps/files/latest/download}"
LITEGAPS_ZIP="$WORK/litegaps.zip"

cleanup() {
    sudo umount "$WORK/mnt" 2>/dev/null || true
    sudo losetup -d "$LOOPDEV" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

command -v simg2img >/dev/null || { echo "Нет simg2img"; exit 1; }
SUDO=""
[ "$(id -u)" = 0 ] || SUDO="sudo"

echo "==> Скачивание LiteGaps (a64, arm32_binder64) с SourceForge"
curl -L -o "$LITEGAPS_ZIP" "$LITEGAPS_URL"
unzip -q "$LITEGAPS_ZIP" -d "$WORK/litegaps"

# В Magisk-модуле LiteGaps системные файлы лежат в system/ внутри архива
[ -d "$WORK/litegaps/system" ] || { echo "В архиве нет system/ — проверь, что это a64-пакет модуля"; exit 1; }

echo "==> Конвертация sparse -> raw"
simg2img "$IMG" "$WORK/system.raw.img"

echo "==> Монтирование и внедрение"
mkdir -p "$WORK/mnt"
$SUDO mount -o loop,rw "$WORK/system.raw.img" "$WORK/mnt"
$SUDO cp -a "$WORK/litegaps/system/." "$WORK/mnt/"
$SUDO chown -R root:root "$WORK/mnt"
$SUDO chmod -R a+rX "$WORK/mnt"
sync
$SUDO umount "$WORK/mnt"

echo "==> Обратная конвертация raw -> sparse"
if command -v img2simg >/dev/null; then
    img2simg "$WORK/system.raw.img" "$IMG.tmp" 4096
    mv -f "$IMG.tmp" "$IMG"
else
    echo "img2simg нет — оставляю raw-образ вместо sparse"
    cp -f "$WORK/system.raw.img" "$IMG"
fi

echo "OK: LiteGaps (a64) внедрён в $IMG"
echo "NOTE: если сборка SourceForge недоступна — скачай a64-пакет вручную и укажи LITEGAPS_URL=<путь/URL>"
