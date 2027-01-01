# 正式版签名与公开发布

本文面向项目维护者和贡献者，说明正式版的签名迁移、构建环境、验证方法与分发内容。当前正式版本为 **2.0.0，versionCode 100**。

## 签名身份与升级兼容

GitHub 已发布的 v1.0 APK 使用旧 Android Debug 签名身份。2.0.0 引入独立的正式签名身份，并通过 apksigner signing lineage 连接旧身份与新身份，保留旧版安装的签名兼容路径。

- Android 8 / 8.1（API 26–27）继续验证旧签名，以保持与已发布 v1.0 APK 的签名兼容。
- Android 9 及以上（API 28+）通过签名轮换使用新正式签名。
- 签名时按 oldest signer 在前、新 signer 在后的顺序提供两个身份，并设置 `--rotation-min-sdk-version 28`，使签名轮换从 Android 9 起生效。
- 后续版本保持同一应用 ID，并沿用正式签名身份及其 lineage。旧私钥、新私钥和 lineage 分别备份，以便持续维护升级兼容性。

证书 SHA-256 指纹：

| 身份 | SHA-256 |
| --- | --- |
| v1.0 旧身份 | `C2075B6412F3EA78246A2FFA3DF09E0556799EC3970A75B144CEBB5283A78990` |
| 2.0.0 正式身份 | `17D47C42B1CAE1DCDDCA171FBB9BAE1DE52BBD40EB551B2FCA9FE74DDA515E68` |

## 本地签名准备

需要 PowerShell、可用于 Android build-tools 的 JDK，以及 Android SDK build-tools **36.0.0**。签名脚本默认从 `ANDROID_HOME` 查找 SDK，也可通过 `-AndroidSdk` 指定。

签名脚本使用现有 unsigned release APK、旧 keystore、正式 keystore 和 lineage。私钥、口令及包含凭据的本地配置保存在仓库和分发目录之外。证书与 lineage 可公开；`signing/` 保存公开证书与签名轮换记录。私钥和 lineage 另作备份。

签名前，在当前进程中通过本地凭据工具或安全会话设置以下环境变量，口令保留在进程环境中：

- `MIO_LEGACY_STOREPASS`：旧 keystore 的 store/key 口令。
- `MIO_RELEASE_STOREPASS`：正式 keystore 的 store/key 口令。

脚本将环境变量名称传给 apksigner，实际口令不出现在命令行参数中。各 keystore 内选定私钥的 key 口令须与对应 store 口令相同。运行后可从当前会话清除这两个环境变量。

输出目录必须已存在，输出 APK 必须尚不存在。以下路径和 alias 均为示例占位值，应替换为本机私有材料的位置：

```powershell
./scripts/Sign-Release.ps1 `
    -InputApk 'C:/build/app-release-unsigned.apk' `
    -OutputApk 'C:/dist/Mio-Monitor-2.0.0-ARM64.apk' `
    -AndroidSdk 'C:/Android' `
    -BuildToolsVersion '36.0.0' `
    -LegacyKeystore 'C:/private/legacy.p12' `
    -LegacyAlias 'legacy' `
    -ReleaseKeystore 'C:/private/release.p12' `
    -ReleaseAlias 'release' `
    -LineagePath 'C:/private/release.lineage'
```

脚本在输出目录下创建独立临时目录，先执行 `zipalign -P 16 -f 4`，再签名并关闭 v4 独立签名文件生成。签名及全部校验通过后，文件移动为最终 APK。输入、输出使用不同路径，已有输出文件会保留；临时清理范围为本次创建的文件。

## 发布前验证

`Sign-Release.ps1` 会检查每次工具的退出码，并执行以下验证；其中 API 26–27 验证旧身份的设备兼容路径，API 28 和 API 33 验证新身份的轮换路径：

```powershell
& 'C:/Android/build-tools/36.0.0/zipalign.exe' -c -P 16 4 'C:/dist/Mio-Monitor-2.0.0-ARM64.apk'
& 'C:/Android/build-tools/36.0.0/apksigner.bat' verify --verbose --print-certs 'C:/dist/Mio-Monitor-2.0.0-ARM64.apk'
& 'C:/Android/build-tools/36.0.0/apksigner.bat' verify --verbose --print-certs --min-sdk-version 26 --max-sdk-version 27 'C:/dist/Mio-Monitor-2.0.0-ARM64.apk'
& 'C:/Android/build-tools/36.0.0/apksigner.bat' verify --verbose --print-certs --min-sdk-version 28 --max-sdk-version 28 'C:/dist/Mio-Monitor-2.0.0-ARM64.apk'
& 'C:/Android/build-tools/36.0.0/apksigner.bat' verify --verbose --print-certs --min-sdk-version 33 --max-sdk-version 33 'C:/dist/Mio-Monitor-2.0.0-ARM64.apk'
```

同时核对应用 ID、versionName/versionCode、ARM64 ABI、release 的非 debuggable 状态，以及 APK 的 SHA256。通过散列比较包内 Flutter AOT 与当前 release 构建输出，保存 Flutter 分析和测试、Android 单元测试、Lint、构建、签名及对齐检查的报告与警告记录。

验证范围：2.0.0 已完成自动化构建与测试、APK 对齐和 API 26–27 / 28 / 33 离线签名验证。开发者已在 **Z40 Pro、OPPO A2、OPPO Reno Z、A41 Ultra** 上实测，**均未发现明显问题**。本次实测记录为开发者提供的整体使用反馈。

开发者内部体验对比：内部测试版“v1.5”沿用旧路线继续叠加 UI 优化。与该内部版本相比，2.0 的交互明显更流畅。

`master` 与 `v2.0.0` 标签统一指向整理后的 2.0 发布提交，包含当前文档、截图和开发者实测记录。正式 APK 未重新构建；发行源码归档、`SOURCE-MANIFEST.json` 和 `VALIDATION.json` 保留原构建源码快照 `7d8a88d3134d97a0c757f2e7c319d9b0dbb0d035`（源码树 `ebdab850464afb949a54c03ad4a637d78530f310`）。本次整理只更新文档、截图与提交历史，应用源码和构建文件与该快照一致。附件中的待实测说明反映归档时状态，当前实测反馈以上文为准。

GitHub 自动生成的 `Source code (zip/tar.gz)` 跟随当前标签；核对原 APK 构建源码时，请使用上传附件 `Mio-Monitor-v2.0.0-source.zip` 及其逐文件校验清单。

## 分发内容与网络说明

版本分发内容包括：

- 正式签名 APK、SHA256 和更新说明。
- 与二进制对应的完整 GPL 源码及构建说明。
- `LICENSE`、`NOTICE`、`THIRD_PARTY_NOTICES.md`、字体许可，以及第三方组件和素材的许可与署名。
- `docs/PRIVACY.md` 和公开签名证书、lineage。

被监控服务默认关闭，用户主动开启后，网络可达设备可无需配对、以未加密 TCP 读取设备名称和硬件遥测，mDNS 会广播设备发现信息，适用于可信网络。CSV 由用户主动导出，崩溃日志保存在本机应用目录；隐私说明和更新说明与这些实际行为保持一致。
