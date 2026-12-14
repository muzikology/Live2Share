# Live2Share App Icon Setup Guide

You've provided a beautiful teal icon with the Live2Share branding and location pin. This guide explains how to convert it to all necessary formats for the app.

## Icon Requirements

Your source icon image needs to be converted to these formats and sizes:

### Web Icons
- **Location:** `web/icons/`
- **Icon-192.png** - 192x192 pixels (web and PWA)
- **Icon-512.png** - 512x512 pixels (web splash screen)
- **Icon-maskable-192.png** - 192x192 with transparent background (PWA)
- **Icon-maskable-512.png** - 512x512 with transparent background (PWA)

### Android Icons
- **Location:** `android/app/src/main/res/`
- **mipmap-mdpi/** - 48x48 pixels (baseline 160dpi)
- **mipmap-hdpi/** - 72x72 pixels (240dpi)
- **mipmap-xhdpi/** - 96x96 pixels (320dpi)
- **mipmap-xxhdpi/** - 144x144 pixels (480dpi)
- **mipmap-xxxhdpi/** - 192x192 pixels (640dpi)
- **Icon file name:** `ic_launcher.png` (or `ic_launcher_foreground.png` for adaptive icons)

### iOS Icons
- **Location:** `ios/Runner/Assets.xcassets/AppIcon.appiconset/`
- **AppIcon-20x20@2x.png** - 40x40 (iPhone notification - 2x)
- **AppIcon-20x20@3x.png** - 60x60 (iPhone notification - 3x)
- **AppIcon-29x29@2x.png** - 58x58 (iPhone Settings - 2x)
- **AppIcon-29x29@3x.png** - 87x87 (iPhone Settings - 3x)
- **AppIcon-40x40@2x.png** - 80x80 (iPhone Spotlight - 2x)
- **AppIcon-40x40@3x.png** - 120x120 (iPhone Spotlight - 3x)
- **AppIcon-60x60@2x.png** - 120x120 (iPhone App - 2x)
- **AppIcon-60x60@3x.png** - 180x180 (iPhone App - 3x)
- **AppIcon-1024x1024@1x.png** - 1024x1024 (App Store)

## How to Convert Your Icon

### Option 1: Using Online Tools (Easiest)
1. Go to [AppIcon.co](https://appicon.co/) or [Ionic Icon Generator](https://ionicframework.com/tools/icon-generator)
2. Upload your source image (the teal icon you provided)
3. Select which platforms you need (Web, iOS, Android)
4. Download the generated zip file
5. Extract and copy files to appropriate directories

### Option 2: Using ImageMagick (Recommended for batch processing)
```bash
# Install ImageMagick on Windows:
# Download from https://imagemagick.org/script/download.php#windows

# Convert source icon to all sizes
magick convert source-icon.png -resize 48x48 android/app/src/main/res/mipmap-mdpi/ic_launcher.png
magick convert source-icon.png -resize 72x72 android/app/src/main/res/mipmap-hdpi/ic_launcher.png
magick convert source-icon.png -resize 96x96 android/app/src/main/res/mipmap-xhdpi/ic_launcher.png
magick convert source-icon.png -resize 144x144 android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png
magick convert source-icon.png -resize 192x192 android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png
magick convert source-icon.png -resize 192x192 web/icons/Icon-192.png
magick convert source-icon.png -resize 512x512 web/icons/Icon-512.png
```

### Option 3: Using VS Code Extensions
1. Install the "App Icon Generator" extension
2. Right-click on your source icon image
3. Select "Generate App Icons"
4. Choose target platforms
5. Files will be generated automatically

### Option 4: Using Python Pillow Script
Create a `generate_icons.py` file and run it:

```python
from PIL import Image
import os

# Source icon file
source = "source-icon.png"
img = Image.open(source)

# Web icons
img.resize((192, 192), Image.Resampling.LANCZOS).save("web/icons/Icon-192.png")
img.resize((512, 512), Image.Resampling.LANCZOS).save("web/icons/Icon-512.png")
img.resize((192, 192), Image.Resampling.LANCZOS).save("web/icons/Icon-maskable-192.png")
img.resize((512, 512), Image.Resampling.LANCZOS).save("web/icons/Icon-maskable-512.png")

# Android icons
android_sizes = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

for folder, size in android_sizes.items():
    path = f"android/app/src/main/res/{folder}/ic_launcher.png"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.Resampling.LANCZOS).save(path)

print("Icons generated successfully!")
```

Then run: `python generate_icons.py`

## After Installing Icons

1. **Flutter Web:** Run `flutter clean` and `flutter run -d chrome`
2. **Android:** Run `flutter run -d android` or rebuild APK
3. **iOS:** Open Xcode and verify icon is showing in project settings

## Files Already in Place

- `web/favicon.png` - Browser tab favicon (update this with your teal icon)
- `web/manifest.json` - PWA manifest (already configured for Live2Share)

## Verification

After adding icons:
1. Check browser console for any icon load errors
2. Verify app appears correctly on device home screen
3. Check PWA install prompt shows correct icon
4. Verify Android launcher shows correct icon

## Next Steps

1. Convert your provided teal icon to all required sizes
2. Replace the icon files in the directories above
3. Run `flutter clean`
4. Rebuild and test on all platforms
5. Verify icons display correctly

## Additional Notes

- The icon should have good padding/safe area (at least 10% margin)
- Use PNG format with transparency for best results
- Square icons work best for most platforms
- Test icon appearance on both light and dark backgrounds
- Consider adaptive icons for Android (2-layer design)

---

**Status:** Ready for icon conversion
**Icon Source:** Provided teal Live2Share icon with location pin
**Target Platforms:** Web, iOS, Android
