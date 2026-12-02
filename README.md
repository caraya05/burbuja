<p align="center">
  <img src="docs/icono.png" width="128" alt="Icono de Burbuja">
</p>

<h1 align="center">Burbuja</h1>

<p align="center">
  <b>Graba tu pantalla con tu cámara en una burbuja.</b><br>
  Para tutoriales, explicaciones y mensajes en vídeo, sin subir nada a ningún sitio.
</p>

<p align="center">
  <a href="https://github.com/caraya05/burbuja/releases/latest/download/Burbuja.zip"><b>⬇︎ Descargar Burbuja para Mac</b></a>
  · macOS 26 o posterior · Apple silicon e Intel · Gratis y de código abierto
</p>

---

## Qué hace

- Tu **cámara en una burbuja redonda** que flota sobre todo y que arrastras a la esquina que quieras, en tres tamaños.
- Graba **tu voz** (micrófono) y, si quieres, el **sonido del Mac**: vídeos, música, llamadas.
- Cuenta atrás **3-2-1** y una pastilla flotante con el tiempo y el botón **Detener**. La pastilla y la ventana de Burbuja **no salen en el vídeo**; la burbuja sí.
- También puedes detener desde el icono rojo de la barra de menús.
- **Pulido automático al terminar**, sin editar nada. Cada efecto se activa por separado, para usar solo lo que necesite cada vídeo:
  - **Zoom donde haces clic**: se acerca suavemente a esa zona y se aleja cuando dejas de hacer clic.
  - **Cursor más grande y suave**, que se esconde si no lo mueves.
  - **Un círculo en cada clic**, para que se vea qué pulsaste.
  - **La pantalla en un marco** con esquinas redondeadas, sombra y fondo de color (Atardecer, Océano, Bosque o Grafito).
  - **Subtítulos automáticos** en el vídeo, y también en un archivo `.srt` para YouTube u otras webs. Se escriben en tu Mac con el reconocimiento de voz de macOS (la primera vez descarga el idioma).
  - **Quitar silencios**: las pausas largas se acortan solas. Solo si no pasa nada en pantalla: si escribes o haces clic sin hablar, eso se queda.
  - Tu cámara va encima, fija y nítida aunque haya zoom. El original se guarda en *Películas › Burbuja › Originales*.
- Los vídeos se guardan en **MP4** (compatible con todo) en **Películas › Burbuja**, y se muestran al terminar.
- **Varias pantallas**: las ves en miniatura, en su orden real, y eliges con un clic. Se graba la pantalla donde está la burbuja. Arrástrala a otra, incluso grabando, y la grabación la sigue; o elige la pantalla en la lista y la burbuja se mueve allí.

Alternativa gratuita y privada a Loom y Screen Studio.

## Instalación

1. [Descarga **Burbuja.zip**](https://github.com/caraya05/burbuja/releases/latest/download/Burbuja.zip) y ábrelo.
2. Arrastra **Burbuja** a **Aplicaciones**.
3. **La primera vez**, macOS dirá que no puede comprobar la app (no está firmada con una cuenta de pago de Apple). Ve a **Ajustes del Sistema › Privacidad y seguridad** y pulsa **«Abrir igualmente»**. O en el Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Burbuja.app
   ```

## Permisos

La primera vez, macOS te pedirá:

| Permiso | Para qué |
|---|---|
| **Cámara** | Mostrarte en la burbuja. |
| **Micrófono** | Grabar tu voz. |
| **Grabación de pantalla y audio del sistema** | Grabar la pantalla. **Después de activarlo, cierra y vuelve a abrir Burbuja.** |

## Privacidad

Los vídeos se quedan **en tu Mac**. Sin internet, sin cuentas, sin estadísticas. Se graba con ScreenCaptureKit, el sistema de grabación del propio macOS.

## Compilar desde el código

```bash
xcode-select --install
git clone https://github.com/caraya05/burbuja.git
cd burbuja
./compilar.sh
open build/Burbuja.app
```

## Más apps de la misma familia

| | |
|---|---|
| [**Faro**](https://github.com/caraya05/faro) | Recordatorios a pantalla completa que no se te escapan. |
| [**Barrido**](https://github.com/caraya05/barrido) | Desinstala apps del todo, con los archivos que dejan escondidos. |
| [**Transforma**](https://github.com/caraya05/transforma) | Convierte fotos, vídeos y audio arrastrando y soltando. |
| [**Folio**](https://github.com/caraya05/folio) | Une, ordena, firma y comprime PDFs. |

## Licencia

[MIT](LICENSE).

---

<details>
<summary><b>English</b></summary>

**Burbuja** records your Mac screen with your camera in a draggable round bubble, plus your microphone and optionally system audio. A 3-2-1 countdown and a floating stop pill (excluded from the recording) make it Loom-like. When you stop, it automatically polishes the video Screen Studio-style: smooth zoom where you click, a larger smoothed cursor, click ripples, on-device automatic subtitles (burned in + .srt), silence removal, and the screen framed on a gradient background with your camera on top. Everything stays on your Mac as MP4 in *Movies › Burbuja*. Built on ScreenCaptureKit. macOS 26+, universal. [Download](https://github.com/caraya05/burbuja/releases/latest/download/Burbuja.zip). MIT license.

</details>
