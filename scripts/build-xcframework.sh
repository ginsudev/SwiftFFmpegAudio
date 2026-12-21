#!/usr/bin/env bash
set -euo pipefail

FFMPEG_VERSION="${1:-7.1.1}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-${ROOT_DIR}/.build-ffmpeg}"
OUT_DIR="${OUT_DIR:-${ROOT_DIR}/build}"
SRC_DIR="${WORK_DIR}/ffmpeg-${FFMPEG_VERSION}"
TARBALL="${WORK_DIR}/ffmpeg-${FFMPEG_VERSION}.tar.xz"

IOS_MIN_VERSION="16.0"
MACOS_MIN_VERSION="13.0"
CPU_COUNT="$(sysctl -n hw.ncpu)"

mkdir -p "${WORK_DIR}" "${OUT_DIR}"

if [[ ! -f "${TARBALL}" ]]; then
  echo "==> Downloading FFmpeg ${FFMPEG_VERSION}..."
  curl -fL "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" -o "${TARBALL}"
fi

if [[ ! -d "${SRC_DIR}" ]]; then
  echo "==> Extracting FFmpeg ${FFMPEG_VERSION}..."
  tar -xf "${TARBALL}" -C "${WORK_DIR}"
fi

COMMON_FLAGS=(
  --disable-gpl
  --disable-nonfree
  --disable-version3
  --disable-everything
  --disable-programs
  --disable-doc
  --disable-debug
  --disable-avdevice
  --disable-avfilter
  --disable-swscale
  --disable-postproc
  --disable-network
  --disable-autodetect
  --disable-iconv
  --disable-bzlib
  --disable-lzma
  --enable-zlib
  --enable-avcodec
  --enable-avformat
  --enable-avutil
  --enable-swresample
  --enable-pic
  --enable-static
  --disable-shared
  # Audio container demuxers
  --enable-demuxer=mp3,aac,flac,ogg,mov,wav,aiff,caf,matroska,asf,ape,wv,tta,mpc,mpc8,tak,dsf,dff,amr,ac3,eac3,dts,mlp,truehd,mpegts
  # Native LGPL audio decoders (zero external library dependencies)
  --enable-decoder=mp3,mp3float,mp2,mp2float,mp1,mp1float,aac,aac_latm,opus,vorbis,wmav1,wmav2,wmapro,wmalossless,ac3,eac3,dca,amrnb,amrwb,mpc7,mpc8,atrac1,atrac3,atrac3p,flac,alac,wavpack,ape,tta,tak,mlp,truehd,pcm_s8,pcm_u8,pcm_s16le,pcm_s16be,pcm_u16le,pcm_u16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_f64le,pcm_f64be,pcm_alaw,pcm_mulaw,dsd_lsbf,dsd_msbf,dsd_lsbf_planar,dsd_msbf_planar
  # Parsers & bitstream filters
  --enable-parser=aac,aac_latm,ac3,dca,flac,mpegaudio,mlp,opus,vorbis,tak
  --enable-bsf=aac_adtstoasc
)

build_slice() {
  local platform="$1" # iphoneos | iphonesimulator | macosx
  local arch="$2"     # arm64 | x86_64
  local slice_id="${platform}-${arch}"
  local build_dir="${WORK_DIR}/build/${slice_id}"
  local prefix_dir="${WORK_DIR}/install/${slice_id}"

  if [[ -f "${prefix_dir}/lib/libFFmpegAudio.a" ]]; then
    echo "==> Reusing cached build for ${slice_id}"
    return 0
  fi

  echo "==> Building FFmpeg ${FFMPEG_VERSION} for ${slice_id}..."
  rm -rf "${build_dir}" "${prefix_dir}"
  mkdir -p "${build_dir}" "${prefix_dir}"

  local sdk_path
  sdk_path="$(xcrun --sdk "${platform}" --show-sdk-path)"
  local cc
  cc="$(xcrun --sdk "${platform}" --find clang)"
  local ar
  ar="$(xcrun --sdk "${platform}" --find ar)"
  local ranlib
  ranlib="$(xcrun --sdk "${platform}" --find ranlib)"
  local strip_bin
  strip_bin="$(xcrun --sdk "${platform}" --find strip)"

  local min_flag
  case "${platform}" in
    iphoneos)
      min_flag="-miphoneos-version-min=${IOS_MIN_VERSION}"
      ;;
    iphonesimulator)
      min_flag="-mios-simulator-version-min=${IOS_MIN_VERSION}"
      ;;
    macosx)
      min_flag="-mmacosx-version-min=${MACOS_MIN_VERSION}"
      ;;
    *)
      echo "Unknown platform: ${platform}" >&2
      exit 1
      ;;
  esac

  local cflags="-arch ${arch} -isysroot ${sdk_path} ${min_flag} -Os -fno-common"
  local ldflags="-arch ${arch} -isysroot ${sdk_path} ${min_flag}"

  local arch_flags=()
  if [[ "${arch}" == "arm64" ]]; then
    arch_flags+=(--arch=arm64 --enable-neon --enable-asm)
  else
    arch_flags+=(--arch=x86_64 --disable-x86asm)
  fi

  pushd "${build_dir}" >/dev/null
  "${SRC_DIR}/configure" \
    --prefix="${prefix_dir}" \
    --enable-cross-compile \
    --target-os=darwin \
    --cc="${cc}" \
    --ar="${ar}" \
    --ranlib="${ranlib}" \
    --strip="${strip_bin}" \
    --extra-cflags="${cflags}" \
    --extra-ldflags="${ldflags}" \
    "${arch_flags[@]}" \
    "${COMMON_FLAGS[@]}"

  make -j"${CPU_COUNT}"
  make install
  popd >/dev/null

  libtool -static -o "${prefix_dir}/lib/libFFmpegAudio.a" \
    "${prefix_dir}/lib/libavformat.a" \
    "${prefix_dir}/lib/libavcodec.a" \
    "${prefix_dir}/lib/libavutil.a" \
    "${prefix_dir}/lib/libswresample.a"
}

copy_and_rewrite_headers() {
  local include_dir="$1"
  local headers_dir="$2"

  cp -R "${include_dir}/libavcodec" "${headers_dir}/"
  cp -R "${include_dir}/libavformat" "${headers_dir}/"
  cp -R "${include_dir}/libavutil" "${headers_dir}/"
  cp -R "${include_dir}/libswresample" "${headers_dir}/"

  # Rewrite FFmpeg's cross-library includes ("libavutil/..." or <libavutil/...>)
  # to framework-qualified includes (<FFmpegAudio/libavutil/...>) so Clang modules
  # and C consumers resolve headers cleanly inside FFmpegAudio.framework.
  find "${headers_dir}" -type f -name '*.h' -print0 | xargs -0 perl -pi -e \
    's!#(\s*include\s+)[<"]((libavcodec|libavformat|libavutil|libswresample)/[^">]+)[>"]!#${1}<FFmpegAudio/${2}>!g'
}

write_umbrella_header() {
  local headers_dir="$1"
  cat > "${headers_dir}/FFmpegAudio.h" <<'EOF'
#pragma once

#include <FFmpegAudio/libavcodec/avcodec.h>
#include <FFmpegAudio/libavformat/avformat.h>
#include <FFmpegAudio/libavformat/avio.h>
#include <FFmpegAudio/libavutil/audio_fifo.h>
#include <FFmpegAudio/libavutil/avutil.h>
#include <FFmpegAudio/libavutil/channel_layout.h>
#include <FFmpegAudio/libavutil/dict.h>
#include <FFmpegAudio/libavutil/error.h>
#include <FFmpegAudio/libavutil/frame.h>
#include <FFmpegAudio/libavutil/log.h>
#include <FFmpegAudio/libavutil/mathematics.h>
#include <FFmpegAudio/libavutil/mem.h>
#include <FFmpegAudio/libavutil/opt.h>
#include <FFmpegAudio/libavutil/rational.h>
#include <FFmpegAudio/libavutil/samplefmt.h>
#include <FFmpegAudio/libswresample/swresample.h>
EOF
}

write_modulemap() {
  local headers_dir="$1"
  local modules_dir="$2"
  {
    echo 'framework module FFmpegAudio {'
    echo '    header "FFmpegAudio.h"'
    (cd "${headers_dir}" && find libavcodec libavformat libavutil libswresample -type f -name '*.h' | sort) | while IFS= read -r rel_path; do
      echo "    textual header \"${rel_path}\""
    done
    echo '    export *'
    echo '}'
  } > "${modules_dir}/module.modulemap"
}

write_info_plist() {
  local plist_path="$1"
  local platform_name="$2" # iPhoneOS | iPhoneSimulator | MacOSX
  local min_os="$3"
  cat > "${plist_path}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>FFmpegAudio</string>
    <key>CFBundleIdentifier</key>
    <string>dev.ginsu.FFmpegAudio</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>FFmpegAudio</string>
    <key>CFBundlePackageType</key>
    <string>FMWK</string>
    <key>CFBundleShortVersionString</key>
    <string>${FFMPEG_VERSION}</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>${platform_name}</string>
    </array>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>MinimumOSVersion</key>
    <string>${min_os}</string>
</dict>
</plist>
EOF
}

link_dylib() {
  local platform="$1"
  local arch="$2"
  local static_lib="$3"
  local output_dylib="$4"

  local sdk_path
  sdk_path="$(xcrun --sdk "${platform}" --show-sdk-path)"
  local cc
  cc="$(xcrun --sdk "${platform}" --find clang)"

  local min_flag
  case "${platform}" in
    iphoneos) min_flag="-miphoneos-version-min=${IOS_MIN_VERSION}" ;;
    iphonesimulator) min_flag="-mios-simulator-version-min=${IOS_MIN_VERSION}" ;;
    macosx) min_flag="-mmacosx-version-min=${MACOS_MIN_VERSION}" ;;
  esac

  "${cc}" -dynamiclib \
    -arch "${arch}" \
    -isysroot "${sdk_path}" \
    "${min_flag}" \
    -install_name "@rpath/FFmpegAudio.framework/FFmpegAudio" \
    -compatibility_version 1.0.0 \
    -current_version 1.0.0 \
    -Wl,-force_load,"${static_lib}" \
    -lz \
    -o "${output_dylib}"
}

create_ios_framework() {
  local name="$1"          # ios-device | ios-simulator
  local platform_name="$2" # iPhoneOS | iPhoneSimulator
  local binary_path="$3"
  local include_dir="$4"
  local fw_dir="${WORK_DIR}/frameworks/${name}/FFmpegAudio.framework"

  rm -rf "${fw_dir}"
  mkdir -p "${fw_dir}/Headers" "${fw_dir}/Modules"
  cp "${binary_path}" "${fw_dir}/FFmpegAudio"
  copy_and_rewrite_headers "${include_dir}" "${fw_dir}/Headers"
  write_umbrella_header "${fw_dir}/Headers"
  write_modulemap "${fw_dir}/Headers" "${fw_dir}/Modules"
  write_info_plist "${fw_dir}/Info.plist" "${platform_name}" "${IOS_MIN_VERSION}"
}

create_macos_framework() {
  local binary_path="$1"
  local include_dir="$2"
  local fw_dir="${WORK_DIR}/frameworks/macos/FFmpegAudio.framework"
  local ver_dir="${fw_dir}/Versions/A"

  rm -rf "${fw_dir}"
  mkdir -p "${ver_dir}/Headers" "${ver_dir}/Modules" "${ver_dir}/Resources"
  cp "${binary_path}" "${ver_dir}/FFmpegAudio"
  install_name_tool -id "@rpath/FFmpegAudio.framework/Versions/A/FFmpegAudio" "${ver_dir}/FFmpegAudio"
  copy_and_rewrite_headers "${include_dir}" "${ver_dir}/Headers"
  write_umbrella_header "${ver_dir}/Headers"
  write_modulemap "${ver_dir}/Headers" "${ver_dir}/Modules"
  write_info_plist "${ver_dir}/Resources/Info.plist" "MacOSX" "${MACOS_MIN_VERSION}"

  ln -s "A" "${fw_dir}/Versions/Current"
  ln -s "Versions/Current/FFmpegAudio" "${fw_dir}/FFmpegAudio"
  ln -s "Versions/Current/Headers" "${fw_dir}/Headers"
  ln -s "Versions/Current/Modules" "${fw_dir}/Modules"
  ln -s "Versions/Current/Resources" "${fw_dir}/Resources"
}

# 1. Build all 5 architecture slices
build_slice "iphoneos" "arm64"
build_slice "iphonesimulator" "arm64"
build_slice "iphonesimulator" "x86_64"
build_slice "macosx" "arm64"
build_slice "macosx" "x86_64"

# 2. Link dynamic libraries per arch & lipo multi-arch slices
mkdir -p "${WORK_DIR}/dylibs"

link_dylib "iphoneos" "arm64" \
  "${WORK_DIR}/install/iphoneos-arm64/lib/libFFmpegAudio.a" \
  "${WORK_DIR}/dylibs/FFmpegAudio-iphoneos-arm64"

link_dylib "iphonesimulator" "arm64" \
  "${WORK_DIR}/install/iphonesimulator-arm64/lib/libFFmpegAudio.a" \
  "${WORK_DIR}/dylibs/FFmpegAudio-iphonesimulator-arm64"

link_dylib "iphonesimulator" "x86_64" \
  "${WORK_DIR}/install/iphonesimulator-x86_64/lib/libFFmpegAudio.a" \
  "${WORK_DIR}/dylibs/FFmpegAudio-iphonesimulator-x86_64"

lipo -create \
  "${WORK_DIR}/dylibs/FFmpegAudio-iphonesimulator-arm64" \
  "${WORK_DIR}/dylibs/FFmpegAudio-iphonesimulator-x86_64" \
  -output "${WORK_DIR}/dylibs/FFmpegAudio-iphonesimulator-universal"

link_dylib "macosx" "arm64" \
  "${WORK_DIR}/install/macosx-arm64/lib/libFFmpegAudio.a" \
  "${WORK_DIR}/dylibs/FFmpegAudio-macosx-arm64"

link_dylib "macosx" "x86_64" \
  "${WORK_DIR}/install/macosx-x86_64/lib/libFFmpegAudio.a" \
  "${WORK_DIR}/dylibs/FFmpegAudio-macosx-x86_64"

lipo -create \
  "${WORK_DIR}/dylibs/FFmpegAudio-macosx-arm64" \
  "${WORK_DIR}/dylibs/FFmpegAudio-macosx-x86_64" \
  -output "${WORK_DIR}/dylibs/FFmpegAudio-macosx-universal"

# 3. Assemble framework bundles
create_ios_framework \
  "ios-device" \
  "iPhoneOS" \
  "${WORK_DIR}/dylibs/FFmpegAudio-iphoneos-arm64" \
  "${WORK_DIR}/install/iphoneos-arm64/include"

create_ios_framework \
  "ios-simulator" \
  "iPhoneSimulator" \
  "${WORK_DIR}/dylibs/FFmpegAudio-iphonesimulator-universal" \
  "${WORK_DIR}/install/iphonesimulator-arm64/include"

create_macos_framework \
  "${WORK_DIR}/dylibs/FFmpegAudio-macosx-universal" \
  "${WORK_DIR}/install/macosx-arm64/include"

# 4. Create XCFramework
XCFRAMEWORK_PATH="${OUT_DIR}/FFmpegAudio.xcframework"
ZIP_PATH="${OUT_DIR}/FFmpegAudio.xcframework.zip"
rm -rf "${XCFRAMEWORK_PATH}" "${ZIP_PATH}"

xcodebuild -create-xcframework \
  -framework "${WORK_DIR}/frameworks/ios-device/FFmpegAudio.framework" \
  -framework "${WORK_DIR}/frameworks/ios-simulator/FFmpegAudio.framework" \
  -framework "${WORK_DIR}/frameworks/macos/FFmpegAudio.framework" \
  -output "${XCFRAMEWORK_PATH}"

# 5. Zip & compute SPM checksum
ditto -c -k --sequesterRsrc --keepParent "${XCFRAMEWORK_PATH}" "${ZIP_PATH}"
CHECKSUM="$(swift package compute-checksum "${ZIP_PATH}")"

echo "${CHECKSUM}" > "${OUT_DIR}/checksum.txt"
echo "==> Built ${XCFRAMEWORK_PATH}"
echo "==> Archived ${ZIP_PATH} ($(du -h "${ZIP_PATH}" | awk '{print $1}'))"
echo "==> Checksum: ${CHECKSUM}"
