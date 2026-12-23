#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_EFI="$(cd "$SCRIPT_DIR/.." && pwd)/EFI"

if [[ ! -f "$SRC_EFI/OC/OpenCore.efi" || ! -f "$SRC_EFI/BOOT/BOOTx64.efi" ]]; then
  echo "错误：在 $SRC_EFI 找不到完整的 OpenCore EFI 文件夹。"
  exit 1
fi

echo "=========================================="
echo "  Intel NUC11PAHi7 - 复制 EFI 到内置 SSD"
echo "=========================================="
echo ""
echo "源 EFI 目录: $SRC_EFI"
echo ""
echo "当前系统中的物理磁盘列表（双硬盘时请认准含 Apple_APFS 的 macOS SATA SSD，不要选 Windows NVMe 盘）："
echo ""
diskutil list physical
echo ""
EFI_PART=""
read -r -p "请输入 macOS 所在内置 SSD 的 EFI 分区编号（如 disk1s1）: " EFI_PART || true

if [[ ! "$EFI_PART" =~ ^disk[0-9]+s[0-9]+$ ]]; then
  echo "输入格式不对（应类似 disk1s1），已取消。"
  exit 1
fi

echo ""
PART_INFO="$(diskutil info "$EFI_PART")"
echo "$PART_INFO" | grep -E "Device Identifier|Volume Name|Partition Type|Disk Size|Internal|Protocol" || true
echo ""

if ! echo "$PART_INFO" | grep -qi "EFI"; then
  echo "错误：/dev/$EFI_PART 看起来不是 EFI 分区，为防止误覆盖已终止。"
  exit 1
fi

CONFIRM=""
read -r -p "确认要把 OpenCore EFI 写入 /dev/$EFI_PART 吗？输入 yes 继续: " CONFIRM || true
if [[ "$CONFIRM" != "yes" ]]; then
  echo "已取消。"
  exit 0
fi

echo ""
echo "正在挂载 /dev/$EFI_PART（可能需要输入开机密码）..."
sudo diskutil mount "/dev/$EFI_PART"

MOUNT_POINT="$(diskutil info "$EFI_PART" | awk -F': ' '/Mount Point/{print $2}' | xargs)"
if [[ -z "$MOUNT_POINT" || ! -d "$MOUNT_POINT" ]]; then
  echo "错误：无法获取 /dev/$EFI_PART 的挂载点。"
  exit 1
fi

echo "已挂载到: $MOUNT_POINT"

if [[ -d "$MOUNT_POINT/EFI/Microsoft" ]]; then
  echo ""
  echo "安全拦截：在 $MOUNT_POINT/EFI 下检测到 Microsoft 目录！"
  echo "这很可能是 Windows 的 EFI 分区，已自动卸载并中止操作，避免影响 Windows 引导。"
  sudo diskutil unmount "/dev/$EFI_PART" || true
  exit 1
fi

if [[ -d "$MOUNT_POINT/EFI" ]]; then
  BACKUP_NAME="EFI.backup.$(date +%Y%m%d-%H%M%S)"
  echo "检测到已有 EFI，先备份为 $MOUNT_POINT/$BACKUP_NAME ..."
  sudo mv "$MOUNT_POINT/EFI" "$MOUNT_POINT/$BACKUP_NAME"
fi

echo "正在复制 EFI 到 $MOUNT_POINT/EFI ..."
sudo cp -R "$SRC_EFI" "$MOUNT_POINT/EFI"
sync

if [[ -f "$MOUNT_POINT/EFI/OC/OpenCore.efi" && -f "$MOUNT_POINT/EFI/BOOT/BOOTx64.efi" ]]; then
  echo ""
  echo "校验通过！"
  ls -lh "$MOUNT_POINT/EFI/BOOT/BOOTx64.efi" "$MOUNT_POINT/EFI/OC/OpenCore.efi" "$MOUNT_POINT/EFI/OC/config.plist"
else
  echo "错误：复制后未检测到 OpenCore 核心文件！"
  exit 1
fi

echo ""
echo "正在卸载 EFI 分区..."
sudo diskutil unmount "/dev/$EFI_PART"

echo ""
echo "完成！现在可以安全推出 U 盘、拔掉 U 盘，直接重启从内置 SSD 启动 macOS。"
