#!/bin/bash
# Сборка «Тамагочи на Touch Bar».
#   bash build.sh          — собрать build/TouchBarTamagotchi.app
#   bash build.sh run      — собрать и запустить
#   bash build.sh install  — собрать, положить в ~/Applications и запустить
#   bash build.sh release  — собрать архив build/TouchBarTamagotchi.zip для GitHub Releases
set -euo pipefail
cd "$(dirname "$0")"

NAME="TouchBarTamagotchi"
APP="build/$NAME.app"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "✗ Не найден компилятор Swift."
  echo "  Установи инструменты разработчика командой:  xcode-select --install"
  exit 1
fi

echo "→ Компилирую…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -parse-as-library -module-name Tamagotchi \
  -framework AppKit -framework ServiceManagement \
  Sources/*.swift -o "$APP/Contents/MacOS/$NAME"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "  (подпись пропущена — не страшно)"
echo "✓ Собрано: $APP"

case "${1:-}" in
  release)
    rm -f "build/$NAME.zip"
    ditto -c -k --keepParent "$APP" "build/$NAME.zip"
    echo "✓ Архив для публикации: build/$NAME.zip"
    open build
    ;;
  run)
    pkill -x "$NAME" 2>/dev/null || true
    sleep 0.3
    open "$APP"
    echo "✓ Запущено — смотри на тачбар"
    ;;
  install)
    pkill -x "$NAME" 2>/dev/null || true
    sleep 0.3
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/$NAME.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/$NAME.app"
    echo "✓ Установлено в ~/Applications и запущено"
    ;;
esac
