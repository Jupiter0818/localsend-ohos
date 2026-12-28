# LocalSend for HarmonyOS NEXT (MVP)

原生鸿蒙（HarmonyOS NEXT / API 12+）重构版本，采用 **ArkTS / ArkUI + 复用 Rust 核心 (`packages/core`) via NAPI-RS (`napi-ohos`)** 架构。

## 目录结构

- `packages/localsend_ohos/`：Rust NAPI 桥接层，直接复用 `packages/core` 的 HTTP v2 服务端/客户端、双向 TLS、UDP 组播发现与子网扫描，并支持鸿蒙零拷贝 FD 传输。
- `ohos/`：HarmonyOS NEXT Stage Model 工程，可直接用 DevEco Studio 打开。
  - `entry/src/main/cpp/types/liblocalsend_ohos/index.d.ts`：Rust NAPI 的 TypeScript 类型声明。
  - `entry/src/main/ets/service/LocalSendEngine.ets`：核心引擎（管理服务启停、局域网发现、收发文件与进度状态）。
  - `entry/src/main/ets/pages/`：接收（`ReceiveTab`）、发送（`SendTab`）、设置（`SettingsTab`）与主框架（`Index`）。

## 构建与运行步骤

### 1. 安装 Rust 鸿蒙编译工具 `ohrs`

```bash
cargo install ohrs
rustup target add aarch64-unknown-linux-ohos x86_64-unknown-linux-ohos
```

### 2. 编译 Rust 核心并同步 `.so`

```bash
cd ohos
./build_rust.sh release
```

脚本会自动检测 macOS 默认的 DevEco Studio NDK 路径（也可手动设置 `OHOS_NDK_HOME`），编译生成 `liblocalsend_ohos.so` 并复制到 `ohos/entry/libs/arm64-v8a/` 与 `ohos/entry/libs/x86_64/`。

### 3. 在 DevEco Studio 中运行

1. 使用 DevEco Studio 打开 `ohos/` 目录。
2. 等待 `ohpm` 同步依赖完成，配置自动签名（File → Project Structure → Signing Configs）。
3. 连接 HarmonyOS NEXT 真机或模拟器运行。
4. 确保手机与局域网内另一台 LocalSend 设备（macOS / Windows / Android / iOS / CLI）连接同一 Wi-Fi，即可互相发现并收发文件或文本。

## 后续扩展方向

- [ ] 后台长时任务保活（`backgroundTaskManager`）防止大文件传输时退后台中断
- [ ] 相册选择（`PhotoViewPicker`）与保存到系统相册（`photoAccessHelper`）
- [ ] 系统分享菜单接入（Share Kit / `ohos.want.action.sendData`）
- [ ] 收藏夹、PIN 码校验与 Web 链接分享
