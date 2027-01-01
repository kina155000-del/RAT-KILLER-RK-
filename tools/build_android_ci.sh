#!/usr/bin/env bash
# Builds all three Android APKs from one commit, with signature/manifest checks.
set -euo pipefail
# Godot 4.4.1 and its Android Gradle template require Java 17.
# The CI image usually contains it, but verify rather than relying on PATH.
if command -v javac >/dev/null 2>&1; then
  java_home="$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")"
else
  java_home=""
fi
if [[ -z "$java_home" ]] || ! "$java_home/bin/javac" -version 2>&1 | grep -Eq '^javac 17([.]|$)'; then
  DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::Retries=3 install -y --no-install-recommends openjdk-17-jdk-headless
  java_home="/usr/lib/jvm/java-17-openjdk-amd64"
fi
export JAVA_HOME="$java_home"
export PATH="$JAVA_HOME/bin:$PATH"
java -version
javac -version 2>&1 | grep -Eq '^javac 17([.]|$)'
sdk="${ANDROID_HOME:-/usr/lib/android-sdk}"
sdkmanager="$(find "$sdk" -type f -name sdkmanager -print -quit)"
test -n "$sdkmanager"
export ANDROID_HOME="$sdk"
export ANDROID_SDK_ROOT="$sdk"
# Licenses can close the input pipe before yes exits; check SDK installation separately.
yes | "$sdkmanager" --sdk_root="$sdk" --licenses >/dev/null || true
"$sdkmanager" --sdk_root="$sdk" "platform-tools" "platforms;android-34" "build-tools;34.0.0" "ndk;23.2.8568313" "cmake;3.10.2.4988404"
test -x "$sdk/platform-tools/adb"
test -x "$sdk/build-tools/34.0.0/apksigner"
test -s "$sdk/platforms/android-34/android.jar"
# All three Android devices load a native Rust library; build host and ABIs.
bash tools/build_rust_native.sh android "$sdk/ndk/23.2.8568313"
template_dir="$HOME/.local/share/godot/export_templates/$GODOT_VERSION.stable"
test -s "$template_dir/android_release.apk"
test -s "$template_dir/android_source.zip"
mkdir -p "$HOME/.config/godot"
cat > "$HOME/.config/godot/editor_settings-4.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$sdk"
export/android/java_sdk_path = "$java_home"
export/android/force_system_user = false
export/android/shutdown_adb_on_exit = true
SETTINGS
cp "$HOME/.config/godot/editor_settings-4.tres" "$HOME/.config/godot/editor_settings-4.4.tres"

# Signing secrets are optional so the first build can run without manual setup.
# A temporary certificate only produces preview APKs and cannot update previous installs.
umask 077
key_dir="$(mktemp -d)"
trap 'rm -rf "$key_dir"' EXIT
key="$key_dir/rk.keystore"
alias="${KEYSTORE_ALIAS:-rk}"
password="${KEYSTORE_PASSWORD:-}"
suffix=""
if [[ -n "${KEYSTORE_B64:-}" && -n "$password" ]]; then
  printf '%s' "$KEYSTORE_B64" | base64 --decode > "$key"
  echo "persistent" > logs/android-signing.txt
elif [[ -z "${KEYSTORE_B64:-}" && -z "$password" ]]; then
  suffix=".preview"
  alias="rkpreview"
  password="$(openssl rand -hex 24)"
  echo "::add-mask::$password"
  keytool -genkeypair -noprompt -storetype PKCS12 -keystore "$key" -storepass "$password" -keypass "$password" -alias "$alias" -keyalg RSA -keysize 2048 -validity 3650 -dname "CN=RK preview CI"
  echo "temporary-preview" > logs/android-signing.txt
  echo "::warning::Sin secretos de firma persistente: APK de prueba con identificador .preview. No actualiza una compilación anterior."
else
  echo "::error::Configura ambos secretos ANDROID_KEYSTORE_B64 y ANDROID_KEYSTORE_PASSWORD, o ninguno."
  exit 1
fi
keytool -list -keystore "$key" -storepass "$password" -alias "$alias" > /dev/null
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$key"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$alias"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$password"
# Version codes increase between normal workflow runs.
sed -i "s|^version/code=.*|version/code=$GITHUB_RUN_NUMBER|; s|^version/name=.*|version/name=\"0.1.$GITHUB_RUN_NUMBER\"|" export_presets.cfg
if [[ -n "$suffix" ]]; then
  sed -i -E 's|^(package/unique_name=")([^"]+)"$|\1\2.preview"|' export_presets.cfg
fi

# Gradle project is only required for the TV-specific manifest/banner.
mkdir -p android/build build/android
unzip -q "$HOME/.local/share/godot/export_templates/$GODOT_VERSION.stable/android_source.zip" -d android/build
printf '%s.stable\n' "$GODOT_VERSION" > android/.build_version
touch android/build/.gdignore
chmod +x android/build/gradlew

# Never allow tests or diagnostics into export packages.
timeout -k 15s 180s godot --headless --editor --path . --import --quit 2>&1 | tee logs/android-import.log
if grep -E 'SCRIPT ERROR|Parse Error' logs/android-import.log; then exit 1; fi
aapt="$sdk/build-tools/34.0.0/aapt"
apksigner="$sdk/build-tools/34.0.0/apksigner"
test -x "$aapt"
test -x "$apksigner"
# aapt/apksigner validation as used for Motor de Peleas.
verify_apk() {
  local apk="$1" id="$2" tv="$3"
  local name="$(basename "$apk" .apk)"
  test -s "$apk"
  unzip -tq "$apk"
  for abi in arm64-v8a armeabi-v7a; do unzip -l "$apk" | grep -E "lib/$abi/(lib)?rk_native[^/]*\.so$"; done
  if [[ "$tv" == no ]]; then unzip -l "$apk" | grep -E "lib/x86_64/(lib)?rk_native[^/]*\.so$"; fi
  "$apksigner" verify --verbose --print-certs "$apk" | tee "logs/$name-signature.log"
  "$aapt" dump badging "$apk" > "logs/$name-badging.log"
  grep -F "package: name='$id$suffix'" "logs/$name-badging.log"
  grep -F "versionCode='$GITHUB_RUN_NUMBER'" "logs/$name-badging.log"
  grep -F 'armeabi-v7a' "logs/$name-badging.log"
  grep -F 'arm64-v8a' "logs/$name-badging.log"
  if [[ "$tv" == no ]]; then
    grep -F 'x86_64' "logs/$name-badging.log"
  fi
  if [[ "$tv" == yes ]]; then
    grep -F 'leanback-launchable-activity:' "logs/$name-badging.log"
    grep -F "uses-feature-not-required: name='android.hardware.touchscreen'" "logs/$name-badging.log"
    "$aapt" dump xmltree "$apk" AndroidManifest.xml > "logs/$name-manifest.log"
    grep -F 'android:banner' "logs/$name-manifest.log"
    "$aapt" dump resources "$apk" > "logs/$name-resources.log"
    grep -F 'rk_tv_banner' "logs/$name-resources.log"
  fi
}
# Export the phone APK without custom Gradle, and TV APKs with their banner.
timeout -k 15s 600s godot --headless --path . --export-release "Android" build/android/RK-Android.apk 2>&1 | tee logs/android-export.log
verify_apk build/android/RK-Android.apk com.kina.ratkiller.rust no
python3 tools/prepare_android_tv.py android/build
timeout -k 15s 1500s godot --headless --path . --export-release "Android TV" build/android/RK-TV.apk 2>&1 | tee logs/tv-export.log
verify_apk build/android/RK-TV.apk com.kina.ratkiller.rust.tv yes
python3 tools/prepare_android_tv.py android/build --variant fire
timeout -k 15s 1500s godot --headless --path . --export-release "Fire TV" build/android/RK-Frt.apk 2>&1 | tee logs/fire-export.log
verify_apk build/android/RK-Frt.apk com.kina.ratkiller.rust.firetv yes

# Every package from the run must carry the same signing certificate.
certs="$(grep -h 'Signer #1 certificate SHA-256 digest:' logs/RK-*-signature.log | sort -u | wc -l)"
test "$certs" -eq 1
grep -F 'Signer #1 certificate SHA-256 digest:' logs/RK-Android-signature.log > logs/android-certificate.txt
