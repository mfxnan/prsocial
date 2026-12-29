#!/bin/bash
# Build APK MISI·KU: sinkronkan mesin Python, gradle, sign permanen.
set -e
cd "$(dirname "$0")"
cp ../pr_social_follow.py ../pr_social_logging.py app/src/main/python/
export JAVA_HOME="$HOME/workspace/rea/targets/apk/build/toolchain/jdk-17.0.21.1+2"
export ANDROID_HOME="$HOME/workspace/rea/targets/apk/build/toolchain/android-sdk"
"$HOME/workspace/rea/targets/apk/build/toolchain/gradle-8.9/bin/gradle" \
  --no-daemon --max-workers=1 :app:assembleRelease
