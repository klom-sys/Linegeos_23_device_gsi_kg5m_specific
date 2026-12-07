#!/system/bin/sh
# KG5m: настройка zram и vm при загрузке.
# Дефолт lz4 (хозяину нравится: быстрый и предсказуемый), fallback lzo-rle/lzo. Размер zram не трогаем — задаёт вендор.

ZRAM=/sys/block/zram0
COMP=$ZRAM/comp_algorithm

if [ -f "$COMP" ]; then
    CURRENT=$(cat "$COMP" 2>/dev/null)
    if echo "$CURRENT" | grep -q 'lz4'; then
        echo lz4 > "$COMP" 2>/dev/null && echo "kg5m_ram: zram -> lz4" || true
    elif echo "$CURRENT" | grep -q 'lzo-rle'; then
        echo lzo-rle > "$COMP" 2>/dev/null && echo "kg5m_ram: zram -> lzo-rle (lz4 недоступен)" || true
    elif echo "$CURRENT" | grep -q 'lzo'; then
        echo lzo > "$COMP" 2>/dev/null && echo "kg5m_ram: zram -> lzo (lz4 недоступен)" || true
    else
        echo "kg5m_ram: lz4/lzo недоступны, остаёмся на: $CURRENT"
    fi
fi

# vm-тюнинг под zram-first
[ -w /proc/sys/vm/swappiness ] && echo 100 > /proc/sys/vm/swappiness
[ -w /proc/sys/vm/vfs_cache_pressure ] && echo 50 > /proc/sys/vm/vfs_cache_pressure
[ -w /proc/sys/vm/page-cluster ] && echo 0 > /proc/sys/vm/page-cluster

exit 0
