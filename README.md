# Intel NUC11PAHi7 macOS Tahoe EFI

适用于 **Intel NUC11PAHi7**（Core i7-1165G7 / Iris Xe 96 EU / 32GB DDR4-3200 / AX201 / I225-V / ALC256）的 OpenCore 1.0.9 引导与长期维护仓库，已在实机 **macOS Tahoe 26.7.1 (25G241)** + **Windows 独立双盘双系统** 完整验证通过。

> **使用前必做（重要）**：
> 1. 公开仓库中的 `EFI/OC/config.plist` 已清空个人三码（`MLB` / `SystemSerialNumber` / `SystemUUID` / `ROM` 均已替换为占位符）。使用前请务必用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 或 OCAT 生成一套属于自己的 **`MacPro7,1`** 三码，填入 `PlatformInfo -> Generic` 后再登录 Apple ID / iCloud。
> 2. 核显用户态加速包 `WhateverXe-Graphics-0.4.6.pkg` 因体积较大未随 Git 提交，请前往上游 WhateverXe Release 下载对应版本后再执行 PostInstall 安装。

## 仓库结构

```text
Intel-NUC11PAHi7-Hackintosh/
├── EFI/                                  # 已验证的 OpenCore 1.0.9 RELEASE 引导（可直接写入 EFI 分区/U 盘）
├── patches/
│   └── whateverxe-0.8.7-nuc11-vt-boardid.patch  # 基于 WhateverXe 0.8.7 的 MacPro7,1 硬解/硬编补丁
├── scripts/
│   ├── verify_efi.py                     # EFI 完整性与 NUC11 红线参数一键离线校验
│   └── apply_nuc11_patch.sh              # 上游 WhateverXe 更新后一键打补丁 + RELEASE 编译脚本
├── PostInstall/
│   ├── 安装EFI到内置SSD.command           # 交互式写入内置 SSD EFI（含防误覆盖 Windows EFI 保护）
│   └── WhateverXe-Graphics-0.4.6.pkg     # （.gitignore 忽略，本地保留）用户态核显加速包
├── docs/
│   └── MAINTENANCE.md                    # 长期维护、WhateverXe 跟进、OTA 更新与踩坑红线手册
├── 硬件清单.md                            # 实机硬件规格与物理 USB 端口映射表
└── com.apple.recovery.boot/              # （大文件已忽略）macOS 恢复镜像目录
```

## 已验证核心特性

- **引导与双系统**：OpenCore 1.0.9 静默苹果 Logo 启动（已关 `-v`），`OpenCanopy` 图形选单 5 秒倒计时；SATA 860 EVO（macOS）与 NVMe（Windows）物理双盘隔离，`CustomSMBIOSGuid = True` + 全 SSDT `_OSI("Darwin")` 保护，互不串扰。
- **CPU / 内存**：`MacPro7,1` + `X86PlatformPlugin` + HWP 满血睿频（Geekbench 7 实测单核 **1910** / 多核 **6343**），32GB DDR4-3200 双通道。
- **核显与视频编解码**：`WhateverXe 0.8.7` + 定向 VideoToolbox `board-id` 补丁，实测：
  - 4K (`3840×2160`) @ 60Hz HiDPI、30-Bit 色深、7.0 GB GART、Metal 2 满载 ~1.70 TFLOPS（`TGLHostRPSReady = Yes`，最高 1300 MHz）；
  - **HEVC 4K 8-bit / 10-bit 硬件解码**：`UsingHW=YES`（~235 fps / ~207 fps），Tahoe 4K 动态航拍壁纸全程核显硬解（封装功耗约 10W）；
  - **H.264 1080p / 4K 硬件编码 & 硬件解码**：`UsingHW=YES`（~123–134 fps / ~40 fps）。
- **网络 / 音频 / OTA**：AX201 Wi-Fi + AirDrop（`ForbiddenItlwm 0.7.0` + `BTLEAdvFixup 0.9.9`）、Intel 蓝牙、I225-V 2.5G 有线、ALC256 声卡（`AppleALC` + `SimpleHDA`）、`RestrictEvents` + `revpatch=sbvmm` 在线 OTA 更新。

## 常用操作

### 1. 修改配置后本地校验
```bash
python3 scripts/verify_efi.py
```

### 2. 全新安装后的系统收尾
```bash
# 安装核显用户态加速包（进目标 macOS 后运行）
sudo installer -pkg /Volumes/MACOS_TOOLS/PostInstall/WhateverXe-Graphics-0.4.6.pkg -target /

# 写入内置 macOS SSD 的 EFI 分区（脚本会自动拦截 Windows EFI 分区）
bash /Volumes/MACOS_TOOLS/PostInstall/安装EFI到内置SSD.command

# 关闭 S3 系统睡眠（仅保留显示器息屏），并开启第三方 SATA SSD TRIM
sudo pmset -a sleep 0 powernap 0 standby 0 autopoweroff 0 disksleep 0
sudo trimforce enable
```

### 3. 上游 `WhateverXe` 更新或 macOS OTA 升级
请直接查阅详细维护文档：[docs/MAINTENANCE.md](docs/MAINTENANCE.md) 与硬件清单：[硬件清单.md](硬件清单.md)。
