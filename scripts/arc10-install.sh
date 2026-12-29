#!/bin/sh
# 把 ARC10 Model 3 / Model Y 离线包（各 10 款）导入车机「车辆模型」App。
# 用法：sh /home/tesla/arc10-install.sh [bundle.tar.gz]
set -eu
PATH=$PATH:/sbin:/usr/sbin:/usr/local/bin:/usr/bin:/bin; export PATH LC_ALL=C

HOME_DIR=/home/thirdparty/apviz-models
BUNDLE=${1:-/tmp/arc10-bundle.tar.gz}
[ -f "$BUNDLE" ] || { echo "[arc10] 找不到数据包：$BUNDLE" >&2; exit 1; }

DATA="$HOME_DIR/data"
mkdir -p "$DATA/state" "$DATA/catalog" "$DATA/models" "$DATA/pictures"
tar -xzf "$BUNDLE" -C "$DATA"

# 合并订阅占位条目（enabled=false，不联网；catalog 已随包导入，App 启动即显示）
SRC="$DATA/state/sources.json"
[ -f "$SRC" ] || echo '{"sources":[]}' > "$SRC"
for link in "https://github.com/arc10/ARC10_Model3_Offline" "https://github.com/arc10/ARC10_ModelY_Offline"; do
  if ! grep -Fq "\"$link\"" "$SRC"; then
    sed -i "s|\"sources\"[[:space:]]*:[[:space:]]*\[|\"sources\":[{\"link\":\"$link\",\"enabled\":false},|" "$SRC"
  fi
done

echo "[arc10] 导入完成："
echo "  Model 3: $(grep -c 'arc3' "$DATA/arc10-models.json" || true) / Model Y: $(grep -c 'arcy' "$DATA/arc10-models.json" || true)"
echo "  catalog: $(ls "$DATA"/catalog/*.json | wc -l)  模型目录: $(ls -d "$DATA"/models/arc* | wc -l)  预览图: $(ls "$DATA"/pictures/*.jpg | wc -l)"

# 重启管理器；不碰 state.json 的车型与当前模型，重启 UI 后仍然保持
if [ -f "$HOME_DIR/scripts/start.sh" ]; then
  sh "$HOME_DIR/scripts/start.sh"
fi
echo "[arc10] 完成，打开车机「车辆模型」即可看到 ARC 10 的 20 款模型"
