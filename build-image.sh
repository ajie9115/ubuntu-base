#!/bin/bash
set -e

# ========================================
# 默认配置
# ========================================
BASE_URL="https://cdimage.ubuntu.com/ubuntu-base/releases/22.04.5/release/ubuntu-base-22.04.5-base-arm64.tar.gz"
TARBALL=""
ROOTFS_DIR="ubuntu-rootfs"
OUTPUT_IMG="rootfs-myubuntu.img"
EXTRA_PERCENT=10
ROOT_PASSWORD="123456"
USER_NAME="ajie"
USER_PASSWORD="123456"
IP_ADDR="2.1.1.88"
NETMASK="255.255.255.0"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ========================================
# 帮助信息
# ========================================
usage() {
    echo "Usage: $0 [options]"
    echo "Options:"
    echo "  -t <tarball>      指定 ubuntu-base tarball 路径 (默认自动下载)"
    echo "  -o <output>       输出镜像文件名 (默认: $OUTPUT_IMG)"
    echo "  -r <rootfs>       rootfs 目录名 (默认: $ROOTFS_DIR)"
    echo "  -p <password>     root 密码 (默认: $ROOT_PASSWORD)"
    echo "  -u <user>         创建的用户名 (默认: $USER_NAME)"
    echo "  -P <user_pass>    用户密码 (默认: $USER_PASSWORD)"
    echo "  -i <ip>           固定 IP 地址 (默认: $IP_ADDR)"
    echo "  -e <percent>      镜像额外空间百分比 (默认: $EXTRA_PERCENT)"
    echo "  -h                显示帮助"
    exit 1
}

while getopts "t:o:r:p:u:P:i:e:h" opt; do
    case $opt in
        t) TARBALL="$OPTARG" ;;
        o) OUTPUT_IMG="$OPTARG" ;;
        r) ROOTFS_DIR="$OPTARG" ;;
        p) ROOT_PASSWORD="$OPTARG" ;;
        u) USER_NAME="$OPTARG" ;;
        P) USER_PASSWORD="$OPTARG" ;;
        i) IP_ADDR="$OPTARG" ;;
        e) EXTRA_PERCENT="$OPTARG" ;;
        h|*) usage ;;
    esac
done

# ========================================
# 依赖检查
# ========================================
check_deps() {
    if ! command -v sudo &> /dev/null; then
        echo "Error: sudo is required."
        exit 1
    fi
    if [ ! -f /usr/bin/qemu-aarch64-static ]; then
        echo "Error: qemu-user-static is required. Install with: sudo apt-get install qemu-user-static"
        exit 1
    fi
    for cmd in mkfs.ext4 dd du awk chroot; do
        if ! command -v "$cmd" &> /dev/null; then
            echo "Error: $cmd is required but not installed."
            exit 1
        fi
    done
    if [ ! -f "${SCRIPT_DIR}/mymkimage.sh" ]; then
        echo "Error: mymkimage.sh not found in ${SCRIPT_DIR}"
        exit 1
    fi
}

# ========================================
# 清理挂载 (异常退出时也会调用)
# ========================================
cleanup() {
    echo "Cleaning up mounts..."
    sudo umount -l "${ROOTFS_DIR}/proc" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/sys" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/dev/pts" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/dev" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/tmp" 2>/dev/null || true
}

# ========================================
# 挂载 / 卸载
# ========================================
do_mount() {
    echo "Mounting virtual filesystems..."
    sudo mount -t proc /proc "${ROOTFS_DIR}/proc"
    sudo mount -t sysfs /sys "${ROOTFS_DIR}/sys"
    sudo mount -o bind /dev "${ROOTFS_DIR}/dev"
    sudo mount -o bind /dev/pts "${ROOTFS_DIR}/dev/pts"
    sudo mount -t tmpfs tmpfs "${ROOTFS_DIR}/tmp"
}

do_umount() {
    echo "Unmounting virtual filesystems..."
    sudo umount -l "${ROOTFS_DIR}/proc" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/sys" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/dev/pts" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/dev" 2>/dev/null || true
    sudo umount -l "${ROOTFS_DIR}/tmp" 2>/dev/null || true
}

# ========================================
# 主流程
# ========================================
main() {
    check_deps

    # ---------- 获取 tarball ----------
    if [ -z "$TARBALL" ]; then
        local tarball_name
        tarball_name=$(basename "$BASE_URL")
        if [ -f "$tarball_name" ]; then
            TARBALL="$tarball_name"
            echo "Using existing tarball: $TARBALL"
        else
            if ! command -v wget &> /dev/null; then
                echo "Error: wget is required to download the base image."
                exit 1
            fi
            echo "Downloading $BASE_URL ..."
            wget "$BASE_URL"
            TARBALL="$tarball_name"
        fi
    fi

    if [ ! -f "$TARBALL" ]; then
        echo "Error: Tarball $TARBALL not found."
        exit 1
    fi

    # ---------- 准备 rootfs 目录 ----------
    if [ -d "$ROOTFS_DIR" ]; then
        echo "Cleaning existing $ROOTFS_DIR ..."
        sudo rm -rf "${ROOTFS_DIR:?}"/*
    else
        mkdir -p "$ROOTFS_DIR"
    fi

    # ---------- 解压 ----------
    echo "Extracting $TARBALL to $ROOTFS_DIR ..."
    sudo tar xf "$TARBALL" -C "$ROOTFS_DIR"

    # ---------- 复制 qemu ----------
    echo "Copying qemu-aarch64-static ..."
    sudo cp /usr/bin/qemu-aarch64-static "${ROOTFS_DIR}/usr/bin/"

    # ---------- 设置 DNS & 软件源 ----------
    sudo cp -b /etc/resolv.conf "${ROOTFS_DIR}/etc/resolv.conf"

    cat << 'EOF' | sudo tee "${ROOTFS_DIR}/etc/apt/sources.list" > /dev/null
deb http://mirrors.aliyun.com/ubuntu-ports/ jammy main restricted universe multiverse
# deb-src http://mirrors.aliyun.com/ubuntu-ports/ jammy main restricted universe multiverse
deb http://mirrors.aliyun.com/ubuntu-ports/ jammy-updates main restricted universe multiverse
# deb-src http://mirrors.aliyun.com/ubuntu-ports/ jammy-updates main restricted universe multiverse
deb http://mirrors.aliyun.com/ubuntu-ports/ jammy-backports main restricted universe multiverse
# deb-src http://mirrors.aliyun.com/ubuntu-ports/ jammy-backports main restricted universe multiverse
deb http://mirrors.aliyun.com/ubuntu-ports/ jammy-security main restricted universe multiverse
# deb-src http://mirrors.aliyun.com/ubuntu-ports/ jammy-security main restricted universe multiverse
EOF

    # ---------- 生成 chroot 内执行的配置脚本 ----------
    cat << EOF | sudo tee "${ROOTFS_DIR}/root/setup.sh" > /dev/null
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive

echo ">>> apt update ..."
apt-get update

echo ">>> apt upgrade ..."
apt-get upgrade -y

echo ">>> Installing packages ..."
apt-get install -y sudo vim net-tools ethtool ifupdown iputils-ping openssh-server udev tzdata file bash-completion

echo ">>> Setting timezone to Asia/Shanghai ..."
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
dpkg-reconfigure -f noninteractive tzdata

echo ">>> Enabling SSH ..."
systemctl enable ssh

echo ">>> Setting default target to multi-user ..."
systemctl set-default multi-user.target

echo ">>> Setting root password ..."
echo "root:${ROOT_PASSWORD}" | chpasswd

echo ">>> Creating user ${USER_NAME} ..."
useradd -m -s /bin/bash -G sudo ${USER_NAME}
echo "${USER_NAME}:${USER_PASSWORD}" | chpasswd

echo ">>> Creating resize-rootfs service ..."
cat > /etc/systemd/system/resize-rootfs.service << 'INNEREOF'
[Unit]
Description=Resize root filesystem to fit partition
After=systemd-remount-fs.service

[Service]
Type=oneshot
ExecStart=/bin/bash -c 'resize2fs /dev/mmcblk0p4'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
INNEREOF

systemctl enable resize-rootfs.service

echo ">>> Configuring network ..."
cat > /etc/network/interfaces << 'INNEREOF'
auto eth0
iface eth0 inet static
    address ${IP_ADDR}
    netmask ${NETMASK}
INNEREOF

echo ">>> Chroot setup complete."
EOF

    sudo chmod +x "${ROOTFS_DIR}/root/setup.sh"

    # ---------- 挂载并进入 chroot 执行配置 ----------
    do_mount

    echo ">>> Running setup inside chroot ..."
    sudo chroot "$ROOTFS_DIR" /bin/bash /root/setup.sh

    # 清理 chroot 内临时脚本
    sudo rm -f "${ROOTFS_DIR}/root/setup.sh"

    do_umount

    # ---------- 制作镜像 ----------
    echo ">>> Building image with mymkimage.sh ..."
    "${SCRIPT_DIR}/mymkimage.sh" "$ROOTFS_DIR" "$OUTPUT_IMG" "$EXTRA_PERCENT"

    echo ""
    echo "========================================"
    echo "Build complete!"
    echo "Image file : ${OUTPUT_IMG}"
    echo "Root pass  : ${ROOT_PASSWORD}"
    echo "User       : ${USER_NAME} / ${USER_PASSWORD}"
    echo "IP         : ${IP_ADDR}"
    echo "========================================"
}

trap cleanup EXIT INT TERM
main