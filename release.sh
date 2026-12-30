#!/bin/zsh
# Выпуск новой версии: собрать, подписать архив ключом Sparkle, сделать appcast.xml и выложить релиз на GitHub.
#   zsh release.sh --notes "Что нового" [--notes-ru "Что нового по-русски"]
#   zsh release.sh --from-ci <run-id> --notes "…"   — взять подписанные и нотаризованные Blankly.zip и .dmg
#                                                     из прогона workflow «release-build», а не собирать локально
#                                                     (прогон в чужом форке: --ci-repo владелец/blankly)
# --notes / --notes-file — описание версии (Markdown): уходит и в релиз GitHub, и в окно обновления Sparkle.
# --notes-ru / --notes-ru-file — то же по-русски: в appcast это <description xml:lang="ru">, Sparkle выберет по языку системы.
# Остальные аргументы уходят в `gh release create` как есть (--prerelease…).
# Ключ Sparkle лежит в Связке ключей (запись app.blankly); macOS может один раз спросить доступ к нему.
set -e
cd "${0:A:h}"

NOTES=; NOTES_RU=; FROM_CI=; CI_REPO=; GH_ARGS=()
while (( $# )); do
  case "$1" in
    --notes)          NOTES=$2; GH_ARGS+=("$1" "$2"); shift 2 ;;
    --notes-file)     NOTES=$(<"$2"); GH_ARGS+=("$1" "$2"); shift 2 ;;
    --notes-ru)       NOTES_RU=$2; shift 2 ;;
    --notes-ru-file)  NOTES_RU=$(<"$2"); shift 2 ;;
    --from-ci)        FROM_CI=$2; shift 2 ;;
    --ci-repo)        CI_REPO=$2; shift 2 ;;
    *)                GH_ARGS+=("$1"); shift ;;
  esac
done

# ad-hoc-подпись у каждой версии своя: обновление сбросило бы у всех разрешения macOS (Finder, «Универсальный доступ»)
check_signature() {
  local info; info=$(codesign -dv "$1" 2>&1)
  [[ "$info" != *"Signature=adhoc"* || -n "$BLANKLY_ALLOW_ADHOC" ]] && return
  echo "Подпись ad-hoc: обновление сбросит разрешения пользователей." >&2
  if [[ -n "$FROM_CI" ]]; then echo "В CI нет секретов Developer ID: добавьте их или выпускайте локально, без --from-ci." >&2
  else echo "Один раз создайте сертификат: zsh sign.sh make-cert" >&2; fi
  echo "Всё равно выпустить так: BLANKLY_ALLOW_ADHOC=1 zsh release.sh …" >&2
  exit 1
}

SPARKLE=.vendor/Sparkle-$(sed -n 's/^SPARKLE_VER=//p' build.sh)

if [[ -n "$FROM_CI" ]]; then
  zsh build.sh --sparkle-only          # только инструменты Sparkle (sign_update)
  rm -rf build && mkdir -p build
  # прогон (в том числе из форка) должен быть собран из того же коммита, что и main здесь
  RUN_SHA=$(gh run view "$FROM_CI" ${CI_REPO:+-R "$CI_REPO"} --json headSha -q .headSha)
  MAIN_SHA=$(git rev-parse origin/main)
  [[ "$RUN_SHA" == "$MAIN_SHA" ]] || { echo "Прогон $FROM_CI собран из $RUN_SHA, а origin/main — $MAIN_SHA. Сначала синхронизируйте форк с main." >&2; exit 1 }
  gh run download "$FROM_CI" ${CI_REPO:+-R "$CI_REPO"} -n Blankly -D build
  [[ -f build/Blankly.zip ]] || { echo "В прогоне $FROM_CI нет Blankly.zip" >&2; exit 1 }
  # версию и подпись берём из самого приложения в архиве
  ditto -x -k build/Blankly.zip build/obj-ci
  VERSION=$(defaults read "$PWD/build/obj-ci/Blankly.app/Contents/Info.plist" CFBundleShortVersionString)
  check_signature build/obj-ci/Blankly.app
  [[ -f "build/Blankly-$VERSION.dmg" ]] || { echo "В прогоне нет Blankly-$VERSION.dmg" >&2; exit 1 }
  rm -rf build/obj-ci
else
  zsh build.sh --no-install
  VERSION=$(defaults read "$PWD/build/Blankly.app/Contents/Info.plist" CFBundleShortVersionString)
  check_signature build/Blankly.app
fi
TAG=${BLANKLY_TAG:-v$VERSION}

# sparkle:edSignature="…" length="…"
SIGNATURE=$("$SPARKLE/bin/sign_update" --account app.blankly build/Blankly.zip)

# Описание версии. Sparkle 2.9+ показывает Markdown сам (sparkle:format="markdown").
# CDATA нельзя прервать, поэтому «]]>» внутри текста разрезаем.
cdata() { printf '%s' "<![CDATA[${1//]]>/]]]]><![CDATA[>}]]>" }
DESCRIPTION=
if [[ -n "$NOTES" ]]; then
  if [[ -n "$NOTES_RU" ]]; then
    DESCRIPTION+="      <description sparkle:format=\"markdown\" xml:lang=\"en\">$(cdata "$NOTES")</description>"$'\n'
    DESCRIPTION+="      <description sparkle:format=\"markdown\" xml:lang=\"ru\">$(cdata "$NOTES_RU")</description>"$'\n'
  else
    DESCRIPTION+="      <description sparkle:format=\"markdown\">$(cdata "$NOTES")</description>"$'\n'
  fi
fi

cat > build/appcast.xml <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Blankly</title>
    <item>
      <title>$VERSION</title>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <link>https://github.com/Guf-Hub/blankly/releases/tag/$TAG</link>
${DESCRIPTION}      <enclosure url="https://github.com/Guf-Hub/blankly/releases/download/$TAG/Blankly.zip"
                 type="application/octet-stream" $SIGNATURE />
    </item>
  </channel>
</rss>
EOF
xmllint --noout build/appcast.xml

# В релиз DMG уходит под постоянным именем Blankly.dmg: на него ссылается cask,
# а плашка скачиваний в README считает только его (без appcast.xml и zip обновлений).
cp "build/Blankly-$VERSION.dmg" build/Blankly.dmg
gh release create "$TAG" build/Blankly.dmg build/Blankly.zip build/appcast.xml --title "Blankly $VERSION" "${GH_ARGS[@]}"

# Сверка без скачивания (скачивание засчиталось бы в счётчик): SHA-256 файла, который отдаёт GitHub.
LOCAL=$(shasum -a 256 build/Blankly.dmg | cut -d' ' -f1)
REMOTE=$(gh api "repos/Guf-Hub/blankly/releases/tags/$TAG" --jq '.assets[] | select(.name=="Blankly.dmg") | .digest' | sed 's/^sha256://')
[[ "$LOCAL" == "$REMOTE" ]] || { echo "SHA-256 не совпал: локально $LOCAL, на GitHub $REMOTE" >&2; exit 1 }
echo "Blankly.dmg на GitHub совпадает с локальным, SHA-256 для cask: $LOCAL"
