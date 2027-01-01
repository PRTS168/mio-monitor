# Mio Flutter 界面模块

`mio_ui` 是 Mio Monitor 2.0 的嵌入式 Flutter 模块，通过仓库内的原版 [Prism UI](../third_party/prism_ui/) 渲染页面、导航、图表与弹窗。Android 宿主和硬件采集位于 [`app/`](../app/)，由 MethodChannel / EventChannel 与本模块通信。完整应用的功能、截图、构建环境和 APK 构建步骤见[项目首页](../README.md)。

## 源码入口

| 路径 | 职责 |
| :--- | :--- |
| [`lib/main.dart`](lib/main.dart)、[`lib/app.dart`](lib/app.dart) | 应用启动、主题及页面装配 |
| [`lib/bridge/`](lib/bridge/) | 原生桥接与开发预览演示数据 |
| [`lib/state/`](lib/state/) | 偏好、遥测与连接状态 |
| [`lib/shell/`](lib/shell/) | 五个主导航页、顶栏与切页 |
| [`lib/pages/`](lib/pages/) | 监控、设置、外观及引导页面 |
| [`lib/ui/`](lib/ui/)、[`assets/`](assets/) | 公共组件、字体、背景、美术与资源许可 |
| [`test/`](test/) | Flutter 自动测试及测试桥接 |

## 开发验证

在本目录执行：

```bash
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

Flutter 与 Dart 的版本要求以 [`pubspec.yaml`](pubspec.yaml) 为准，当前验证环境和 Android 构建命令见项目首页。该目录提供嵌入模块，完整 Android APK 从仓库根目录构建。

Web / 非 Android 桥接使用 `MioDemoEngine` 供开发预览，演示读数不能作为设备实测结果；Android 原生连接失败时显示错误和重试入口。本文不据开发预览声明其他平台的正式应用支持。

## 文档与版本边界

当前界面采用 Flutter / Prism UI。[历史开发文档](../docs/开发文档.md)保留旧 Compose 路线的设计与探针记录；内部测试版“v1.5”也属于旧路线，并非公开发布版本。旧界面规格、环境与限制不能直接作为本模块当前行为。版本变化见[更新日志](../CHANGELOG.md)，发布与验证范围见[正式版发布说明](../docs/RELEASING.md)，数据处理见[隐私与网络说明](../docs/PRIVACY.md)。
