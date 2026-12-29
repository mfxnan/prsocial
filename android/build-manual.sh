#!/bin/bash
# Rakit APK MISI·KU tanpa Gradle (Gradle OOM di VM kecil):
# aapt2 + javac + d8 + zipalign + apksigner, runtime Chaquopy resmi
# dari Maven Central. Signing keystore permanen di luar repo.
set -e
cd "$(dirname "$0")"
ROOT=$PWD
SDK=${ANDROID_HOME:-$HOME/workspace/rea/targets/apk/build/toolchain/android-sdk}
BT=$SDK/build-tools/34.0.0
ANDROID_JAR=$SDK/platforms/android-34/android.jar
export JAVA_HOME=${JAVA_HOME:-$HOME/workspace/rea/targets/apk/build/toolchain/jdk-17.0.21.1+2}
JAVAC=$JAVA_HOME/bin/javac
export PATH=$JAVA_HOME/bin:$PATH
WORK=$ROOT/build-manual
CACHE=$ROOT/.chaquopy-cache
mkdir -p "$WORK" "$CACHE"
B=https://repo.maven.apache.org/maven2/com/chaquo/python
dl() { [ -f "$CACHE/$1" ] || curl -sfL -o "$CACHE/$1" "$2"; }
dl chaquopy_java.jar $B/runtime/chaquopy_java/17.2.0/chaquopy_java-17.2.0.jar
dl bootstrap.imy $B/runtime/bootstrap/17.2.0/bootstrap-17.2.0-3.12.imy
dl chaquopy.so $B/runtime/chaquopy/17.2.0/chaquopy-17.2.0-3.12-arm64-v8a.so
dl libchaquopy_java.so $B/runtime/libchaquopy_java/17.2.0/libchaquopy_java-17.2.0-3.12-arm64-v8a.so
dl target-arm64.zip $B/target/3.12.12-0/target-3.12.12-0-arm64-v8a.zip
dl stdlib.zip $B/target/3.12.12-0/target-3.12.12-0-stdlib.zip

cp ../pr_social_follow.py ../pr_social_logging.py app/src/main/python/

# --- assets/chaquopy ---
rm -rf "$WORK/assets" "$WORK/lib" "$WORK/classes" "$WORK/dex" "$WORK/res.zip"
mkdir -p "$WORK/assets/chaquopy/bootstrap-native/arm64-v8a/java" \
         "$WORK/lib/arm64-v8a" "$WORK/classes" "$WORK/dex"
cp "$CACHE/bootstrap.imy" "$WORK/assets/chaquopy/bootstrap.imy"
cp "$CACHE/chaquopy.so" "$WORK/assets/chaquopy/bootstrap-native/arm64-v8a/java/chaquopy.so"
cp "$CACHE/libchaquopy_java.so" "$WORK/lib/arm64-v8a/"
python3 - "$CACHE" "$WORK" <<'PYEOF'
import os, sys, zipfile
cache, work = sys.argv[1], sys.argv[2]
target = zipfile.ZipFile(os.path.join(cache, "target-arm64.zip"))
boot = ["_bz2", "_ctypes", "_datetime", "_lzma", "_random", "_sha2",
        "_struct", "binascii", "math", "mmap", "zlib"]
for name in target.namelist():
    if name.startswith("jniLibs/arm64-v8a/") and name.endswith(".so"):
        out = os.path.join(work, "lib/arm64-v8a", os.path.basename(name))
        open(out, "wb").write(target.read(name))
    if name.startswith("lib-dynload/arm64-v8a/") and name.endswith(".so"):
        base = os.path.basename(name)
        if any(base.startswith(b + ".") for b in boot):
            out = os.path.join(
                work, "assets/chaquopy/bootstrap-native/arm64-v8a", base)
            open(out, "wb").write(target.read(name))
# stdlib-arm64-v8a.imy: semua dynload di root zip
with zipfile.ZipFile(os.path.join(
        work, "assets/chaquopy/stdlib-arm64-v8a.imy"), "w",
        zipfile.ZIP_DEFLATED) as z:
    for name in target.namelist():
        if name.startswith("lib-dynload/arm64-v8a/") and name.endswith(".so"):
            z.writestr(os.path.basename(name), target.read(name))
# stdlib-common.imy = stdlib.zip apa adanya
import shutil
shutil.copy(os.path.join(cache, "stdlib.zip"),
            os.path.join(work, "assets/chaquopy/stdlib-common.imy"))
# app.imy: kode Python aplikasi
with zipfile.ZipFile(os.path.join(
        work, "assets/chaquopy/app.imy"), "w", zipfile.ZIP_DEFLATED) as z:
    src = "app/src/main/python"
    for name in sorted(os.listdir(src)):
        if name.endswith(".py"):
            z.write(os.path.join(src, name), name)
# requirements kosong per-ABI
with zipfile.ZipFile(os.path.join(
        work, "assets/chaquopy/requirements-arm64-v8a.imy"), "w"):
    pass
PYEOF

# Chaquopy loadLibrary("python3.12") lalu loadLibrary("python3"):
# libpython3.so adalah salinan libpython3.12.so (plugin Gradle membuatnya)
cp "$WORK/lib/arm64-v8a/libpython3.12.so" "$WORK/lib/arm64-v8a/libpython3.so"

# --- requirements-common.imy: requests + PySocks (pure python) ---
if [ ! -f "$CACHE/requirements-common.imy" ]; then
  python3 -m pip download --no-deps -d "$CACHE/wheels" \
    requests urllib3 certifi charset-normalizer idna PySocks >/dev/null
  python3 - "$CACHE" <<'PYEOF'
import glob, os, sys, zipfile
cache = sys.argv[1]
with zipfile.ZipFile(os.path.join(cache, "requirements-common.imy"),
                     "w", zipfile.ZIP_DEFLATED) as out:
    for wheel in glob.glob(os.path.join(cache, "wheels", "*.whl")):
        with zipfile.ZipFile(wheel) as z:
            for name in z.namelist():
                if ".dist-info/" in name or name.endswith(".dist-info/RECORD"):
                    continue
                out.writestr(name, z.read(name))
                if name == "certifi/cacert.pem":
                    open(os.path.join(cache, "cacert.pem"), "wb").write(
                        z.read(name))
PYEOF
fi
cp "$CACHE/requirements-common.imy" "$WORK/assets/chaquopy/"
cp "$CACHE/cacert.pem" "$WORK/assets/chaquopy/"

# --- build.json dengan hash assets ---
python3 - "$WORK" <<'PYEOF'
import hashlib, json, os, sys
base = os.path.join(sys.argv[1], "assets/chaquopy")
assets = {}
for root, _dirs, files in os.walk(base):
    for name in files:
        path = os.path.join(root, name)
        rel = os.path.relpath(path, base)
        assets[rel] = hashlib.sha1(open(path, "rb").read()).hexdigest()
json.dump({"assets": assets, "extract_packages": [],
           "python_version": "3.12"},
          open(os.path.join(base, "build.json"), "w"), indent=4)
PYEOF

# --- resources + manifest ---
"$BT/aapt2" compile --dir app/src/main/res -o "$WORK/res.zip"
"$BT/aapt2" link -o "$WORK/unsigned.apk" -I "$ANDROID_JAR" \
  --manifest app/src/main/AndroidManifest.xml \
  --java "$WORK/classes" -A "$WORK/assets" \
  --min-sdk-version 24 --target-sdk-version 34 \
  --version-code 7 --version-name 1.6 "$WORK/res.zip"

# --- java -> dex ---
find app/src/main/java "$WORK/classes" -name "*.java" > "$WORK/sources.txt"
"$JAVAC" -encoding UTF-8 -source 17 -target 17 -cp "$ANDROID_JAR:$CACHE/chaquopy_java.jar" \
  -d "$WORK/classes" @"$WORK/sources.txt"
"$BT/d8" --release --min-api 24 --output "$WORK/dex" \
  $(find "$WORK/classes" -name "*.class") "$CACHE/chaquopy_java.jar"

# --- gabung dex + lib ke apk, align, sign ---
cd "$WORK"
zip -q unsigned.apk -j dex/classes.dex
zip -q -0 -r unsigned.apk lib
"$BT/zipalign" -f -p 4 unsigned.apk aligned.apk
KEYSTORE=${MISIKU_KEYSTORE:-$HOME/workspace/rea/targets/prsocial/signing/misiku.keystore}
PASS=$(cat "${MISIKU_KEYSTORE_PASSWORD_FILE:-$HOME/workspace/rea/targets/prsocial/signing/keystore-password.txt}")
"$BT/apksigner" sign --ks "$KEYSTORE" --ks-key-alias misiku \
  --ks-pass "pass:$PASS" --key-pass "pass:$PASS" \
  --out "$ROOT/misiku-v1.6.apk" aligned.apk
"$BT/apksigner" verify --print-certs "$ROOT/misiku-v1.6.apk" | head -3
ls -la "$ROOT/misiku-v1.6.apk"
