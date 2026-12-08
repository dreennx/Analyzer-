
<h1 align="center">NX Analyzer</h1>

<p align="center">
  <b>Analizador de perfiles públicos de Roblox</b><br>
  Script Luau con interfaz minimalista, 13 temas y validación de datos en tiempo real.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-3.9.3-blueviolet?style=flat-square" alt="version"/>
  <img src="https://img.shields.io/badge/lenguaje-Luau-blue?style=flat-square" alt="luau"/>
  <img src="https://img.shields.io/badge/licencia-Proprietary-red?style=flat-square" alt="license"/>
</p>

---

## ¿Qué es?

NX Analyzer es un script de Luau que analiza perfiles públicos de Roblox desde el cliente. Reúne solo información pública (perfil, amigos, seguidores, grupos, badges, juegos, inventario y avatar) y la muestra en una interfaz limpia, con puntuación de riesgo y validación de cada dato recibido.

## Pestañas

| Pestaña | Contenido |
|---------|-----------|
| **Perfil** | ID, username, display name, fecha de creación, edad de la cuenta, descripción, verificación, presencia y avatar. |
| **Estadísticas** | Amigos, seguidores, seguidos, grupos, badges y juegos creados. |
| **Items** | Inventario público y valor (datos de Rolimons cuando están disponibles). |
| **Análisis** | Puntuación de riesgo por factores (antigüedad, actividad, historial, red social, etc.). |
| **Huella** | Huella digital pública del perfil: historial de nombres y cambios detectados entre análisis. |
| **Ajustes** | Tema, animaciones, head tags, intro y herramienta de reparación (RPA). |

## Características

- **Quick Analyze**: añade un botón **Analizar** al menú que aparece al hacer clic sobre un jugador; analiza su perfil al instante. El menú se adapta al tema del Analyzer y se cierra al pulsar fuera.
- **Lista de jugadores**: los jugadores del servidor en tarjetas, con acceso directo al análisis.
- **NX Shields**: verifica la integridad de cada respuesta de la API y descarta datos vacíos, corruptos o inconsistentes. No muestra datos inventados.
- **NX Intel**: historial de usernames y cambios de perfil, guardado en local.
- **NX Head Tags**: tags visuales sobre los jugadores, sincronizados desde un repositorio remoto.
- **Username Decoder**: analiza el patrón del nombre de usuario.
- **RPA (Reparar)**: en Ajustes. Revisa y repara la configuración local, la caché de iconos y fondos, y el estado de la UI.
- **Avisos remotos**: mensajes del desarrollador que se muestran dentro del Analyzer.
- **13 temas**: cambio en vivo sin recargar.
- **Interfaz**: pestañas a todo el ancho que se adaptan al redimensionar, arrastre suave de la ventana, feedback de hover, transiciones fluidas y sin animaciones de rebote. Las animaciones se pueden desactivar.
- **Iconos y fondos con caché**: se cargan desde disco al instante, se verifican y se vuelven a descargar si el archivo está dañado.
- **Persistencia local**: guarda tus preferencias en JSON con copia de seguridad automática.

## Temas

Negro · Azul · Verde · Tor (por defecto) · Rojo · Morado · Cyan · Rosa · Arctic · Naranja · Tokyo · Claro · NX

## Estructura

```
├── ANALYZER.lua        # Script principal (~16.7K líneas)
├── assets/             # Iconos y recursos de la UI
└── LICENSE             # All Rights Reserved
```

## Requisitos

- Roblox con un executor compatible con Luau y peticiones HTTP.
- Opcional: `writefile` / `readfile` / `isfile` (persistencia y caché) y `getcustomasset` (iconos y fondos).

## Uso

1. Ejecuta `ANALYZER.lua` en tu executor dentro de una partida.
2. Escribe el username o el ID del perfil, o haz clic sobre un jugador y pulsa **Analizar**.
3. Revisa los resultados en las pestañas.

## Privacidad

El Analyzer solo consulta endpoints públicos. **No lee ni envía tu cookie de sesión ni tus credenciales.**

## Licencia

Licencia propietaria. Todos los derechos reservados. Consulta [LICENSE](LICENSE).

---

<p align="center">
  Desarrollado por <a href="https://github.com/dreennx"><b>dreennx</b></a>
</p>
