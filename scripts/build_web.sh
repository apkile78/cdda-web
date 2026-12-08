#!/bin/bash  
set -e  
  
SOURCE_DIR="cdda-source"  
OUTPUT_DIR="web-output"  
  
echo "Starting CDDA WebAssembly build using official 0.I build scripts..."  
  
# Capture the repo checkout root BEFORE we cd into the source tree, so we can  
# reliably find vendored files (coi-serviceworker.min.js, error-overlay.js,  
# and the patched mmap_file.cpp) later.  
REPO_ROOT="$(pwd)"  
  
SOURCE_ABS_PATH="$(pwd)/$SOURCE_DIR"  
OUTPUT_ABS_PATH="$(pwd)/$OUTPUT_DIR"  
echo "Source directory: $SOURCE_ABS_PATH"  
echo "Output directory: $OUTPUT_ABS_PATH"  
  
if [ ! -d "$SOURCE_ABS_PATH" ]; then  
  echo "Error: Source directory not found at $SOURCE_ABS_PATH"  
  exit 1  
fi  
  
mkdir -p "$OUTPUT_ABS_PATH"  
cd "$SOURCE_ABS_PATH"  
  
# --- Step 0: Apply our patched mmap_file.cpp into the fetched source ---  
# The mmap crash during world gen is INSIDE the compiled engine (.wasm), so it  
# can only be fixed in C++. We keep just the one patched file at the repo root  
# and drop it into the downloaded source here, right before compiling, so the  
# compiler builds OUR version instead of the stock one.  
if [ ! -f "$REPO_ROOT/mmap_file.cpp" ]; then  
  echo "ERROR: patched mmap_file.cpp not found at repo root ($REPO_ROOT)."  
  exit 1  
fi  
if [ ! -f "src/mmap_file.cpp" ]; then  
  echo "ERROR: src/mmap_file.cpp not found in fetched source - layout changed."  
  echo "Listing src/ for reference:"  
  ls -la src/ | head -n 40  
  exit 1  
fi  
echo "Applying patched mmap_file.cpp into src/..."  
cp "$REPO_ROOT/mmap_file.cpp" "src/mmap_file.cpp"  
  
# --- Step 1: Compile with Emscripten ---  
if [ ! -f "build-scripts/build-emscripten.sh" ]; then  
  echo "ERROR: build-scripts/build-emscripten.sh not found in this source tree."  
  echo "The build layout has changed again - listing build-scripts/ for reference:"  
  ls -la build-scripts/  
  exit 1  
fi  
  
# The upstream Emscripten release defaults to -Os. Use LLVM LTO so the
# release compiler can optimize hot game code at -O3 across translation units.
# GOLD=0 is required because the upstream Makefile otherwise selects GNU gold
# for LTO, which is not the WebAssembly linker.
export LTO=1
export CLANG=1
export GOLD=0

echo "Compiling CDDA with LLVM LTO (-O3; single-threaded game runtime)..."
echo "Compiling cataclysm-tiles.js via build-scripts/build-emscripten.sh..."  
bash build-scripts/build-emscripten.sh  
  
# --- Step 2: Package data + assemble the real web bundle ---  
if [ ! -f "build-scripts/prepare-web.sh" ]; then  
  echo "ERROR: build-scripts/prepare-web.sh not found in this source tree."  
  exit 1  
fi  
  
echo "Packaging data and assembling web bundle via build-scripts/prepare-web.sh..."  
bash build-scripts/prepare-web.sh  
  
# --- Step 3: Copy the official build/ output straight to OUTPUT_DIR ---  
if [ ! -d "build" ]; then  
  echo "ERROR: prepare-web.sh did not produce a build/ directory as expected."  
  exit 1  
fi  
  
echo "Copying official web bundle to output..."  
cp -r build/. "$OUTPUT_ABS_PATH/"  
  
# --- Sanity check ---  
for f in cataclysm-tiles.js cataclysm-tiles.wasm cataclysm-tiles.data cataclysm-tiles.data.js index.html; do  
  if [ ! -f "$OUTPUT_ABS_PATH/$f" ]; then  
    echo "WARNING: expected file missing from output: $f"  
  fi  
done  
  
# --- Post-processing on the official generated index.html ---
echo "Post-processing index.html and installing PWA assets..."
if [ ! -f "$OUTPUT_ABS_PATH/index.html" ]; then
  echo "ERROR: index.html not found in output"
  exit 1
fi

for asset in sw.js manifest.webmanifest icon.png icon-192.png error-overlay.js; do
  if [ ! -f "$REPO_ROOT/$asset" ]; then
    echo "ERROR: required PWA asset not found: $REPO_ROOT/$asset"
    exit 1
  fi
  cp "$REPO_ROOT/$asset" "$OUTPUT_ABS_PATH/"
done

# Use the release tag when supplied; otherwise create a unique build version.
CACHE_VERSION="${BUILD_VERSION:-$(date -u +%Y%m%d%H%M%S)}"
CACHE_VERSION="$(printf '%s' "$CACHE_VERSION" | tr -cd '[:alnum:]_.-')"
[ -n "$CACHE_VERSION" ] || CACHE_VERSION="$(date -u +%Y%m%d%H%M%S)"
sed -i "s/__CACHE_VERSION__/$CACHE_VERSION/g" "$OUTPUT_ABS_PATH/sw.js"

# Keep the visible error console injection unchanged.
sed -i 's#<head>#<head><script src="error-overlay.js"></script>#' "$OUTPUT_ABS_PATH/index.html"
# Register the combined worker and declare the installable PWA manifest.
sed -i 's#<head>#<head><link rel="manifest" href="manifest.webmanifest"><script>if ("serviceWorker" in navigator) { if (!navigator.serviceWorker.controller) { navigator.serviceWorker.addEventListener("controllerchange", function () { window.location.reload(); }, { once: true }); } window.addEventListener("load", function () { navigator.serviceWorker.register("./sw.js").catch(function (error) { console.error("Service worker registration failed:", error); }); }); }</script>#' "$OUTPUT_ABS_PATH/index.html"

echo "index.html post-processed (PWA + error overlay; cache version: $CACHE_VERSION)"
echo "Build completed successfully!"
echo "Web output prepared in: $OUTPUT_ABS_PATH"
