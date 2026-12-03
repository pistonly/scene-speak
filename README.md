# 随拍外语

随拍外语是一款 Flutter 手机应用。拍摄或从相册选一张照片，MiniCPM‑V 在手机上识别场景和可见内容。照片预览里可以选两种练习。

- **看图学**根据照片生成两到三句外语描述，并从中提取最多三个实用词组。词组校验发现问题时，本地模型会按反馈补找，结果页会保留描述和合格词组。每条都可以朗读，中文释义可以逐条展开和收起。
- **情景对话**根据照片安排角色和任务。用文字完成三轮对话后，会得到中文反馈和一句可复用的外语表达。

当前支持英语、日语、法语、西班牙语，以及入门、进阶两档。首页的「咖啡店点单」提供无需下载模型的英语示例，也可以把同一张菜单交给模型生成新的练习。

「看图学」结果页可逐条保存句子和词组，也可保存整课。闪卡按照片归入「知识库」，照片和进度保存在本机。「今日复习」先显示照片和中文提示，翻卡后可朗读答案，并按记得、模糊或忘记安排下次复习。

## 在 iOS 模拟器中运行

项目支持 iOS 16.4 及以上。本机使用 Flutter 3.47 和 Xcode 27 验证。Xcode 27 可在 Device Hub 中查看模拟器。首次构建需要联网获取依赖与 SwiftPM 运行库。Flutter 的 Swift Package Manager 集成需保持开启，系统语音插件使用 CocoaPods。

```sh
flutter pub get
open -a /Applications/Xcode.app/Contents/Applications/DeviceHub.app
flutter devices
flutter run -d <模拟器设备 ID>
```

模拟器没有真机相机，可以点「从相册选」，或直接使用内置示例。模拟器用 CPU 推理，读图时会缩小输入。可以用下面的命令把项目里的菜单加入模拟器相册。

```sh
xcrun simctl addmedia booted assets/cafe-menu.jpg
```

用自己的照片生成练习时，在首页点「端侧模型」下载 MiniCPM‑V 4.7 1B 的 Q4_K_M 权重和视觉投影文件，总计约 1.78 GB。下载可暂停并继续，文件经过 SHA‑256 校验。模型保存在应用缓存，清理缓存后可重新下载。照片和对话由本机处理，本应用不上传照片。朗读需要系统提供对应的语音。

## Android

Android 与 iOS 共享 Flutter 界面和练习逻辑，使用同一组模型文件。准备好 Android SDK 后，可用下面的命令为 Android 9 及以上的 ARM64 真机生成 APK。

```sh
flutter build apk --target-platform android-arm64
```

本次测试仅覆盖 iOS 模拟器。用于发布的 Android APK 需配置自己的签名。

## 验证

```sh
flutter analyze
flutter test
flutter test integration_test/local_model_test.dart -d <模拟器设备 ID> --no-uninstall
```

集成测试会在缓存为空时下载真实模型，用内置菜单验证看图学的生成、释义切换与朗读，以及三轮情景对话。

[MiniCPM‑V GGUF 权重](https://huggingface.co/openbmb/MiniCPM-V-4.7-1B-gguf) · [llamadart](https://pub.dev/packages/llamadart)
