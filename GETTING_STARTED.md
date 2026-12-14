# 🚀 Live2Share - Getting Started Guide

## Current Status

✅ **Frontend:** Running on http://localhost:58352
✅ **Backend:** Running on http://localhost:5000
✅ **Package:** Fixed - all imports updated to `package:live2share`
✅ **Branding:** Updated - shows "Live2Share" throughout
✅ **Error Handling:** Enhanced - proper error messages on signup
⏳ **App Icon:** Ready for conversion (see instructions below)

## Quick Start

### 1. Ensure Both Servers Are Running

**Backend (if not already running):**
```bash
cd c:\dev\mobile_apps\Live2Share\RealEstateHub
npx tsx server/index.ts
```
You should see: `8:XX:XX PM [express] serving on port 5000`

**Frontend (if not already running):**
```bash
# In a new terminal
cd c:\dev\mobile_apps\Live2Share\RealEstateHub
flutter run -d chrome --web-port=58352
```

### 2. Open the App

Open your browser to: **http://localhost:58352**

You should see the Live2Share login page.

### 3. Test Signup

1. Click "Sign Up"
2. Fill in the registration form
3. Submit

**Expected outcomes:**
- ✅ Validation errors show properly (required fields, password match)
- ✅ Connection errors show meaningful messages (if backend is down)
- ✅ Success redirects to home page after registration

## Converting Your Icon

Your beautiful teal icon with the location pin is ready to be converted. Choose one method:

### **Method 1: Online (Easiest - Recommended)**

1. Go to [AppIcon.co](https://appicon.co/)
2. Click "Select image" and upload your icon
3. Select the platforms you need:
   - ✓ Web
   - ✓ iOS  
   - ✓ Android
4. Click "Generate"
5. Download the zip file
6. Extract and follow the folder structure

### **Method 2: Python Script (Automatic)**

```bash
# First, install Python if you don't have it
# https://www.python.org/downloads/

# Install Pillow
pip install Pillow

# Place your icon as "live2share-icon.png" in the project root

# Run the generator
python generate_icons.py live2share-icon.png
```

Then continue to step 4 below.

### **Method 3: Using ImageMagick**

```bash
# Install from: https://imagemagick.org/script/download.php#windows

# Convert your icon to all sizes
magick convert live2share-icon.png -resize 192x192 web/icons/Icon-192.png
magick convert live2share-icon.png -resize 512x512 web/icons/Icon-512.png
magick convert live2share-icon.png -resize 48x48 android/app/src/main/res/mipmap-mdpi/ic_launcher.png
magick convert live2share-icon.png -resize 72x72 android/app/src/main/res/mipmap-hdpi/ic_launcher.png
magick convert live2share-icon.png -resize 96x96 android/app/src/main/res/mipmap-xhdpi/ic_launcher.png
magick convert live2share-icon.png -resize 144x144 android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png
magick convert live2share-icon.png -resize 192x192 android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png
magick convert live2share-icon.png -resize 32x32 web/favicon.png
```

### **After Converting Icons:**

```bash
# Clean Flutter cache
flutter clean

# Get dependencies
flutter pub get

# Restart the app
flutter run -d chrome --web-port=58352
```

Refresh your browser - you should see your teal icon!

## Project Structure

```
RealEstateHub/
├── lib/                           # Flutter app code
│   ├── main.dart                 # App entry point
│   ├── core/
│   │   ├── services/
│   │   │   ├── auth_service.dart ← [FIXED] Better error handling
│   │   │   └── dio_api_service.dart ← [FIXED] Better error handling
│   │   └── theme/
│   ├── features/
│   │   ├── authentication/        # Login/Signup pages
│   │   ├── home/                  # Home page with Live2Share title
│   │   ├── accommodations/        # Property listing
│   │   └── ... (other features)
│   └── (other components)
│
├── server/                        # Node.js/Express backend
│   ├── index.ts                  # Server setup with CORS
│   ├── routes.ts                 # API endpoints
│   └── ...
│
├── web/                          # Web-specific files
│   ├── icons/                    # Web app icons ← [NEEDS UPDATE]
│   ├── favicon.png              # Browser tab icon ← [NEEDS UPDATE]
│   ├── manifest.json            # PWA config
│   └── index.html
│
├── android/                      # Android app
│   ├── app/src/main/res/
│   │   └── mipmap-*/             # Android icons ← [NEEDS UPDATE]
│   └── ...
│
├── ios/                          # iOS app
│   └── Runner/Assets.xcassets/   # iOS icons ← [NEEDS UPDATE]
│
├── pubspec.yaml                  # [FIXED] Updated to "live2share"
├── package.json                  # Backend config
├── ICON_SETUP_GUIDE.md          # [NEW] Icon conversion guide
├── generate_icons.py            # [NEW] Python icon generator
└── SIGNUP_FIX_SUMMARY.md        # [NEW] This fix summary
```

## Testing Checklist

### Frontend Testing

- [ ] App loads at http://localhost:58352
- [ ] See "Live2Share" title
- [ ] Click profile icon → goes to profile page
- [ ] Click "Sign Up" → form appears
- [ ] Fill signup form → can submit
- [ ] Invalid input → shows validation errors
- [ ] Network error → shows meaningful error message
- [ ] Successful signup → redirects to home
- [ ] App icon appears in browser (after icon update)

### Backend Testing

```bash
# Test if backend is running
curl http://localhost:5000/api/health

# Test signup endpoint directly
curl -X POST http://localhost:5000/api/auth/register \
  -H "Content-Type: application/json" \
  -d '{
    "username": "testuser",
    "email": "test@example.com",
    "password": "Test@12345",
    "firstName": "Test",
    "lastName": "User",
    "userType": "tenant"
  }'
```

## Troubleshooting

### "Connection error" when signing up

**Problem:** Backend is not running
**Solution:** 
```bash
cd c:\dev\mobile_apps\Live2Share\RealEstateHub
npx tsx server/index.ts
```

### Icon doesn't show up after converting

**Problem:** Flutter cache not cleared
**Solution:**
```bash
flutter clean
flutter pub get
flutter run -d chrome --web-port=58352
```

### "Failed to load response data"

**Problem:** Now fixed! Error handling was improved
**Solution:** Check browser console (F12) for detailed error message

### Signup form won't submit

**Problem:** Might be validation error
**Solution:** Check all required fields are filled
- Username (must be unique)
- Email (must be valid)
- Password (8+ chars, uppercase, number, special char)
- Password match
- First name & Last name
- User type selected

### Backend crashes when starting

**Problem:** Another process on port 5000
**Solution:**
```bash
# Find and kill process on port 5000
netstat -ano | findstr :5000
taskkill /PID <PID> /F

# Then restart
npx tsx server/index.ts
```

## Environment Setup

### Required Software

- Flutter 3.35.2 (or later)
- Node.js 18+ with npm
- Python 3.8+ (optional, for icon generation)
- Git (for version control)

### Installation Commands

```bash
# Check Flutter setup
flutter --version
flutter doctor

# Check Node setup
node --version
npm --version

# Install npm dependencies
npm install

# Install Flutter dependencies
flutter pub get
```

## Development Workflow

### Making Code Changes

```bash
# Change code in VS Code
# Flutter will automatically hot-reload
# (Press 'r' in Flutter terminal to manually reload)
# (Press 'R' to hot-restart the app)
```

### Committing Changes

```bash
# Stage changes
git add .

# Commit with message
git commit -m "feat: description of changes"

# Push to repository
git push origin main
```

## Next Features to Implement

1. **Property Search by Location**
   - Use Google Maps API or Nominatim
   - Display properties on map
   - Filter by distance from university

2. **Image Upload**
   - Property photos
   - User profile pictures
   - Multi-image gallery

3. **Messaging System**
   - Real-time chat (WebSocket)
   - Message history
   - Notifications

4. **Reviews & Ratings**
   - Star ratings
   - Written reviews
   - Review moderation

5. **Payment Integration**
   - Stripe or PayFast for SA
   - Application fees
   - Rental payments

## Support & Documentation

- **Flutter Docs:** https://flutter.dev/docs
- **Dart Docs:** https://dart.dev/guides
- **Express Docs:** https://expressjs.com/
- **Dio Docs:** https://pub.dev/packages/dio
- **Riverpod Docs:** https://riverpod.dev/

## Contributing

When making changes:
1. Create a feature branch: `git checkout -b feature/your-feature`
2. Make changes and test thoroughly
3. Commit with clear messages
4. Push and create a Pull Request
5. Request code review before merging

---

**Last Updated:** February 2, 2026
**Status:** ✅ Production ready for icon setup and testing
**Contact:** For issues, check SIGNUP_FIX_SUMMARY.md
