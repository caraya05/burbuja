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

<p align="center">
  <a href="https://github.com/caraya05/burbuja/releases/latest"><img src="https://img.shields.io/github/v/release/caraya05/burbuja?label=versi%C3%B3n&color=orange" alt="Versión"></a>
  <a href="https://github.com/caraya05/burbuja/releases"><img src="https://img.shields.io/github/downloads/caraya05/burbuja/total?label=descargas" alt="Descargas"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple" alt="macOS 26 o posterior">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-blue" alt="Licencia MIT"></a>
</p>

<p align="center">
  <img src="docs/demo.gif" width="820" alt="Vídeo grabado con Burbuja: zoom donde haces clic, subtítulos y la cámara en una burbuja">
</p>

---

## Qué hace

<img src="docs/ventana.png" width="340" align="right" alt="La ventana de Burbuja: cámara, micrófono, pantallas en miniatura y opciones de pulido">

- Tu **cámara en una burbuja redonda** que flota sobre todo y que arrastras a la esquina que quieras, en tres tamaños.
- Graba **tu voz** (micrófono) y, si quieres, el **sonido del Mac**: vídeos, música, llamadas.
- Cuenta atrás **3-2-1** y una pastilla flotante con el tiempo y el botón **Detener**. La pastilla y la ventana de Burbuja **no salen en el vídeo**; la burbuja sí.
- **Pausa** cuando quieras y sigue después: lo grabado en pausa no sale en el vídeo.
- **Atajos desde cualquier app**: **⌥⇧⌘R** empieza y detiene la grabación; **⌥⇧⌘P** la pausa y la sigue. También puedes pausar y detener desde el icono rojo de la barra de menús.
- **Recorta el principio y el final** al terminar, con vista previa (el mismo recortador de QuickTime). También desde las tijeras ✂︎ de cada grabación. Si el vídeo tiene subtítulos, el `.srt` se ajusta solo.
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

<p align="center"><sub>Ejemplo hecho con Burbuja, con una pantalla y una cámara de muestra.</sub></p>

<table>
  <tr>
    <td><img src="docs/pulido.jpg" alt="Vídeo pulido: la pantalla en un marco con fondo, subtítulos y la cámara en una burbuja"></td>
    <td><img src="docs/zoom.jpg" alt="El mismo vídeo acercándose a donde se hizo clic"></td>
  </tr>
  <tr>
    <td align="center"><sub>Marco con fondo, subtítulos y tu cámara</sub></td>
    <td align="center"><sub>Zoom suave donde haces clic</sub></td>
  </tr>
</table>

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

## Preguntas frecuentes

- **¿Por qué macOS dice que no puede comprobar la app?** Porque no está firmada con una cuenta de desarrollador de pago de Apple (cuesta 99 $ al año). El código está aquí, a la vista. Ábrela una vez con «Abrir igualmente» (ver arriba) y no vuelve a preguntar.
- **¿Cómo la actualizo?** Descarga la versión nueva y reemplaza la app en **Aplicaciones**. Tus datos y ajustes se conservan.
- **¿Cómo la desinstalo?** Arrástrala a la Papelera, o usa [Barrido](https://github.com/caraya05/barrido) para quitarla junto con sus ajustes.
- **¿Dónde están mis vídeos?** En *Películas › Burbuja*. El vídeo original, sin pulir, queda en *Películas › Burbuja › Originales*.
- **¿Puedo grabar sin cámara?** Sí: desactiva la cámara en los ajustes y se graba solo la pantalla.
- **¿Los subtítulos funcionan en otros idiomas?** Usan el idioma de tu Mac; la primera vez macOS descarga el modelo de ese idioma.

## Compilar desde el código

```bash
xcode-select --install
git clone https://github.com/caraya05/burbuja.git
cd burbuja
./compilar.sh
open build/Burbuja.app
```

Al subir cambios a `main`, GitHub compila la app y, si la versión de `Info.plist` es nueva, publica esa versión con el `.zip` listo para descargar ([`publicar.yml`](.github/workflows/publicar.yml)). Si activas el hook con `git config core.hooksPath .githooks`, cada `git push` además la compila e instala en `/Applications`.

## Más apps de la misma familia

Todas gratis, de código abierto y sin enviar nada a internet.

| | | |
|---|---|---|
| <img src="https://raw.githubusercontent.com/caraya05/faro/main/docs/icono.png" width="40" alt=""> | [**Faro**](https://github.com/caraya05/faro) | Avisos a pantalla completa que no se te escapan. |
| <img src="https://raw.githubusercontent.com/caraya05/barrido/main/docs/icono.png" width="40" alt=""> | [**Barrido**](https://github.com/caraya05/barrido) | Desinstala apps del todo, con los archivos que dejan escondidos. |
| <img src="https://raw.githubusercontent.com/caraya05/transforma/main/docs/icono.png" width="40" alt=""> | [**Transforma**](https://github.com/caraya05/transforma) | Convierte fotos, vídeos y audio arrastrando y soltando. |
| <img src="https://raw.githubusercontent.com/caraya05/folio/main/docs/icono.png" width="40" alt=""> | [**Folio**](https://github.com/caraya05/folio) | Une, ordena, firma y comprime PDFs. |
| <img src="https://raw.githubusercontent.com/caraya05/pulso/main/docs/icono.png" width="40" alt=""> | [**Pulso**](https://github.com/caraya05/pulso) | CPU, memoria y red en la barra de menús, y qué app frena tu Mac. |

## Desarrollador

<table>
  <tr>
    <td><img src="docs/desarrollador.png" width="72" alt="caraya05"></td>
    <td>
      <b>Creado por <a href="https://github.com/caraya05">caraya05</a></b><br>
      Apps nativas para Mac, gratuitas, de código abierto y sin rastreo.
    </td>
  </tr>
</table>

## Licencia

[MIT](LICENSE).

---

<details>
<summary><b>English</b></summary>

**Burbuja** records your Mac screen with your camera in a draggable round bubble, plus your microphone and optionally system audio. A 3-2-1 countdown and a floating pill with pause and stop (excluded from the recording) make it Loom-like; global shortcuts ⌥⇧⌘R (start/stop) and ⌥⇧⌘P (pause/resume) work from any app, and a QuickTime-style trimmer lets you cut the start and end afterwards. When you stop, it automatically polishes the video Screen Studio-style: smooth zoom where you click, a larger smoothed cursor, click ripples, on-device automatic subtitles (burned in + .srt), silence removal, and the screen framed on a gradient background with your camera on top. Everything stays on your Mac as MP4 in *Movies › Burbuja*. Built on ScreenCaptureKit. macOS 26+, universal. [Download](https://github.com/caraya05/burbuja/releases/latest/download/Burbuja.zip). MIT license.

</details>
