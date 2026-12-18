#!/usr/bin/env bash
# Builds the Flutter web app into the Worker's static folder:
#   backend/public/index.html  -> landing page
#   backend/public/app/        -> the app (opened by the landing page buttons)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT/app"
flutter build web --release --base-href /app/
rm -rf "$ROOT/backend/public/app"
mkdir -p "$ROOT/backend/public"
cp -R build/web "$ROOT/backend/public/app"
cp "$ROOT/web/index.html" "$ROOT/backend/public/index.html"
for f in favicon.svg favicon.ico favicon-32.png apple-touch-icon.png icon-192.png icon-512.png icon-maskable-512.png og.jpg site.webmanifest; do cp "$ROOT/web/$f" "$ROOT/backend/public/$f"; done
echo "Web build ready in backend/public. Deploy with: cd backend && npx wrangler deploy"
