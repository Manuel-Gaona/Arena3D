#!/usr/bin/env bash
# ==============================================================================
# Script para iniciar el Servidor Dedicado en Arduino UNO Q (Linux ARM64)
# Uso:
#   1. Copia este script y 'servidor_online.pck' a tu Arduino UNO Q.
#   2. Ejecuta: chmod +x iniciar_servidor_arduino.sh && ./iniciar_servidor_arduino.sh
# ==============================================================================
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

PORT="${1:-7777}"
QUEUE_SEC="${2:-15}"
WARMUP_SEC="${3:-10}"

echo "========================================================="
echo "  SERVIDOR DEDICADO ARENA 3D - ARDUINO UNO Q (UDP $PORT)"
echo "========================================================="

if [ -f "./servidor_online.arm64" ]; then
    chmod +x ./servidor_online.arm64
    exec ./servidor_online.arm64 --headless -- --dedicated --port="$PORT" --queue="$QUEUE_SEC" --warmup="$WARMUP_SEC"
elif [ -f "./godot.arm64" ]; then
    chmod +x ./godot.arm64
    exec ./godot.arm64 --headless --main-pack ./servidor_online.pck -- --dedicated --port="$PORT" --queue="$QUEUE_SEC" --warmup="$WARMUP_SEC"
elif command -v godot >/dev/null 2>&1; then
    exec godot --headless --main-pack ./servidor_online.pck -- --dedicated --port="$PORT" --queue="$QUEUE_SEC" --warmup="$WARMUP_SEC"
else
    echo "ERROR: No se encontro el binario de Godot para Linux ARM64."
    echo "Coloca el binario de Godot Linux ARM64 en esta carpeta con el nombre 'godot.arm64' (o 'servidor_online.arm64') y vuelve a ejecutar este script."
    exit 1
fi
