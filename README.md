# UM Nav

## 在 Mac 上构建 iOS

需要完整的 Xcode 和 iOS SDK、CocoaPods，以及 Flutter 3.38.9。先打开 Xcode 完成初始设置，再在 **Xcode → Settings → Accounts** 登录你自己的 Apple Account。准备一部 iPhone，用 USB 连接、解锁并选择信任这台 Mac。系统要求时，在 iPhone 的 **Settings → Privacy & Security → Developer Mode** 开启开发者模式。可参照 [Flutter 的 iOS 设置说明](https://docs.flutter.dev/platform-integration/ios/setup)。

1. 解压 `UM-Nav-iOS.zip`，双击 `Build-iOS.command`，输入 **3** 准备工程并打开 Xcode。首次下载依赖需要联网。
2. 在 Xcode 选择 **Runner 项目 → Runner target → Signing & Capabilities**，勾选 **Automatically manage signing**，选择自己的 **Team**。Bundle ID `com.campuspathnavigator.umnav` 已与 Firebase iOS 注册配对。选择连接的 iPhone 后让 Xcode 完成签名设置。
3. 再次双击 `Build-iOS.command`，按 **Return** 即可编译并安装到 iPhone。若 Flutter 列出多个设备，选连接的 iPhone。

自己的 iPhone 可用免费的 **Personal Team** 测试，签名配置每 7 天到期，需要重新安装。若有 Apple Developer Program Team 和已注册的测试设备，可选择 **2** 导出开发版 IPA，输出在 `build/ios/ipa/`。[Apple Personal Team 说明](https://developer.apple.com/help/account/basics/about-your-developer-account) · [Flutter IPA 导出说明](https://docs.flutter.dev/deployment/ios)

若 Finder 没有运行脚本，可在解压后的文件夹打开 Terminal，执行 `bash Build-iOS.command`。若 CocoaPods 下载 Mapbox SDK 时返回 HTTP 401，再按 [Mapbox 下载认证说明](https://docs.mapbox.com/help/troubleshooting/ios-sdk-installation/) 配置下载 token。

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
## Local Mapbox setup

Before building a fresh clone, create these two Git-ignored files:

- `lib/mapbox_local.dart`: `const localMapboxToken = 'YOUR_PUBLIC_TOKEN';` (public token only, bundled with the app).
- `android/mapbox.local.properties`: `MAPBOX_DOWNLOADS_TOKEN=YOUR_SECRET_TOKEN` (Android SDK downloads only, with Downloads:Read).

Replace the placeholders, then run `flutter run`. Never put the secret token in Dart.
