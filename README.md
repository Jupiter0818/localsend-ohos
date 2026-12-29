# LocalSend for HarmonyOS NEXT

基于 **ArkTS / ArkUI + Rust 核心（NAPI-RS）** 构建的原生鸿蒙版 [LocalSend](https://localsend.org/)，用于在局域网内与 Windows、macOS、Linux、Android、iOS 等其他 LocalSend 设备高速、安全地互传文件与文本。

## 界面预览（浅色 / 深色模式）

![LocalSend HarmonyOS NEXT Preview](./docs/screenshots/preview.jpg)

## 核心特性

- **100% 复用官方 Rust 协议核心**：直接复用 `packages/core` 的 LocalSend v2.2 协议栈（HTTP/HTTPS 服务端与客户端、双向 TLS 证书校验、UDP 组播发现与 `/24` 子网扫描）。
- **零拷贝文件传输**：通过鸿蒙 NAPI 与 `RawFd`，从系统文件选择器 / 图库选取的文件与视频直接由 Rust 零拷贝流式传输。
- **鸿蒙原生视觉与 120Hz 高刷动效**：
  - 极简氛围流光背景 + 双层光感玻璃徽章 + 悬浮光感玻璃胶囊底部导航栏（上下全屏沉浸避让状态栏与手势区）
  - 完整自动深浅色模式（跟随系统 / 浅色 / 深色即时切换）与中 / 英双语国际化（i18n）
  - 120Hz 高刷景深页面切换、雷达波纹与弹簧按压反馈、原生半模态面板（`bindSheet`）与居中确认弹窗
- **完整实用功能**：
  - **多类型收发**：支持文件、相册图片/视频、纯文本消息，以及**多文件选择性接收**
  - **网页链接分享（Web Share）**：内置网页下载与网页上传服务，自动生成二维码，对方免装 App 浏览器扫码即可互传
  - **双向系统分享（Share Kit）**：支持从鸿蒙图库 / 文件管理 / 浏览器直接分享拉起发送，也支持在接收记录中一键调起系统分享转发
  - **相册与文件导出**：图片/视频一键存入系统图库（`showAssetsCreationDialog`），任意文件可导出至「文件管理」，接收记录持久化保存
  - **安全与诊断**：双向 PIN 码保护、收藏常用设备、手动添加局域网 IP、本机信息与 SHA-256 证书指纹核对
  - **大文件稳定性与实况窗**：实时传输速率显示、传输中自动防息屏（`setWindowKeepScreenOn`），并已集成鸿蒙实况窗（`LiveViewKit`，配置 AGC 实况窗签名权益后自动生效）

## 项目结构

```text
localsend-ohos/
├── docs/screenshots/          # 应用预览截图
├── ohos/                      # HarmonyOS NEXT (API 12+) Stage Model 工程
│   ├── AppScope/
│   ├── entry/src/main/
│   │   ├── cpp/types/liblocalsend_ohos/   # Rust NAPI TypeScript 类型声明
│   │   ├── resources/rawfile/             # 实况窗胶囊图标资源
│   │   └── ets/
│   │       ├── entryability/              # 沉浸式窗口、深浅色与系统分享入口
│   │       ├── i18n/                      # 中 / 英双语国际化
│   │       ├── model/                     # 数据模型与工具函数
│   │       ├── service/                   # LocalSendEngine、SettingsService、LiveViewService
│   │       └── pages/                     # 接收 / 发送 / 设置与光感玻璃导航壳
│   └── build_rust.sh          # 一键交叉编译 Rust 核心并同步 .so
└── packages/
    ├── core/                  # LocalSend 纯 Rust 协议核心（无 Flutter 依赖）
    └── localsend_ohos/        # napi-ohos 桥接层（编译输出 liblocalsend_ohos.so）
```

## 构建与运行

### 环境要求

- **DevEco Studio**（HarmonyOS NEXT / API 12+ SDK）
- **Rust 工具链**（项目通过 `rust-toolchain.toml` 锁定版本）
- **[`ohrs`](https://github.com/ohos-rs/ohrs)**（用于交叉编译 Rust NAPI `.so`）

### 1. 安装 Rust 与 `ohrs`

```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source "$HOME/.cargo/env"
cargo install ohrs
```

### 2. 编译 Rust 原生核心库

```bash
cd ohos
./build_rust.sh release
```

脚本会自动检测 macOS 下默认的 DevEco Studio NDK 路径（也可通过环境变量 `OHOS_NDK_HOME` 手动指定），安装对应鸿蒙 Rust target，编译生成 `liblocalsend_ohos.so` 并自动复制到 `ohos/entry/libs/arm64-v8a/` 与 `ohos/entry/libs/x86_64/`。

### 3. 在 DevEco Studio 中运行

1. 使用 DevEco Studio 打开 `ohos/` 目录。
2. 等待 `ohpm` 同步依赖完成，在 **File → Project Structure → Signing Configs** 中勾选自动签名。
3. 连接 HarmonyOS NEXT 真机或模拟器，点击 **Run** 运行。
4. 确保手机与局域网内其他 LocalSend 设备处于同一 Wi-Fi 下，即可互相发现并收发文件或文本。

> 也可以直接前往本仓库 [Releases](https://github.com/Jupiter0818/localsend-ohos/releases) 下载未签名 `.hap` / `.app` 包，使用自己的华为开发者证书重签名后安装（无需搭建 Rust 编译环境）。

## 致谢与协议

- 本项目的 Rust 协议核心（`packages/core`）来自开源项目 [LocalSend](https://github.com/localsend/localsend)。
- 本项目遵循 [Apache-2.0 License](./LICENSE) 开源协议。
