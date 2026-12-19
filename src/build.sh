#!/usr/bin/env bash

export ADD_CONFIG=(
  # Drodspaces 推荐
  --disable USER_NS
  --enable DEVTMPFS
  --enable DEVTMPFS_MOUNT
  # Apatch 需求
  --enable KALLSYMS
  --enable KALLSYMS_ALL
  # 取消 KSU
  --disable KSU

  --disable CONFIG_CC_STACKPROTECTOR_STRONG
)

export SCRIPT_DIR="$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")" &>/dev/null && pwd)"
export KERNEL_SOURCE_DIR=${SCRIPT_DIR}/4.14.186
# 切换初始环境
if [ -d ${KERNEL_SOURCE_DIR} ]; then
  cd ${KERNEL_SOURCE_DIR}
else
  echo "内核源码目录不存在"
  exit 1
fi
export CLANG_DIR="${CLANG_DIR:-/data/用户/项目/Kernel/Android-GKI/android12-5.10/prebuilts-master/clang/host/linux-x86/clang-r416183b}"
if [ ! -d "${CLANG_DIR}" ]; then
  echo "编译工具不存在"
  exit 2
fi
# Makefile 强制 -no-integrated-as，需要外部 aarch64 gas；否则 clang 回退到 x86 的 /usr/bin/as
export GAS_DIR="${GAS_DIR:-/data/用户/项目/Kernel/Android-GKI/android12-5.10/prebuilts/gas/linux-x86}"
if [ ! -x "${GAS_DIR}/aarch64-linux-gnu-as" ]; then
  echo "aarch64 汇编器不存在: ${GAS_DIR}/aarch64-linux-gnu-as"
  exit 3
fi

env_setup() {
  echo "设置环境……"

  export ARCH=arm64
  export SUBARCH=arm64

  export PATH="$GAS_DIR:$CLANG_DIR/bin:$PATH"

  export AR=llvm-ar
  export NM=llvm-nm
  export OBJDUMP=llvm-objdump
  export OBJCOPY=llvm-objcopy
  export STRIP=llvm-strip
  export DEFCONFIG="OPPO-A72_docker_lxc_kvm_defconfig"

}

clean_setup() {
  local do_clean=0
  local has_build=0

  for x in "$@"; do
    case "$x" in
    --clean) do_clean=1 ;;
    --build) has_build=1 ;;
    esac
  done

  if [ "$do_clean" = "1" ]; then
    make clean && make mrproper
    rm -rf out
  fi

  # 只有 --clean 而没有 --build 时，清理后退出
  if [ "$do_clean" = "1" ] && [ "$has_build" = "0" ]; then
    echo "未继续编译"
    exit 0
  fi

  mkdir -p out
  make -j2 CC=clang O=out $DEFCONFIG
  echo "已经生成新的 out 目录"
}

config_setup() {
  ./scripts/config --file out/.config ${ADD_CONFIG[@]}
}

build_setup() {
  local opts=(
    # -j$(nproc --all)
    -j5
    CC=clang
    O=out
    ARCH=arm64
    CLANG_TRIPLE=aarch64-linux-gnu-
    CROSS_COMPILE=aarch64-linux-android-
    CROSS_COMPILE_ARM32=arm-linux-androideabi-
    LD=ld.lld
    AR=llvm-ar
    NM=llvm-nm
    OBJDUMP=llvm-objdump
    OBJCOPY=llvm-objcopy
    STRIP=llvm-strip
    KCFLAGS="-fno-builtin-stpcpy"
  )
  make ${opts[@]}
}

main() {
  env_setup
  clean_setup "$@"
  config_setup
  build_setup
}

main "$@"
