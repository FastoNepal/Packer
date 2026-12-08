#!/bin/bash
set -euo pipefail
echo $1
pwd
cd ../..
pwd

# for removing version line from pubpsec.yml in linux or window
# sed -i '/version:/d' pubspec.yaml

# Remove existing version line (macOS compatible)
sed -i '' '/^version:/d' pubspec.yaml

echo '\n'

echo -e version: 1.0.$1+$1 >> pubspec.yaml

echo "Building AAB... version $1"


mkdir -p gen

# flutter build appbundle --obfuscate --split-debug-info=./ --release --dart-define=APIType=production

AAB=./build/app/outputs/bundle/release/app-release.aab

# Remove any stale AAB so a failed build can never upload an old version
rm -f "$AAB"

# If shorebird fails after the AAB was built (e.g. its upload step), still ship the fresh AAB
if ! shorebird release android --obfuscate --split-debug-info=./ --dart-define=APIType=production; then
  if [ -f "$AAB" ]; then
    echo "⚠️ shorebird release failed, but $AAB was built; continuing without a Shorebird release"
  else
    echo "❌ shorebird release failed before building the AAB"
    exit 1
  fi
fi

cp ./build/app/outputs/bundle/release/app-release.aab ./gen/fasto-packer.aab

