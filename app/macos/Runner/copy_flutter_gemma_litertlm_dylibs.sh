#!/bin/sh
set -e

FRAMEWORKS="${TARGET_BUILD_DIR}/${FRAMEWORKS_FOLDER_PATH}"
if [ ! -d "${FRAMEWORKS}" ]; then
  exit 0
fi

for base in LiteRtMetalAccelerator LiteRtTopKMetalSampler GemmaModelConstraintProvider; do
  rm -f "${FRAMEWORKS}/lib${base}.dylib"
done

for candidate in \
  "${HOME}/Library/Caches/flutter_gemma/native/macos_arm64" \
  "${PODS_ROOT}/../Flutter/ephemeral/.symlinks/plugins/flutter_gemma/native/litert_lm/prebuilt/macos_arm64" \
  "${SRCROOT}/../../native/litert_lm/prebuilt/macos_arm64"; do
  if [ -f "${candidate}/libGemmaModelConstraintProvider.dylib" ]; then
    PLUGIN_PREBUILT="${candidate}"
    break
  fi
done

if [ -z "${PLUGIN_PREBUILT:-}" ]; then
  echo "[flutter_gemma] ERROR: Could not find macOS companion dylibs."
  echo "[flutter_gemma] Run 'flutter clean && flutter pub get' to repopulate the Native Assets cache."
  exit 1
fi

for base in GemmaModelConstraintProvider LiteRtMetalAccelerator; do
  if [ ! -f "${PLUGIN_PREBUILT}/lib${base}.dylib" ]; then
    echo "[flutter_gemma] ERROR: Required companion ${base} is missing."
    exit 1
  fi
done

sign_target() {
  target="$1"
  if [ "${CODE_SIGNING_ALLOWED:-YES}" = "NO" ]; then
    return
  fi

  if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ] && [ "${EXPANDED_CODE_SIGN_IDENTITY:-}" != "-" ]; then
    codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY}" --timestamp=none "${target}"
  else
    codesign --force --sign - --timestamp=none "${target}"
  fi
}

for base in GemmaModelConstraintProvider LiteRtMetalAccelerator LiteRtTopKMetalSampler; do
  src="${PLUGIN_PREBUILT}/lib${base}.dylib"
  if [ ! -f "${src}" ]; then
    echo "[flutter_gemma] WARNING: ${src} not found."
    continue
  fi

  fw_dir="${FRAMEWORKS}/${base}.framework"
  rm -rf "${fw_dir}"
  mkdir -p "${fw_dir}/Versions/A/Resources"
  cp "${src}" "${fw_dir}/Versions/A/${base}"
  chmod 755 "${fw_dir}/Versions/A/${base}"

  (
    cd "${fw_dir}"
    ln -sfh A Versions/Current
    ln -sfh "Versions/Current/${base}" "${base}"
    ln -sfh "Versions/Current/Resources" Resources
  )

  cat > "${fw_dir}/Versions/A/Resources/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>${base}</string>
  <key>CFBundleIdentifier</key><string>com.kaiwe.app.flutter-gemma.${base}</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundlePackageType</key><string>FMWK</string>
</dict>
</plist>
EOF

  sign_target "${fw_dir}"
  echo "[flutter_gemma] copied ${base}.framework"
done

LITERTLM="${FRAMEWORKS}/LiteRtLm.framework/Versions/A/LiteRtLm"
if [ -f "${LITERTLM}" ]; then
  install_name_tool -change \
    @rpath/libGemmaModelConstraintProvider.dylib \
    @rpath/GemmaModelConstraintProvider.framework/Versions/A/GemmaModelConstraintProvider \
    "${LITERTLM}"
  if ! otool -L "${LITERTLM}" | grep -q \
    '@rpath/GemmaModelConstraintProvider.framework/Versions/A/GemmaModelConstraintProvider'; then
    echo "[flutter_gemma] ERROR: LiteRtLm still references the unbundled constraint-provider dylib."
    exit 1
  fi
  sign_target "${LITERTLM}"
fi
