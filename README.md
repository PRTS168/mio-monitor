<div align="center">

# Mio 澪 · Mio Monitor

**查看 Android 设备的 CPU、GPU、电池、温度与传感器数据。**

**2.0.0** · Android 8.0+ · ARM64 · Kotlin + Flutter / Prism UI · GPL-3.0

[下载正式版](https://github.com/PRTS168/mio-monitor/releases/tag/v2.0.0) · [更新日志](CHANGELOG.md) · [隐私与网络说明](docs/PRIVACY.md)

</div>

Mio 澪是一款 Android 硬件监控应用。它使用系统接口与可读取的硬件节点采集数据，提供实时概览、趋势图、温度释义、传感器总览、CSV 导出，以及可选的网络设备监控。硬件支持范围取决于设备、系统版本和授权情况。

## 2.0 更新重点

- **界面与导航重构**：采用 Flutter 与 Prism UI，更新玻璃控件、页面转场和弹窗；手机可选浮动 Dock 或贴底导航栏，宽屏使用侧边栏。
- **主题与外观**：集中设置深浅主题、OLED 纯黑、种子色与色彩风格、字体、字号、玻璃细节和导航效果。背景光效提供关闭、柔和、浓郁三档；动态流动独立开关，默认关闭。
- **温度信息与释义**：以最高可读温区、电池温度、系统温控和传感器列表组织信息，显示数据来源，并可展开名称、热状态与冷却档位说明。

CPU / GPU、电池、内存和传感器监控，Root / Shizuku 增强读取、局域网双模式与 CSV 导出在 2.0 中继续提供。完整变化及界面选项调整见 [更新日志](CHANGELOG.md)。

## 下载与安装

当前正式版为 **v2.0.0（versionCode 100）**，支持 **Android 8.0 及以上的 ARM64 设备**。

| 文件 | 用途 |
| :--- | :--- |
| [正式签名 APK](https://github.com/PRTS168/mio-monitor/releases/download/v2.0.0/Mio-Monitor-v2.0.0-arm64.apk) | 下载安装应用 |
| [SHA-256 校验清单](https://github.com/PRTS168/mio-monitor/releases/download/v2.0.0/SHA256SUMS.txt) | 核对下载文件完整性 |
| [对应源码](https://github.com/PRTS168/mio-monitor/releases/download/v2.0.0/Mio-Monitor-v2.0.0-source.zip) | 与正式 APK 对应的源码、依赖许可和构建材料 |
| [完整发布页](https://github.com/PRTS168/mio-monitor/releases/tag/v2.0.0) | 更新说明、完整发行包、验证记录与公开证书 |

安装前可使用系统的 SHA-256 工具，将文件散列与校验清单对应条目比较。Android 覆盖升级需要兼容的包名与签名，并满足版本号要求。v1.0 到当前版本的签名变化和已验证范围见 [正式版签名与发布说明](docs/RELEASING.md)。

开发者实测：**Z40 Pro、OPPO A2、OPPO Reno Z、A41 Ultra，均未发现明显问题**。

开发者内部体验对比：内部测试版“v1.5”沿用旧路线继续叠加 UI 优化。与该内部版本相比，2.0 的交互明显更流畅。

`master` 与 [`v2.0.0` 标签](https://github.com/PRTS168/mio-monitor/tree/v2.0.0)已统一整理为同一发布提交。APK 的原构建源码快照 `7d8a88d3134d97a0c757f2e7c319d9b0dbb0d035` 仍保留在发行页的对应源码归档中；本次文档与截图整理未改动应用代码。

## 界面预览（演示数据）

以下截图由当前 Flutter 组件与内置演示桥接渲染，展示 2.0 界面。读数用于界面预览，实际设备可读取的项目取决于硬件、系统与授权情况。

| 仪表盘 | CPU | GPU |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-dashboard.png" alt="Mio 2.0 仪表盘，演示数据" width="260"> | <img src="docs/screenshots/02-cpu.png" alt="Mio 2.0 CPU 页面，演示数据" width="260"> | <img src="docs/screenshots/03-gpu.png" alt="Mio 2.0 GPU 页面，演示数据" width="260"> |
| 电池 | 温度 | 设置 |
| <img src="docs/screenshots/04-battery.png" alt="Mio 2.0 电池页面，演示数据" width="260"> | <img src="docs/screenshots/05-thermal.png" alt="Mio 2.0 温度页面，演示数据" width="260"> | <img src="docs/screenshots/06-settings.png" alt="Mio 2.0 设置页面，演示数据" width="260"> |

| 主题与外观 | 温度释义展开 |
| :---: | :---: |
| <img src="docs/screenshots/07-appearance.png" alt="Mio 2.0 主题与外观设置，演示数据" width="260"> | <img src="docs/screenshots/08-thermal-details.png" alt="Mio 2.0 温度传感器释义展开，演示数据" width="260"> |

## 功能

- **本机监控**：CPU 核心频率与占用、GPU 负载与频率、内存、电池电压、电流、功率及设备可提供的健康信息。
- **温度与散热状态**：展示系统可读取的热区、HAL 温度和冷却状态。点击条目展开名称与读数的说明；任一释义展开时固定列表顺序，数值继续更新，全部收起后恢复按最新温度排序。
- **外观设置**：深浅主题、种子色与色彩风格、OLED 纯黑、字体、字号、导航和切页效果。背景光效有关闭、柔和、浓郁三档，并可单独开启缓慢流动；减少动效、后台或页面遮挡时限制动态效果。
- **使用引导**：首次成功展示后保存状态；通过返回或下滑关闭也不会在下次启动时重复弹出。可在“设置 → 使用引导”重新查看。
- **数据导出**：由用户主动导出本机快照 CSV，用于排查或自行分析。
- **网络监控**：发现或连接运行 Mio Agent 的设备；也可主动开启本机被监控服务，将硬件遥测提供给其他客户端。

## 数据与授权

硬件采集以只读方式运行，CPU/GPU 频率、充电策略与温控设置由系统管理。应用在本机保存偏好与日志，并按用户操作导出文件。

基础功能可直接使用。Root 和 Shizuku 是可选的增强读取通道，用于访问需要额外权限的硬件节点与系统接口。可读取的项目由系统和厂商实现决定；缺失或不可读取的数据以缺失状态显示，与真实零值区分。

温度名称由系统或驱动提供，例如 `cpu-0-1` 的编号含义取决于设备实现。冷却状态采用驱动定义的档位编号。页面释义说明这些名称与读数的含义，便于观察趋势；节点、精度和更新速度因机型而异。

Agent 默认关闭，开启后使用 mDNS 发现和明文 TCP 传输，连接流程不含配对或客户端身份验证。网络可达的客户端可以读取设备名称和硬件遥测。服务可通过设备的网络接口访问，具体范围由网络和路由配置决定。共享的数据与后台运行方式见 [隐私与网络说明](docs/PRIVACY.md)。

## 源码结构

| 路径 | 职责 |
| :--- | :--- |
| `app/` | Android 原生宿主、硬件采集、Root/Shizuku 读取、遥测、CSV、网络 Agent 与监控端 |
| `mio_ui/lib/bridge/` | Flutter 与 Kotlin 的 MethodChannel / EventChannel 桥接 |
| `mio_ui/lib/state/` | 偏好、实时数据与连接状态 |
| `mio_ui/lib/pages/` | 概览、CPU、GPU、电池、温度、设置和引导页面 |
| `mio_ui/lib/shell/` | 导航与页面切换 |
| `mio_ui/lib/ui/` | 公共组件、背景、字体与触感 |
| `mio_ui/test/`、`app/src/test/` | Flutter 与 JVM 自动测试 |
| `third_party/prism_ui/` | 保留的上游 Prism UI 源码，参考提交 `2c76840` |

UI 使用内嵌 Flutter 模块与 Prism UI 的组件及着色器。导航、部分切页逻辑、图标和外观预览参考了 FlClash，并保留相应来源说明。非 Android 平台的桥接演示数据用于开发预览；Android 原生连接失败会显示错误与重试入口。

模块入口见 [Flutter 模块说明](mio_ui/README.md)。早期 A41Probe 与 Compose 路线的设计和探针记录保留在[历史开发文档](docs/开发文档.md)，其中的旧界面、构建环境与测试范围按当时版本理解。

## 从源码构建

### 构建环境

当前验证使用：

- Flutter **3.50.4** / Dart **3.14.4**。
- JDK **17**，`JAVA_HOME` 指向该 JDK。
- Android SDK Platform **android-36**、Build-Tools **36.0.0**，`ANDROID_HOME` 指向 SDK。
- Gradle **9.5.0**，使用仓库提供的 Gradle Wrapper。

在项目根目录创建 `local.properties`，填入本机 Android SDK 与 Flutter SDK 路径。该文件已由 `.gitignore` 忽略：

```properties
sdk.dir=/path/to/android-sdk
flutter.sdk=/path/to/flutter
```

### 获取依赖与验证

在项目根目录执行。Windows 使用 `gradlew.bat` 替代 `./gradlew`。

```bash
cd mio_ui
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
cd ..
./gradlew :app:testDebugUnitTest :app:lintDebug
```

### 构建 APK

```bash
# 开发测试包
./gradlew :app:assembleDebug -Ptarget-platform=android-arm64

# Release 构建，随后按发布流程签名与校验
./gradlew :app:assembleRelease -Ptarget-platform=android-arm64
```

APK 位于 `app/build/outputs/apk/` 对应变体目录，签名信息可用 `apksigner verify` 查看。`android-arm64` 对应 ARM64 设备；其他架构可使用相应目标参数构建和验证。

发布流程包括版本信息、Release 调试属性、签名及证书连续性、ABI、ZIP 对齐、依赖与许可文件和产物散列检查。签名私钥及口令在仓库外管理，构建记录与发布产物对应保存。验证范围包含静态分析、自动测试和包检查；各机型的观感、帧率与功耗以相应实测记录为准。

签名配置、本地签名脚本及完整发布步骤见 [正式版签名与发布说明](docs/RELEASING.md)。

## 问题反馈

问题反馈可包含应用版本、设备型号、Android 版本、复现步骤及授权档位。相关 CSV 或崩溃日志有助于定位问题；公开分享时，可先移除其中与问题无关的设备名称、网络地址、文件路径和个人信息。

## 开源许可与致谢

项目组合代码采用 **GNU General Public License v3.0**，见 [LICENSE](LICENSE)、[NOTICE](NOTICE) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。第三方库、字体和美术素材保留各自声明及适用许可。

- 原 Mio Monitor 采集与工具代码保留原始 MIT 版权声明。
- Prism UI 及参考移植的 FlClash 代码保留 GPL 许可及来源说明。
- 内置字体的许可证随 `mio_ui/assets/licenses/` 分发。
- 角色“澪（Mio）”素材的权利声明见项目现有通知文件。
