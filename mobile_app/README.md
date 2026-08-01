# Book Summarizer Mobile App

This is a Flutter mobile application for managing book series and generating recaps using LLMs.

## Setup Instructions

### Prerequisites
- Flutter SDK 3.0 or higher
- Android Studio or VS Code with Flutter extension
- Android SDK with API level 36 or higher

### Quick Start
1. Install dependencies:
```bash
cd mobile_app
flutter pub get
```

2. Run the application:
```bash
flutter run
```

### Android Build Troubleshooting

If you encounter the following error during build:
```
Execution failed for task ':file_picker:checkDebugAarMetadata'.
> Dependency ':flutter_plugin_android_lifecycle' requires libraries and applications that depend on it to compile against version 36 or later of the Android APIs.
```

This is due to version compatibility issues with the file_picker dependency. Follow these steps to resolve:

1. Open Android Studio
2. Go to **File** → **Project Structure**
3. Set **compileSdkVersion** to 36 in **app** module
4. Set **targetSdkVersion** to 36 in **app** module  
5. Update your Android SDK to API level 36 or higher

Alternatively, you can manually edit `android/app/build.gradle.kts` and ensure:
```kotlin
android {
    compileSdk = 36
    targetSdk = 36
}
```

## Features
- Manage book series with automatic EPUB uploads  
- Generate chapter-by-chapter summaries (200 words focused on plot beats)
- Create book-level master synopses (1,500 words)
- Generate cohesive series recaps across multiple books
- Configure backend URL and AI model settings