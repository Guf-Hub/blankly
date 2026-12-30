#!/bin/zsh
# Подпись и нотаризация Blankly. Вызывается из build.sh и из workflow release-build.
#   zsh sign.sh sign <Blankly.app> <ext.entitlements>   — подписать (изнутри наружу)
#   zsh sign.sh notarize <Blankly.app> <версия>         — нотаризовать, staple, пересобрать zip и DMG
#   zsh sign.sh make-cert                               — один раз: создать постоянный самоподписанный сертификат
#
# macOS помнит выданные разрешения (Finder, «Универсальный доступ») за подписью. У ad-hoc она в каждой сборке новая,
# и обновление сбрасывает разрешения. Сертификат из make-cert — одна подпись на все версии.
# Без SIGN_IDENTITY берём его, если он есть в Связке ключей, иначе ad-hoc. Нотаризация — только с Developer ID.
# Переменные окружения (значения никогда не печатаем):
#   SIGN_IDENTITY     — имя сертификата «Developer ID Application: … (TEAMID)»; «-» = ad-hoc
#   NOTARY_KEY_PATH   — путь к файлу ключа App Store Connect API (.p8)
#   NOTARY_KEY_ID, NOTARY_ISSUER_ID — идентификаторы этого ключа
set -e
set +x
MODE=$1; APP=$2
CERT_NAME="Blankly Self-Signed"
# отпечаток сертификата из Связки ключей; пусто — его нет
self_signed() { security find-identity -p codesigning | sed -n "s/^ *[0-9]*) \([0-9A-F]\{40\}\) \"$CERT_NAME\".*/\1/p" | head -1 }
SELF=$(self_signed)
IDENTITY=${SIGN_IDENTITY:-${SELF:--}}
# без Developer ID: ни hardened runtime, ни нотаризации. Developer ID можно задать и именем, и отпечатком
PLAIN=; if [[ "$IDENTITY" == "-" || "$IDENTITY" == "$SELF" || "$IDENTITY" == "$CERT_NAME" ]]; then PLAIN=1; fi
NAME=${APP:t:r}

case "$MODE" in
sign)
  EXT="$APP/Contents/PlugIns/BlanklyFinder.appex"
  EXT_ENT=$3
  if [[ -n "$PLAIN" ]]; then
    # ad-hoc или самоподписанный: расширение (с песочницей), потом приложение. Без hardened runtime:
    # с ним приложение без Team ID не загрузит Sparkle.framework
    codesign --force --sign "$IDENTITY" --entitlements "$EXT_ENT" "$EXT"
    codesign --force --sign "$IDENTITY" "$APP"
    codesign --verify --deep --strict "$APP"
    exit 0
  fi
  # Developer ID + hardened runtime. Порядок: вложенное раньше внешнего.
  SIGN=(codesign --force --sign "$IDENTITY" --options runtime --timestamp)
  FW="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
  "${SIGN[@]}" "$FW/XPCServices/Installer.xpc"
  "${SIGN[@]}" --preserve-metadata=entitlements "$FW/XPCServices/Downloader.xpc"
  "${SIGN[@]}" "$FW/Autoupdate"
  "${SIGN[@]}" "$FW/Updater.app"
  "${SIGN[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
  # расширение Finder — со своими entitlements песочницы
  "${SIGN[@]}" --entitlements "$EXT_ENT" "$EXT"
  # приложению нужно управлять Finder через AppleScript
  APP_ENT=$(mktemp -t blankly-app-ent).plist
  cat > "$APP_ENT" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.automation.apple-events</key><true/></dict></plist>
EOF
  "${SIGN[@]}" --entitlements "$APP_ENT" "$APP"
  rm -f "$APP_ENT"
  codesign --verify --deep --strict "$APP"
  echo "signed: $APP"
  ;;

notarize)
  VERSION=$3
  if [[ -n "$PLAIN" ]]; then echo "нет Developer ID: нотаризация пропущена"; exit 0; fi
  : "${NOTARY_KEY_PATH:?нет NOTARY_KEY_PATH}" "${NOTARY_KEY_ID:?нет NOTARY_KEY_ID}" "${NOTARY_ISSUER_ID:?нет NOTARY_ISSUER_ID}"
  NOTARIZE=(xcrun notarytool submit --wait --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
  OUTDIR=${APP:h}
  # 1. приложение: отправить, дождаться, прикрепить квитанцию (staple)
  ditto -c -k --keepParent "$APP" "$OUTDIR/notarize-app.zip"
  "${NOTARIZE[@]}" "$OUTDIR/notarize-app.zip"
  rm -f "$OUTDIR/notarize-app.zip"
  xcrun stapler staple "$APP"
  # 2. zip и DMG собираем заново — уже со staple (тот же порядок, что в build.sh, шаг 4)
  ditto -c -k --keepParent "$APP" "$OUTDIR/$NAME.zip"
  DMGSRC=$OUTDIR/obj/dmg-notarized; rm -rf "$DMGSRC"; mkdir -p "$DMGSRC"
  cp -R "$APP" "$DMGSRC/" && ln -s /Applications "$DMGSRC/Applications"
  DMG="$OUTDIR/$NAME-$VERSION.dmg"; rm -f "$DMG"
  hdiutil create -quiet -volname "$NAME" -srcfolder "$DMGSRC" -ov -format UDZO "$DMG"
  codesign --force --sign "$IDENTITY" --timestamp "$DMG"
  # 3. DMG тоже нотаризуем и прикрепляем
  "${NOTARIZE[@]}" "$DMG"
  xcrun stapler staple "$DMG"
  spctl --assess --type execute --verbose "$APP"
  echo "notarized: $APP, $OUTDIR/$NAME.zip, $DMG"
  ;;

make-cert)
  [[ -z "$SELF" ]] || { echo "Сертификат «$CERT_NAME» уже есть в Связке ключей"; exit 0 }
  TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
  printf '%s\n' '[req]' 'distinguished_name=dn' 'x509_extensions=ext' 'prompt=no' '[dn]' "CN=$CERT_NAME" '[ext]' \
    'basicConstraints=critical,CA:false' 'keyUsage=critical,digitalSignature' 'extendedKeyUsage=critical,codeSigning' > "$TMP/cert.cnf"
  export P12_PASS=$(uuidgen)   # одноразовый: только на время импорта
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$TMP/cert.cnf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/cert.p12" -passout env:P12_PASS
  security import "$TMP/cert.p12" -P "$P12_PASS" -T /usr/bin/codesign >/dev/null
  [[ -n "$(self_signed)" ]] || { echo "Сертификат не появился в Связке ключей" >&2; exit 1 }
  echo "Готово: «$CERT_NAME» в Связке ключей. Сделайте копию (Связка ключей → Мои сертификаты → Экспортировать):"
  echo "потеряете ключ — следующее обновление снова сбросит разрешения у пользователей."
  ;;

*) echo "usage: sign.sh sign <app> <ext.entitlements> | notarize <app> <version> | make-cert" >&2; exit 2 ;;
esac
