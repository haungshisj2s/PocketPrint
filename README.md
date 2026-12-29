# 口袋打印 · PocketPrint

用口袋热敏打印机打印本地文档、照片、自定义文本和分格打印。独立社区项目，与厂商无隶属关系。

**iOS / Android 0.3.0 测试版**。Android 使用 Kotlin + Jetpack Compose，iOS 使用 Swift + SwiftUI。两端独立完成排版、预览和数据分块，沿用原有蓝牙连接及设备绑定。目标设备为讯飞 XFPT01（384 点宽、ESC/POS 光栅）。之前版本测试过 iPhone 17 Pro、红米 K80 Pro。新版本的真机重连耗时及连续打印仍待验证。

## 适配与测试

| 项目 | 说明 |
| --- | --- |
| 已适配打印机 | 讯飞口袋打印机 |
| 已测试机型 | iPhone 17 Pro、红米 K80 Pro |

其他打印机型号、手机机型与固件版本的兼容性仍在验证中。

## 预览与下载

以下演示和截图来自旧版，供迁移对照。界面演示（10.8 秒高清版见 [GitHub MP4](https://github.com/haungshisj2s/PocketPrint/releases/download/v0.1.6/PocketPrint-0.1.6-demo.mp4) ｜ [Gitee MP4](https://gitee.com/huangshishangjiang/PocketPrint/releases/download/v0.1.6/PocketPrint-0.1.6-demo.mp4)）：

![口袋打印演示](assets/demo.gif)

| 首页 | 自定义文本 | 分格打印 |
| --- | --- | --- |
| ![首页](assets/home.png) | ![自定义文本](assets/text.png) | ![分格打印](assets/grid.png) |

以下为双原生预发布版，蓝牙连接和实际出纸仍需真机验证。安装包与校验值见 [GitHub v0.3.0 Release](https://github.com/haungshisj2s/PocketPrint/releases/tag/v0.3.0) ｜ [Gitee v0.3.0 Release](https://gitee.com/huangshishangjiang/PocketPrint/releases/tag/v0.3.0)：

| 平台 | GitHub | Gitee 镜像 | 说明 |
| --- | --- | --- | --- |
| Android 8.0+ | [PocketLabel-0.3.0.apk](https://github.com/haungshisj2s/PocketPrint/releases/download/v0.3.0/PocketLabel-0.3.0.apk) | [下载](https://gitee.com/huangshishangjiang/PocketPrint/releases/download/v0.3.0/PocketLabel-0.3.0.apk) | Debug 签名，可直接安装 |
| iOS | [PocketLabel-unsigned-0.3.0.ipa](https://github.com/haungshisj2s/PocketPrint/releases/download/v0.3.0/PocketLabel-unsigned-0.3.0.ipa) · [PocketLabel-iPhone-0.3.0.zip](https://github.com/haungshisj2s/PocketPrint/releases/download/v0.3.0/PocketLabel-iPhone-0.3.0.zip) | [ipa](https://gitee.com/huangshishangjiang/PocketPrint/releases/download/v0.3.0/PocketLabel-unsigned-0.3.0.ipa) · [zip](https://gitee.com/huangshishangjiang/PocketPrint/releases/download/v0.3.0/PocketLabel-iPhone-0.3.0.zip) | 未签名，仅用于构建检查或自行签名；普通 iPhone 安装需 TestFlight 或自签 |
| 校验 | [SHA256SUMS-0.3.0.txt](https://github.com/haungshisj2s/PocketPrint/releases/download/v0.3.0/SHA256SUMS-0.3.0.txt) | [下载](https://gitee.com/huangshishangjiang/PocketPrint/releases/download/v0.3.0/SHA256SUMS-0.3.0.txt) | 上述文件的 SHA-256 |

双平台仓库：[GitHub · haungshisj2s/PocketPrint](https://github.com/haungshisj2s/PocketPrint) ｜ [Gitee · huangshishangjiang/PocketPrint](https://gitee.com/huangshishangjiang/PocketPrint)

## 首页

应用显示名为「口袋打印」。保留原应用标识 org.pocketlabel.app，便于沿用签名与升级；工程目录已更名为 PocketPoint，安装包仍使用 PocketLabel 前缀。

- 文档打印可选 PDF 或 Word。
- 照片打印可从系统相册或文件选择器导入本地图片。
- 打印模板默认打开「自定义文本」。支持输入或粘贴最多 3000 个字符，调节字号、靠左、居中或靠右，自动换行，每 20 行分一页。切换到「分格打印」可设置每行 1–8 枚、任意行数（默认 5 行），逐格编辑文字与样式，或多选批量设置。
- 右上角打开设备管理，可改名、查看蓝牙名称、系统设备标识和上次连接时间。测试连接只检查可写接口，不走纸。首页设备卡可直接重连。

## 第一次打印

装好连续热敏纸并关上纸仓。打开打印机，点首页「添加打印机」，允许蓝牙权限，在列表中选择自己的设备。验证 FF00 下的 FF02 支持带响应写入后，应用会在本机保存绑定。首次绑定请确认附近只有自己的打印机开启。绑定仅用于识别设备，不提供身份认证。

1. 打开「打印模板」中的「分格打印」。默认 2 列 × 5 行，前两格预填 `M3×6`、`M3×8`。「每行枚数」可设 1–8，「行数」可设任意正整数（默认 5；单批受 4096 点走纸与 1000 格上限约束），可用加减按钮或输入框调整，改尺寸时已填内容按格序保留。整行没有标签文字、也不需要印出空白格边框时自动跳过，不占走纸。
2. 「打印边框」开关控制是否印出边框；点「边框风格」展开单选，提供裁切虚线、细实线、粗实线、双线框、点线框、圆角框、四角定位、无边框 8 种，选择后应用到全部格。也可逐格在下方覆盖边框风格。裁切虚线/无边框的空白格不印出，其余风格会为空白格印出边框。
3. 点任意单元格，在下方编辑本格文字（最多 32 字）与独立样式：字号 8–100 px、字符间距 0–16 px、对齐（靠左/居中/靠右）、浓度（轻/适中/浓）、笔画（粗体/细体）、边框、排列（横排/竖排）、旋转（0°/90°/180°/270°）。文字超宽时先等比缩小字号，仍放不下再 XY 等比缩放，不会横向压扁。
4. 点「多选」后勾选多个单元格，改样式即批量生效，文字可点「批量填入选中格」统一填入；另有「全选」「取消」「示例」「螺丝套装」「清空」。螺丝套装含 21 种螺丝和 3 种螺母，行数调到 12 可全部容纳。
5. 顶部额外留白与底部送纸各 0–20 mm（默认 0 mm / 10 mm，所有打印类型共用）；分格打印的浓度按格独立生效，全局浓度此时隐藏。软件对黑色像素做腐蚀、原样保留或膨胀，没有调节打印头热量，细笔画可能在轻档消失，请检查预览。整批只在末尾送纸一次，打印头到撕纸口的纸段无法通过软件消除。
6. 查看预计走纸长度，点「连接并打印」再确认，允许蓝牙权限。旧版 Android 扫描可能需要定位权限及开启定位。保持在前台直到完成。已发送只表示蓝牙写入完成。异常后请先检查纸面，避免重复打印。

无账号、云服务或埋点，标签在本地生成，未实现草稿持久化，关闭前请自行保留原文。

## 照片和文件

在顶部选择照片、PDF 或 Word，点选择文件，检查黑白预览与走纸长度，确认后只打印当前页。打印多页时逐页选择并确认。切换模式会清空当前导入文件。顶部额外留白默认 0 mm，底部送纸默认 10 mm（便于纸张完全送出出纸口），两者均可按页调整 0–20 mm。

- 照片支持系统原生解码器支持的 JPG、PNG 等图片，单个文件最多 25 MB。默认网点模式保留灰阶层次，扫描件可切换黑白文字。图像等比例适配 384 点宽、3600 点高以内，超长图会缩小。
- PDF 使用 iOS Core Graphics 或 Android PdfRenderer 在本地逐页绘制。请选择未加密、本机可读取的文件。页面缩小到约 48 mm 宽后小字可能难以辨认，请检查预览。原文件页边距保留。
- Word 支持未加密 DOCX，正文和表格单元格文字按顺序重排，每页 20 行，字号 16–48 px。源文件最多 25 MB，正文 XML 最多 8 MB，正文最多 6 万字符。未还原图片、表格布局、页眉页脚或原始分页。请将旧版 DOC 或有版式需求的文档导出为 PDF 再打印。
- 文件只在本机处理，不上传。照片和 PDF 的深浅通过灰度阈值调节。Word 与分格打印调节笔画粗细。PDF 默认使用黑白文字模式。

## 构建

两端应用均不打包 web 目录，无需服务器或 JavaScript 运行环境。web/ 保留原版页面与算法，便于对照回归。覆盖升级需使用与旧版一致的应用标识和签名。

### Android 8.0 及以上

安装 JDK 17、Android SDK 35 和 Build Tools 34.0.0，设置 ANDROID_HOME，或用 Android Studio 打开 android 目录。首次构建需访问 Gradle、Google 和 Maven Central。

    cd android
    ./gradlew assembleDebug

产物位于 android/app/build/outputs/apk/debug/PocketLabel-0.3.0.apk。对外发行时更换 applicationId 并使用自己的发布密钥签署 Release，保管好密钥，不要提交到仓库。

### iPhone · iOS 15 及以上

在 Mac 使用 Xcode 打开 ios/PocketLabel.xcodeproj。在 PocketLabel 目标的 Signing & Capabilities 中选择自己的 Team，设置唯一 Bundle Identifier，连接 iPhone 后运行。对外测试可用有分发权限的开发者账号通过 Archive 和 TestFlight 分发。

    ./ios/build-unsigned.sh

生成 dist/PocketLabel-unsigned-0.3.0.ipa 和隔空投送用的 PocketLabel-iPhone-0.3.0.zip，仅用于构建检查或后续签名。未签名文件无法直接安装到普通 iPhone。

## 实现和验证

- 两端分别由 Native.kt / Native.swift 管理页面、编辑和确认，Render.kt / Render.swift 负责排版，Raster.kt / Raster.swift 实现光栅和分块，Word.kt / Word.swift 读取 DOCX。分格打印每格在复用的 384 点宽离屏画布上独立绘制、独立光栅化，再按字节对齐合成到整页位图，避免逐格浓度串扰。384 点宽，每毫米按 8 点估算，每行 48 字节，高位在左，黑色为 1。每块最多 240 行。头部为 1D 76 30 00 30 00 加两字节小端高度。
- ios/App.swift 使用 CoreBluetooth，Android 使用 BluetoothGatt。两端验证 FF00 / FF02 后顺序写入，等待写回调。未解析 FF03 的缺纸状态，写入中断不自动重发。
- 原生测试在 Android 目录执行 `./gradlew testDebugUnitTest`。iOS 启动模拟器后在仓库根目录执行 `./tests/ios.sh`，多台模拟器时可指定 SIMULATOR_ID。两套测试均与 tests/fixtures 下的原版输出逐字节比对，覆盖文字、网点、黑白三种模式及三档浓度。只有基准变更时才需执行 `node tests/reference.cjs` 重新生成样本。
- 旧版回归测试使用 Node.js 20 或更高版本执行 `node --test tests/*.test.js`。提交兼容性反馈时请附手机系统、打印机型号、设置、是否截断和实测留白，隐去地址与序列号。
- 建议实机按两枚、跨块多行、整套的顺序验证，每次先检查纸面。测试拒绝授权、蓝牙关闭和中途断连，确认不会自动重复打印。

## 许可

应用源码采用 MIT 许可。原生 DOCX 解压使用 Android ZipFile 和 iOS zlib。旧版测试基准使用 fflate 0.8.2（MIT），见 web/vendor/fflate-LICENSE.txt。Gradle Wrapper 由 Gradle 项目提供，遵循 Apache License 2.0，见 android/gradle/LICENSE-2.0.txt。

## 版本化打包

以上文件名以当前版本为例。构建前更新 iOS 的 MARKETING_VERSION 和 CURRENT_PROJECT_VERSION，Android 的 versionName 和 versionCode。构建脚本自动读取对应版本。执行 ./package-source.sh 可将 Git 暂存区打包为同时标有 iOS 和 Android 版本的源码 ZIP。相同版本重新打包会覆盖同名产物。

### 0.3.0 设备管理与连接诊断

- iOS 保存系统外设 UUID，Android 保存蓝牙设备地址。通过 UserDefaults 或 SharedPreferences 在本机保存一台设备。改名只影响本应用。解除绑定会清除设备资料并断开本次连接，不更改系统配对或厂商账号。
- 首次扫描同时查找 AF30 与 FF00 广播，3 秒后扩大扫描范围，按蓝牙名称、广播服务或已绑定标识筛选。iOS 也查询系统已连接的设备。选择设备后验证 FF02 写入属性，不再向任意可写特征发送打印数据。
- 已绑定设备优先直接连接，5 秒未连上时转入扫描。重连只接受原标识。换机、重装或蓝牙地址变化后如无法找到原设备，请解除绑定再添加。不要在两个应用中同时发送打印任务。
- 连接在测试和打印后保留，空闲默认 5 分钟，可选 1、5、15 或 30 分钟。系统挂起应用时计时可能推迟。使用其他打印软件前可手动断开。连接测试只表明打印接口可用，不能确认纸仓、电量或出纸状态。
- 实机验证建议依次测试首次选择、重启应用后重连、连续两次打印、空闲断开和手动解绑。记录从点击到可写的耗时。打印中断时先检查纸面，不自动重试。
- 旧版可选界面测试使用本地 Playwright 和 Chrome，在仓库根目录执行 node tests/printer-ui.cjs。测试用模拟桥接事件验证设备选择与解绑，不访问真实蓝牙。


## 支持项目

如果喜欢这个项目，请点击 **Star** 支持一下：[GitHub · haungshisj2s/PocketPrint](https://github.com/haungshisj2s/PocketPrint) ｜ [Gitee · huangshishangjiang/PocketPrint](https://gitee.com/huangshishangjiang/PocketPrint)。也欢迎提交 Issue 分享打印机型号、手机系统与实机兼容性反馈。
