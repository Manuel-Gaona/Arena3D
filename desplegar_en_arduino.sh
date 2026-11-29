#!/usr/bin/env bash
# ==============================================================================
# Instalador Automatico 24/7 (Docker + Playit.gg) para Arduino UNO Q
# ==============================================================================
set -e

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "========================================================="
echo "  CONFIGURACION AUTOMATICA 24/7 - ARENA 3D + PLAYIT.GG"
echo "========================================================="

if [ -n "$1" ]; then
    SECRET_KEY_VAL="$1"
elif [ -f ".env" ] && grep -q "PLAYIT_SECRET_KEY=" .env; then
    echo "Usando PLAYIT_SECRET_KEY guardada en .env"
    SECRET_KEY_VAL=""
else
    read -rp "Pega aqui tu SECRET_KEY de Playit.gg (de la opcion Docker): " SECRET_KEY_VAL
fi

if [ -n "$SECRET_KEY_VAL" ]; then
    echo "PLAYIT_SECRET_KEY=$SECRET_KEY_VAL" > .env
    echo "SECRET_KEY guardada en .env"
fi

# Asegurar que el servicio de Docker inicie siempre al prender el Arduino
if command -v systemctl >/dev/null 2>&1; then
    sudo systemctl enable --now docker || true
fi

# Construir y levantar ambos contenedores con restart: always
echo "Iniciando contenedores (Servidor Arena 3D + Playit.gg)..."
sudo docker compose up -d --build

echo ""
echo "¡LISTO! Ambos servicios estan corriendo y se iniciaran SIEMPRE SOLOS"
echo "cada vez que enchufes o reinicies tu Arduino UNO Q."
echo "Para ver los logs del servidor ejecuta: sudo docker logs -f arena3d-server"
