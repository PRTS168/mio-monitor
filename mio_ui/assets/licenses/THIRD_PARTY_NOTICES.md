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
- **Flutter Framework 3.50.4**：Copyright 2014 The Flutter Authors，**BSD 3-Clause License**（https://flutter.dev）
- **Flutter Engine**：Copyright 2013 The Flutter Authors，**BSD 3-Clause License**
- **Dart SDK 3.14.4**：Copyright 2012, the Dart project authors，**BSD 3-Clause License**
- **`collection` 1.19.1**：Copyright 2015, the Dart project authors，**BSD 3-Clause License**
- **`path_parsing` 1.1.0**：Copyright (c) 2018 Dan Field，**MIT License**，完整原文如下。

Copyright (c) 2018 Dan Field

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## 4. Kotlin 与 AndroidX / Shizuku
- **Kotlin Stdlib / kotlinx.coroutines**：Copyright JetBrains s.r.o.，**Apache License 2.0**
- **AndroidX (core-ktx, activity, lifecycle-runtime-ktx, annotation)**：Copyright The Android Open Source Project，**Apache License 2.0**
- **Shizuku API (`dev.rikka.shizuku:api`, `dev.rikka.shizuku:provider`)**：Copyright Rikka，**Apache License 2.0**
- **JUnit 4（仅测试依赖）**：**Eclipse Public License 1.0 (EPL-1.0)**

## 5. 角色美术素材
`mio_ui/assets/art/` 中的 10 个角色立绘与表情差分文件，与原 Mio Monitor 公开 `v1.0` 项目 `app/src/main/res/drawable-nodpi/` 内的同名文件逐一内容相同，未作修改。原项目采用 MIT License，版权声明为 `Copyright (c) 2026 A41 Probe Authors`；上述素材保留该版权声明与 MIT 许可，MIT 完整原文见根目录 `NOTICE` 和随包的 `NOTICE.txt`。

## 6. 内置字体

以下字体遵循 **SIL Open Font License 1.1**，完整版权声明、保留字体名称和许可正文随包附于 `mio_ui/assets/licenses/FONTS-OFL.txt`，并可在应用内“开源许可”页面阅读：

- **Noto Sans SC**：Copyright 2014-2021 Adobe，保留字体名称 `Source`。
- **Noto Serif SC**：Copyright 2012 Google Inc. All Rights Reserved.
- **LXGW WenKai**：Copyright 2021-2026 LXGW；Copyright 2020 The Klee Project Authors；保留名称和附加许可见随附原文。
- **JetBrains Mono**：Copyright 2020 The JetBrains Mono Project Authors。

## 7. 随附完整许可正文与来源

- `mio_ui/assets/licenses/APACHE-2.0.txt`：Apache License 2.0 完整原文，适用于上述 Apache-2.0 组件。原文逐字节复制自锁定测试依赖 `fake_async` 1.3.3 的 `LICENSE`；组件版权声明分别保留在本文件、源文件头部及上游 `NOTICE` 中。
- `mio_ui/assets/licenses/BSD-3-Clause.txt`：依次包含 Flutter Framework 3.50.4、Flutter Engine `9cd60c2018612c4602571f959abc20236181c996`、Dart SDK 3.14.4 和 `collection` 1.19.1 各自 `LICENSE` 的完整原文。Flutter Engine 文本同时保留 `ink_sparkle.frag` 所用 Flutter 版权与 BSD 条款。
- 本节正文取自本次构建使用的 Flutter SDK 及 `pubspec.lock` 对应本机依赖缓存；未更改原许可内容。`path_parsing` 1.1.0 的 MIT 原文见第 3 节。
- 应用内“开源许可”页面同时加载上述 Apache、BSD、项目 GPL、第三方声明和字体 OFL 正文。
