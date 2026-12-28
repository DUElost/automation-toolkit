#!/usr/bin/env bash
# Shared toolchain discovery for build_dex.sh / run_tests.sh (source, do not execute).
# Overridable: JAVAC, JAVA, D8, ANDROID_JAR, ANDROID_HOME.

_find_javac() {
  if [ -n "${JAVAC:-}" ]; then printf '%s\n' "$JAVAC"; return 0; fi
  if command -v javac >/dev/null 2>&1; then command -v javac; return 0; fi
  local d
  for d in "${JAVA_HOME:-}" "$HOME/ai-coding-build/jdk11" "$HOME/ai-coding-build/jdk8" /usr/lib/jvm/default-java; do
    if [ -n "$d" ] && [ -x "$d/bin/javac" ]; then printf '%s\n' "$d/bin/javac"; return 0; fi
  done
  return 1
}

_find_java() {
  if [ -n "${JAVA:-}" ]; then printf '%s\n' "$JAVA"; return 0; fi
  if command -v java >/dev/null 2>&1; then command -v java; return 0; fi
  local d
  for d in "${JAVA_HOME:-}" "$HOME/ai-coding-build/jdk11" "$HOME/ai-coding-build/jdk8" /usr/lib/jvm/default-java; do
    if [ -n "$d" ] && [ -x "$d/bin/java" ]; then printf '%s\n' "$d/bin/java"; return 0; fi
  done
  return 1
}

_find_d8() {
  if [ -n "${D8:-}" ]; then printf '%s\n' "$D8"; return 0; fi
  if command -v d8 >/dev/null 2>&1; then command -v d8; return 0; fi
  local base cand
  for base in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/ai-coding-build/sdk" "$HOME/Android/Sdk" "$HOME/Library/Android/sdk"; do
    if [ -n "$base" ] && [ -d "$base/build-tools" ]; then
      cand=$(find "$base/build-tools" -maxdepth 2 -type f -name d8 2>/dev/null | sort -V | tail -1)
      if [ -n "$cand" ]; then printf '%s\n' "$cand"; return 0; fi
    fi
  done
  return 1
}

_find_adb() {
  if [ -n "${ADB_BIN:-}" ]; then printf '%s\n' "$ADB_BIN"; return 0; fi
  if command -v adb >/dev/null 2>&1; then command -v adb; return 0; fi
  local base cand
  for base in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/ai-coding-build/sdk" "$HOME/Android/Sdk" "$HOME/Library/Android/sdk"; do
    if [ -n "$base" ] && [ -x "$base/platform-tools/adb" ]; then
      printf '%s\n' "$base/platform-tools/adb"; return 0
    fi
  done
  return 1
}

_find_android_jar() {
  if [ -n "${ANDROID_JAR:-}" ]; then printf '%s\n' "$ANDROID_JAR"; return 0; fi
  local base cand
  for base in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/ai-coding-build/sdk" "$HOME/Android/Sdk" "$HOME/Library/Android/sdk"; do
    if [ -n "$base" ] && [ -d "$base/platforms" ]; then
      cand=$(find "$base/platforms" -maxdepth 2 -type f -name android.jar 2>/dev/null | sort -V | tail -1)
      if [ -n "$cand" ]; then printf '%s\n' "$cand"; return 0; fi
    fi
  done
  return 1
}

JAVAC="$(_find_javac || true)"
JAVA="$(_find_java || true)"
D8="$(_find_d8 || true)"
ANDROID_JAR="$(_find_android_jar || true)"
ADB_BIN="$(_find_adb || true)"
export JAVAC JAVA D8 ANDROID_JAR ADB_BIN
