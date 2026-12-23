# Intel NUC11PAHi7 黑苹果长期维护与升级手册

本手册记录本机架构设计、上游驱动跟进流程与已验证的红线约束，方便后续长期维护或随时接手。

---

## 1. 架构与双系统盘位总览

| 盘位 | 硬件 | 角色 | EFI 分区 |
|---|---|---|---|
| **NVMe (`disk0`)** | Kingston SNVS500G 500GB | Windows 系统盘 + 数据盘 | 独立 Windows EFI（不动） |
| **SATA (`disk1`)** | Samsung SSD 860 EVO 500GB | macOS Tahoe 26.7.1 + OpenCore 1.0.9 | 独立 OpenCore EFI（BIOS 排第一） |

- **双系统隔离**：两套系统各自独占物理硬盘和 EFI；`CustomSMBIOSGuid = True` + `UpdateSMBIOSMode = Custom` 且全部 6 个 SSDT 均带 `_OSI("Darwin")` 保护，Windows 看到原生 NUC11 硬件。
- **为什么用 `MacPro7,1` + 补丁 A**：
  - `MacPro7,1` 在 Tahoe 下具备完整桌面电源管理（`X86PlatformPlugin` + HWP 睿频）和稳定显示唤醒，但苹果 `AppleGVA` 会拦截 `MacPro7,1` 的核显视频编解码；
  - 补丁 `patches/whateverxe-0.8.7-nuc11-vt-boardid.patch` 仅在 `IOPlatformExpertDevice` 的 `board-id` 查询上，针对苹果原生签名的 `VTDecoderXPCService` / `VTEncoderXPCService` 返回 `iMac20,1`（`Mac-CFF7D910A743CAAF`），不动 `WindowServer` 与整机机型，解锁 H.264 硬解/硬编与 HEVC 4K 8/10-bit 硬解；
  - 内置应急开关：在 `boot-args` 中加入 `-wex-no-vt-boardid` 即可秒退纯原版行为。

---

## 2. 升级 `WhateverXe` 标准流程（上游发新版时）

只需 3 步（在 NUC 本机已装 Xcode Command Line Tools，无需完整 30GB Xcode）：

1. **备份当前可用的 `WhateverXe.kext`**（急救 U 盘里始终留一份已知可开机 EFI）。
2. **下载新版 `WhateverXe` 源码**（确保配套 `MacKernelSDK` 与 `Lilu.kext` 头文件在同目录），运行本仓库脚本自动打补丁并编译：
   ```bash
   bash scripts/apply_nuc11_patch.sh ~/nuc11-xe/WhateverXe
   ```
   > 若未来 `WhateverXe` 官方已主线合并 Issue #214（`MacPro7,1` VideoToolbox 支持），可直接跳过打补丁，直接使用官方 Release。
3. **配套检查与替换**：
   - 将编译产物 `WhateverXe.kext` 拷入仓库 `EFI/OC/Kexts/` 与内置 SSD 的 EFI 分区；
   - 若上游同步发布了新版 `AppleIntelTGLCompat.kext` 或用户态 `WhateverXe-Graphics-0.4.x.pkg`，一并更新；
   - 运行 `python3 scripts/verify_efi.py` 校验无误后重启验收（确认 `ioreg` 中 `"WhateverXeVTBoardId" = Yes`、`"TGLHostRPSReady" = Yes`）。

---

## 3. macOS OTA 小版本更新标准流程

本配置已通过 `RestrictEvents.kext` + `revpatch=sbvmm` 解锁系统设置在线更新。执行 OTA 更新前按以下顺序操作最稳妥：

1. 确认急救 U 盘里有一份当前可正常启动的完整 `EFI/`；
2. 确认当前 `WhateverXe` 与 `ForbiddenItlwm` 支持目标小版本；
3. 按 `ForbiddenItlwm` 上游要求，先在 `EFI/OC/config.plist` 的 `boot-args` 中**临时去掉 `-btleadv` 和 `-btleadvnodupfilter`** 并重启一次；
4. 在「系统设置 → 通用 → 软件更新」中下载并完成 OTA 升级；
5. 升级进桌面稳定后，再把 `-btleadv -btleadvnodupfilter` 加回 `boot-args`（恢复 AirDrop）。

---

## 4. 关键红线（踩坑备忘，切勿误改）

| 配置项 | 要求 | 原因 |
|---|---|---|
| `Booter.Quirks.SetupVirtualMap` | **必须 `False`** | 设为 `True` 会卡死在 ExitBS |
| `Kernel.Quirks.AppleXcpmExtraMsrs` | **必须 `True`** | NUC11 Tiger Lake 内核启动依赖 |
| `boot-args` 含 `slide=95` | **必须保留** | 实测固定的 KASLR 滑移，解决 ExitBS 卡死 |
| `boot-args` 含 `keepsyms=1` | **必须保留** | `SimpleHDA.kext` 在 Tahoe 下依赖内核符号 |
| `boot-args` 含 `-wex-no-edp` | **必须保留** | NUC11 无内置 eDP 屏 |
| `boot-args` 含 `-wex-display-trace` | **严禁添加** | 原版 `0.8.7` 在 NUC11 modeset 时触发内核 panic |
| IGPU `AAPL,GfxYTile` | **严禁添加** | Tiger Lake 开启会引发 GPU hang |
| S3 系统睡眠 | **保持关闭** | `sudo pmset -a sleep 0 powernap 0 standby 0 autopoweroff 0 disksleep 0`（仅用显示器息屏，唤醒 100% 稳定） |

---

## 5. 已知上游边界（非本机配置故障）

- **Geekbench Metal GPU 跑分**（`WhateverXe` Issue #126 / #206）：Tiger Lake 跑 *Horizon Detection / Feature Matching* 重度 Compute Shader 会触发 RCS/CCS 卡死并拖死 `WindowServer`，日常使用不受影响，等上游修复即可；
- **重启偶发 DP/HDMI 丢信号**（`WhateverXe` Issue #217）：极偶发需热插拔线缆或重启恢复；
- **不支持的硬件特性**：Metal 3（Intel x86 macOS 无实现）、AV1 硬解（仅 Apple Silicon M3/M4）、HEVC 硬编（donor 驱动返回 `-12908`）、FairPlay DRM（`-disablegfxfirmware` 禁用 GuC/ME）。

---

## 6. 核心 Kext 清单（已验证版本）

| Kext | 版本 | 用途 |
|---|---|---|
| `Lilu.kext` | 1.7.3 | 内核补丁框架 |
| `WhateverXe.kext` | 0.8.7 + NUC11 VT 补丁 | Iris Xe 核显加速 + `MacPro7,1` 硬解/硬编 |
| `AMFIAnchor.kext` / `Injector` | 0.1.2 / 1.0.0 | `WhateverXe-Graphics` 用户态签名信任锚 |
| `RestrictEvents.kext` | 1.1.7 | 配合 `revpatch=sbvmm` 解锁 OTA |
| `VirtualSMC` / `SMCProcessor` / `SMCSuperIO` | 1.3.9 | SMC 与温度/风扇传感器 |
| `ForbiddenItlwm.kext` / `BTLEAdvFixup.kext` | 0.7.0 / 0.9.9 | AX201 Wi-Fi + AirDrop (Tahoe) |
| `IntelBluetoothFirmware` / `BlueToolFixup` | 2.5.0 / 2.7.3 | AX201 蓝牙 |
| `AppleIGC.kext` | 1.9 | Intel I225-V 2.5G 有线网卡 |
| `AppleALC.kext` / `SimpleHDA.kext` | 1.9.9 / 1.0.1 | Realtek ALC256 音频 (`layout-id=13`) |
| `USBToolBox.kext` / `UTBMap.kext` | 1.2.0 / 1.1 | NUC11 实测物理 USB 端口映射 |
| `NVMeFix.kext` | 1.1.4 | NVMe 电源与兼容性修复 |
| `XHCI-unsupported.kext` | 0.9.2 | Tiger Lake USB 控制器兼容 |
