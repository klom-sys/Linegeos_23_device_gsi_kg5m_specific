#!/system/bin/sh
# KG5m game-mode: on|off
# Цель задаётся пропертёй sys.kg5m.game.pkg (по умолчанию — пакет Blood Strike, правь под себя).
# Включение: su -c 'setprop sys.kg5m.game 1'

MODE="$1"
GAME_PKG=$(getprop sys.kg5m.game.pkg)
[ -z "$GAME_PKG" ] && GAME_PKG="com.netease.bloodstrike"

CPUSET=/dev/cpuset
ANIM_FILE=/data/local/tmp/kg5m_anim_backup

save_anim() {
    settings get global window_animation_scale > "$ANIM_FILE" 2>/dev/null
    settings get global transition_animation_scale >> "$ANIM_FILE" 2>/dev/null
    settings get global animator_duration_scale >> "$ANIM_FILE" 2>/dev/null
}

restore_anim() {
    if [ -f "$ANIM_FILE" ]; then
        A1=$(sed -n 1p "$ANIM_FILE"); A2=$(sed -n 2p "$ANIM_FILE"); A3=$(sed -n 3p "$ANIM_FILE")
        [ -n "$A1" ] && settings put global window_animation_scale "$A1"
        [ -n "$A2" ] && settings put global transition_animation_scale "$A2"
        [ -n "$A3" ] && settings put global animator_duration_scale "$A3"
        rm -f "$ANIM_FILE"
    fi
}

game_on() {
    # 1. Чистка памяти: фоновые + кэши
    am kill-all >/dev/null 2>&1
    sync; echo 3 > /proc/sys/vm/drop_caches 2>/dev/null

    # 2. CPU: 4x A53 — игре 3 ядра (cpu1-3), системе cpu0
    PID=$(pidof "$GAME_PKG")
    if [ -n "$PID" ]; then
        for d in foreground top-app; do
            [ -d "$CPUSET/$d" ] && echo 0-2 > "$CPUSET/$d/cpus" 2>/dev/null
        done
        for t in /proc/$PID/task/*; do
            echo 0-2 > "$t/cpuset" 2>/dev/null || echo 0-2 > "$t/affinity" 2>/dev/null
        done
        echo 3 > "$CPUSET/background/cpus" 2>/dev/null
        echo 3 > "$CPUSET/restricted/cpus" 2>/dev/null
    fi

    # 3. GPU: governor в max (PowerVR/MTK)
    for g in /sys/kernel/ged/hal/gpu_freq_max_limit /sys/kernel/gpu/gpu_governor; do
        [ -w "$g" ] && echo 390000 > "$g" 2>/dev/null
    done

    # 4. Анимации в 0
    save_anim
    settings put global window_animation_scale 0
    settings put global transition_animation_scale 0
    settings put global animator_duration_scale 0

    # 5. Игровой процесс не убивать по OOM
    PID=$(pidof "$GAME_PKG")
    [ -n "$PID" ] && for t in /proc/$PID/task/*; do echo -1000 > "$t/oom_score_adj" 2>/dev/null; done

    echo "kg5m_game_mode: ON ($GAME_PKG)"
}

game_off() {
    # Вернуть cpuset по умолчанию
    [ -d "$CPUSET/top-app" ] && echo 0-3 > "$CPUSET/top-app/cpus" 2>/dev/null
    [ -d "$CPUSET/foreground" ] && echo 0-3 > "$CPUSET/foreground/cpus" 2>/dev/null
    [ -d "$CPUSET/background" ] && echo 0-3 > "$CPUSET/background/cpus" 2>/dev/null
    [ -d "$CPUSET/restricted" ] && echo 3 > "$CPUSET/restricted/cpus" 2>/dev/null
    restore_anim
    echo "kg5m_game_mode: OFF"
}

case "$MODE" in
    on) game_on ;;
    off) game_off ;;
    *) echo "usage: kg5m_game_mode.sh on|off"; exit 1 ;;
esac
exit 0
