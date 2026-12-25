# Bridge School Frontend

Flutter mobile application for the Bridge School Teacher Observation Management System.

## Prerequisites

- Flutter SDK (3.11.4 or higher)
- Dart SDK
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
flutter build apk --release
```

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
│   └── main.dart     # Application entry point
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

The frontend will connect to the backend API running at `http://localhost:3000`. Make sure the backend is running before testing API integrations.

## Contributing

1. Create a feature branch
2. Make your changes
3. Run tests and linters
4. Submit a pull request

## License

Private project for Bridge School.
