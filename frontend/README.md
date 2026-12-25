# Classroom Observation Frontend

Flutter app for the Classroom Observation system: coordinators assign observations, observers write them up, and teachers review and acknowledge them.

## Prerequisites

- Flutter **3.41.6** (Dart 3.11). Newer Flutter releases (3.50+) need Gradle 9 and will not build the Android project as it is.
- Android Studio (for Android development)
- Xcode (for iOS development on macOS)
- A code editor (VS Code, Android Studio, or IntelliJ IDEA)

## Getting Started

### 1. Install Flutter

If you haven't already installed Flutter, follow the official installation guide:
https://docs.flutter.dev/get-started/install

### 2. Verify Installation

```bash
flutter doctor
```

This command checks your environment and displays a report of the status of your Flutter installation.

### 3. Install Dependencies

```bash
flutter pub get
```

### 4. Run the Application

#### On Chrome (Web)
```bash
flutter run -d chrome
```

#### On Android Emulator
First, start an Android emulator, then:
```bash
flutter run -d <device-id>
```

#### On iOS Simulator (macOS only)
```bash
flutter run -d ios
```

#### On Windows
```bash
flutter run -d windows
```

### 5. Build for Production

#### Android APK
```bash
flutter build apk --release --dart-define-from-file=env/prod.json
```

You can also skip the local build: every push to `frontend/` runs `.github/workflows/build-apk.yml`, and the APK can be downloaded from that run's **Artifacts** for 14 days. Release builds are currently signed with the debug key, so uninstall the old app before installing a new build.

#### Android App Bundle
```bash
flutter build appbundle --release
```

#### iOS
```bash
flutter build ios --release
```

#### Web
```bash
flutter build web --release
```

#### Windows
```bash
flutter build windows --release
```

## Project Structure

```
frontend/
├── android/          # Android platform-specific code
├── ios/              # iOS platform-specific code
├── lib/              # Main Dart code
│   ├── main.dart     # Entry point, routes, "server is starting" banner
│   ├── screens/      # One file per screen, per role
│   ├── services/     # API client, auth, cold-start retry and server wake-up
│   ├── models/       # JSON models
│   └── widgets/      # Shared widgets
├── linux/            # Linux platform-specific code
├── macos/            # macOS platform-specific code
├── test/             # Unit and widget tests
├── web/              # Web platform-specific code
├── windows/          # Windows platform-specific code
├── pubspec.yaml      # Project dependencies and metadata
└── README.md         # This file
```

## Development

### Hot Reload

While the app is running, you can make changes to your code and press `r` in the terminal to hot reload the app.

### Hot Restart

Press `R` (capital R) in the terminal to perform a hot restart.

### Debugging

Use the Flutter DevTools for debugging:
```bash
flutter pub global activate devtools
flutter pub global run devtools
```

## Testing

Run all tests:
```bash
flutter test
```

## Troubleshooting

### Clear Build Cache
```bash
flutter clean
flutter pub get
```

### Update Dependencies
```bash
flutter pub upgrade
```

### Check for Issues
```bash
flutter doctor -v
```

## Backend Integration

The API address is set at build time through `API_BASE_URL`:

```bash
flutter run --dart-define-from-file=env/prod.json                 # hosted API on Render
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api   # local backend, Android emulator
```

Without either flag it defaults to `http://localhost:3000/api`, which only works on web or desktop.

The hosted API sleeps when idle. `lib/services/server_warmup.dart` wakes it at launch, and
`network_retry.dart` retries reads with backoff (6 attempts) and holds writes until the server answers.

## Contributing

1. Create a feature branch
2. Make your changes
3. Run tests and linters
4. Submit a pull request

## License

Portfolio project.
