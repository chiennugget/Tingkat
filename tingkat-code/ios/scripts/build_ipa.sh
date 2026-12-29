#!/bin/sh
# Builds dist/Tingkat.ipa for SideStore or DxSign to sign. It is only signed ad hoc here, so the Health
# permission is inside it for the signer to copy.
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
# The widgets first: signing the app seals them as they are.
codesign --force --sign - --entitlements Widgets/Support/Widgets.entitlements --generate-entitlement-der dist/Payload/Caltrack.app/PlugIns/TingkatWidgets.appex
codesign --force --sign - --entitlements Caltrack/Support/Caltrack.entitlements --generate-entitlement-der dist/Payload/Caltrack.app
codesign --verify --deep --strict dist/Payload/Caltrack.app
(cd dist && zip -qry Tingkat.ipa Payload && rm -rf Payload)
