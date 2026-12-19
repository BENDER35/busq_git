#!/usr/bin/env bash
# Compila APKs separados para Android 13 (API 33) y Android 16 (API 36) sin Gradle.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(basename "$(dirname "$HERE")")"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Android/Sdk}}"
BT="${ANDROID_BUILD_TOOLS:-$SDK/build-tools/35.0.0}"
SAFE="$(printf '%s' "$REPO" | tr -cd '[:alnum:]' | tr '[:upper:]' '[:lower:]')"
PKG="com.bender35.${SAFE:-app}"
WORK="$HERE/.build-src"
rm -rf "$WORK"; mkdir -p "$WORK/src/$PKG" "$WORK/assets"

if [ -f "$HERE/AndroidManifest.xml" ]; then
  cp "$HERE/AndroidManifest.xml" "$WORK/AndroidManifest.xml"
else
  cat > "$WORK/AndroidManifest.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="$PKG" android:versionCode="1" android:versionName="1.0">
    <uses-sdk android:minSdkVersion="24" android:targetSdkVersion="36" />
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="com.termux.permission.RUN_COMMAND" />
    <application android:label="$REPO" android:theme="@android:style/Theme.DeviceDefault.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
XML
fi

src_found=0
for s in "$HERE/src" "$HERE/java"; do
  [ -d "$s" ] || continue
  while IFS= read -r f; do
    cp "$f" "$WORK/src/$PKG/$(basename "$f")"
    src_found=1
  done < <(find "$s" -name '*.java' -type f 2>/dev/null | head -40)
done
if [ "$src_found" -eq 0 ]; then
  cat > "$WORK/src/$PKG/MainActivity.java" <<JAVA
package $PKG;
import android.app.Activity;
import android.os.Bundle;
import android.webkit.WebView;
public class MainActivity extends Activity {
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        WebView w = new WebView(this);
        w.getSettings().setJavaScriptEnabled(true);
        w.loadUrl("file:///android_asset/index.html");
        setContentView(w);
    }
}
JAVA
fi

if [ -d "$HERE/assets" ] && [ -n "$(ls -A "$HERE/assets" 2>/dev/null)" ]; then
  cp -r "$HERE/assets/"* "$WORK/assets/"
elif [ -f "$HERE/assets/index.html" ]; then
  cp "$HERE/assets/index.html" "$WORK/assets/"
else
  cat > "$WORK/assets/index.html" <<HTML
<!doctype html><meta charset="utf-8"><title>$REPO</title>
<h1>$REPO</h1><p>Versión Android. github.com/BENDER35/$REPO</p>
HTML
fi

if command -v javac >/dev/null 2>&1; then
  JH="$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")"
  export JAVA_HOME="${JAVA_HOME:-$JH}"; PATH="$JAVA_HOME/bin:$PATH"
fi
KS="${ANDROID_DEBUG_KEYSTORE:-$HOME/.android/debug.keystore}"
if [ ! -f "$KS" ]; then
  mkdir -p "$(dirname "$KS")"
  keytool -genkeypair -v -keystore "$KS" -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi

for spec in "33:android13" "36:android16"; do
  api="${spec%%:*}"; label="${spec##*:}"
  JAR="$SDK/platforms/android-$api/android.jar"
  [ -f "$JAR" ] || { echo "Falta $JAR" >&2; exit 1; }
  OUT="$HERE/build-$api"; rm -rf "$OUT"; mkdir -p "$OUT/classes" "$OUT/dex"
  sed -E "s/android:minSdkVersion=\"[0-9]+\"/android:minSdkVersion=\"24\"/;
          s/android:targetSdkVersion=\"[0-9]+\"/android:targetSdkVersion=\"$api\"/" \
      "$WORK/AndroidManifest.xml" > "$OUT/AndroidManifest.xml"
  "$BT/aapt2" link -I "$JAR" --manifest "$OUT/AndroidManifest.xml" \
      -A "$WORK/assets" -o "$OUT/base.apk" \
      --min-sdk-version 24 --target-sdk-version "$api" \
      --version-code 1 --version-name "1.0" >/dev/null 2>&1
  javac --release 8 -encoding UTF-8 -classpath "$JAR" -d "$OUT/classes" \
      $(find "$WORK/src" -name '*.java') 2>/dev/null
  "$BT/d8" --lib "$JAR" --min-api 24 --output "$OUT/dex" \
      $(find "$OUT/classes" -name '*.class') >/dev/null 2>&1
  cp "$OUT/base.apk" "$OUT/unsigned.apk"
  ( cd "$OUT/dex" && zip -q "$OUT/unsigned.apk" classes.dex )
  "$BT/zipalign" -f 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"
  "$BT/apksigner" sign --ks "$KS" --ks-pass pass:android --key-pass pass:android \
      --ks-key-alias androiddebugkey --out "$HERE/${SAFE}-${label}.apk" "$OUT/aligned.apk" >/dev/null 2>&1
done
rm -rf "$WORK"
echo "OK: ${SAFE}-android13.apk ${SAFE}-android16.apk"
