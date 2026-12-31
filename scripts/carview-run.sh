#!/bin/sh
# 车机 /home 与 /var 都是 noexec 挂载，carview 只能放到可执行的 /run 下再运行。
# 二进制本体保存在持久化的 /home/tesla/carview，每次调用时同步到 /run/car-menu/bin。
BIN_SRC=/home/tesla/carview
BIN_DIR=/run/car-menu/bin
BIN_RUN=$BIN_DIR/carview
if [ ! -x "$BIN_RUN" ] || ! cmp -s "$BIN_SRC" "$BIN_RUN" 2>/dev/null; then
  mkdir -p "$BIN_DIR" 2>/dev/null
  cp -f "$BIN_SRC" "$BIN_RUN" 2>/dev/null
  chmod 755 "$BIN_RUN" 2>/dev/null
fi
exec env -u LD_LIBRARY_PATH "$BIN_RUN" "$@"
