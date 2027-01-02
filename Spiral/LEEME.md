# Spiral 0.5.9 · Apple Silicon · macOS 27

La ventana clásica reúne la imagen, la grabadora y las opciones de escritura. Dreamcast SelfBoot abre https://archive.org/download/DreamcastSelfBoot en tu navegador solo cuando hacés clic. Spiral no envía tu imagen a ese sitio ni descarga archivos automáticamente.

## Idioma / Language

Usá **English** en el pie de la ventana para cambiar al inglés. La primera vez Spiral se abre en español. Guarda la preferencia en esta Mac sin cerrar la imagen. El selector se pausa durante las operaciones. Los registros previos y la salida original de la unidad se conservan.

Use **Español** at the bottom of the window to switch back to Spanish. Spiral remembers the selected language on this Mac. Standard macOS dialogs follow your system preferences.

## Abrir la bandeja

Seleccioná la unidad y usá Abrir bandeja. Con un disco insertado, el botón cambia a Expulsar disco y macOS solicita el desmontaje y la expulsión. Si falla, cerrá los archivos en uso y volvé a intentarlo. El control se bloquea mientras Spiral procesa una imagen, graba, verifica o expulsa. La opción Expulsar al finalizar sigue siendo independiente.

## CUE + BIN → CDI

Pulsá **CUE + BIN → CDI…** o ⇧⌘C. Elegí la carpeta del juego, el CUE, un BIN de la misma carpeta o un comprimido con el CUE y sus pistas. Con la carpeta seleccionada, Spiral busca los CUE en ese nivel. Si abrís un BIN o un CUE aislado, macOS puede pedir permiso para leer los otros archivos. Si ya tenés abierto el CUE, el botón te lleva directamente a Guardar. Si querés otro juego, primero elegí Cambiar. Si hay más de un CUE que menciona el mismo BIN, elegí el correcto de la lista. No se infiere el mapa de pistas de un BIN suelto.

Elegí el nombre y el destino del archivo. La aplicación publica el CDI solo después de releer su índice y comprobar los datos de cada pista. Usá un nombre nuevo. La conversión no reemplaza archivos ni acciona la grabadora. El botón Mostrar en Finder abre la carpeta del resultado.

En un CUE de GD-ROM con las marcas de densidad de Redump y la tercera pista de datos en 45.000, Spiral genera un **CDI de archivo**. Guarda las zonas como dos sesiones en un índice DiscJuggler, con la etiqueta SPIRALGD para que Spiral recupere las marcas de densidad al exportar de nuevo. Conserva los sectores y la pista de audio. Otros lectores pueden interpretar las zonas como sesiones normales o no admitir el tamaño. Conservá el CUE y los BIN originales. Este formato no reduce el contenido, no agrega autoarranque y no es grabable en CD-R.

## Elegir y convertir

Arrastrá el CDI, el CUE o el comprimido a la ventana. También podés usar ⌘O. Para un CUE, conservá los BIN en la carpeta del CUE o en las subcarpetas indicadas en el archivo. Si un comprimido contiene varias imágenes, elegí cuál abrir. Todo el procesamiento ocurre en la Mac. La app usa libarchive del sistema para ZIP, 7z, TAR comprimido y variantes de RAR compatibles. No admite contraseña ni archivos divididos. Se limita la extracción a 4096 entradas y 5 GB de imágenes. Reservá unos 4 GB para procesar un juego de 80 minutos, más el espacio que necesite el comprimido al abrirse.

La app recomienda grabación directa para imágenes de Dreamcast compatibles. Convertir a CDI agrupa las pistas en un archivo. Convertir a CUE + BIN crea una carpeta con un CUE y un BIN por pista. Elegí una carpeta de destino que no contenga ya la salida. Spiral relee el índice y compara los datos de las pistas por SHA-256 antes de publicar el resultado. Los originales quedan intactos.

Se admiten CD de una o dos sesiones con pistas binarias de audio, Mode 1 y Mode 2 en los formatos contemplados por el lector. Un CD convencional puede convertirse sin habilitar la grabación de Dreamcast. Las conversiones conservan sectores e índices 00 y 01, normalizan pausas iniciales y usan REM SESSION y REM SPIRAL_LBA para las sesiones. Otros lectores de CUE pueden ignorar estos comentarios. No se conserva el texto de CD, las rutas internas ni metadatos de autor. Las imágenes con directivas o índices no admitidos se rechazan. Un GD-ROM con zonas de distinta densidad requiere una adaptación específica del software. Cambiar el formato de archivo no lo convierte en un CD-R autoarrancable.

## Grabar

Elegí una unidad y un CD-R virgen. La velocidad automática pide la mínima que ofrece la combinación de unidad y disco. El dispositivo puede ajustarla. Al confirmar la grabación, Spiral escribe la primera sesión, espera el estado estable del disco, comprueba la posición de la segunda sesión y desmonta el volumen óptico. Si Finder lo mantiene ocupado, reintenta el desmontaje hasta cuatro veces. Las escrituras no se repiten automáticamente. La segunda sesión y el cierre se ejecutan en el mismo flujo. No retires el disco ni suspendas la Mac.

La opción Verificar datos al terminar está activada inicialmente. Relee las pistas de datos y la tabla de pistas. No verifica el audio ni confirma el arranque en consola. Expulsar al finalizar está desactivada inicialmente. Solo se ejecuta después de terminar correctamente la operación elegida. Ambas preferencias se guardan. La comprobación de archivos temporales y los controles preventivos de capacidad e inicio de sesión se mantienen siempre.

## Dos sesiones de datos sin espacio para el cierre TAO

En un CDI o CUE de dos pistas de datos, si el inicio de la segunda sesión coincide con la longitud íntegra de la primera más 11.400 sectores y los dos últimos sectores contienen datos o la pista quedaría por debajo de 300 sectores, Spiral elige SAO para la primera sesión. Se aplica por la estructura del disco, sin depender del título. La segunda sesión mantiene TAO. Si los últimos dos sectores son relleno vacío y se pueden sustituir por los de cierre TAO, Spiral conserva el flujo anterior.

Para la primera sesión SAO, Spiral prepara un CUE privado de una sola pista MODE2/2352. Valida el formato de entrada, conserva los 2048 bytes de datos por sector y genera dirección, EDC y ECC con libedc_ecc. El CUE y el BIN temporales se comprueban antes de escribir. Para la verificación física o la recuperación se comparan los datos lógicos de 2048 bytes. La conversión sigue usando las pistas originales.

El dispositivo debe anunciar SAO y TAO en la consulta previa. Esta información por sí sola no garantiza que la combinación de grabadora y CD-R admita SAO multisesión. Si la posición, la longitud o la capacidad no coinciden después de la primera sesión, la app se detiene. Nunca se vuelve a grabar automáticamente la primera pista ni se fuerza el inicio de la segunda. Para un primer ensayo físico se recomienda activar Verificar datos al terminar.

En ciertas compilaciones de datos la segunda sesión copia el descriptor del volumen de la primera. Si el volumen y su directorio raíz coinciden y ambas pistas tienen los dos sectores vacíos XA de cierre esperados, la sesión de arranque de 302 sectores aporta 300 bloques de datos. El cierre lo genera TAO. Las conversiones conservan los sectores originales.

## Recuperación y registro

Si falla la transición, conservá el CD-R y la imagen original. Esperá a que la unidad informe una sesión completa y ampliable. Cuando aparezca Verificar sesión 1, usalo para releer las pistas sin escribir. Si coinciden los sectores, el inicio de la segunda sesión y la capacidad, se habilita Grabar sesión 2. Requiere confirmación. Spiral guarda la verificación completa y comprueba la identidad física del medio, la imagen, el LBA y la capacidad sin releer la primera sesión. Si macOS no entrega un identificador, Verificar y grabar permite hacerlo en una sola operación con confirmación previa. La verificación de recuperación es independiente de la verificación opcional al finalizar.

En una sesión de datos abierta, Archivo → Comparar sector de la sesión 1… (⇧⌘R) permite comprobar un LBA contra los 2048 bytes de la imagen. Esta lectura puntual sirve para diagnosticar errores. Siempre se exige la comprobación completa para continuar. En la recuperación de datos se solicitan 8× y hasta 12 reintentos de lectura a la unidad. La velocidad de grabación se elige por separado.

Si readcd informa de un sector sin corregir, se bloquea la continuación para esa unidad hasta abrir la bandeja, detectar la ausencia de medio estable o insertar un CD-R virgen. Cambiar de imagen o velocidad y refrescar la lista no resuelven ese fallo. Un CD-R no permite sobrescribir los datos. Revisá la superficie del disco y probá su lectura en otra unidad si es posible. Al expulsar el disco o reiniciar macOS se requiere otra verificación. Si cerrás Spiral y volvés a abrir la misma imagen con el mismo medio todavía insertado, puede reutilizar la comprobación. Archivo → Volver a verificar la sesión 1 permite forzar otra lectura. La verificación final opcional de una recuperación comprueba la tabla de pistas completa y los datos nuevos de la sesión 2.

Se admite una pista de datos XA o una sesión de audio. En audio, readcd debe entregar todos los sectores en modo de lectura completa con subcanales. Se comparan los 2352 bytes principales de cada sector con la imagen. Una pista de silencio puede ser idéntica entre juegos, por lo que tenés que elegir el archivo original. Una sesión incompleta, un desplazamiento de lectura del audio, una unidad sin lectura compatible o cualquier discrepancia bloquean la continuación. No se intenta reparar una escritura interrumpida a mitad de pista.

Durante la grabación de audio, Spiral solicita a macOS que evite montar el disco de esa unidad para evitar la apertura automática de Música. Si la operación se interrumpe, mantiene esta protección durante un máximo de 90 segundos tras el fallo. No cambia preferencias generales ni cierra Música. La apertura automática también depende del sistema y de la unidad.

El botón Ver registro muestra los intentos de la sesión actual con fecha, etapa, dispositivo, velocidad, LBA, salida del motor y errores. Usá Copiar registro antes de salir. Al desactivar Verificar datos al terminar, la expulsión se trata por separado y un problema de expulsión no vuelve a marcar la escritura como fallida.

## Buscar e imprimir

Con ⌘F, escribí el nombre del juego y usá Buscar en Descargas u Otra carpeta para ubicar imágenes y comprimidos compatibles. Seleccionar un archivo lo abre en Spiral.

**Disco original** es la búsqueda inicial. Contiene 1.154 imágenes para 742 títulos de Dreamcast catalogadas como Disc en [LaunchBox](https://gamesdb.launchbox-app.com/). Incluye regiones y títulos alternativos. Cuando hay varias imágenes de la misma región, revisá la vista previa. El número de variante indica el orden en la lista y puede no corresponder al número de disco. El material procede de la comunidad y puede incluir escaneos retocados. No se sustituye una imagen faltante por una tapa de caja.

**Tapa de caja** conserva las 1.356 entradas de [Libretro](https://github.com/libretro-thumbnails/Sega_-_Dreamcast/tree/master/Named_Boxarts). Permite imprimir un cuadrado de 120 mm para la caja o recortar su portada para CD-R. También podés elegir una imagen local.

La aplicación filtra títulos en la Mac. Al elegir una entrada solicita las imágenes de esa entrada a LaunchBox o Libretro. La consulta y las imágenes de juegos locales no se suben.

**Impresión.** El diseño del disco se ajusta completo al diámetro de impresión. Elegí el diámetro entre 110 y 120 mm y el centro entre 15 y 45 mm según el soporte. Si el escaneo tiene márgenes, aumentá el zoom y revisá la vista previa. El zoom solo cambia el tamaño del diseño dentro del círculo. Imprimí al 100 % sin ajustar a página, con impresora y soporte compatibles. También podés guardar un PDF desde el diálogo de macOS.

Los índices DiscArt.json y Dreamcast.txt están incluidos. Para reconstruir el índice de discos desde [los metadatos públicos de LaunchBox](https://gamesdb.launchbox-app.com/Metadata.zip), ejecutá `/usr/bin/python3 DiscIndex.py Metadata.zip` y volvé a compilar. Las pruebas de recuento corresponden al catálogo incluido.

## Dos discos en una hoja A4

1. Abrí Buscar y carátulas con ⌘F y seleccioná Dos discos · A4.
2. Elegí un disco o una imagen local. Ajustá el centro y el zoom y pulsá Agregar disco 1.
3. Buscá otro título o edición y pulsá Agregar disco 2. El primer diseño conserva sus ajustes. Usá Invertir para cambiar el orden o la cruz para quitar un diseño.
4. Comprobá la vista previa y elegí Imprimir A4 o Guardar PDF. Los dos diseños se conservan mientras Spiral esté abierta.

La página mide 210 × 297 mm en vertical. Los diámetros exteriores son de 120 mm, separados por 14 mm. Las guías punteadas señalan el borde y el hueco central, y las cruces marcan el centro. Usá A4, una página por hoja, 100 % y sin ajustar a página. Comprobá que la referencia entre los discos mida 50 mm antes de cortar. La posición es para una hoja lisa y puede no coincidir con etiquetas precortadas.

## Caja de CD en una hoja A4

1. Abrí Buscar y carátulas con ⌘F y elegí Caja · A4. Si ya abriste el juego, Spiral sugiere su título.
2. Buscá por nombre y seleccioná la región. Revisá las piezas en la vista previa. En cada menú Elegir podés cargar un escaneo local recortado al borde de la pieza, reintentar la descarga o cambiar de variante cuando haya varias.
3. En Auto se estima si la contratapa ya trae los lomos según su proporción. Usá Incluidos para un escaneo completo o Separados para unir el dorso y los lomos. Si solo hay una imagen de lomo, se repite a los dos lados. Si hay dos, podés invertir su posición. Si faltan, cargá tu propio escaneo. Limpiar borra solo la selección actual de la caja.
4. Elegí Guardar PDF o Imprimir A4, una página por hoja, vertical al 100 % sin ajustar al papel. Comprobá que la línea central mida 50 mm. Primero marcá los pliegues uniendo las guías punteadas de arriba y abajo. Después recortá por las marcas continuas de las esquinas.

La plantilla es para una caja estándar de CD. La portada mide 120 × 120 mm y el dorso central 138 × 118 mm. Con [lomos de 6 mm](https://www.cdroms.com.au/printing.php) la contratapa mide 150 × 118 mm. Con [lomos de 6,5 mm](https://www.alpha-duplication.com/pdf-spec-sheets/CD-Jewel-Case-Traycard.pdf) mide 151 × 118 mm. Medí tu caja antes de elegir. Los escaneos se ajustan a estas medidas y pueden deformarse si tienen otras proporciones. Las cajas gruesas PAL o multidisco pueden requerir otra plantilla.

Jewel.json contiene 1.053 combinaciones de juego y región para 717 títulos del catálogo comunitario de [LaunchBox](https://gamesdb.launchbox-app.com/). El índice reúne Box - Front y Box - Back del mismo juego y región, con Box - Spine cuando está disponible. Excluye las categorías de fanart. La calidad, las variantes, el orden de los lomos y la autenticidad dependen de los aportes. Para regenerarlo usá `/usr/bin/python3 JewelIndex.py Metadata.zip` y volvé a compilar.

## Crédito de Spiral

El enlace **Copyleft [terriblecrow.com](https://terriblecrow.com)** está al pie de la ventana principal. El [ícono original del sitio](https://terriblecrow.com/favicon.svg) se incluye en TerribleCrow.svg para mostrarlo sin conexión. El enlace se abre en el navegador predeterminado solo cuando lo activás.

## Pruebas locales

En 0.5.6 se probó la conversión de un CUE y tres BIN de Soulcalibur, comenzando desde el tercer BIN. También se probaron Daytona, CUE de una o varias pistas, una imagen de Mode 1 y el rechazo de archivos faltantes.

En la versión 0.5.5 el simulador leyó el ZIP de Daytona USA (USA), comprobó las direcciones y los 2048 bytes de usuario de cada uno de los 328.820 sectores preparados de la primera pista e hizo un muestreo del EDC. La segunda sesión prevista empieza en 340.220. Se simuló el rechazo de una grabadora sin SAO y de un inicio en 340.222, la verificación y la recuperación. La conversión CDI a CUE + BIN y de vuelta al CDI conservó los datos de ambas pistas. No se hizo una prueba física de grabación o de arranque.

Para repetirlo, generá el simulador como se indica abajo y ejecutá `./sim "/ruta/al/Daytona USA (USA).zip"`. El simulador usa un dispositivo ficticio sin ejecutar cdrecord ni readcd.

En 0.5.3 se midieron en el PDF la portada, el dorso, los dos anchos de lomo y las posiciones de las guías. Se probó la caja de The King of Fighters 2002 (Japón) con dos lomos distintos y se comprobó que macOS muestre una sola página. No se hizo una impresión física.

En 0.5.2 CoverTests.swift crea en memoria un PDF de una hoja A4 y mide los dos discos, los centros y la línea de 50 mm. El parámetro opcional `--proof` guarda PairProof.pdf con colores de prueba en la carpeta actual.

Para probar las búsquedas, la selección por región, las variantes, el cambio de catálogo y las dimensiones de impresión, ejecutá `swiftc -module-cache-path "$PWD/cache" Language.swift DiscPage.swift Jewel.swift Covers.swift CoverTests.swift -o coverTests && ./coverTests`. El parámetro opcional `--online` comprueba las descargas del disco y de la caja de Bomberman Online (USA) y la caja de SoulCalibur (Japón) sin imprimir.

En 0.5.0 se probó el flujo simulado de audio y datos, la verificación independiente, el rechazo de una lectura alterada, la continuación, la expulsión fallida y la unidad vacía. El alcance del control de montaje se prueba con `swiftc -module-cache-path "$PWD/cache" Mount.swift MountTests.swift -o mountTests && ./mountTests`. Se probó en macOS la búsqueda local de Bomberman Online, la portada y el diálogo de impresión. Quedan pendientes las pruebas físicas de grabación, recuperación, apertura de Música e impresión.

En 0.4.1 se corrigió el rechazo de imágenes como Bomberman Online (USA). Al preparar la escritura TAO, Spiral excluye únicamente un par final de sectores XA Form 2 vacíos con subcabeceras y EDC coincidentes, inmediatamente después del volumen ISO de bloques de 2048 bytes. La exportación conserva ambos sectores originales. Los sectores Form 2 internos o con contenido siguen bloqueando la escritura. Se probó el ZIP con una simulación y una conversión de ida y vuelta. Queda pendiente probar el CD-R en la consola.

Para probar la validación sin grabadora, ejecutá `swiftc -module-cache-path "$PWD/cache" -import-objc-header Archive.h bin/libedc_ecc.a Language.swift Image.swift Engine.swift XATests.swift -o xatests && ./xatests`.

En 0.4.0 se probó la lectura de un CDI de dos pistas y se comprobó que el botón de bandeja quede desactivado durante el análisis. Se verificó la URL del enlace en la interfaz. Las operaciones manuales de bandeja se probaron con dispositivos simulados, sin accionar la unidad física.

Para ejecutar las pruebas de bandeja sin hardware, usá `swiftc -module-cache-path "$PWD/cache" Language.swift Tray.swift TrayTests.swift -o traytests && ./traytests`.

### Pruebas del motor

Se probó por software la transición automática con la primera solicitud de desmontaje fallida, las cuatro combinaciones de los interruptores, un inicio de sesión incorrecto, falta de espacio y recuperación de datos. Se verificó el recorrido CDI a CUE/BIN y de vuelta con Resident Evil y el inverso con CUE de prueba y un CD convencional. Se probaron ZIP, TAR.GZ y la extracción de un 7z con un GD-ROM. Falta validar una grabación continua de principio a fin y la expulsión con un nuevo CD-R. El disco de Resident Evil que arrancó en consola se completó mediante recuperación en 0.1.2.

## Compilar y probar

Con las herramientas de línea de comandos de Apple y SDK 27, ejecutá `bash build.sh` en la carpeta descomprimida. La app se firma localmente. Para probar el lector y el flujo con datos sintéticos, ejecutá en orden `/usr/bin/python3 cases.py`, `/usr/bin/python3 simulate.py` y `./sim cases/single.cue cases/split.cue cases/multi.cue cases/data.cue cases/sao*.cue`. El simulador reemplaza el proceso externo por respuestas locales. El archivo bad.cue es un caso de rechazo, excluido de la simulación positiva. Test.swift es otra entrada para probar el lector de forma independiente.

Se incluyen cdrecord, readcd y la biblioteca estática bin/libedc_ecc.a de cdrtools 3.02a09 de Jörg Schilling, compilación arm64_tahoe de Homebrew, la receta de compilación, licencias y fuentes originales en src.tgz. La descarga del paquete Homebrew se comprobó con SHA-256 f288c36da4a1fb214eea796214193de02c0193d7e1237829114fe5b978e5e0f4 y la fuente con c7e4f732fb299e9b5d836629dadf5512aa5e6a5624ff438ceb1d056f4dcb07c2. El código de Spiral se compila por separado. Las imágenes del usuario quedan fuera del paquete.

Para probar las conversiones, ejecutá los siguientes comandos desde esta carpeta.

```sh
/usr/bin/python3 cases.py
swiftc -O -module-cache-path "$PWD/cache" -import-objc-header Archive.h -larchive bin/libedc_ecc.a Language.swift Image.swift Engine.swift Archive.swift Convert.swift Roundtrip.swift -o round
./round cases/single.cue cases/split.cue cases/multi.cue cases/mode1.cue cases/bad.cue cases/unsafe.zip
```

Las últimas dos entradas deben rechazarse. El lector de CDI se contrastó con [CDIrip](https://github.com/jozip/cdirip/blob/master/cdi.c) y [la descripción de cabeceras de cditools](https://github.com/Conkwer/cditools/blob/main/cdiextractor.cpp).

## Prueba bilingüe sin grabadora

Con las imágenes sintéticas de `cases.py`, ejecutá `swiftc -module-cache-path "$PWD/cache" -import-objc-header Archive.h -larchive bin/libedc_ecc.a Language.swift Archive.swift Convert.swift Image.swift Engine.swift LanguageTests.swift -o langTests && ./langTests`. Usa preferencias temporales y elimina el CDI de prueba al terminar.
