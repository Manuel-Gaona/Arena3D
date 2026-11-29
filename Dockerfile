FROM debian:bookworm-slim

# Instalar dependencias minimas para ejecutar Godot Headless en Linux (ARM64 o x86_64)
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    unzip \
    libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Descargar automaticamente el binario oficial de Godot Linux segun la arquitectura del dispositivo (arm64 o x86_64)
RUN ARCH="$(uname -m)" && \
    if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then \
        GODOT_ARCH="linux.arm64"; \
    else \
        GODOT_ARCH="linux.x86_64"; \
    fi && \
    echo "Descargando Godot Headless para arquitectura: $GODOT_ARCH" && \
    (curl -fL "https://github.com/godotengine/godot-builds/releases/download/4.4.1-stable/Godot_v4.4.1-stable_${GODOT_ARCH}.zip" -o /tmp/godot.zip || \
     curl -fL "https://github.com/godotengine/godot/releases/download/4.4.1-stable/Godot_v4.4.1-stable_${GODOT_ARCH}.zip" -o /tmp/godot.zip) && \
    unzip -q /tmp/godot.zip -d /tmp/ && \
    mv /tmp/Godot_v* /app/godot_server && \
    chmod +x /app/godot_server && \
    rm -f /tmp/godot.zip

# Copiar directamente el codigo fuente del proyecto (100% portable desde git clone sin requerir .pck previo)
COPY project.godot icon.svg /app/
COPY scenes /app/scenes
COPY scripts /app/scripts

EXPOSE 7777/udp

# Ejecutar el servidor dedicado multi-sala en puerto UDP 7777
CMD ["/app/godot_server", "--headless", "--path", "/app", "--", "--dedicated", "--port=7777", "--queue=15", "--warmup=10"]
