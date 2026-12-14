# ALS citsensor "display info won't handle!!!" 逆向报告

目标：`rom-prep/warsaw/citsensor.bin`（= `/odm/bin/hw/vendor.xiaomi.sensor.citsensorservice.aidl`，ARM64 PIE，
.text 0x84000–0xCE580，boledalgo **静态链入主程序**，无独立 libsensor-boledalgo.so；tag 串 @0xBD55）。
工具：llvm-objdump/readelf。

## 1. 分支判据（0xaa7f0 `displayInfoCallback`）

```
proc(obj, ev):                          # 0xaa7f0
  if ev[0x00] != -1: 缓存 obj+0x56c; ==0 时 vtable[7](obj,0)（熄屏 flush）
  elif ev[0x08] != -1: 缓存 obj+0x5a0
  elif ev[0x10] != -1: ==1 时把 obj+0x90 事件入队（Displayinfo2SlpiNotifier）
  elif ev[0x18] != -1:  # display power state
      INFO "display power state: %d, prev state: %d"
      组 48B QSH 消息 {sensorType, id=5, 17.0f, (float)ps, (float)ev[0x20]} → 0x975a4
      失败 "transfer power state to type %d failed"
  elif ev[0x1C] != -1: 缓存 obj+0x5dc（flatmode/HBM）
  else: WARN "display info won't handle!!!" (0xaad78) → return   # 不发 QSH、不更 dbv、不重算 lux
```
记录是 48 字节**稀疏结构**，各 int 字段 **-1 = 未更新**；不比较 display id/type/分辨率/时间戳。
`dbv:%.0f,lux:%.1f,cct:…` 在 0x8a570–0x8a5b8（只有 dbv 有效且变化超阈值才打印）。

## 2. display info 的来源

- (a) 内置轮询 0xa9c1c：读 `/sys/class/backlight/panel0-backlight/brightness` + `/sys/class/mi_display/disp-DSI-0/flatmode_check`
  （副屏 panel1/DSI-1 本机不存在），小读取器 0xaa708（open+read+sscanf "%d"）。
- (b) **外部回调 std::function**（0xaf234/0xaf2b0 → 0xaae80 → proc）：来自厂商 sensor 栈经 SLPI 往返
  （"DisplayId %d Displayinfo2SlpiNotifier…"、"display2slpiNonui/Prox-notifier"）；**全 -1 记录从此路进入**。
- (c) displayInfoManager（thread，ctor 0xb2b70 打开 `/dev/mi_display/disp_feature` O_RDONLY；parser 0xb31xx：
  DC state/flatmode/HBM/aod/displayFrequency；import `vendor.qti.hardware.display.config-V12` 的 BnDisplayConfigCallback/IDisplayConfig）。
  由框架写入的语义字段 = ev[0x18] power state、ev[0x1C] flatmode/HBM、ev[0x20] aod。
  **stock MIUI 经 displayfeature HAL 写 mi_display 驱动再通知回来；Lineage 无人喂。**

## 3. 实测

- strace(18s)：运行期纯 binder，零次 backlight/mi_display/disp_feature 打开 → 事件全靠 binder 推。
- `cmd display set-brightness 0 0.1` 不产生任何 boledalgo 日志；`input keyevent 26` 开关屏 →
  `display power state: 0/1` + `startCalculateLux: drop some sensordata screen on!!!`（ALS 数据在流）。
- init 日志 `value of brightness -99999.000000` → 算法从未拿到显示亮度。
- 属性：`persist.vendor.debug.qshcalapi`、`persist.vendor.debug.cwb.disable`（只切 CWB 管理器）、
  `persist.vendor.sensors.run_als_model`（只选系数模型）→ **没有属性能绕开"全 -1"分支**。

## 4. 修复方案

1. **框架喂 display info（正解）**：Lineage 在亮度/PS 变化时通过
   `vendor.xiaomi.sensor.citsensorservice.ICitSensorService/default`（servicemanager #457，running）推记录，
   至少让 ev[0x18]/0x1C/0x20 之一非 -1。注入点：SystemUI/DisplayPowerController 的 brightness observer，
   或一个持久 shim 服务（监听 DisplayManagerGlobal + Settings.System.screen_brightness）。
   需先在 stock MIUI jar 中确认方法编号/parcel 布局。
2. **属性退化验证**：`setprop persist.vendor.debug.cwb.disable true` + 重启服务，确认无 CWB 时行为（预期仍 WARN）。
3. **二进制补丁**：把 0xaad78 的 reject 重定向到 0xaaa40 只消噪音，**不解决 0 lux**。

## 5. 验证

```
adb shell logcat -c; adb shell setprop ctl.restart citsensorservice
adb shell logcat -s libsensor-boledalgo:V libsensor-displayInfoManager:V &
adb shell input keyevent 26; adb shell cmd display set-brightness 0 0.05; adb shell cmd display set-brightness 0 0.9
```
成功判据：出现 `dbv:<n>,lux:<…>` 且 lux>0，不再只有 WARN；CWB 回调仍在。
