# KVM 调整（Windows on ARM 支持）

应用日期：2026-12-19
来源帖子：https://www.coolapk.com/feed/72122616 （MTK KVM running for Window Speed UP 最新进展，作者 jsbsbxjxh66）

## 背景

帖子要解决的核心问题：MTK 机型（天玑 1200 / OPPO K9Pro 等，kernel 4.14.186）跑 KVM 时，
Windows on ARM 必须加 `kernel-irqchip=off` 才能启动，导致中断走 userspace 模拟、性能和跑分不稳定。
根因是 4.14 内核太老，内核中断相关的两个问题在上游 5.9 / 5.10 才修复。打上补丁后可用
`kernel-irqchip=on` 直接启动 Windows，走内核中断，速度明显提升。

前提仍是：preloader 未让 GenieZone 占据 EL2，安卓内核启动时仍在 EL2，KVM 才能接管 EL2。
本项目的目标机型（MT6853 / OPPO A72 5G 等）与 defconfig 见 [BUILD.md](BUILD.md)。

## 三个补丁

归档在 [patches/](patches/)，路径相对 `src/4.14.186/`：

| 补丁 | 文件 | 作用 |
|------|------|------|
| [0001](patches/0001-kvm-outer-cacheability-fix.patch) | `virt/kvm/arm/vgic/vgic-mmio-v3.c` | PENDBASER/PROPBASER 的 outer cacheability 默认值从 nC 改为 SameAsInner，修复 Windows 在 vgicv3+ITS 下无法启动。上游 Alexander Graf，2020-07。 |
| [0002](patches/0002-kvm-remove-stage2-read-perm-check.patch) | `virt/kvm/arm/mmu.c` | 删除 `user_mem_abort()` 里过严的 stage-2 读权限检查，修复嵌套虚拟化下虚拟机不定时崩溃。对照上游 e9c7a1e1a。 |
| [0003](patches/0003-kvm-vgic-its-ctrl-reset.patch) | `virt/kvm/arm/vgic/vgic-its.c`、`arch/arm64/include/uapi/asm/kvm.h` | 增加 `KVM_DEV_ARM_ITS_CTRL_RESET`(attr=4)，消除 QEMU 的 "ITS KVM: full reset is not supported" 警告。作者说"好像没啥影响"，属功能补全。 |

0001 是让 Windows 能启动的关键；0002 是稳定性；0003 可选但已一并应用。

## 适配差异（照搬帖子 diff 会失败）

帖子里的 diff 是简化/拼接版（含省略号、占位 hash、另一版本的内核），不能直接用 `git apply`。
实际手工套用并做了如下适配：

- 路径：帖子写 `virt/arm/kvm/...`，本源码实际是 `virt/kvm/arm/...`。
- 0002：帖子用 `fault_is_perm` / `exec_fault` 变量，本源码对应 `fault_status == FSC_PERM && !write_fault`。
- 0003：函数顺序不同（`vgic_mmio_write_its_baser` 在 `vgic_its_free_device` 之前），为此加了两个
  辅助函数的前向声明；`vgic_its_free_collection_list` 按本源码签名调用
  `vgic_its_free_collection(its, coll_id)`；`vgic_its_ctrl` 用 `its->dev->kvm` 取 kvm。
  详见 0003 patch 头部的"适配说明"。

## 验证

- 三个补丁的改动点均静态核对通过（宏、函数定义/引用、删除项）。
- 用内核 Kbuild 保存的原始编译命令（`.o.cmd`）重放，针对性编译
  `vgic-mmio-v3.o`、`mmu.o`、`vgic-its.o` 全部 `rc=0`，无警告。
- 未跑完整内核链接（耗时），由常规 `./build.sh` 增量编译接续。

## 运行时配套（来自帖子，非源码改动）

- QEMU 启动参数用 `kernel-irqchip=on`（打补丁后不必再 off）。
- 用 `taskset -c` 绑定同架构大核启动，成功率更高；启动后可切回全核心。
- 熄屏性能下降时执行：
  ```sh
  dumpsys deviceidle disable
  echo yes > /sys/power/wake_lock
  ```
- 越新的 QEMU 不绑核启动失败概率越高；帖子作者反馈 qemu 5.0/6.0 低版本更稳。
- 参考项目：limbo_tensor（https://github.com/wasdwasd0105/limbo_tensor）、virtio-win 驱动。

## 已知局限

KVM 无 GPU 加速，Windows 只能上网/看视频；virtio-gpu 驱动图标更小但图形压力更大。
