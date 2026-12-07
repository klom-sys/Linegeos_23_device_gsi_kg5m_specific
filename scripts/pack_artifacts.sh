#!/bin/bash
# Упаковка артефактов: sparse .img (для fastboot) + raw .img.gz (для DSU)
# Использование: bash pack_artifacts.sh <system.img> <имя_артефакта>
set -e

SRC_IMG="${1:?usage: pack_artifacts.sh <system.img> <name>}"
NAME="${2:?usage: pack_artifacts.sh <system.img> <name>}"
DIR="$(dirname "$SRC_IMG")"

command -v simg2img >/dev/null || {
    echo "simg2img не найден — ставится пакет android-sdk-libsparse-utils или из исходников (out/host/linux-x86/bin)"
    exit 1
}

echo "==> $NAME.img (sparse, для fastboot)"
cp -f "$SRC_IMG" "$DIR/$NAME.img"

echo "==> $NAME.img.gz (raw, для DSU Sideloader)"
simg2img "$SRC_IMG" "$DIR/$NAME.raw.img"
gzip -f -k -9 "$DIR/$NAME.raw.img"
mv -f "$DIR/$NAME.raw.img.gz" "$DIR/$NAME.img.gz"
rm -f "$DIR/$NAME.raw.img"

echo "Готово:"
ls -lh "$DIR/$NAME.img" "$DIR/$NAME.img.gz"
