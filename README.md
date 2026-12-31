<div align="center">

# Mio 澪 · Mio Monitor

**实时读懂手机的 CPU、GPU、电池与温度。**

纯只读 · 不写系统节点 · 免 root 可用 · 读不到的数据如实显示

<br/>

![Version](https://img.shields.io/badge/version-v2.0.0-007AFF)
![Android](https://img.shields.io/badge/Android-8.0%2B-3DDC84?logo=android&logoColor=white)
![UI](https://img.shields.io/badge/UI-Flutter%203.50.4%20%2B%20Prism%20UI-007AFF?logo=flutter&logoColor=white)
![LiquidGlass](https://img.shields.io/badge/%E6%B6%B2%E6%80%81%E7%8E%BB%E7%92%83-prism__ui%20Shader-8E7CC3)
![Readonly](https://img.shields.io/badge/%E5%8F%AA%E8%AF%BB-%E4%B8%8D%E5%86%99%E7%B3%BB%E7%BB%9F%E8%8A%82%E7%82%B9-orange)
![License](https://img.shields.io/badge/License-GPL--3.0-blue)

</div>

---

Mio 澪 是一款安卓硬件参数与性能监控应用。它把设备能够读到的硬件信息尽可能完整、准确地呈现出来：CPU 每核频率与占用、GPU 负载与频率、电池电压电流功率与健康度、数十路热区温度与散热档位、内存与全量传感器，并支持局域网内监控其它设备（被监控端 Agent）与 CSV 数据导出。

本分支（`refactor/flclash-ui`）对界面进行了**底层重构**：摒弃原先的 Jetpack Compose 仿制方案，改为**内嵌 Flutter 3.50.4 模块 + 原封不动运行 FlClash 同款原版 `prism_ui` 库**，完整使用其全部原生组件、真实液态玻璃着色器（`liquid_glass.frag`）与全部原生弹簧/按压/切页/展开/弹窗/菜单/Sheet 动效；壳层三态导航、切页机制与主题外观页结构亦与 FlClash 保持一致。

---

## 三条基本原则

**只读。** 不写任何系统节点，不修改任何硬件设置，不申请与功能无关的权限。它只读取，不干预。

**免 root 可用。** 安装后即可读取电量、内存、传感器以及多数机型的 CPU 频率与占用。安装 Shizuku（非 root，一次性授权）或授予 Root 后，热区温度、CPU 占用、充电器输入侧电压电流与调度节点进一步开放。

**读不到的如实显示。** 无法读取的项显示「—」并说明原因与授权入口，不使用 0 代替。监控工具的价值建立在数据可信之上，这一条不作妥协。

---

## 架构总览

```
┌──────────────────────────────────────────────────────────────┐
│  app/  Android 原生宿主（Kotlin, FlutterActivity）              │
│  ├─ MainActivity.kt        注册 MioBridge，承载 Flutter 引擎     │
│  ├─ data/SnapshotCollector / Readers / Models               │
│  │                         原有只读硬件采集（Root/Shizuku 增强）│
│  ├─ data/TelemetryEngine   1s 周期采集与 60 点历史环形缓冲      │
│  ├─ data/BridgeCodec       原生数据 → 标准 Map 序列化契约       │
│  ├─ data/MioBridge         MethodChannel + EventChannel 桥接    │
│  └─ data/CsvExporter       本地 CSV 导出                      │
└───────────────────────┬──────────────────────────────────────┘
                        │ MethodChannel: com.a41probe.monitor/native
                        │ EventChannel : com.a41probe.monitor/events
┌───────────────────────▼──────────────────────────────────────┐
│  mio_ui/  Flutter 3.50.4 Module（纯 prism_ui 组件，无 Material）│
│  ├─ app.dart / main.dart   PrismApp 入口、主题映射、ViewScope   │
│  ├─ bridge/mio_bridge.dart 原生桥客户端 + 桌面/测试演示数据引擎   │
│  ├─ state/mio_store.dart   全局响应式状态中心（ChangeNotifier） │
│  ├─ shell/mio_shell.dart   FlClash 三态导航 + Fade/Slide 切页管线│
│  │                         （_FadeTabPage / FadeSnapshotPainter）│
│  └─ pages/                 概览 / 性能 / 电池 / 温度 / 设置       │
│     ├─ theme_page.dart     外观页（1:1 移植 FlClash 微缩预览）    │
│     ├─ theme/              MiniScreen 画笔 / PreviewChoiceGroup │
│     ├─ sensors_page.dart   全量系统传感器实时数值               │
│     ├─ remote_device_page.dart  远端设备详情                    │
│     └─ about_page.dart     关于、硬件参数与许可证全文           │
└──────────────────────────────────────────────────────────────┘

third_party/prism_ui/   原封不动 vendor 的 FlClash 官方 prism_ui 源码
                        (commit 2c76840，含 liquid_glass.frag 与 ink_sparkle.frag)
```

---

## 原生动效与组件对应清单

| 交互场景 | 使用的原版 `prism_ui` / FlClash 机制 |
| :--- | :--- |
| 底部导航 / 宽屏侧栏 | `NavigationDock`（液态玻璃浮动胶囊，毛玻璃折射）/ `NavigationBar`（贴底）/ `NavigationSidebar`，三态 `floatingBar` 切换；`BarItemPresence` 图标形变过渡；`BottomInsetScope` 自动避让 |
| 标签页切换 | FlClash `_MioPageViewHost` 三态页宿主：非相邻跳页虚拟槽位交换、`fade`（`fadeTabDuration`/`fadeTabCurve` + `_FadeTabPage`/`SnapshotWidget` 消除残影与玻璃重捕获）与 `slide`（`kTabScrollDuration`）两种模式，`KeepScope`/`TickerMode` 保活 |
| 下拉刷新 | `RefreshScrollView` 原生阻尼回弹刷新头 |
| 列表与分组 | `SectionsView` / `generateSection` / `generateGroup` / `ListHeader`，`ItemPositionProvider` 首尾圆角自适应合并，按压 `PressSurface` 原生回弹 |
| 二级页面展开 | `MioListItem.open` 使用 `OpenContainer` 卡片原位放大展开 + 共享轴转场；宽屏自动切换 `showNestedExtend`；返回手势右滑跟手 |
| 底部动作面板 | `showSnapSheet` 原生分段吸附抽屉（磁吸档位、拖拽跟手、背景毛玻璃） |
| 弹窗与确认框 | `showFloatingDialog` + `InputDialog` 浮起式圆角对话框（背景失焦模糊与弹簧缩放） |
| 长按 / 溢出菜单 | `ContextMenuRegion`、`AppBarActionButton`（`IconButtonData.menuItems`）液态玻璃锚点菜单（图标弹性展开、分组标题、勾选态） |
| 消息提示 | `BannerHost` 悬浮玻璃横幅（自动叠放、滑入弹簧曲线） |
| 控件 | `Switch`（原生果冻拨杆）、`Slider`（拖动气泡 label + 形变轨道 + `onChangeEnd`）、`SegmentedControl`（胶囊滑块）、`Checkbox`（圆形勾绘） |
| 图表与指标 | `LineChart`（实时曲线插值动画）、`ProportionBar`（簇负载比例条宽度动画）、`LinearProgressIndicator`（不定态流光加载） |
| 主题与外观 | FlClash 原版 `MiniScreen` 微缩手机（点击其 Dock 可直接试玩切页动效）、`MiniSplitScreen` 深浅斜切缩略图、`PreviewChoiceGroup` 缩略图选择器、色板圆点勾选回弹与 HSV 自定义调色、文字缩放 `AnimatedSize` 实时预览；`ColorScheme.fromSeed` + `ColorStyle` 四种调色风格 + OLED 纯黑 |

---

## 构建说明

### 前置环境
- **Flutter SDK**：`3.50.4`（stable，含 Dart 3.14+）
- **JDK**：17（`JAVA_HOME` 指向 JDK 17 根目录）
- **Android SDK**：Platform `android-36`、Build-Tools `36.0.0`（`ANDROID_HOME` 指向 SDK 根目录）
- **Gradle**：9.5.0（仓库 wrapper 已配置）

在根目录创建 `local.properties`（已被 `.gitignore` 忽略）：

```properties
sdk.dir=C:\\Android
flutter.sdk=E:\\flutter-sdk\\flutter
```

### 编译步骤

```bash
# 1. 拉取 Flutter 模块依赖（确保生成 mio_ui/.android 包装器）
cd mio_ui
flutter pub get
cd ..

# 2. 编译 Debug APK（默认全 ABI；只打 arm64 可加 -Ptarget-platform=android-arm64）
./gradlew :app:assembleDebug -Ptarget-platform=android-arm64

# 3. 静态检查与单元测试
cd mio_ui
flutter analyze
flutter test
```

产物位置：`app/build/outputs/apk/debug/app-debug.apk`。

> 真机构建建议：日常手机（2018 年后机型基本均为 ARM64）建议显式加 `-Ptarget-platform=android-arm64` 打包，APK 更精简、合并原生库更快（32 位 Debug 版 `libflutter.so` 未压缩单库超过 350MB，全 ABI 合并对磁盘空间和内存要求更高）。

> 网络受限环境提示：`io.flutter:*` 引擎构件不在 Maven Central，而由 Flutter 官方 Maven 仓库（`https://download.flutter.io`）分发；若跨境下载缓慢或断流，可将仓库声明替换为腾讯云镜像 `https://mirrors.cloud.tencent.com/flutter/download.flutter.io`（配在 `settings.gradle` 与 Flutter module 生成的 `:flutter` 仓库中，或在 Gradle `init.d` 脚本中统一注入镜像仓库）。

> Web 预览兼容性说明：原版 `prism_ui` 只针对原生移动端维护，其 `lib/liquid_glass.dart` 调用 `ui.SceneBuilder.pushClipRSuperellipse(_outline)` 在 Flutter Web SDK 中缺少 `required` 参数 `clipBehavior`。**仓库内 `third_party/prism_ui` 保持原版一行不改**（Android APK 直接编译原版即可通过）；若需在浏览器里预览，可在仓库目录之外复制一份 `prism_ui` 并将该行补为 `builder.pushClipRSuperellipse(_outline, clipBehavior: ui.Clip.antiAlias);` 供 Web 工程引用。

> 桌面/Web 预览：`MioNativeBridge` 在非 Android 平台会自动切换到内置的 `MioDemoEngine` 动态演示数据源（每秒生成拟真 CPU/GPU/温度/电池曲线、在线/离线远端设备与传感器数据），因此可以直接在 Edge 浏览器或桌面端运行预览全部动画效果，无需 Android 真机。

---

## 开源许可与致谢

本项目整体采用 **GNU General Public License v3.0** 开源（见根目录 `LICENSE`、`NOTICE` 与 `THIRD_PARTY_NOTICES.md`）：
- 原 Mio Monitor（`b80123a`）中采用 MIT 许可的硬件采集与工具代码保留原始版权声明 `Copyright (c) 2026 A41 Probe Authors`。
- 内嵌 `third_party/prism_ui` 为未修改原版第三方库（GPL-3.0，`2c76840`）。
- 壳层切页机制、`AppGlyphs` 及外观页微缩预览组件移植自 FlClash（GPL-3.0，`dcb0388`）。
- 角色「澪（Mio）」立绘为原项目美术素材，版权保留归原作者所有。
