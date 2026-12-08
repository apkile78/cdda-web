#!/bin/bash
set -e

RELEASE_TAG="${1:-latest}"
CDDA_REPO="CleverRaven/cataclysm-dda"
SOURCE_DIR="cdda-source"

echo "Fetching CDDA release: $RELEASE_TAG"

# Extract base tag from iteration tags (e.g., 0.I-build2 -> 0.I)
BASE_TAG=$(echo "$RELEASE_TAG" | sed 's/-build.*$//')
echo "Base CDDA release tag: $BASE_TAG"

if [ "$BASE_TAG" = "latest" ]; then
  echo "Fetching latest stable Ito release tag..."
  LATEST_TAG=$(git ls-remote --tags "https://github.com/${CDDA_REPO}.git" | awk '$2 ~ /^refs\/tags\/0\.[A-Z]$/ { sub("refs/tags/", "", $2); print $2 }' | sort -V | tail -n1)
  if [ -z "$LATEST_TAG" ]; then
    echo "Error: Could not resolve the latest stable Ito tag."
    exit 1
  fi
  BASE_TAG="$LATEST_TAG"
fi

# Reuse the restored source cache only when it is complete and matches this tag.
SOURCE_MARKER="$SOURCE_DIR/.cdda-release-tag"
if [ -d "$SOURCE_DIR" ] &&
   [ -f "$SOURCE_MARKER" ] &&
   [ "$(cat "$SOURCE_MARKER")" = "$BASE_TAG" ] &&
   [ -f "$SOURCE_DIR/build-scripts/build-emscripten.sh" ] &&
   [ -f "$SOURCE_DIR/src/mmap_file.cpp" ]; then
  echo "Reusing cached CDDA source for $BASE_TAG."
  exit 0
fi

echo "No valid source cache for $BASE_TAG; downloading a clean source tree."
rm -rf "$SOURCE_DIR"
mkdir -p "$SOURCE_DIR"
cd "$SOURCE_DIR"

echo "Downloading $BASE_TAG from GitHub..."
wget -O "cataclysm-dda-${BASE_TAG}.tar.gz" "https://github.com/${CDDA_REPO}/archive/refs/tags/${BASE_TAG}.tar.gz"

echo "Extracting tarball..."
tar -xzf "cataclysm-dda-${BASE_TAG}.tar.gz"

EXTRACTED_DIR=$(find . -maxdepth 1 -type d -name "Cataclysm-DDA-*" | head -n1)
if [ -z "$EXTRACTED_DIR" ]; then
  EXTRACTED_DIR=$(find . -maxdepth 1 -type d -name "cataclysm-dda-*" | head -n1)
fi
if [ -z "$EXTRACTED_DIR" ]; then
  echo "Error: Could not find extracted directory"
  ls -la
  exit 1
fi

echo "Found extracted directory: $EXTRACTED_DIR"
shopt -s dotglob
mv "$EXTRACTED_DIR"/* .
shopt -u dotglob
rm -rf "$EXTRACTED_DIR"
rm "cataclysm-dda-${BASE_TAG}.tar.gz"
printf '%s\n' "$BASE_TAG" > .cdda-release-tag

echo "Source fetched successfully to: $SOURCE_DIR"
echo "Base release tag: $BASE_TAG"
echo "Build iteration tag: $RELEASE_TAG"
