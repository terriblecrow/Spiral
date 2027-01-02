# Spiral · Dreamcast CD-R Utility

**Por ahora, Spiral solo funciona en Mac. · Spiral is currently Mac-only.**  
Apple Silicon (arm64) · macOS 27+ · Español / English

**[Descargar Spiral 0.5.9 · Download for Mac (DMG, 4.4 MB)](https://github.com/terriblecrow/Spiral/releases/download/v0.5.9/Spiral-0.5.9.dmg)**

[SHA-256 del DMG](https://github.com/terriblecrow/Spiral/releases/download/v0.5.9/Spiral-0.5.9.dmg.sha256) · [Código fuente / Source ZIP](https://github.com/terriblecrow/Spiral/releases/download/v0.5.9/Spiral-0.5.9-Source.zip) · [Compilar](#compilar-en-mac) · [Build](#build-on-mac) · [Código / Source](Spiral/) · [Capturas / Screenshots](screenshots/) · [Releases](https://github.com/terriblecrow/Spiral/releases)

![Spiral para Mac con las opciones de imagen, grabación y verificación](screenshots/spiral.png)

## Español

Spiral es una app nativa para Mac que permite grabar imágenes de Dreamcast compatibles con CD-R, convertir pistas y preparar carátulas para imprimir.

1. Abrí el DMG, arrastrá **Spiral** a **Aplicaciones** y abrí la app desde ahí.
2. Elegí un CDI, un CUE con sus BIN o un archivo comprimido compatible. Spiral analiza la imagen y muestra si se puede grabar.
3. Para grabar, conectá una grabadora de CD, insertá un CD-R virgen y revisá la velocidad. Podés activar la verificación de datos y la expulsión al terminar.
4. Confirmá la grabación y mantené la Mac activa hasta que finalice.

### Recuperar un CD-R sin repetir la verificación

Si la grabación se interrumpió **entre sesiones**, conservá el CD-R y abrí la imagen original. La primera sesión debe estar completa y el disco debe admitir otra sesión.

1. Pulsá **Verificar sesión 1**. Spiral lee las pistas y compara sus huellas SHA-256 con la imagen. Si encuentra un sector que sigue ilegible tras los reintentos, bloquea la continuación.
2. Cuando aparezca **Grabar sesión 2**, confirmá para completar ese mismo CD-R. Spiral reutiliza el resultado guardado y comprueba la identidad del medio, el sector de inicio y el espacio disponible. Si activaste la verificación final, comprueba el índice y los datos nuevos de la segunda sesión.

**¿Cerraste Spiral?** Si el disco sigue en la misma unidad, al abrir la misma imagen Spiral puede recuperar la verificación guardada. Expulsar el disco, cambiar de imagen, reiniciar la Mac o perder el resultado guardado puede exigir una lectura nueva. Para repetirla a mano, usá **Archivo → Volver a verificar la sesión 1…**.

Si macOS no identifica el medio de forma estable, **Verificar y grabar…** permite confirmar una sola operación. Spiral lee la primera sesión una vez y continúa automáticamente si todos los controles pasan. Un CD-R no se puede sobrescribir ni reparar a mitad de pista.

### Conversión y carátulas

Podés convertir entre CUE + BIN y CDI sin grabadora. Un GD-ROM convertido para archivo conserva sus pistas y sigue sin ser grabable en CD-R.

**Carátulas.** Buscá por título o región y prepará una o dos etiquetas de disco, o la tapa, la contratapa y los lomos de la caja. Para mantener las medidas, imprimí el PDF al 100 % en A4.

Esta versión tiene firma local y carece de notarización de Apple. macOS puede bloquear la primera apertura. El DMG incluye las herramientas de cdrtools, sus fuentes originales y las licencias correspondientes. No incluye juegos.

### Compilar en Mac

Usá una Mac con Apple Silicon y macOS 27 o posterior. Instalá las herramientas de línea de comandos de Xcode con `xcode-select --install` si todavía no las tenés. Comprobá que `xcrun --sdk macosx --show-sdk-version` devuelva 27 o superior. Probado con el SDK 27.2 y Swift 6.4.2.

```sh
git clone https://github.com/terriblecrow/Spiral.git
cd Spiral/Spiral
bash build.sh
open Spiral.app
```

El script genera y firma localmente `Spiral.app` junto a [build.sh](Spiral/build.sh). Si descargaste el [ZIP de la rama main](https://github.com/terriblecrow/Spiral/archive/refs/heads/main.zip), descomprimilo, entrá en la carpeta que contiene `build.sh` y ejecutá las últimas dos líneas. La grabadora solo es necesaria para trabajar con discos físicos.

[Guía de uso y pruebas](Spiral/LEEME.md) · [Dependencias de cdrtools](Spiral/bin/)

## English

Spiral is a native Mac app for burning compatible Dreamcast images to CD-R, converting tracks and printing disc and case artwork.

1. Open the DMG, drag **Spiral** to **Applications**, then launch the app from there. Click **English** in the lower-right corner to switch languages.
2. Choose a CDI, a CUE with its BIN files or a supported archive. Spiral checks whether the image can be burned.
3. Connect a CD burner, insert a blank CD-R and check the speed. Data verification and automatic ejection are optional.
4. Confirm the burn and keep your Mac awake until it finishes.

### Resume a CD-R without verifying twice

If burning stopped **between sessions**, keep the CD-R and open the original image. The first session must be complete and the disc must still be appendable.

1. Select **Verify session 1**. Spiral reads the tracks and compares their SHA-256 hashes with the image. If a sector remains unreadable after retries, Spiral blocks recovery.
2. When **Burn session 2** appears, confirm to finish the same CD-R. Spiral reuses the saved result and checks the disc identity, next writable address and available space. Optional final verification checks the table of contents and the newly written session 2 data.

**Closed Spiral?** Leave the disc in the same drive and reopen the same image. Spiral can reuse the saved check. Ejecting the disc, switching images, restarting your Mac or losing the saved result may require a fresh read. To request one manually, choose **File → Verify session 1 again…**.

If macOS cannot provide a stable disc ID, **Verify and burn…** combines both steps under one confirmation. Spiral reads the first session once and continues automatically if all checks pass. A CD-R cannot be overwritten or repaired midway through a track.

### Conversion and artwork

Convert between CUE + BIN and CDI without a burner. Archiving a GD-ROM preserves its tracks but does not make it burnable to CD-R.

**Artwork.** Search by title or region. Print one or two disc labels or a jewel case insert with front, back and spines. Print the PDF on A4 at 100% to preserve the dimensions.

This build is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. The DMG includes cdrtools binaries, upstream sources and license notices. No games are included.

### Build on Mac

Use an Apple Silicon Mac running macOS 27 or later. Install the Xcode Command Line Tools with `xcode-select --install` if needed. Check that `xcrun --sdk macosx --show-sdk-version` returns 27 or later. Tested with SDK 27.2 and Swift 6.4.2.

```sh
git clone https://github.com/terriblecrow/Spiral.git
cd Spiral/Spiral
bash build.sh
open Spiral.app
```

The script builds and ad hoc signs `Spiral.app` next to [build.sh](Spiral/build.sh). If you downloaded the [main branch ZIP](https://github.com/terriblecrow/Spiral/archive/refs/heads/main.zip), extract it, enter the folder containing `build.sh` and run the last two commands. Only physical disc operations require a burner.

The repository includes the [arm64 cdrtools dependencies](Spiral/bin/). To test the two-session workflow without a drive, run the following commands from the folder containing `build.sh`. The simulator uses synthetic data and a mock drive.

```sh
/usr/bin/python3 cases.py
/usr/bin/python3 simulate.py
./sim cases/multi.cue cases/data.cue cases/sao2352.cue
```

## Capturas / Screenshots

| Análisis de pistas · Track analysis | Dos discos en A4 · Two discs on A4 |
| --- | --- |
| ![Spiral analyzing a sample CUE with three tracks](screenshots/tracks.png) | ![Vista previa de dos etiquetas de disco en A4 con guías de corte](screenshots/artwork.png) |

[Ver las capturas a tamaño completo · View full-size screenshots](screenshots/)

---

[terriblecrow.com](https://terriblecrow.com)
