#!/bin/bash

export ARCH=arm64
export SUBARCH=arm64

export CLANG_DIR="/data/用户/项目/Kernel/Android-GKI/android12-5.10/prebuilts-master/clang/host/linux-x86/clang-r416183b"
export PATH="$CLANG_DIR/bin:$PATH"

export AR=llvm-ar
export NM=llvm-nm
export OBJDUMP=llvm-objdump
export OBJCOPY=llvm-objcopy
export STRIP=llvm-strip

DEFCONFIG="OPPO-A72_docker_lxc_kvm_defconfig"

# 下面的环境变量在这应该无效

KERNEL_KSU=no

# 关闭驱动签名
KERNEL_QD=yes

# 允许设置SELINUX
KERNEL_SELINUX=yes

#make clean && make mrproper
#rm -rf out
#mkdir -p out
#
#make -j2 CC=clang O=out $DEFCONFIG
# 将之前的修改生效
make -C $(pwd) O=out menuconfig

make -j$(nproc --all) \
  CC=clang \
  O=out \
  ARCH=arm64 \
  CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-android- \
  CROSS_COMPILE_ARM32=arm-linux-androideabi- \
  LD=ld.lld \
  AR=llvm-ar \
  NM=llvm-nm \
  OBJDUMP=llvm-objdump \
  OBJCOPY=llvm-objcopy \
  STRIP=llvm-strip \
  KCFLAGS="-fno-builtin-stpcpy"
