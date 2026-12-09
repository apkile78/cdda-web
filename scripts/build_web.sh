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
  
# The upstream 0.I Makefile defaults to -Os for Emscripten release builds.
# Patch both compile and link optimization levels to -O3. LTO stays disabled:
# Emscripten 3.1.51's LTO link failed while processing its libc.a bitcode archive.
python3 - <<'PY'
from pathlib import Path

makefile = Path("Makefile")
text = makefile.read_text()
compile_old = "  else ifeq ($(NATIVE), emscripten)\n    OPTLEVEL = -Os\n"
compile_new = "  else ifeq ($(NATIVE), emscripten)\n    OPTLEVEL = -O3\n"
link_old = "  ifeq ($(RELEASE), 1)\n    # Release-mode Linker flags.\n    LDFLAGS += -Os\n"
link_new = "  ifeq ($(RELEASE), 1)\n    # Release-mode Linker flags.\n    LDFLAGS += $(OPTLEVEL)\n"

if text.count(compile_old) != 1:
    raise SystemExit("Expected exactly one upstream Emscripten compile OPTLEVEL=-Os setting; refusing to patch an unknown Makefile.")
if text.count(link_old) != 1:
    raise SystemExit("Expected exactly one upstream Emscripten release linker -Os setting; refusing to patch an unknown Makefile.")

text = text.replace(compile_old, compile_new, 1)
text = text.replace(link_old, link_new, 1)
makefile.write_text(text)
print("Patched upstream Makefile: Emscripten compile and link optimization are both -O3.")
PY

# Keep LTO disabled; use Clang for the release build.
export LTO=0
export CLANG=1
export GOLD=0

# Optimization flags changed from -Os to -O3. Do not reuse a PCH produced
# with the old flags: Clang rejects it because __OPTIMIZE_SIZE__ differs.
if [ -d "pch" ]; then
  echo "Removing stale precompiled headers before the -O3 build..."
  find pch -type f -name '*.pch' -delete
fi

echo "Compiling CDDA with Clang -O3 (compile + link; LTO disabled)..."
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
