# 已处理问题记录

按时间顺序记录编译链路上遇到的问题、根因与处理。

## 1. `--clean` 参数失效（已修复）

**现象**：`./build.sh --clean` 不清理，反而重新生成 defconfig 并继续编译。

**根因**：原 `main()` 调用 `clean_setup` 时没有传 `"$@"`，导致 `clean_setup` 内 `for x in "$@"` 恒为空，`--clean` 检测不到。同时 `--build` 走 `local input_arr=(${input_arr[@]})` 依赖 bash 动态作用域读上层局部变量，两套机制混用。

**处理**：`main()` 改为 `clean_setup "$@"`；`clean_setup` 内改用 `do_clean` / `has_build` 两个标志统一解析参数。语义保持：

- `--clean` = 清理后退出；
- `--build` / 无参数 = 编译；
- `--clean --build` = 清理后继续编译。

**验证**：`bash -n` 通过；打桩 mock make/rm/mkdir 跑四种参数分支，行为符合预期。

## 2. `/usr/bin/as: 未识别的选项 "-EL"`（已修复，方案 A）

**现象**：编译在 `scripts/mod/empty.o` 失败：

```
/usr/bin/as: 未识别的选项 "-EL"
clang-12: error: assembler command failed with exit code 1
make[3]: *** [../scripts/Makefile.build:357：scripts/mod/empty.o] 错误 1
```

伴随 `arch/arm64/Makefile:57: Detected assembler with broken .inst` 警告。

**根因链**：

1. `Makefile:525`：`cc-name=clang` 时无条件 `CLANG_FLAGS += -no-integrated-as`，强制 clang 用外部 gas。
2. `.S` 汇编规则是 `cmd_as_o_S = $(CC) $(a_flags) -c -o $@ $<`（`scripts/Makefile.build:426`），仍经 clang，但 clang 因 `-no-integrated-as` 要找外部汇编器。
3. 脚本 `CROSS_COMPILE=aarch64-linux-android-`，但系统/项目里没有暴露 `aarch64-linux-android-as` 或 `aarch64-linux-gnu-as` 到 PATH。
4. clang 回退到 PATH 里的 x86 `/usr/bin/as`；`arch/arm64/Makefile:95` 的 `AS += -EL`（小端标志）被传下，x86 as 不认 `-EL`。

**处理（方案 A）**：新增 `GAS_DIR`，指向 `android12-5.10/prebuilts/gas/linux-x86`（内有 `aarch64-linux-gnu-as`），并在 `env_setup` 中把 `$GAS_DIR` 前置到 PATH。脚本会校验 `aarch64-linux-gnu-as` 可执行，缺失 `exit 3`。

**验证**：

- 复现：`clang --target=aarch64-linux-gnu -no-integrated-as -c t.s` → 报同样错误。
- 修复后：在 Makefile 实际参数 `--target=aarch64-linux-gnu --prefix= --gcc-toolchain=/ -no-integrated-as` 下，`clang` 成功产出 `ARM aarch64` 的 `.o`。
- 完整编译已推进：`out/` 下生成大量 `.o`（arch/arm64/crypto、block、fs、kernel、lib 等），说明已越过该错误。

**未采纳的方案 B**：加 `-integrated-as` 覆盖 `-no-integrated-as`、改用 clang 集成汇编器。实测也能产出正常 aarch64 `.o`，但老内核 4.14 用集成汇编器存在兼容风险（这正是 Makefile 当年加 `-no-integrated-as` 的原因），故未采用。

## 3. `AS=clang` 无效（已移除）

**背景**：排障 2 时曾在 `build_setup`  opts 里加过 `AS=clang`，试图让汇编器变成 clang。

**为何无效**：

- 该内核 `.S` 汇编走 `$(CC) $(a_flags)`，不经过 `$(AS)`；`$(AS)` 在顶层 `Makefile` / `scripts/Makefile.build` 中没有真实规则调用。
- `arch/arm64/Makefile:95` 有 `AS += -EL`，会把它拼成 `clang -EL`，反而更糟。

**处理**：从 `build_setup` opts 中删除 `AS=clang`。

## 4. `mtk-vcu` 重复符号（已修复）

**现象**：链接 `vmlinux` 时 `ld.lld` 报大量 `duplicate symbol`，均为 `mtk_vcodec_mem.c` 里的函数（`mtk_vcu_mem_init` / `mtk_vcu_mem_release` / `mtk_vcu_set_buffer` / `mtk_vcu_get_buffer` / `mtk_vcu_get_page` / `mtk_vcu_free_buffer` / `mtk_vcu_free_page` / `mtk_vcu_buffer_ref_dec` / `vcu_io_buffer_cache_sync` / `vcu_buffer_flush_all` / `vcu_buffer_cache_sync`），同一个 `mtk_vcodec_mem.o` 在 archive `built-in.o` 里出现两次（一次带符号名、一次带 `.text+偏移`）。最终 `make[1]: *** [Makefile:1184：vmlinux] 错误 1`。

**根因**：`drivers/media/platform/mtk-vcu/Makefile` 中 `mtk_vcodec_mem.o` 被引入两次——第 4-5 行 `mtk-vcu-y += mtk_vcodec_mem.o` 先链入复合目标 `mtk-vcu.o`，第 7 行 `obj-$(CONFIG_VIDEO_MEDIATEK_VCU) += mtk-vcu.o mtk_vcodec_mem.o` 又把它单独列为顶层 `obj-y` 目标，于是链接时同一文件被收录两遍。

**处理**：删除第 7 行末尾的 `mtk_vcodec_mem.o`：

```diff
-obj-$(CONFIG_VIDEO_MEDIATEK_VCU) += mtk-vcu.o mtk_vcodec_mem.o
+obj-$(CONFIG_VIDEO_MEDIATEK_VCU) += mtk-vcu.o
```

该修法与 `history/00-介绍.txt` / `00-说明.txt` 的记录一致。之前核查时源码尚未应用，本次编译实际撞上该错误后已就地修复。

**注意**：改的是**源码目录** `src/4.14.186/drivers/media/platform/mtk-vcu/Makefile`（非 `out/`）。由于 `out/` 是 out-of-tree 构建，Kbuild 会跟踪 Makefile 依赖，增量重编即可；若仍复现，用 `./build.sh --clean --build` 全量重编。

## 5. `scripts/config` 前缀写法（非问题）

`ADD_CONFIG` 混用 `USER_NS`（不带前缀）与 `CONFIG_CC_STACKPROTECTOR_STRONG`（带前缀）。实测 `scripts/config` 会自动补 `CONFIG_` 前缀并转大写，两种写法都正确生成对应 `CONFIG_*`，无需统一。

## 附：`CC_STACKPROTECTOR_STRONG` 状态说明

早期查看 `out/.config` 时该项仍为 `=y`，一度怀疑 `--disable` 未生效。后来确认那份 `.config` 生成于脚本改动之前；重新生成 defconfig 后，该项已是 `# CONFIG_CC_STACKPROTECTOR_STRONG is not set`。判断配置是否生效，需以**当前** `out/.config` 为准。
