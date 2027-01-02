# Spiral 0.5.9 · macOS 27+ · Apple Silicon

## Compilar en Mac

Instalá las herramientas de línea de comandos de Xcode. Abrí Terminal en esta carpeta y ejecutá `bash build.sh`. El script compila la aplicación para arm64 y firma localmente `Spiral.app`. Esta versión de prueba no está notarizada por Apple.

Para verificar un disco con una sesión de datos abierta, elegí la imagen original. En Archivo → Comparar sector de la sesión 1… (⇧⌘R), podés comparar un sector sin escribir. Verificar sesión 1 comprueba las pistas completas. Si la unidad informa un sector ilegible tras los reintentos, la continuación queda bloqueada. Un CD-R no se puede sobrescribir.

## Build on Mac

Install the Xcode Command Line Tools. In Terminal, run `bash build.sh` from this folder. The script builds and locally signs `Spiral.app` for arm64. This test build has not been notarized by Apple.

For an open data session, select the original image. File → Compare session 1 sector… (⇧⌘R) checks a single sector without writing. Verify session 1 checks the full tracks. An uncorrected sector blocks recovery. CD-Rs cannot be overwritten.

## Pruebas sin grabadora / Tests without a drive

```sh
/usr/bin/python3 cases.py
/usr/bin/python3 simulate.py
./sim cases/multi.cue cases/data.cue cases/sao2352.cue
swiftc -module-cache-path "$PWD/cache" -import-objc-header Archive.h bin/libedc_ecc.a Language.swift Image.swift Engine.swift XATests.swift -o xatests
./xatests
```

[Guía de uso y pruebas](LEEME.md) · [cdrtools](bin/README.md)
