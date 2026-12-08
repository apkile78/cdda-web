#!/bin/bash
set -e

SOURCE_DIR="cdda-source"
OUTPUT_DIR="web-output"

echo "Starting CDDA WebAssembly build using official 0.I build scripts..."

# Capture the repository checkout root before entering the fetched source tree.
REPO_ROOT="$(pwd)"
SOURCE_ABS_PATH="$REPO_ROOT/$SOURCE_DIR"
OUTPUT_ABS_PATH="$REPO_ROOT/$OUTPUT_DIR"
echo "Source directory: $SOURCE_ABS_PATH"
echo "Output directory: $OUTPUT_ABS_PATH"

if [ ! -d "$SOURCE_ABS_PATH" ]; then
  echo "Error: Source directory not found at $SOURCE_ABS_PATH"
  exit 1
fi

mkdir -p "$OUTPUT_ABS_PATH"
cd "$SOURCE_ABS_PATH"

# Apply the patched mmap_file.cpp into the fetched source.
if [ ! -f "$REPO_ROOT/mmap_file.cpp" ]; then
  echo "ERROR: patched mmap_file.cpp not found at repo root ($REPO_ROOT)."
  exit 1
fi
if [ ! -f "src/mmap_file.cpp" ]; then
  echo "ERROR: src/mmap_file.cpp not found in fetched source - layout changed."
  ls -la src/ | head -n 40
  exit 1
fi
echo "Applying patched mmap_file.cpp into src/..."
cp "$REPO_ROOT/mmap_file.cpp" "src/mmap_file.cpp"

# Compile with Emscripten.
if [ ! -f "build-scripts/build-emscripten.sh" ]; then
  echo "ERROR: build-scripts/build-emscripten.sh not found in this source tree."
  ls -la build-scripts/
  exit 1
fi

echo "Compiling cataclysm-tiles.js via build-scripts/build-emscripten.sh..."
bash build-scripts/build-emscripten.sh

# Assemble the official web bundle.
if [ ! -f "build-scripts/prepare-web.sh" ]; then
  echo "ERROR: build-scripts/prepare-web.sh not found in this source tree."
  exit 1
fi

echo "Packaging data and assembling web bundle via build-scripts/prepare-web.sh..."
bash build-scripts/prepare-web.sh

if [ ! -d "build" ]; then
  echo "ERROR: prepare-web.sh did not produce a build/ directory as expected."
  exit 1
fi

echo "Copying official web bundle to output..."
cp -r build/. "$OUTPUT_ABS_PATH/"

# Fail early rather than deploying an incomplete game.
for f in cataclysm-tiles.js cataclysm-tiles.wasm cataclysm-tiles.data cataclysm-tiles.data.js index.html; do
  if [ ! -f "$OUTPUT_ABS_PATH/$f" ]; then
    echo "ERROR: expected file missing from output: $f"
    exit 1
  fi
done

# Generate both required PWA icon sizes in the repository root.
python3 "$REPO_ROOT/scripts/generate_pwa_icons.py"

echo "Post-processing official index.html..."
for asset in sw.js manifest.webmanifest icon.png icon-192.png error-overlay.js; do
  if [ ! -f "$REPO_ROOT/$asset" ]; then
    echo "ERROR: required PWA asset not found at repo root: $asset"
    exit 1
  fi
done

cp "$REPO_ROOT/sw.js" "$OUTPUT_ABS_PATH/sw.js"
cp "$REPO_ROOT/manifest.webmanifest" "$OUTPUT_ABS_PATH/manifest.webmanifest"
cp "$REPO_ROOT/icon.png" "$OUTPUT_ABS_PATH/icon.png"
cp "$REPO_ROOT/icon-192.png" "$OUTPUT_ABS_PATH/icon-192.png"
cp "$REPO_ROOT/error-overlay.js" "$OUTPUT_ABS_PATH/error-overlay.js"

# A release tag makes cache versions reproducible; a timestamp is the fallback.
CACHE_VERSION="${BUILD_VERSION:-$(date -u +%Y%m%d%H%M%S)}"
CACHE_VERSION="$(printf '%s' "$CACHE_VERSION" | tr -cd 'A-Za-z0-9._-')"
if [ -z "$CACHE_VERSION" ]; then
  CACHE_VERSION="$(date -u +%Y%m%d%H%M%S)"
fi
sed -i "s/VERSION/$CACHE_VERSION/g" "$OUTPUT_ABS_PATH/sw.js"

# Register one combined worker for both offline caching and COOP/COEP.
sed -i 's#<head>#<head><link rel="manifest" href="manifest.webmanifest"><script>if ("serviceWorker" in navigator) { window.addEventListener("load", function () { navigator.serviceWorker.register("sw.js").catch(function (error) { console.error("CDDA service worker registration failed:", error); }); }); }</script>#' "$OUTPUT_ABS_PATH/index.html"

# Keep the existing visible error console injection unchanged.
sed -i 's#<head>#<head><script src="error-overlay.js"></script>#' "$OUTPUT_ABS_PATH/index.html"

# Verify the generated page and every required PWA asset.
grep -q 'rel="manifest"' "$OUTPUT_ABS_PATH/index.html"
grep -q 'serviceWorker.register("sw.js")' "$OUTPUT_ABS_PATH/index.html"
for f in sw.js manifest.webmanifest icon.png icon-192.png error-overlay.js; do
  test -s "$OUTPUT_ABS_PATH/$f" || { echo "ERROR: missing PWA output: $f"; exit 1; }
done

echo "index.html post-processed (PWA worker + manifest + error overlay)"
echo "Build completed successfully!"
echo "Web output prepared in: $OUTPUT_ABS_PATH"
