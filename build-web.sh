#!/bin/bash
set -e

ROOT="$(cd "$(dirname "$0")" && pwd)"
BACKEND="$ROOT/backend"

echo "Building DropCode Flutter Web..."

cd "$ROOT"
flutter pub get
flutter build web --release \
  --dart-define=API_BASE=""

echo "Copying Flutter build to backend/public/app..."

mkdir -p "$BACKEND/public/app"
rm -rf "$BACKEND/public/app"/*
cp -R "$ROOT/build/web/." "$BACKEND/public/app/"

echo "DropCode web build completed successfully."
