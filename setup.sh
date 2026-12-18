#!/usr/bin/env bash
# One-time setup: generates the Android, iOS and web platform folders around lib/,
# then adds camera permission for the rider's QR scanner.
set -euo pipefail
cd "$(dirname "$0")"

flutter create . --org com.dropcode --project-name dropcode --platforms android,ios,web
flutter pub get

# Android: camera permission for scanning delivery codes
MANIFEST=android/app/src/main/AndroidManifest.xml
if ! grep -q "android.permission.CAMERA" "$MANIFEST"; then
  perl -0pi -e 's#<application#<uses-permission android:name="android.permission.CAMERA" />\n    <uses-permission android:name="android.permission.INTERNET" />\n    <application#' "$MANIFEST"
fi

# iOS: camera usage message (required by Apple)
PLIST=ios/Runner/Info.plist
if ! /usr/libexec/PlistBuddy -c "Print :NSCameraUsageDescription" "$PLIST" >/dev/null 2>&1; then
  /usr/libexec/PlistBuddy -c "Add :NSCameraUsageDescription string 'DropCode uses the camera to scan the buyer’s delivery code.'" "$PLIST"
fi

# Web: brand the page title and theme colour
sed -i.bak 's#<title>.*</title>#<title>DropCode</title>#; s#<meta name="description" content="[^"]*">#<meta name="description" content="Pay on delivery, without the cash.">#' web/index.html && rm -f web/index.html.bak
cp ../web/favicon.svg web/favicon.svg 2>/dev/null || true
cp ../web/icon-192.png web/icons/Icon-192.png 2>/dev/null || true
cp ../web/icon-512.png web/icons/Icon-512.png 2>/dev/null || true
cp ../web/icon-maskable-512.png web/icons/Icon-maskable-512.png 2>/dev/null || true
sed -i.bak 's#<link rel="icon" type="image/png" href="favicon.png"/>#<link rel="icon" type="image/svg+xml" href="favicon.svg"/>#' web/index.html && rm -f web/index.html.bak

echo
echo "Done. Next:"
echo "  flutter run -d chrome --dart-define=API_BASE=http://localhost:8787     # web, against local backend"
echo "  flutter run --dart-define=API_BASE=https://<your-worker>.workers.dev   # phone"
