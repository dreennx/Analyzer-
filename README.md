<h1 align="center">NX Analyzer</h1>

<p align="center">
  <b>Analizador de perfiles públicos de Roblox</b><br>
  Script en Luau que reúne, valida y presenta la información pública de una cuenta en una sola interfaz.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/versi%C3%B3n-3.4-blueviolet?style=flat-square" alt="Versión 3.4"/>
  <img src="https://img.shields.io/badge/lenguaje-Luau-blue?style=flat-square" alt="Lenguaje: Luau"/>
  <img src="https://img.shields.io/badge/precio-gratuito-brightgreen?style=flat-square" alt="Precio: gratuito"/>
  <img src="https://img.shields.io/badge/licencia-propietaria-red?style=flat-square" alt="Licencia propietaria"/>
</p>

<p align="center">
  <a href="#descripción">Descripción</a> ·
  <a href="#requisitos">Requisitos</a> ·
  <a href="#uso">Uso</a> ·
  <a href="#funciones">Funciones</a> ·
  <a href="#privacidad-y-red">Privacidad</a> ·
  <a href="#licencia">Licencia</a>
</p>

---

## Descripción

NX Analyzer consulta los datos públicos de un perfil de Roblox (identidad, estadísticas, grupos, badges, experiencias, avatar e inventario) y los organiza en pestañas, con puntuaciones orientativas y comprobación de cada respuesta recibida.

El principio del proyecto es sencillo: **no se inventan datos**. Si un dato no se puede obtener, no se muestra ni cuenta en contra del usuario.

NX Analyzer es gratuito.

## Requisitos

| Requisito | Necesario para |
|-----------|----------------|
| Executor compatible con Luau y con peticiones HTTP (`request` o equivalente) | Funcionamiento general |
| `writefile`, `readfile` e `isfile` (opcional) | Guardar preferencias, historial y caché |
| `getcustomasset` (opcional) | Mostrar iconos y fondos propios |
| `setfpscap` (opcional) | Desbloquear los FPS |

## Uso

1. Entra en una experiencia de Roblox y ejecuta [`ANALYZER.lua`](ANALYZER.lua) en tu executor.
2. Escribe un nombre de usuario o un UserId en el buscador, o pulsa **Analyze** junto a un jugador en la lista del servidor.
3. Consulta los resultados en las pestañas.

| Tecla | Acción |
|-------|--------|
| `R` | Analizar a la persona más cercana. Se puede cambiar, quitar o desactivar en Ajustes. |
| `RightShift` | Ocultar o mostrar el Analyzer |
| `Tab` | Ocultar o mostrar la lista de jugadores |

## Pestañas

| Pestaña | Contenido |
|---------|-----------|
| **Perfil** | Identidad, fecha de creación, antigüedad, verificación, actividad y suscripción. |
| **Estadísticas** | Amigos, seguidores, seguidos, grupos, badges, favoritos y experiencias creadas. |
| **Items** | Objetos equipados, precio del avatar, grupos, badges recientes y RAP. |
| **Análisis** | Puntuaciones de confianza, actividad, influencia y riesgo de cuenta alternativa, amigos en común e historial de nombres. |
| **Huella** | Enlaces e informe copiable. En modo avanzado, también identificadores, recolección profunda y estado de cada fuente. |
| **Ajustes** | Temas, animaciones, tags, tecla de análisis rápido, notificaciones, FPS, NX Shields, modo avanzado y modo OPSEC. |

## Funciones

### Análisis

- **Análisis rápido**: una tecla analiza a la persona más cercana y un aviso superior muestra el progreso. El aviso se puede desactivar.
- **Actividad**: indica si el jugador está en tu servidor o, si es tu amigo, a qué juega. Para otras personas depende de lo que Roblox permita consultar.
- **NX Shields**: comprueba las respuestas de las APIs y descarta las vacías, corruptas o inconsistentes antes de mostrarlas.
- **NX Intel**: guarda en tu equipo los cambios de perfil observados entre análisis.
- **Username Decoder**: propone posibles nombres a partir del nombre de usuario. Funciona en local, sin consultas externas.
- **RAP**: se calcula con el inventario oficial de Roblox y usa Rolimon's como respaldo.

### Lista de jugadores

- Sustituye a la lista de Roblox con los mismos datos en orden alfabético, y añade **Analyze** en cada fila.
- Al pulsar un jugador se abre un menú para ver su avatar, añadirlo o eliminarlo como amigo, bloquearlo o denunciarlo. **Denunciar** abre el menú de Roblox en la sección Personas, donde se completa la denuncia.
- La lista original vuelve al cerrar u ocultar el Analyzer.

### Interfaz

- **30 paletas**: Ayu (predeterminada), Arctic, Negro, Azul y una colección de 26, entre ellas Catppuccin, Dracula, Nord, Tokyo Night, Gruvbox y GitHub. Se aplican al instante.
- **NX Head Tags**: etiquetas sobre los jugadores registrados en este repositorio, que sustituyen a su nombre de Roblox. De lejos se reducen a un círculo. Un clic sobre una etiqueta te teletransporta a la posición de ese jugador.
- **Barra superior**: jugadores, latencia y FPS en tiempo real.
- **Desbloquear FPS**: quita el límite de FPS. Está desactivado de forma predeterminada y puede aumentar el consumo y la temperatura del equipo.
- **Novedades**: tras una actualización aparece una pestaña unida a la ventana con los cambios. Se muestra una sola vez.

## Cómo interpretar las puntuaciones

Las puntuaciones van de 0 a 100 y son **estimaciones basadas en reglas**, no pruebas. El riesgo de cuenta alternativa combina seis factores:

| Factor | Peso |
|--------|-----:|
| Antigüedad | 25 % |
| Actividad | 25 % |
| Red social | 20 % |
| Perfil | 15 % |
| Verificación | 10 % |
| Historial de nombres | 5 % |

Un valor alto no demuestra que una cuenta sea alternativa, y las sugerencias del Username Decoder no confirman la identidad de nadie. No los uses como única base para acusar o sancionar a otra persona.

## Privacidad y red

- **Credenciales**: el script no lee la cookie `.ROBLOSECURITY` ni pide contraseñas, y no envía cookies ni tokens de sesión al servidor intermedio.
- **Modo OPSEC** (activado de forma predeterminada): evita que las consultas a las APIs de Roblox usen la sesión de tu cliente. Si el servidor intermedio está configurado, pasan primero por él y Roblox recibe la IP de ese servidor y no la tuya.
- **El servidor intermedio necesita una clave privada**, que no se incluye en este repositorio y se lee del archivo `NX_key.txt` en la carpeta de trabajo del executor. Sin ella, o si el servidor falla, las consultas salen directamente desde tu equipo: **Roblox ve tu IP** y el Analyzer te avisa.
- **Qué recibe el servidor intermedio**, si se usa: la consulta, es decir, su dirección, su método y, cuando procede, sus parámetros públicos. Como cualquier servidor, también recibe la IP desde la que te conectas.
- **Con el modo OPSEC desactivado**: las consultas salen directamente desde tu equipo y, como último recurso, pueden hacerse con el cliente de Roblox, que podría asociarlas a tu sesión.
- **Otras conexiones**: GitHub, para tags, iconos y avisos del desarrollador, y Rolimon's, para datos de valor.
- **Datos guardados**: las preferencias, el historial y un registro local de fallos (`NX_registro.txt`) se almacenan en la carpeta de trabajo de tu executor.

## Limitaciones

- Roblox limita la frecuencia de consultas y exige iniciar sesión para algunos datos; en esos casos el campo se oculta. El modo avanzado conserva el detalle de cada fuente.
- Las funciones disponibles dependen del executor que utilices.
- Los cambios en las APIs de Roblox pueden afectar temporalmente al funcionamiento.

## Estructura del repositorio

```
├── ANALYZER.lua     # Script principal
├── assets/          # Fondos e iconos de la interfaz
├── tags/v2/         # Roles y etiquetas de jugadores
├── LICENSE          # Condiciones de uso
└── README.md
```

## Aviso

NX Analyzer es un proyecto independiente, sin afiliación con Roblox Corporation ni con Rolimon's, ni respaldo de ninguno de los dos. El uso de executors puede incumplir las condiciones de uso de Roblox y acarrear sanciones en tu cuenta; utilizarlo es responsabilidad tuya.

## Soporte

Para comunicar un error o proponer una mejora, abre una [incidencia](https://github.com/dreennx/Analyzer-/issues) e indica el executor que usas, los pasos para reproducir el problema y, si es posible, una captura.

## Créditos

Iconos de máscara, Wi-Fi y transferencia de datos: [Icons8](https://icons8.com).

## Licencia

Uso personal gratuito. Todos los derechos reservados: no se permite modificar, redistribuir ni vender el software sin autorización. Consulta las condiciones completas en [LICENSE](LICENSE).

---

<p align="center">
  Desarrollado por <a href="https://github.com/dreennx"><b>dreennx</b></a>
</p>
