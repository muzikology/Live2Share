# Google Maps API Setup Guide

To enable live location search with autocomplete, you need a Google Maps API key with Places API enabled.

## Step 1: Create/Access Google Cloud Project

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Sign in with your Google account
3. Either:
   - Select an existing project, OR
   - Click "New Project" and create a new one (e.g., "Live2Share")

## Step 2: Enable Places API

1. In your project, go to **APIs & Services > Library**
2. Search for "Places API"
3. Click on "Places API" and click **Enable**
4. Also enable "Geocoding API" (optional but recommended)

## Step 3: Create API Key

1. Go to **APIs & Services > Credentials**
2. Click **Create Credentials > API Key**
3. Copy the generated API key

## Step 4: Restrict API Key (Recommended for Production)

1. Click on your new API key to edit it
2. Under **Application restrictions**:
   - For web: Choose "HTTP referrers" and add your domains
   - For Android: Choose "Android apps" and add your package name and SHA-1
   - For iOS: Choose "iOS apps" and add your bundle identifier
3. Under **API restrictions**:
   - Choose "Restrict key"
   - Select "Places API" and "Geocoding API"
4. Click **Save**

## Step 5: Provide the API Key to the App

The key is read at build time via `String.fromEnvironment('GOOGLE_PLACES_API_KEY')` in
[lib/core/services/places_service.dart](lib/core/services/places_service.dart) — it is never hardcoded in source.

Pass it with `--dart-define` when running or building:

```bash
flutter run -d chrome --dart-define=GOOGLE_PLACES_API_KEY=your_key_here
flutter build apk --release --dart-define=GOOGLE_PLACES_API_KEY=your_key_here
```

For CI (Codemagic, GitHub Actions, etc.), store the key as a secret environment variable and
pass it to the build command the same way. Never commit a real key to source control or docs.

> **Note:** A real API key was previously committed to this file and to
> [lib/core/services/places_service.dart](lib/core/services/places_service.dart). Treat that key as
> compromised — rotate/delete it in Google Cloud Console and issue a new, restricted key before release.

⚠️ **Security Warning**: Never commit API keys to version control. Use environment variables or secure storage for production.

## Step 6: Test the Integration

1. Restart your Flutter app: `flutter run -d chrome --web-port=58352`
2. Navigate to Accommodations or Properties page
3. Start typing in the Location field
4. You should see autocomplete suggestions for South African cities

## API Usage Limits

- **Free Tier**: $200 credit per month
- **Places Autocomplete**: ~$2.83 per 1000 requests (after free credit)
- **Geocoding**: ~$5.00 per 1000 requests (after free credit)

Monitor your usage in Google Cloud Console > Billing

## Troubleshooting

**No autocomplete suggestions:**
- Check browser console for errors
- Verify API key is correct
- Ensure Places API is enabled
- Check API key restrictions aren't blocking requests

**"This API key is not authorized to use this service":**
- Enable Places API in Google Cloud Console
- Check API restrictions on your key
- Wait a few minutes after enabling (propagation delay)

**CORS errors:**
- For web apps, add your domain to API key restrictions
- For localhost testing, you may need to allow all referrers temporarily
