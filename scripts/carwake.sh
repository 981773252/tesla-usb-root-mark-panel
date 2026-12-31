#!/bin/sh
# 点亮车机中央屏（车辆驻车仅开空调时 QtCar 处于 DisplayStateOff / 黑屏）
# 原理：QtCar 的 DisplayStateManager 监听本地数据值 CD_displayState，
#       写入 "2"（Accessory）会让 UI 重新进入可交互亮屏状态，再把背光调亮。
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/var/run/dbus/system_bus_socket
export DISPLAY=:0

dbus-send --system --print-reply --dest=com.tesla.CenterDisplay /LocalDataValue \
  com.tesla.LocalDataValue.DataSetValueRequest \
  string:CD_displayState variant:string:"2" >/dev/null 2>&1

dbus-send --system --print-reply --dest=com.tesla.DisplayManager /CenterDisplay \
  com.tesla.DisplayManager.BacklightControl double:30.0 >/dev/null 2>&1

echo "wake-sent"
