#!/bin/bash
set -e

OUTPUT_DIR="web-output"
echo "Packaging web build for GitHub Pages deployment..."
if [ ! -d "$OUTPUT_DIR" ]; then
  echo "ERROR: web-output directory not found!"
  exit 1
fi

touch "$OUTPUT_DIR/.nojekyll"
cat > "$OUTPUT_DIR/README.md" << 'EOF'
# CDDA WebAssembly Build

This is the WebAssembly build of Cataclysm: Dark Days Ahead.

Open index.html in a supported browser. After the first complete online load, the installed PWA can launch offline. See the repository README for details.
EOF

if [ -f "BUILD_VERSION" ]; then cp BUILD_VERSION "$OUTPUT_DIR/"; fi

cat > "$OUTPUT_DIR/BUILD_INFO.json" << EOF
{
  "build_date": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "build_type": "${BUILD_TYPE:-Release}",
  "tiles": "${BUILD_TILES:-true}",
  "sound": "${BUILD_SOUND:-true}",
  "localization": "${BUILD_LOCALIZATION:-false}",
  "emscripten_version": "${EMSCRIPTEN_VERSION:-3.1.51}"
}
EOF

echo "Verifying critical game and PWA files..."
CRITICAL_FILES=("cataclysm-tiles.js" "cataclysm-tiles.wasm" "cataclysm-tiles.data" "cataclysm-tiles.data.js" "index.html" "sw.js" "manifest.webmanifest" "icon.png" "icon-192.png" "error-overlay.js")
for file in "${CRITICAL_FILES[@]}"; do
  if [ ! -s "$OUTPUT_DIR/$file" ]; then
    echo "ERROR: Critical file $file is missing or empty"
    exit 1
  fi
done

PNG_SIGNATURE="$(od -An -tx1 -N8 "$OUTPUT_DIR/icon.png" | tr -d '[:space:]')"
if [ "$PNG_SIGNATURE" != "89504e470d0a1a0a" ]; then
  echo "ERROR: icon.png is not a valid PNG file"
  exit 1
fi

grep -q 'rel="manifest"' "$OUTPUT_DIR/index.html" || { echo "ERROR: index.html does not reference the manifest"; exit 1; }
grep -q 'serviceWorker.register' "$OUTPUT_DIR/index.html" || { echo "ERROR: index.html does not register the service worker"; exit 1; }
if grep -q '__CACHE_VERSION__' "$OUTPUT_DIR/sw.js"; then
  echo "ERROR: service worker cache version placeholder was not replaced"
  exit 1
fi

echo "Web output directory structure:"
ls -la "$OUTPUT_DIR/"
echo "Packaging completed successfully!"
echo "Web output directory: $OUTPUT_DIR"
echo "Files ready for GitHub Pages deployment"
