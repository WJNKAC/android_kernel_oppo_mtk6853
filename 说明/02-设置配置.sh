# 配置 APatch 所需的内核选项
./scripts/config --file out/.config \
  --enable KALLSYMS \
  --enable KALLSYMS_ALL

# Droidspaces 要求与推荐
./scripts/config --file out/.config \
  --disable USER_NS \
  --enable DEVTMPFS \
  --enable DEVTMPFS_MOUNT

# 取消 KSU 支持
./scripts/config --file out/.config --disable KSU
