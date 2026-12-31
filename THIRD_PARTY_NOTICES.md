# 第三方开源组件声明（Third-Party Notices）

Mio Monitor 在 GPLv3 下开源分发。以下第三方组件分别遵循其自身的开源许可证，其版权声明与许可条款在此完整保留。

## 1. prism_ui（FlClash 官方 UI 库）
- 来源：https://github.com/chen08209/prism_ui
- 版本 / Commit：`0.2.0` / `2c768406144cf0bb04658139f574d0734b82a856`
- 许可证：**GNU General Public License v3.0**
- 使用方式：原封不动 vendor 于 `third_party/prism_ui`，未修改任何库内源码。

`prism_ui` 内含以下经其作者改写并注明各自许可证的子组件（依据其官方 `NOTICE` 文件原文）：

- **`lib/hct/`**：`material_color_utilities`
  - Copyright 2021 Google LLC
  - 许可证：Apache License 2.0
- **`lib/shapes/`**：`material_new_shapes`
  - Copyright (c) 2025 Agbama Gifted
  - 许可证：MIT License
- **`lib/sliver_list/`**：`super_sliver_list`
  - Copyright (c) 2024 Matej Knopp, Superlist and the contributors
  - 许可证：MIT License
- **`lib/navigator_resizable.dart`**：`navigator_resizable`
  - Copyright (c) 2024 Daichi Fujita
  - 许可证：MIT License
- **`shaders/ink_sparkle.frag`**：来自 Flutter 引擎/框架的墨水涟漪着色器
  - Copyright 2013 The Flutter Authors
  - 许可证：BSD 3-Clause License
- **`shaders/liquid_glass.frag`**：Prism UI / FlClash 原创液态玻璃折射着色器
  - 许可证：GNU General Public License v3.0

### MIT License（适用于 `material_new_shapes`、`super_sliver_list`、`navigator_resizable`）

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## 2. FlClash
- 来源：https://github.com/chen08209/FlClash
- 参考 Commit：`dcb0388b5d58a5a4adf53975d001c10ed9980fc7`
- 许可证：**GNU General Public License v3.0**
- 说明：壳层三态导航切换机制、`_FadeTabPage` / `FadeSnapshotPainter` 切页快照动画管线、`AppGlyphs` 矢量图标字形、以及主题外观设置页的微缩手机预览（`MiniScreen` / `MiniSplitScreen` / `_MiniScreenPainter` / `PreviewChoiceGroup` / `InfoSection`）参考并移植自该项目（对应文件头部均已保留出处注释）。

## 3. Flutter SDK 与 Dart 官方 Packages
- **Flutter Framework**：Copyright 2013 The Flutter Authors，**BSD 3-Clause License**（https://flutter.dev）
- **`collection`**：Copyright 2015 The Dart Authors，**BSD 3-Clause License**
- **`path_parsing`**：Copyright 2017 The Chromium Authors / Dart Authors，**BSD 3-Clause License**

## 4. Kotlin 与 AndroidX / Shizuku
- **Kotlin Stdlib / kotlinx.coroutines**：Copyright JetBrains s.r.o.，**Apache License 2.0**
- **AndroidX (core-ktx, activity, lifecycle-runtime-ktx, annotation)**：Copyright The Android Open Source Project，**Apache License 2.0**
- **Shizuku API (`dev.rikka.shizuku:api`, `dev.rikka.shizuku:provider`)**：Copyright Rikka，**Apache License 2.0**
- **JUnit 4（仅测试依赖）**：**Eclipse Public License 1.0 (EPL-1.0)**

## 5. 角色美术素材
角色「澪（Mio）」立绘与表情差分为原 Mio Monitor 项目的原创美术素材，遵循原项目约定使用，保留原作者 `A41 Probe Authors` 相关权利声明。
