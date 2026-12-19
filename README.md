# OPPO / Realme MT6853 内核（Docker/LXC/KVM）项目说明

## 原项目目标

在 OPPO / Realme 搭载天玑 720 / 800U（MT6853，kernel 4.14.186）的机型上，编译一个支持 Docker / LXC / KVM 的内核。

- 内核版本：4.14.186
- 处理器：MT6853（天玑 720 / 800U）
- 基线系统：Android 12
- 编译工具链：Android 12 / 5.10 GKI 的 clang-r416183b + 同套 gas

## 源码来源

本内核源码来自作者 **jsbsbxjxh66** 的其中一个项目分支（MTK MT6853 下游内核 / Android 12 / 4.14.186 线），在此基础上做了去 KernelSU、Droidspaces 推荐配置对齐等定制。

- 作者 GitHub：<https://github.com/jsbsbxjxh66>，相关内核仓库包括 [`MTK-Downstream-Kernel-KVM`](https://github.com/jsbsbxjxh66/MTK-Downstream-Kernel-KVM)、[`mtk-mainline-kernel`](https://github.com/jsbsbxjxh66/mtk-mainline-kernel) 等。
- 本地 git remote 当前指向 Gitee `wei-jiangnan/android_kernel_oppo_mtk6853`（`android12` 分支，HEAD `6dd93858`），这是定制后 fork 出来的仓库。
- 说明：本地可见 git 历史最早可追溯到 2023-08-30（`Create README.md`），与上述 GitHub 仓库的 commit 无交集，故无法从 git 层面确定具体来自作者哪一个项目分支；此处按作者来源记录。

## 目录结构

```
.
├── README.md               # 本文件：总览 + 快速开始
├── docs/                   # 详细文档
│   ├── BUILD.md            # 构建系统详解（build.sh / 工具链 / 配置）
│   └── TROUBLESHOOTING.md  # 已遇到的问题与处理记录
├── history/                # 历史脚本、背景说明与归档
│   ├── README.md           # 机型支持矩阵（历史目标）
│   ├── 00-介绍.txt / 00-说明.txt
│   ├── 01-env.sh / 02-设置配置.sh / 03-manual-build.sh
│   ├── clang.sh / clang-11.sh / setup.sh / config.env
│   └── arks/KernelSU/      # KernelSU 源码归档
└── src/
    ├── build.sh            # 当前主构建脚本（唯一入口）
    ├── 4.14.186/           # 内核源码
    │   └── out/            # 编译输出（O=out，out-of-tree）
    └── vendor/             # 预留
```

## 快速开始

在 `src/` 目录下执行：

```bash
cd src
./build.sh            # 增量编译（用现有 out/ 继续）
./build.sh --clean    # 只清理 out/，不编译
./build.sh --clean --build  # 清理后完整重编
```

默认 defconfig：`OPPO-A72_docker_lxc_kvm_defconfig`。编译产物在 `src/4.14.186/out/arch/arm64/boot/`。

换机型的 defconfig 在 `src/4.14.186/arch/arm64/configs/` 下，见 [BUILD.md](docs/BUILD.md) 的机型表。

## 环境依赖

- clang 与 gas 工具链路径见 [BUILD.md](docs/BUILD.md)「工具链」一节，可用 `CLANG_DIR` / `GAS_DIR` 环境变量覆盖。
- 脚本会自动校验工具链存在，缺失时以不同退出码报错（`exit 1` 源码目录、`exit 2` clang、`exit 3` gas）。
- 当前机器没有 `aarch64-linux-android-*` 的 gcc/binutils，构建全部走 LLVM 工具链（clang + ld.lld + llvm-ar 等），**不依赖** android gcc。

## 文档索引

- [BUILD.md](docs/BUILD.md)：build.sh 各阶段、参数语义、工具链来源、`ADD_CONFIG` 各项作用与生效状态。
- [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)：`--clean` 失效、`/usr/bin/as -EL` 汇编器错误、mtk-vcu 重复符号等已处理记录。
- [KVM-PATCHES.md](docs/KVM-PATCHES.md)：Windows on ARM 支持的三处 KVM 补丁（来源、作用、适配差异、验证、运行时配套），patch 归档在 [docs/patches/](docs/patches/)。
