# MeshDrop Development Setup

This guide lists the exact commands required to set up and run MeshDrop on Ubuntu Linux (tested on Ubuntu 26.04 LTS) and build for Android and Windows.

## 1. System Dependencies (Ubuntu / Debian Linux)

For native Linux desktop builds (`flutter build linux`) and secure storage / SQLite support:

```bash
sudo apt update && sudo apt install -y \
  git curl unzip xz-utils \
  cmake clang ninja-build pkg-config \
  libgtk-3-dev liblzma-dev libsecret-1-dev libsqlite3-dev
```

## 2. Flutter SDK (User-Local Stable Installation)

```bash
mkdir -p ~/development
git clone --depth 1 -b stable https://github.com/flutter/flutter.git ~/development/flutter
```

Add Flutter to your `~/.zshrc` (or `~/.bashrc`):

```bash
export PATH="$HOME/development/flutter/bin:$PATH"
```

Reload your shell and verify:

```bash
source ~/.zshrc
flutter doctor -v
```

## 3. Android SDK Setup (Optional — Required for Android APK Builds)

Ensure OpenJDK 17+ is installed (`java --version`). Download Android Command-Line Tools into `~/Android/Sdk/cmdline-tools/latest`, then review and accept licenses interactively:

```bash
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$PATH:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools"
sdkmanager --licenses
sdkmanager "platform-tools" "platforms;android-35" "build-tools;35.0.0"
```

## 4. Project Initialization & Code Generation

```bash
git clone <repository-url> meshdrop
cd meshdrop
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

## 5. Running MeshDrop

### Single Linux Instance
```bash
flutter run -d linux
```

### Two Isolated Linux Instances (Local Multi-Peer Testing)
Each instance receives its own database, cryptographic identity, and listening port:

```bash
# Terminal 1
flutter build linux --debug
./build/linux/x64/debug/bundle/meshdrop --data-dir=/tmp/meshdrop_alice --port=45874

# Terminal 2
./build/linux/x64/debug/bundle/meshdrop --data-dir=/tmp/meshdrop_bob --port=45875
```

### Android Physical Device (USB Debugging)
```bash
adb devices
flutter run -d <device-id>
```

## 6. Verification Commands

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build linux
flutter build apk --debug
```
