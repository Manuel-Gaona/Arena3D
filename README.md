# Arena 3D — Shooter Táctico Multi-Modo (Online y LAN)

Shooter 3D multijugador desarrollado en **Godot Engine 4.7**, compatible con **Teclado y Mouse (PC)**, **Control de Xbox** y **Dispositivos Móviles (Pantalla Táctil)**.

Incluye **6 modos de juego**, **4 mapas 3D**, **7 mecánicas especiales**, sistema de **colas y votaciones** en servidor dedicado y **Modo Local / LAN** con opción de rellenar con Bots IA.

---

## Características
- **6 Modos de Juego**: *Arena Clásica (Todos vs Todos)*, *Batalla de Escuadras (4 vs 4)*, *Battle Royale (Solitario / Dúos / Escuadras)* y *Oleadas de Zombis (Cooperativo)*.
- **4 Mapas 3D**: *Simulación Rota (Glitch)*, *Escritorio Gigante (Juguetes)*, *Santuario Alquímico* y *Estadio Futurista*.
- **7 Mecánicas Especiales**: *Clásico*, *Rebote Letal*, *Gravedad Lunar*, *Apagón Neón*, *El Suelo Quema*, *Caza & Dash* y *Núcleo de Poder*.

---

## Cómo Descargar y Ejecutar Todo en tu Computadora

No necesitas ningún servidor externo encendido: puedes ejecutar **el juego y tu propio servidor dedicado directamente en tu PC**.

### Requisitos
- **Godot Engine 4.7.2 (Standard)** — Descárgalo gratis en [godotengine.org/download](https://godotengine.org/download/).
- *(Opcional)* **Git** para clonar el repositorio.

---

### Paso 1: Descargar el proyecto

**Opción A — Con Git:**
```bash
git clone https://github.com/Manuel-Gaona/Arena3D.git
cd Arena3D
```

**Opción B — Descargar ZIP (sin instalar Git):**
1. Haz clic en el botón verde **`<> Code`** en la parte superior de este repositorio.
2. Haz clic en **`Download ZIP`**.
3. Descomprime la carpeta en tu computadora (por ejemplo en `Documentos/Arena3D`).

---

### Paso 2: Abrir el proyecto en Godot
1. Abre **Godot Engine 4.7.2**.
2. Haz clic en **`Importar`** (*Import*).
3. Selecciona el archivo **`project.godot`** dentro de la carpeta que descargaste y pulsa **`Importar y Editar`**.

---

### Paso 3: Elegir cómo quieres ejecutarlo en tu PC

#### Opción 1 — Jugar al instante en Modo Local / LAN (sin iniciar servidor aparte)
1. En Godot presiona **`F5`** (o el botón **Play ▶**).
2. Entra a **`MODO LOCAL / LAN`** → **`CREAR PARTIDA LOCAL (PASO A PASO)`**.
3. Elige el **Modo de Juego**, el **Mapa 3D**, la **Mecánica Especial** y activa **`Rellenar con Bots IA`** si quieres jugar contra la computadora.
4. Pulsa **`¡CREAR E INICIAR PARTIDA!`**.

> **Jugar con varios en la misma PC o Wi-Fi:** Cualquier otra ventana o dispositivo en la misma red Wi-Fi verá tu partida aparecer automáticamente en la lista **`PARTIDAS DISPONIBLES EN TU RED WI-FI / LAN`** al entrar a Modo Local.

---

#### Opción 2 — Ejecutar el Servidor Dedicado y el Modo Online completo en tu propia PC
Si quieres probar el **Modo Online** (emparejamiento automático, cola de espera, votaciones especiales de mapa/mecánica y relleno con bots) **100% en tu propia computadora**:

1. **Apunta el juego a tu propia PC (`localhost`)**:
   - Abre el archivo `scripts/network_config.gd` dentro de Godot.
   - Cambia las líneas de dirección del servidor por `127.0.0.1` y puerto `7777`:
     ```gdscript
     const ONLINE_SERVER_HOST := "127.0.0.1"
     const ONLINE_SERVER_PORT := 7777
     ```
   - Guarda el archivo (`Ctrl + S`).
   - *(Alternativa sin editar código: puedes iniciar el cliente desde terminal pasando `-- --server=127.0.0.1:7777` o la variable de entorno `ARENA_ONLINE_SERVER=127.0.0.1:7777`).*

2. **Inicia el servidor dedicado en tu PC**:
   - **En Windows**: Haz doble clic en **`iniciar_servidor_online.bat`** dentro de la carpeta del proyecto.
     - Se abrirá una consola negra mostrando:
       `[SERVIDOR MULTI-SALA] UDP puerto 7777 | 6 Modos | 4 Mapas | 7 Mecanicas | Cola 15s + Espera 10s`
     - Deja esa ventana abierta mientras juegas.
     - *(Si el script no encuentra Godot automáticamente, puedes definir la ruta en la variable de entorno `GODOT_BIN` o ejecutar el comando de Linux/macOS de abajo).*
   - **En Linux / macOS** (o desde PowerShell en Windows):
     ```bash
     godot --path . --headless -- --dedicated --port=7777 --queue=15 --warmup=10
     ```

3. **Inicia el juego y conéctate a tu servidor local**:
   - En Godot presiona **`F5`** (o **Play ▶**).
   - Entra a **`JUGAR ONLINE`**, selecciona cualquier modo y haz clic en **`BUSCAR PARTIDA`**.
   - Tu juego se conectará a la consola del servidor dedicado corriendo en tu PC. Al terminar la cola (15 segundos), la sala se llenará con bots e iniciará la partida.

> **Consejo para probar con 2 o más jugadores en la misma computadora:**
> En el menú superior de Godot ve a **`Depurar` → `Personalizar instancias a ejecutar...`** (*Debug → Customize Run Instances*), activa **Habilitar múltiples instancias** y elige **2** (o más). Al presionar `F5` se abrirán varias ventanas del juego a la vez para probar el multijugador Online o LAN desde tu propia PC.

---

## Controles

| Acción | Teclado y Mouse (PC) | Control de Xbox | Móvil (Pantalla Táctil) |
| :--- | :--- | :--- | :--- |
| **Moverse** | `W A S D` | Stick Izquierdo / D-Pad | Joystick Virtual Izquierdo |
| **Apuntar / Cámara** | Mouse | Stick Derecho *(con Aim Assist suave)* | Deslizar en la mitad derecha |
| **Disparar** | Click Izquierdo | `RT` o `RB` | Botón `FUEGO` (derecho o izquierdo) |
| **Saltar** | `Espacio` | `A` o `LB` | Botón `SALTO` |
| **Dash** *(en Caza & Dash)* | `Shift` | `B`, `L3` o `LT` | Botón `DASH` |
| **Interactuar / Comprar / Botín** | `E` | `X` o `Y` | Botón contextual `USAR / MEJORAR / BOTÍN` |
| **Pausa / Menú** | `ESC` | `Start` o `View` | Botón superior `II PAUSA` |
| **Navegar Menús** | Mouse | Stick Izq / D-Pad (`A` aceptar, `B` volver, `LB/RB` cambiar paso) | Tocar botones |

> **Probar controles móviles en PC:** Puedes activar el HUD táctil en tu computadora pulsando el botón **`Probar Modo Móvil`** en la barra superior del menú principal o dentro del menú de Pausa.

---

## Exportar a Android (`.apk`) o Desplegar Servidor 24/7 (Opcional)

### Generar el APK para Android
1. En Godot ve a **`Editor` → `Gestionar Plantillas de Exportación...`** e instala las plantillas de **Godot 4.7.2**.
2. Configura tus rutas de **Android SDK** y **Java SDK** en **`Editor` → `Configuración del Editor...` → `Exportar` → `Android`**.
3. Ve a **`Proyecto` → `Exportar...`**, selecciona el preset **`Android`** y haz clic en **`Exportar Proyecto...`**.

### Servidor Dedicado 24/7 con Docker + Playit.gg (Linux / ARM64)
Si deseas dejar el servidor corriendo 24/7 en otro dispositivo (PC Linux, Raspberry Pi o Arduino UNO Q) accesible desde Internet sin abrir puertos:
1. Crea un agente **Docker** en [playit.gg](https://playit.gg/) y obtén tu `SECRET_KEY`.
2. Ejecuta en tu servidor Linux:
   ```bash
   chmod +x desplegar_en_arduino.sh
   ./desplegar_en_arduino.sh TU_SECRET_KEY_DE_PLAYIT
   ```
3. Crea un túnel **Custom UDP** hacia `127.0.0.1:7777` en Playit.gg y coloca la dirección pública resultante en `scripts/network_config.gd`.
