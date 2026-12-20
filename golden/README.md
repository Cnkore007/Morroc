# Windows Golden Reference 截图基准集

本目录存放 P2 定义的 **48 个标准化机位/界面清单**（[shots.manifest.json](shots.manifest.json)），用于 P3 阶段 macOS Metal 与 Windows D3D11 的像素级回归对比。

> **说明**：当前构建机为 Apple M4 macOS（无 Windows GPU / Wine），尚未实际运行 `ro3.exe` 抓取真实 D3D11 黄金图。以下工具均已就绪，在 Windows 机器上按步骤执行即可产图并回传对比。

## 目录约定

```text
golden/
  shots.manifest.json            # 48 个机位清单与默认阈值 (UI SSIM>=0.98, 3D SSIM>=0.93)
  windows/
    1280x720/<id>.png            # Windows 黄金基准图（不入 git 大二进制，按需归档）
    1280x720/<id>.meta.json      # 分辨率 / GPU / D3D11 / SHA-256 / 采集时间
  macos/
    1280x720/<id>.png            # macOS 候选截图
```

## Windows 采集步骤

1. 在 macOS/Windows 构建最小叠加层（不改动原始 `Ragnarok3/`）：
   ```bash
   python3 scripts/build_windows_overlay.py --lang zh-CN --out /path/to/windows-overlay
   ```
2. 在 Windows 上将官方 `Ragnarok3/` 复制一份到可写目录（如 `C:\Games\Morroc-Windows`），应用叠加层：
   ```powershell
   .\apply_windows_overlay.ps1 -TargetDir "C:\Games\Morroc-Windows" -OverlayDir ".\windows-overlay"
   ```
   如需回滚：`.\apply_windows_overlay.ps1 -TargetDir "C:\Games\Morroc-Windows" -Restore`
3. 使用统一启动器启动 Windows 客户端：
   ```powershell
   .\launch_windows.ps1 -Launcher ".\ro3-launcher.exe" -Config ".\launcher.toml" -Width 1280 -Height 720
   ```
4. 逐机位采集黄金图：
   ```powershell
   .\scripts\capture_golden.ps1 -Resolution "1280x720"
   ```

## 像素对比（macOS / Windows 通用）

```bash
python3 scripts/compare_visual.py \
  --ref golden/windows/1280x720/login_01_main.png \
  --cand golden/macos/1280x720/login_01_main.png \
  --diff-out /tmp/diff_login_01.png \
  --min-ssim 0.98 --max-delta-e 3.0
```
