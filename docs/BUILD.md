# 构建系统详解

## 入口：`src/build.sh`

唯一主入口，其它 `history/*.sh` 是早期手工脚本/备份，不再作为构建路径。脚本从自身位置推导 `SCRIPT_DIR` 与 `KERNEL_SOURCE_DIR`，再 `cd` 到源码树，因此可从任意目录调用。

执行流程（`main`）：

```
env_setup → clean_setup "$@" → config_setup → build_setup
```

### env_setup

- `ARCH=arm64`、`SUBARCH=arm64`
- `PATH="$GAS_DIR:$CLANG_DIR/bin:$PATH"` —— gas 必须在 clang 之前
- `AR/NM/OBJDUMP/OBJCOPY/STRIP` 指向 llvm-* 工具
- `DEFCONFIG=OPPO-A72_docker_lxc_kvm_defconfig`

### clean_setup（参数解析）

| 参数 | 行为 |
|------|------|
| 无参数 | 用现有 `out/` 增量编译 |
| `--clean` | `make clean && make mrproper`，删 `out/`，然后退出 |
| `--build` | 直接编译（同无参数） |
| `--clean --build` | 先清理，再完整重新编译 |

参数通过 `clean_setup "$@"` 从 `main` 传入，用 `do_clean` / `has_build` 两个标志解析，不依赖 bash 动态作用域。

### config_setup

```bash
./scripts/config --file out/.config ${ADD_CONFIG[@]}
```

直接改 `out/.config`，随后 `build_setup` 的 make 会把它同步进 autoconf。`scripts/config` 会自动补 `CONFIG_` 前缀、转大写，所以带/不带前缀写法都可用（已实测）。

### ADD_CONFIG 各项作用

| 项 | 设置 | 用途 | 当前 out/.config 状态 |
|----|------|------|----------------------|
| `USER_NS` | disable | Droidspaces 推荐（用户命名空间相关） | `# CONFIG_USER_NS is not set` |
| `DEVTMPFS` | enable | Droidspaces 推荐 | `CONFIG_DEVTMPFS=y` |
| `DEVTMPFS_MOUNT` | enable | Droidspaces 推荐 | `CONFIG_DEVTMPFS_MOUNT=y` |
| `KALLSYMS` | enable | APatch 需要 | `CONFIG_KALLSYMS=y` |
| `KALLSYMS_ALL` | enable | APatch 需要 | `CONFIG_KALLSYMS_ALL=y` |
| `KSU` | disable | 取消 KernelSU | `CONFIG_KSU` 缺失（未启用） |
| `CONFIG_CC_STACKPROTECTOR_STRONG` | disable | 关闭栈保护强化 | `# ... is not set` |

> 说明：以上状态取自一次实际编译生成的 `out/.config`。`CC_STACKPROTECTOR_STRONG` 早期未生效是因为当时用的是脚本改动前的旧 `.config`；重新生成 defconfig 后已为 `not set`。

### build_setup

`make` 关键参数：

- `CC=clang`（不使用 ccache）
- `CLANG_TRIPLE=aarch64-linux-gnu-`
- `CROSS_COMPILE=aarch64-linux-android-`、`CROSS_COMPILE_ARM32=arm-linux-androideabi-`
- `LD=ld.lld`、`AR=llvm-ar`、`NM=llvm-nm`、`OBJDUMP/OBJCOPY/STRIP=llvm-*`
- `KCFLAGS="-fno-builtin-stpcpy"`
- 并行度：当前为 `-j5`（早期为 `-j2`；`history/03-manual-build.sh` 用 `-j$(nproc --all)`）

## 工具链

两套目录，都来自 `android12-5.10` 预编译包：

| 变量 | 路径 | 内容 |
|------|------|------|
| `CLANG_DIR` | `/data/用户/项目/Kernel/Android-GKI/android12-5.10/prebuilts-master/clang/host/linux-x86/clang-r416183b` | clang-12、ld.lld、llvm-ar/nm/objdump/objcopy/strip 等 |
| `GAS_DIR` | `/data/用户/项目/Kernel/Android-GKI/android12-5.10/prebuilts/gas/linux-x86` | `aarch64-linux-gnu-as`、`aarch64-linux-gnu-elfedit`、arm/x86 gas 等 |

两者均可用同名环境变量覆盖，便于换挂载点/换版本。

**为什么需要 GAS_DIR**：本内核 `Makefile:525` 在 `cc-name=clang` 时无条件加 `-no-integrated-as`，强制 clang 调用外部 GNU as。若 PATH 里没有 aarch64 的 gas，clang 会回退到 x86 的 `/usr/bin/as`，收到 `-EL` 就报 `未识别的选项 "-EL"`。把 gas 目录前置到 PATH 后，`aarch64-linux-gnu-as` 可被找到，汇编正常。详见 [TROUBLESHOOTING.md](TROUBLESHOOTING.md)。

**关于 CROSS_COMPILE**：系统里没有 `aarch64-linux-android-*` 的 gcc/binutils，但这些工具在命令行被 `CC=clang`、`LD=ld.lld`、llvm-* 全量覆盖，实际不依赖它们。实测在 `--prefix= --gcc-toolchain=/`（由 `CROSS_COMPILE` 推导出的 Makefile 参数）下，只要 gas 在 PATH，汇编即可成功，因此无需改 CROSS_COMPILE 前缀。

## 机型与 defconfig

`src/4.14.186/arch/arm64/configs/` 下的 docker/lxc/kvm 配置：

| defconfig | 机型 |
|-----------|------|
| `OPPO-A72_docker_lxc_kvm_defconfig` | OPPO A72 5G（脚本默认） |
| `OPPO-A53_docker_lxc_kvm_defconfig` | OPPO A53 5G |
| `Realme-Q2_docker_lxc_kvm_defconfig` | Realme Q2 5G |
| `Realme-V15-docker-lxc-kvm_defconfig` | Realme V15 5G |
| `Reno4SE-docker-lxc-kvm_defconfig` | OPPO Reno4SE 5G |

`history/README.md` 还列了 K7x、Q2 Pro、V5、X7 等机型/支持状态，属于历史目标记录，未经当前脚本验证。换机型时把 `env_setup` 里的 `DEFCONFIG` 改成对应值即可（当前脚本未做命令行切换）。

## KernelSU 状态

当前构建脚本明确 `--disable KSU`，`out/.config` 中没有 `CONFIG_KSU`，源码树里 `drivers/kernelsu` 也已移除（git 中标记删除）。`history/arks/KernelSU/` 保留了 KernelSU 源码归档。

因此**当前脚本产出的是关闭 KernelSU 的内核**；`history/README.md` 里"支持 kernelsu"是历史目标描述，不代表当前构建状态。需要 KSU 时应从归档恢复驱动并改回 `--enable KSU`，这属于另一条构建路径。
