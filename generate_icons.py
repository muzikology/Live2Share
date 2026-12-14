#!/usr/bin/env python3
"""
Live2Share Icon Generator
Converts a source icon image to all required sizes and formats for web, Android, and iOS.

Usage:
    python generate_icons.py source-icon.png
"""

import os
import sys
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    print("ERROR: Pillow not installed. Install with: pip install Pillow")
    sys.exit(1)


def create_directories():
    """Create necessary directories if they don't exist."""
    dirs = [
        "web/icons",
        "android/app/src/main/res/mipmap-mdpi",
        "android/app/src/main/res/mipmap-hdpi",
        "android/app/src/main/res/mipmap-xhdpi",
        "android/app/src/main/res/mipmap-xxhdpi",
        "android/app/src/main/res/mipmap-xxxhdpi",
        "ios/Runner/Assets.xcassets/AppIcon.appiconset",
    ]
    
    for d in dirs:
        Path(d).mkdir(parents=True, exist_ok=True)
        print(f"✓ Directory: {d}")


def generate_web_icons(source_image):
    """Generate web icons."""
    print("\nGenerating Web Icons...")
    sizes = {
        "web/icons/Icon-192.png": 192,
        "web/icons/Icon-512.png": 512,
        "web/icons/Icon-maskable-192.png": 192,
        "web/icons/Icon-maskable-512.png": 512,
    }
    
    for path, size in sizes.items():
        resized = source_image.resize((size, size), Image.Resampling.LANCZOS)
        resized.save(path)
        print(f"  ✓ {path} ({size}x{size})")


def generate_android_icons(source_image):
    """Generate Android launcher icons."""
    print("\nGenerating Android Icons...")
    sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    
    for folder, size in sizes.items():
        path = f"android/app/src/main/res/{folder}/ic_launcher.png"
        resized = source_image.resize((size, size), Image.Resampling.LANCZOS)
        resized.save(path)
        print(f"  ✓ {path} ({size}x{size})")


def generate_ios_icons(source_image):
    """Generate iOS App icons."""
    print("\nGenerating iOS Icons...")
    # iOS icon sizes and names
    sizes = [
        (20, 2, "iPhone Notification"),      # 40x40 @2x
        (20, 3, "iPhone Notification"),      # 60x60 @3x
        (29, 2, "iPhone Settings"),          # 58x58 @2x
        (29, 3, "iPhone Settings"),          # 87x87 @3x
        (40, 2, "iPhone Spotlight"),         # 80x80 @2x
        (40, 3, "iPhone Spotlight"),         # 120x120 @3x
        (60, 2, "iPhone App"),               # 120x120 @2x
        (60, 3, "iPhone App"),               # 180x180 @3x
        (1024, 1, "App Store"),              # 1024x1024
    ]
    
    for base_size, scale, description in sizes:
        size = base_size * scale
        scale_text = f"@{scale}x" if scale > 1 else "@1x"
        name = f"AppIcon-{base_size}x{base_size}{scale_text}.png"
        path = f"ios/Runner/Assets.xcassets/AppIcon.appiconset/{name}"
        
        resized = source_image.resize((size, size), Image.Resampling.LANCZOS)
        resized.save(path)
        print(f"  ✓ {name} ({size}x{size} - {description})")


def generate_favicon(source_image):
    """Generate web favicon."""
    print("\nGenerating Favicon...")
    favicon = source_image.resize((32, 32), Image.Resampling.LANCZOS)
    favicon.save("web/favicon.png")
    print(f"  ✓ web/favicon.png (32x32)")


def main():
    if len(sys.argv) < 2:
        print("Usage: python generate_icons.py <source-icon.png>")
        print("\nExample:")
        print("  python generate_icons.py live2share-icon.png")
        sys.exit(1)
    
    source_file = sys.argv[1]
    
    # Verify source file exists
    if not os.path.isfile(source_file):
        print(f"ERROR: Source icon file not found: {source_file}")
        sys.exit(1)
    
    try:
        # Open source image
        print(f"Loading source icon: {source_file}")
        source_image = Image.open(source_file).convert("RGBA")
        print(f"  ✓ Image size: {source_image.size}")
        
        # Create directories
        create_directories()
        
        # Generate all icons
        generate_web_icons(source_image)
        generate_android_icons(source_image)
        generate_ios_icons(source_image)
        generate_favicon(source_image)
        
        print("\n" + "=" * 50)
        print("✓ All icons generated successfully!")
        print("=" * 50)
        print("\nNext steps:")
        print("1. Run: flutter clean")
        print("2. Run: flutter pub get")
        print("3. Test on web: flutter run -d chrome")
        print("4. Test on Android: flutter run -d android")
        print("5. Test on iOS: flutter run -d ios")
        
    except Exception as e:
        print(f"\nERROR: {e}")
        sys.exit(1)


if __name__ == "__main__":
    main()
