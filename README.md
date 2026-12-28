# LocalSend for HarmonyOS NEXT

基于 **ArkTS / ArkUI + Rust 核心（NAPI-RS）** 构建的原生鸿蒙版 [LocalSend](https://localsend.org/)，用于在局域网内与 Windows、macOS、Linux、Android、iOS 等其他 LocalSend 设备高速、安全地互传文件与文本。

## 核心特性

- **100% 复用官方 Rust 协议核心**：直接复用 `packages/core` 的 LocalSend v2.2 协议栈（HTTP/HTTPS 服务端与客户端、双向 TLS 证书校验、UDP 组播发现与 `/24` 子网扫描）。
- **零拷贝文件传输**：通过鸿蒙 NAPI 与 `RawFd`，从系统文件选择器 / 图库选取的文件与视频直接由 Rust 零拷贝流式传输。
- **鸿蒙原生视觉体验**：
  - 悬浮光感玻璃胶囊底部导航栏（`BlurStyle` 实时折射 + 沉浸式手势区避让）
  - 完整自动深浅色模式（支持跟随系统 / 浅色 / 深色即时切换）
  - 原生系统 `SymbolGlyph` 图标、分组卡片、半模态面板（`bindSheet`）与居中确认弹窗
- **实用功能完整覆盖**：
  - 接收与发送文件、相册图片/视频、纯文本消息
  - 快速保存（免确认自动接收）与导出文件至鸿蒙「文件管理」
  - 双向 PIN 码安全保护（接收端设置 PIN / 发送端自动弹窗输入 PIN）
  - 收藏常用设备与手动添加局域网 IP（应对屏蔽组播的路由器环境）
  - 接入鸿蒙系统分享菜单（Share Kit），可从相册或文件管理直接分享发送

## 项目结构

```text
localsend-ohos/
├── ohos/                      # HarmonyOS NEXT (API 12+) Stage Model 工程
│   ├── AppScope/
│   ├── entry/src/main/
│   │   ├── cpp/types/liblocalsend_ohos/   # Rust NAPI TypeScript 类型声明
│   │   └── ets/
│   │       ├── entryability/              # 沉浸式窗口、深浅色与系统分享入口
│   │       ├── model/                     # 数据模型与工具函数
│   │       ├── service/                   # LocalSendEngine 与 Preferences 持久化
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

## 致谢与协议

- 本项目的 Rust 协议核心（`packages/core`）来自开源项目 [LocalSend](https://github.com/localsend/localsend)。
- 本项目遵循 [Apache-2.0 License](./LICENSE) 开源协议。
