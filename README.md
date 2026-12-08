# QR Studio

Every QR code, one place. Create, scan, repair and keep your QR codes with a Material 3 Expressive interface.

## Features

- **Create** - text, links, Wi-Fi, email, SMS, phone, location and contact (vCard) QR codes, with error-correction control and PNG sharing.
- **Scan** - fast QR scanning with torch, camera switching and one-tap copy / open / save.
- **Fix** - repairs QR codes photographed across wall tiles, seams or creases. Live camera analysis detects the seam lines in real time and inpaints them; a before/after slider shows the result. The algorithm (pure Dart, no native OpenCV) is in [`lib/features/fix/seam_fixer.dart`](lib/features/fix/seam_fixer.dart).
- **History** - everything you made, scanned or repaired, searchable, filterable and favoritable.
- **Theme** - Material 3 with five seed palettes, light / dark / system modes.

## Stack

- Flutter + Dart
- `qr_flutter` for rendering, `mobile_scanner` for scanning, `camera` for the live repair pipeline
- `shared_preferences` for history and settings
- Material 3 Expressive-inspired design system in `lib/core/theme`

## Getting started

```bash
flutter pub get
flutter run
```

## Build

```bash
flutter build apk --release
```

CI (`.github/workflows/ci.yml`) runs `flutter analyze`, the test suite and the APK build on every push. Tag a release to publish the APK automatically:

```bash
git tag v1.0.0 && git push origin v1.0.0
```

## How the QR repair works

1. The camera frame is converted to grayscale and downscaled to at most 960px.
2. Two detectors search for seams:
   - **Hough voting** restricted to near-axis angles, which finds continuous dark tile gaps even when they are tilted;
   - **gradient pairing**, which finds faint grooves that read as a consistent shadow/highlight pair.
3. Each seam is masked and inpainted by linear interpolation perpendicular to the line, so white modules refill white and dark modules refill dark.

The original Python prototype lives in [`tools/fix_qr.py`](tools/fix_qr.py).

## License

MIT
