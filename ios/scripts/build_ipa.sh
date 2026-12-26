#!/bin/sh
# Builds dist/Caltrack.ipa without signing it. SideStore or DxSign signs it later.
# Usage, from ios/: scripts/build_ipa.sh <version> <build>
set -eu
version=$1
build=$2
# On this Mac the two public Supabase values come from .env.local, on GitHub from the repo's variables.
if [ -f .env.local ]; then set -a; . ./.env.local; set +a; fi
: "${VITE_SUPABASE_URL:?is needed for restaurant search}" "${VITE_SUPABASE_ANON_KEY:?is needed for restaurant search}"
xcodegen generate -q
xcodebuild -project Caltrack.xcodeproj -scheme Caltrack -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" -quiet build
rm -rf dist
mkdir -p dist/Payload
cp -R build/Build/Products/Release-iphoneos/Caltrack.app dist/Payload/
(cd dist && zip -qry Caltrack.ipa Payload && rm -rf Payload)
