#!/bin/sh
# Builds Tesseract 5.5.1 as one small program with nothing around it: no image formats, no network, no training tools.
# The app gives it a plain grey picture and gets words back. Needs git, cmake and Xcode. Run it from any folder: ./build-tesseract.sh
# Tesseract: Apache License 2.0. Leptonica: BSD 2-clause. Language file hin.traineddata: Apache License 2.0.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"; W="${TMPDIR:-/tmp}/tidy-tesseract"; mkdir -p "$W"; cd "$W"
F="-DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 -DCMAKE_POLICY_VERSION_MINIMUM=3.5"
[ -d leptonica ] || git clone -q --depth 1 --branch 1.85.0 https://github.com/DanBloomberg/leptonica.git
[ -d tesseract ] || git clone -q --depth 1 --branch 5.5.1 https://github.com/tesseract-ocr/tesseract.git
echo "leptonica $(git -C leptonica rev-parse HEAD)"; echo "tesseract $(git -C tesseract rev-parse HEAD)"
cmake -S leptonica -B lb $F -DCMAKE_INSTALL_PREFIX="$W/out" -DBUILD_PROG=OFF -DENABLE_ZLIB=OFF -DENABLE_PNG=OFF -DENABLE_GIF=OFF -DENABLE_JPEG=OFF -DENABLE_TIFF=OFF -DENABLE_WEBP=OFF -DENABLE_OPENJPEG=OFF > lept.log 2>&1 || { tail -30 lept.log; exit 1; }
cmake --build lb --target install -j 4 >> lept.log 2>&1 || { tail -30 lept.log; exit 1; }
cmake -S tesseract -B tb $F -DCMAKE_PREFIX_PATH="$W/out" -DBUILD_TRAINING_TOOLS=OFF -DBUILD_TESTS=OFF -DDISABLE_CURL=ON -DDISABLE_ARCHIVE=ON -DDISABLE_TIFF=ON -DOPENMP_BUILD=OFF -DGRAPHICS_DISABLED=ON -DINSTALL_CONFIGS=OFF > tess.log 2>&1 || { tail -30 tess.log; exit 1; }
cmake --build tb --target tesseract -j 4 >> tess.log 2>&1 || { grep -E "error|Undefined" -A6 tess.log | tail -40; exit 1; }
T="$(find tb -type f -name tesseract -perm -u+x | head -1)"; strip -x "$T"; cp "$T" "$HERE/tesseract"
otool -L "$HERE/tesseract" | tail -n +2; ls -l "$HERE/tesseract"
