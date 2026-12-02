FROM debian:bookworm-slim

# Instalar dependencias minimas para ejecutar Godot Headless y Playit.gg en Linux (ARM64 o x86_64)
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    unzip \
    libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Descargar automaticamente Godot 4.7.2 y Playit.gg (playitd) nativos para la arquitectura del dispositivo (arm64/aarch64 o x86_64)
RUN ARCH="$(uname -m)" && \
    if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then \
        GODOT_ARCH="linux.arm64"; \
        PLAYIT_DEB="playit_arm64.deb"; \
    else \
        GODOT_ARCH="linux.x86_64"; \
        PLAYIT_DEB="playit_amd64.deb"; \
    fi && \
    echo "Descargando Godot 4.7.2 Headless para: $GODOT_ARCH" && \
    curl -fL "https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_${GODOT_ARCH}.zip" -o /tmp/godot.zip && \
    unzip -q /tmp/godot.zip -d /tmp/ && \
    mv /tmp/Godot_v* /app/godot_server && \
    chmod +x /app/godot_server && \
    rm -f /tmp/godot.zip && \
    echo "Descargando Playit.gg nativo ($PLAYIT_DEB)..." && \
    curl -fL "https://github.com/playit-cloud/playit-agent/releases/latest/download/${PLAYIT_DEB}" -o /tmp/playit.deb && \
    dpkg-deb -x /tmp/playit.deb / && \
    chmod +x /usr/bin/playitd /opt/playit/playitd && \
    mkdir -p -m 0700 /var/lib/playit/certs && \
    rm -f /tmp/playit.deb

# Copiar directamente el codigo fuente del proyecto (100% portable desde git clone)
COPY project.godot icon.svg /app/
COPY assets /app/assets
COPY scenes /app/scenes
COPY scripts /app/scripts

# Generar automaticamente el cache de clases globales (.godot/global_script_class_cache.cfg) al construir la imagen
RUN /app/godot_server --headless --path /app --import

EXPOSE 7777/udp

# Ejecutar el servidor dedicado multi-sala en puerto UDP 7777 por defecto
CMD ["/app/godot_server", "--headless", "--path", "/app", "--", "--dedicated", "--port=7777", "--queue=15", "--warmup=10"]
