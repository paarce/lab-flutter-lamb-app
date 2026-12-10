#!/usr/bin/env bash
# Genera un APK de release firmado y lo publica en Firebase App Distribution.
#
# Uso:
#   scripts/release.sh                 # sube el número de build, compila, publica
#   scripts/release.sh --no-bump       # no toca pubspec.yaml (reintentar una subida)
#   scripts/release.sh --skip-tests    # no ejecuta flutter analyze / flutter test
#   scripts/release.sh --group familia # otro grupo de testers (por defecto: testers)
#   scripts/release.sh --notes "texto" # notas propias (por defecto: última sección del CHANGELOG)
#
# Requisitos (una sola vez): ver README, sección "Distribución".
set -euo pipefail

cd "$(dirname "$0")/.."

GROUP="testers"
BUMP=1
TESTS=1
NOTES=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --group) GROUP="$2"; shift 2 ;;
    --notes) NOTES="$2"; shift 2 ;;
    --no-bump) BUMP=0; shift ;;
    --skip-tests) TESTS=0; shift ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; exit 2 ;;
  esac
done

fail() { echo "ERROR: $*" >&2; exit 1; }

# --- Comprobaciones previas -------------------------------------------------
command -v flutter >/dev/null || fail "flutter no está en el PATH"
command -v firebase >/dev/null || fail "falta la CLI de Firebase (npm i -g firebase-tools)"
[[ -f android/key.properties ]] || fail "falta android/key.properties (copia android/key.properties.example)"
[[ -f lib/config/secrets.dart ]] || fail "falta lib/config/secrets.dart"
[[ -f android/app/google-services.json ]] || fail "falta android/app/google-services.json"

KEYSTORE=$(sed -n 's/^storeFile=//p' android/key.properties)
[[ -f "$KEYSTORE" ]] || fail "la keystore no existe en: $KEYSTORE"

APP_ID=$(sed -n 's/.*"mobilesdk_app_id": *"\([^"]*\)".*/\1/p' android/app/google-services.json | head -1)
[[ -n "$APP_ID" ]] || fail "no pude leer mobilesdk_app_id de google-services.json"

if ! firebase projects:list >/dev/null 2>&1; then
  fail "no hay sesión en Firebase. Ejecuta: firebase login"
fi

# --- Versión ----------------------------------------------------------------
CURRENT=$(sed -n 's/^version: *//p' pubspec.yaml | head -1)
NAME="${CURRENT%+*}"
BUILD="${CURRENT#*+}"
if [[ "$BUMP" == 1 ]]; then
  BUILD=$((BUILD + 1))
  sed -i.bak "s/^version: .*/version: ${NAME}+${BUILD}/" pubspec.yaml && rm -f pubspec.yaml.bak
fi
echo "==> Versión ${NAME}+${BUILD}"

# --- Notas de versión -------------------------------------------------------
# App Distribution muestra las notas como texto plano: se convierte el Markdown del CHANGELOG
# (sin negritas, encabezados ni comillas) y solo se dejan los puntos principales.
if [[ -z "$NOTES" ]]; then
  BODY=$(awk '
    /^## \[/ { n++; next }
    n == 1 && /^---/ { exit }
    n == 1 && /^#### Notas/ { skip = 1; next }
    n == 1 && /^####/ { skip = 0; sub(/^#### */, ""); print ""; print $0 ":"; next }
    n == 1 && !skip && /^- / { sub(/^- /, "• "); print }
  ' CHANGELOG.md | sed 's/\*\*//g; s/`//g' | head -30)
  NOTES="Versión ${NAME}+${BUILD}
${BODY}"
fi

# --- Calidad ----------------------------------------------------------------
if [[ "$TESTS" == 1 ]]; then
  echo "==> flutter analyze"
  flutter analyze --no-fatal-infos --no-fatal-warnings
  echo "==> flutter test"
  flutter test
fi

# --- Compilación ------------------------------------------------------------
echo "==> flutter build apk --release"
flutter build apk --release
APK=build/app/outputs/flutter-apk/app-release.apk
[[ -f "$APK" ]] || fail "no se generó $APK"

# --- Publicación ------------------------------------------------------------
echo "==> Subiendo a Firebase App Distribution (grupo: $GROUP)"
firebase appdistribution:distribute "$APK" \
  --app "$APP_ID" \
  --groups "$GROUP" \
  --release-notes "$NOTES"

echo
echo "Listo: versión ${NAME}+${BUILD} publicada. Los testers del grupo '$GROUP' reciben el aviso."
echo "Recuerda commitear el cambio de versión en pubspec.yaml."
