#!/bin/bash
# Анализ стоковых дампов KG5m без монтирования (read-only, debugfs).
# Использование: bash a17/analyze_stock.sh <файл1> [файл2 ...]
#   каждый файл — vendor/system_ext/product .img (sparse или raw) или super.img
# Результат: kg5m-stock-report.md рядом с запуском.
# Зависимости: debugfs (e2fsprogs), simg2img (android-sdk-libsparse-utils),
#   для super.img опционально lpdump/lpunpack (из platform-tools / AOSP out).
set -e

need() { command -v "$1" >/dev/null 2>&1 || { echo "ERROR: нет утилиты $1"; exit 1; }; }
need debugfs
HAS_SIMG=0; command -v simg2img >/dev/null 2>&1 && HAS_SIMG=1
HAS_LP=0;  command -v lpdump >/dev/null 2>&1 && HAS_LP=1
HAS_UNPACK=0; command -v lpunpack >/dev/null 2>&1 && HAS_UNPACK=1

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
REPORT="$PWD/kg5m-stock-report.md"
: > "$REPORT"

log() { echo "$@"; echo "$@" >> "$REPORT"; }

raw_of() {
    local SRC="$1" DST="$2"
    if [ "$(head -c4 "$SRC" | od -An -tx1 | tr -d ' \n')" = "3aff26ed" ]; then
        [ "$HAS_SIMG" = 1 ] || { echo "ERROR: $SRC — sparse-образ, а simg2img нет"; exit 1; }
        simg2img "$SRC" "$DST"
    else
        cp "$SRC" "$DST"
    fi
}

process_partition() {
    local RAW="$1" LABEL="$2"
    log "### Раздел: $LABEL"
    log ""
    dbg() { debugfs -R "$1" "$RAW" 2>/dev/null || true; }

    PROP=""
    for PP in /default.prop /vendor/default.prop /system/etc/prop.default \
              /etc/prop.default /build.prop /vendor/build.prop /system/build.prop; do
        OUT=$(dbg "cat $PP")
        if [ -n "$OUT" ]; then PROP="$PROP
$OUT"; fi
    done

    if [ -n "${PROP// /}" ]; then
        log "#### Ключевые пропсы"
        echo '```'
        echo "$PROP" | grep -E '^ro\.(vndk|build\.version\.sdk|product\.cpu\.abilist|board|vendor|treble|dynamic_partitions|first_api_level|product\.name|product\.device|sepolicy)' | sort -u
        echo '```'
        log ""
        log "VNDK-версия: $(echo "$PROP" | grep -oP '^ro\.vndk\.version=\K\S+' | head -1) | vndk.lite: $(echo "$PROP" | grep -oP '^ro\.vndk\.lite=\K\S+' | head -1)"
        log ""
    fi

    log "#### fstab"
    echo '```'
    for FP in /etc/fstab.* /vendor/etc/fstab.*; do
        OUT=$(dbg "cat $FP")
        [ -n "$OUT" ] && echo "$OUT"
    done
    echo '```'
    log ""

    log "#### 32/64-бит раскладка"
    echo '```'
    for D in /bin /lib/vndk-sp /lib64/vndk-sp /lib/vndk-sp-30 /lib64/vndk-sp-30 \
             /lib/vndk-sp-31 /lib64/vndk-sp-31 /lib/vndk-sp-28 /lib64/vndk-sp-28; do
        N=$(dbg "ls -l $D" | grep -c '^-') || true
        [ "${N:-0}" -gt 0 ] 2>/dev/null && echo "$D: $N файлов"
    done
    echo "linker: $(dbg 'ls /bin' | grep -oE 'linker[0-9]{2}' | sort -u | tr '\n' ' ')"
    echo '```'
    log ""

    log "#### init-rc (первые 60)"
    echo '```'
    dbg "ls /etc/init" | awk '{print $NF}' | head -60
    echo '```'
    log ""

    log "#### selinux"
    echo '```'
    SV=$(dbg "cat /etc/selinux/plat_sepolicy_vers.txt")
    [ -n "$SV" ] && echo "plat_sepolicy_vers: $SV"
    dbg "ls -l /etc/selinux" | grep -E 'precompiled_sepolicy|plat_and_mapping' | awk '{print "  ", $NF}'
    echo '```'
    log ""
}

log "# KG5m stock report — $(date -u '+%Y-%m-%d %H:%M UTC')"
log "Вход: $*"
log ""

for SRC in "$@"; do
    [ -f "$SRC" ] || { echo "WARN: $SRC не найден — пропуск"; continue; }
    NAME="$(basename "$SRC")"
    log "## $NAME"
    log ""
    case "$NAME" in
        super*)
            log "### Динамические разделы (lpdump)"
            if [ "$HAS_LP" = 1 ]; then
                echo '```'
                lpdump "$SRC" 2>/dev/null | head -40 | tee /dev/stderr
                echo '```'
            else
                log "lpdump не найден — метаданные пропускаются (см. NOTES.md: v1.2, Virtual A/B, system_a/system_ext_a/vendor_a/product_a, ext4)"
            fi
            log ""
            if [ "$HAS_UNPACK" = 1 ]; then
                echo "==> lpunpack $NAME"
                mkdir -p "$WORK/super"
                lpunpack "$SRC" "$WORK/super" || true
                for P in "$WORK"/super/*.img; do
                    [ -e "$P" ] || continue
                    process_partition "$P" "super/$(basename "$P" .img)"
                    rm -f "$P"
                done
            else
                log "lpunpack не найден — super не разобран; прогони скрипт на вынутых разделах"
            fi
            ;;
        *)
            raw_of "$SRC" "$WORK/part.raw"
            process_partition "$WORK/part.raw" "${NAME%.img}"
            rm -f "$WORK/part.raw"
            ;;
    esac
done

log ""
log "Конец отчёта."
echo "Готово. Отчёт: $REPORT"
