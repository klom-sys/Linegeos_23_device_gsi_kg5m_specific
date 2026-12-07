#!/system/bin/sh
# KG5m: настройка zram и vm при загрузке.
# zstd если ядро умеет, иначе lz4. Размер zram не трогаем — задаёт вендор.

ZRAM=/sys/block/zram0
COMP=$ZRAM/comp_algorithm

if [ -f "$COMP" ]; then
    CURRENT=$(cat "$COMP" 2>/dev/null)
    if echo "$CURRENT" | grep -q 'zstd'; then
        echo zstd > "$COMP" 2>/dev/null && echo "kg5m_ram: zram -> zstd" || true
    else
        echo "kg5m_ram: zstd недоступен (CONFIG_CRYPTO_ZSTD нет), остаёмся на: $CURRENT"
    fi
fi

# vm-тюнинг под zram-first
[ -w /proc/sys/vm/swappiness ] && echo 100 > /proc/sys/vm/swappiness
[ -w /proc/sys/vm/vfs_cache_pressure ] && echo 50 > /proc/sys/vm/vfs_cache_pressure
[ -w /proc/sys/vm/page-cluster ] && echo 0 > /proc/sys/vm/page-cluster

exit 0
