# Morroc

Morroc 是配合 [Cnkore007/Prontera](https://github.com/Cnkore007/Prontera) 服务端（`prontera-server` 及 `/prontera/*` 接口）使用的跨平台客户端工程（`v0.0.1`），聚焦 macOS 原生 Metal 宿主适配层、跨平台 Rust 启动器以及 macOS / Windows 双端补丁与校验管线。

> 本仓库**不包含**任何官方客户端素材、VFS 数据包、官方 Managed DLL、Lua 载荷、私钥、本地配置或构建产物。运行时通过本地 gitignored 的 `client.toml` / `launcher.toml` 指向用户自备的官方客户端目录与工具链。

## 配套服务端

Morroc 默认对接 `Prontera`（`prontera-server`）的以下 HTTP 端点（默认 `http://127.0.0.1:5380`，`big_area = 168`）：

- `GET /prontera/gate-key.pem` — 获取 Gate RSA 公钥（PKCS#1 PEM），构建补丁时实时拉取并注入 `Phonest.Common.dll`
- `GET /prontera/status` — 查询服务端在线状态（启动器探测与冒烟检查使用）
- `GET /serverlist/v2/{big_area}/serverlist.json` — 区服列表与 MicroGate / GameGate 地址
- `POST /sdk/login` — 登录认证入口

请先启动 [Cnkore007/Prontera](https://github.com/Cnkore007/Prontera) 的 `prontera-server`，再执行补丁、冒烟或启动客户端。

## 目录结构

| 路径 | 说明 |
| --- | --- |
| `launcher/` | 跨平台统一启动器 `ro3-launcher`（Rust：多服探测、RSA 指纹校验、差分更新、日志采集、macOS/Windows 匿名管道启动证明） |
| `unity/Editor/ClientBuild.cs` | 参数化 Unity 批处理构建入口（通过环境变量配置输出路径与产品名 `Morroc`） |
| `unity/MacFix/Runtime/` | 生产运行时适配层（`MacFix.dll`）：`PlatformBootstrap`、`MacRuntimeHost`、`RuntimeConfig`、`Video/`（AVPro/Metal 桥）、`Rendering/`（Shader 注册/替换、地形/草/TMP 修复）、`UI/`（射线守卫与外部本地化叠加层 `LocalizationOverlay`） |
| `unity/MacFix/Diagnostics/` | 诊断程序集（`MacFix.Diagnostics.dll`）：仅 `RO3_DIAG=1` 或 `RO3_LINE1_LOG=1` 时激活；`build_mac.sh --release` 会完全剔除 |
| `unity/MacShaders/` | 79 个针对 macOS Metal 还原/编写的替代 Shader：`UI/`（20）、`Scene/`（14）、`Character/`（13）、`PostFX/`（14）、`URP/`（18） |
| `unity/ComputeShader/`、`unity/Resources/shader/` | Metal 计算着色器替代（`TerrainColliderBake.compute`、`UploadBuffer.compute`） |
| `native/macos/` | 原生桥实现（`avpro_avfoundation.m`、`fsni.c`、`ak_stub.c`）、SDK 兼容空桩 `stubs/`（11 个）与自测 `tests/avpro_selftest.c` |
| `native/common/ro3launch.c` | 旧版 C 启动器回退实现（默认使用 Rust `ro3-launcher`） |
| `native/deps.lock.json` | 外部原生依赖版本锁定（构建 `libxlua.dylib` 用，源码不入库） |
| `tools/patchers/` | 5 个 .NET 8 IL 补丁器：`dnpatcher`、`noop`、`patcher2`、`strpatch`、`vtablefix` |
| `scripts/` | 共享配置库（`common.py`）、构建/补丁/打包/冒烟脚本、Windows 叠加层工具与视觉对比脚本 |
| `golden/` | 48 机位 Windows D3D11 黄金截图基准清单与对比说明 |
| `config/`、`client.example.toml`、`launcher.example.toml` | 非敏感配置模板 |

## 环境要求

- **服务端**：已启动的 `prontera-server`（来自 `Cnkore007/Prontera`）。
- **macOS 构建**：Apple Silicon macOS、Unity `2022.3.62f3`、Rust `1.85+`、.NET `8` SDK、Python `3`。
- **用户自备数据**：只读的官方客户端目录（含 `ro3_Data/StreamingAssets/{VFS,Recovery,LocalProto}`）与导出数据目录。

## 快速开始

### 1. 准备配置

```bash
cp client.example.toml client.toml
# 按本机路径修改 client.toml，[server].url 指向运行中的 prontera-server（默认 http://127.0.0.1:5380）
```

如需多服配置与差分更新，可复制 `launcher.example.toml` 为 `launcher.toml` 并按需修改 `[[servers]]`、`pinned_gate_key_sha256` 与 `[update]`。

### 2. 构建工具链与补丁器

```bash
./scripts/build_patchers.sh
./scripts/build_native.sh --launcher-only
./scripts/build_native.sh --stubs-only
```

### 3. 构建 macOS 客户端（`Morroc.app`）

`build_mac.sh` 会自动同步 `unity/` 覆盖层、调用 Unity batchmode 构建、执行 `patch_app.py` 并实时从 `/prontera/gate-key.pem` 拉取公钥写入托管 DLL：

```bash
# 开发构建（含 MacFix.Diagnostics.dll，配合 RO3_DIAG=1 诊断使用）
./scripts/build_mac.sh

# 发布构建（完全剔除 MacFix.Diagnostics.dll）
./scripts/build_mac.sh --release

# 独立打包与签名（可选 --bundle-assets --dmg --sign IDENTITY --notarize PROFILE）
./scripts/package_mac.sh
```

若仅需对已构建的 `.app` 重新应用服务端地址与公钥补丁：

```bash
python3 ./scripts/patch_app.py
```

### 4. 启动客户端

请通过 `ro3-launcher` 启动（直接双击无启动证明参数会触发保护退出）：

```bash
./launcher/target/release/ro3-launcher launch \
  --app /path/to/Morroc.app/Contents/MacOS/Morroc \
  --server http://127.0.0.1:5380 \
  --big-area 168 \
  --log /path/to/logs/player.log \
  --log-dir /path/to/logs \
  --width 1280 --height 720
```

如需在运行时加载外部本地化覆盖层，可设置环境变量 `RO3_LOCALE`（如 `zh-CN`，设为 `en`/`off`/`0` 可关闭）与 `RO3_LOC_DIR`。

### 5. 冒烟检查与调试

```bash
# 探测 /prontera/status、/prontera/gate-key.pem、serverlist、TCP 端口与启动心跳
python3 ./scripts/smoke_test.py

# 切换到本地配置模板
python3 ./scripts/smoke_test.py --config config/local.example.toml
```

### 6. Windows 叠加层

不改动原始只读客户端目录，在可写副本上生成并应用补丁叠加层：

```bash
python3 ./scripts/build_windows_overlay.py --lang zh-CN --out /path/to/windows-overlay
```

在 Windows 上执行：

```powershell
.\scripts\apply_windows_overlay.ps1 -TargetDir "C:\Games\Morroc-Windows" -OverlayDir ".\windows-overlay"
.\scripts\launch_windows.ps1 -Launcher ".\ro3-launcher.exe" -Config ".\launcher.toml" -Width 1280 -Height 720
```

## 本地验证

```bash
# 启动器单元测试
cargo test --manifest-path launcher/Cargo.toml

# 语法检查
python3 -m py_compile scripts/*.py tools/*.py
bash -n scripts/*.sh
```

## 许可

本项目基于 [GPL-3.0-or-later](LICENSE) 许可发布。请勿提交或分发受版权保护的官方客户端资源、VFS、托管 DLL、导出数据、本地配置或私钥。
