#!/bin/bash
set -e

rootfs_dir=$1
rootfs_file=$2
extra_percent=${3:-10}

# ---------- 参数校验 ----------
if [ -z "$rootfs_dir" ] || [ -z "$rootfs_file" ]; then
    echo "Usage: $0 <rootfs_dir> <output_img> [extra_percent]"
    exit 1
fi

if [ ! -d "$rootfs_dir" ]; then
    echo "Error: $rootfs_dir is not a directory."
    exit 1
fi

# ---------- 计算动态大小（用sudo确保能遍历所有目录） ----------
SIZE_MB=$(sudo du -sm "$rootfs_dir" | awk '{print $1}')
EXTRA_SPACE=$(( SIZE_MB * extra_percent / 100 ))
TOTAL_SIZE=$(( SIZE_MB + EXTRA_SPACE ))

echo "========================================"
echo "Source size : ${SIZE_MB}MB"
echo "Extra space : ${EXTRA_SPACE}MB (${extra_percent}%)"
echo "Total size  : ${TOTAL_SIZE}MB"
echo "========================================"

# ---------- 清理旧文件 ----------
if [ -f "$rootfs_file" ]; then
    echo "-- Delete existing $rootfs_file ..."
    rm -f "$rootfs_file"
fi

# ---------- 创建稀疏镜像 ----------
echo "-- Create sparse image $rootfs_file (${TOTAL_SIZE}MB) ..."
dd if=/dev/zero of="$rootfs_file" bs=1M seek=$TOTAL_SIZE count=0

# ---------- 制作 ext4 镜像 ----------
# 优先尝试 mkfs.ext4 -d 直接填充（需要sudo才能读取root权限的文件）
if sudo mkfs.ext4 2>&1 | grep -wq -- "-d"; then
    echo "-- Using mkfs.ext4 -d to fill image directly ..."
    sudo mkfs.ext4 -F -L linuxroot -d "$rootfs_dir" "$rootfs_file"
else
    # 回退到挂载复制
    echo "-- Using mount+copy method ..."
    sudo mkfs.ext4 -F -L linuxroot "$rootfs_file"
    
    rootfs_mnt=$(mktemp -d)
    trap 'sudo umount -l "$rootfs_mnt" 2>/dev/null; rm -rf "$rootfs_mnt"' EXIT
    
    sudo mount "$rootfs_file" "$rootfs_mnt"
    sudo cp -a "$rootfs_dir"/. "$rootfs_mnt"/
    sudo sync
    sudo umount "$rootfs_mnt"
    
    trap - EXIT
    rm -rf "$rootfs_mnt"
fi

# ---------- 禁用自动检查 ----------
echo "-- Disable auto filesystem check ..."
sudo /sbin/tune2fs -c 0 -i 0 "$rootfs_file"

# 把文件所有权改回当前用户，避免后续操作需要sudo
sudo chown $(id -u):$(id -g) "$rootfs_file" 2>/dev/null || true

echo "-- Done: $rootfs_file"
ls -lh "$rootfs_file"
