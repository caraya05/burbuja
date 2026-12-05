#!/bin/bash
# Compila Burbuja como app universal (Apple silicon + Intel) en build/Burbuja.app
#
# Uso:  ./compilar.sh          compila la app
#       ./compilar.sh --zip    además crea build/Burbuja.zip (para publicar en Releases)
#
# Solo necesita las herramientas de línea de comandos de Xcode:  xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"

rm -rf build/Burbuja.app build/obj
mkdir -p build/Burbuja.app/Contents/MacOS build/Burbuja.app/Contents/Resources build/obj

for ARQ in arm64 x86_64; do
  echo "Compilando para ${ARQ}…"
  swiftc -O -parse-as-library -swift-version 5 \
    -target "$ARQ-apple-macos26.0" \
    -file-prefix-map "$PWD=." -debug-prefix-map "$PWD=." \
    Sources/*.swift -o "build/obj/Burbuja-$ARQ"
done
lipo -create build/obj/Burbuja-arm64 build/obj/Burbuja-x86_64 -output build/Burbuja.app/Contents/MacOS/Burbuja

cp Info.plist build/Burbuja.app/Contents/

if [ ! -f build/AppIcon.icns ] || [ icono.conf -nt build/AppIcon.icns ]; then
  rm -rf build/AppIcon.iconset
  mkdir -p build/AppIcon.iconset
  # shellcheck disable=SC2046
  swift Recursos/generar_icono.swift build/AppIcon.iconset $(cat icono.conf)
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns build/Burbuja.app/Contents/Resources/
[ -f Recursos/desarrollador.png ] && cp Recursos/desarrollador.png build/Burbuja.app/Contents/Resources/

# Requisito fijo: macOS reconoce la app por su identificador y conserva los permisos al actualizar.
codesign --force --deep --sign - -r='designated => identifier "io.github.caraya05.burbuja"' build/Burbuja.app

if [ "${1:-}" = "--zip" ]; then
  rm -f build/Burbuja.zip
  ditto -c -k --norsrc --keepParent build/Burbuja.app build/Burbuja.zip
  echo "Zip: build/Burbuja.zip"
fi
echo "Listo: build/Burbuja.app"
