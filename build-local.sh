#!/bin/bash
# Сборка плагина против локальной установки EDT (без Maven/Tycho).
# Использование: ./build-local.sh ["путь к каталогу 1cedt"]
set -e

EDT_HOME="${1:-/c/Users/mgr/AppData/Local/1C/1cedtstart/installations/1C_EDT 2026.1/1cedt}"
JDK="/c/Program Files/1C/1CE/components/axiom-jdk-full-17.0.16+12-x86_64"
ROOT="$(cd "$(dirname "$0")" && pwd)"
PLUGIN="$ROOT/bundles/ru.yanygin.dt.cfbuilder.plugin.ui"
BUILD="$ROOT/build"
BUNDLES_INFO="$EDT_HOME/configuration/org.eclipse.equinox.simpleconfigurator/bundles.info"

[ -f "$BUNDLES_INFO" ] || { echo "bundles.info не найден: $BUNDLES_INFO"; exit 1; }

rm -rf "$BUILD"
mkdir -p "$BUILD/classes"

# classpath = все бандлы работающей EDT (точные версии из bundles.info), Windows-пути через ';'
# пути в bundles.info бывают абсолютными (file:/C:/...) и относительными от каталога установки (osgi.install.area = 1cedt)
INSTALL_DIR=$(cygpath -m "$EDT_HOME")
CP=$(grep -v '^#' "$BUNDLES_INFO" | awk -F, '{print $3}' | grep '\.jar' \
  | sed -e 's|^file:/||' -e "s|^\.\./|$INSTALL_DIR/../|" -e "s|^plugins/|$INSTALL_DIR/plugins/|" | paste -sd';' -)

# единый argfile: пути в кавычках, прямые слэши (обратные слэши в argfile — escape)
{
  echo "-encoding UTF-8"
  echo "-source 17 -target 17 -proc:none -nowarn"
  echo "-cp \"$CP\""
  echo "-d \"$(cygpath -m "$BUILD/classes")\""
  find "$PLUGIN/src" -name '*.java' | while read -r f; do echo "\"$(cygpath -m "$f")\""; done
} > "$BUILD/javac.args"

"$JDK/bin/javac.exe" "@$(cygpath -m "$BUILD/javac.args")"

# ресурсы из src (messages*.properties и т.п.) — javac их не копирует
(cd "$PLUGIN/src" && find . -type f ! -name '*.java' -exec cp --parents {} "$BUILD/classes/" \;)

# упаковка jar: классы + ресурсы плагина
QUALIFIER=$(date +%Y%m%d%H%M)
VERSION_BASE=$(grep '^Bundle-Version:' "$PLUGIN/META-INF/MANIFEST.MF" | sed 's/Bundle-Version: //;s/\.qualifier//' | tr -d '\r')
VERSION="$VERSION_BASE.$QUALIFIER"
JAR="$BUILD/ru.yanygin.dt.cfbuilder.plugin.ui_$VERSION.jar"

STAGE="$BUILD/stage"
mkdir -p "$STAGE"
cp -r "$BUILD/classes/." "$STAGE/"
cp -r "$PLUGIN/META-INF" "$STAGE/"
sed -i "s/^Bundle-Version: .*/Bundle-Version: $VERSION/" "$STAGE/META-INF/MANIFEST.MF"
cp "$PLUGIN/plugin.xml" "$PLUGIN"/plugin*.properties "$STAGE/"
cp -r "$PLUGIN/icons" "$STAGE/"

(cd "$STAGE" && "$JDK/bin/jar.exe" -c -m META-INF/MANIFEST.MF -f "$(cygpath -w "$JAR")" $(ls | grep -v META-INF) )

# локальный update site для установки через "Справка - Установить новое ПО"
FEATURE_SRC="$ROOT/bundles/ru.yanygin.dt.cfbuilder.plugin.ui.feature"
FEATURE_ID="ru.yanygin.dt.cfbuilder.plugin.ui.feature"
SITE="$BUILD/site"
mkdir -p "$SITE/features" "$SITE/plugins"

cp "$JAR" "$SITE/plugins/"

FSTAGE="$BUILD/feature-stage"
mkdir -p "$FSTAGE"
sed -e "s/version=\"[0-9][0-9.]*\.qualifier\"/version=\"$VERSION\"/" \
    -e "s/version=\"0\.0\.0\"/version=\"$VERSION\"/" \
    "$FEATURE_SRC/feature.xml" > "$FSTAGE/feature.xml"
cp "$FEATURE_SRC/feature.properties" "$FSTAGE/" 2>/dev/null || true
(cd "$FSTAGE" && "$JDK/bin/jar.exe" -c -f "$(cygpath -w "$SITE/features/${FEATURE_ID}_$VERSION.jar")" .)

cat > "$SITE/site.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<site>
   <feature url="features/${FEATURE_ID}_$VERSION.jar" id="$FEATURE_ID" version="$VERSION">
      <category name="ru.yanygin.dt.cfbuilder.plugin.ui.category"/>
   </feature>
   <category-def name="ru.yanygin.dt.cfbuilder.plugin.ui.category" label="EDT CF builder"/>
</site>
EOF

echo "OK: $JAR"
echo "Update site: $(cygpath -w "$SITE")"
