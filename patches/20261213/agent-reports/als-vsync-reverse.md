# warsaw 屏下 ALS 的 vsync/DRI 测量路径逆向报告

> 来源：只读研究助理；静态分析为主（调研期间设备 adb 已掉线，未做在线验证）。
> 结论摘要见文末。

## 0. 关键文件索引

| 角色 | 路径 |
|---|---|
| SSC 驱动 registry 出厂默认 | `/odm/etc/sensors/config/sm8750_tcs3720_fb.json`（stock 同名文件与我们的 odm.img 内文件 sha256 逐字节一致） |
| 面板模型/标定 | `/mnt/vendor/persist/sensors/lightSensorCali.json`、`Lux_F_channel_data.txt`；ODM `…/etc/sensors/config/lightSensorConfig.json` |
| 运行时消费者（核心） | `/odm/bin/hw/vendor.xiaomi.sensor.citsensorservice.aidl`（rc: `init.boled.lightsensor.rc`、`vendor.xiaomi.sensor.citsensorservice.aidl.rc`，`late_start`，开机自启） |
| SSC 通道 | `/vendor/bin/sscrpcd sensorspd adsp`、`libsnsapi*.so`、`/vendor/dsp/adsp/sns_tppe.so` |
| HAL 上报 | `/vendor/lib64/sensors.qsh.so`（类 `ambient_light / ambient_light_raw / ambient_light_strm / fod`） |
| 显示侧 | dtbo `mdp_vsync` pinctrl（TLMM gpio86/gpio87）；vendor_dlkm `msm_drm.ko`（含 mi_display/CWB/FOD） |
| init 权限 | `vendor/etc/init/init.vendor.sensors.rc` 只 chown/chmod persist 路径并 start vendor.sensors，**无任何脚本写 registry 值** |

## 1. DRI/vsync 的真实语义

- `SNS_STD_SENSOR_ATTRID_DRI` 在 `sns_tppe.so` 中存在：DRI = 传感器 INT 引脚 Data-Ready 中断。
  `dri_irq_num=-1`、`is_dri=0` 是**出厂产品默认**（stock persist registry 同样 0/-1），驱动走 FIFO/定时轮询。
- vsync 路径：registry `.als.def_config` 有 `vsync_irq_num=86`、`vsync_freq=60`、`vsync_invert=0`、**`a_vsync_en=0`**；
  prox 侧 `p_vsync_en=1` 且带 9 通道 `p_sync_delay_us_0..8`（消隐期固定延时采样）。
  GPIO86 = TLMM，我们的 dtbo 与 stock dtbo 都含 `mdp_vsync` pinctrl（gpio86/87）；`msm_drm.ko` 有 `MDP_VSYNC_SEL`/`INTF_*_MDP_VSYNC_*` 寄存器操作。
  → **DT/内核侧没有缺失**，`a_vsync_en=0` 也是产品默认。

## 2. 真正"消面板光"的机制（运行期软件闭环）

`citsensorservice`（ODM HAL，SELinux 域 `vendor_hal_citsensorservice_xiaomi_default`）：
1. 经 `android.frameworks.sensorservice.ISensorManager/default` 订阅 `TCS3720 ALSPRX Ambient Light Sensor Raw Data`（type 33171111，20ms）；
2. 监听 `/sys/class/backlight/panel0-backlight/brightness`（`ro.vendor.sensor.maxbrightness=8191` 归一）；
3. 用 **CWB（Concurrent WriteBack）** 抓一帧真实显示内容（`requestFramebuffer`、`onCwbSuccess/onCwbError`、`persist.vendor.sensors.used.framebuffer`、`CWB_ALS: Bightness/RGB3/RGB4`）；
4. 结合 `lightSensorCali.json` 的 `panel_Info_cali.data_b`（每行=背光档→ch0..ch3 自发光模型）算 `dbv/lux/cct`，
   再经 `updateTcs3720RegistryInfo`（sns_registry QMI）把面板模型/背光写回 SSC，驱动做 `ambient = raw − panel(backlight)`；
5. 结果经 `sensors.qsh.so` 的 `ambient_light` 以 on-change（`a_thrs_width=10`，10%）上报。

## 3. 我们 ROM 的断点（logcat 证据）

- `citsensorservice` 活着，但**反复找不到 `android.frameworks.sensorservice.ISensorManager/default`**
  （"could not be found trying to start it as a lazy AIDL service"，207 次），另有 `avc denied {read} system_prop`。
- 抓取期间 system_server 在重启循环。
- 因此：raw 订阅没建立 → 面板模型/背光从未回写 → SSC 只按默认出静态值（~114–122），仅订阅/灭屏瞬间动一下。与现象完全吻合。

## 4. 修复路线（按可行性）

1. **喂饱 citsensorservice**：确保 system_server 稳定；加 `on property:sys.boot_completed=1` 后 restart
   `vendor.xiaomi.sensor.citsensorservice.aidl`；补齐 sepolicy（`fwk_sensor_service:service_manager find`、`system_prop` read 等）。
2. **验证 CWB 闭环**：测 `persist.vendor.sensors.used.framebuffer`（Lineage 没有 MIUI framework 去设置它）；
   若 `onCwbError`/`setCWBOutputBuffer ERROR` 刷屏，说明 composer/IDisplayConfig 不支持其 CWB ROI，需要退化到"仅背光模型"或关掉抓帧。
3. **（最后手段）registry vsync 实验**：ODM json `.als.def_config.a_vsync_en=1`（ver 递增）+ 备份并清空
   `/mnt/vendor/persist/sensors/registry` 触发重 seed；若响应特性变化，说明 SSC 在等 GPIO86 mdp_vsync。

## 5. 一键验证（设备在线时）

```sh
adb shell "logcat -d | grep -E 'citsensorservice.*(startCalculateLux|CWB|Registry|backlight|registry)'" | tail -30
adb shell "dumpsys sensorservice | grep -iE 'ALSPRX|Light sensor|citsensor'"
adb shell 'while :; do dumpsys sensorservice | grep -m2 -A1 "Light sensor"; echo ---; sleep 1; done'
adb shell "logcat -b all -d | grep 'avc.*citsensor'"
```
成功判据：遮屏 2s 内 lux < 20；关灯掉值；拉背光时 raw ch0 大幅动而 processed lux 基本不动；出现 `dbv:…lux:…` 行。

## 6. 结论

`is_dri=0 / dri_irq=-1 / a_vsync_en=0` 是出厂默认（stock 相同），不是病因；ALS 消屏光靠 citsensorservice
（raw 订阅 + backlight sysfs + CWB 抓帧 + lightSensorCali 面板模型 → sns_registry 运行期写回 ADSP）。
我们 ROM 的断点极可能是该服务的 `ISensorManager` 解析失败导致闭环未启动；优先修 sepolicy/启动顺序，DT/内核无需改动。

## §8 在线验证补充（2026-12-14 13:0x，设备在线时实测）

- `setprop ctl.restart citsensorservice` 后服务能成功连上 `ISensorManager/default`（servicemanager 日志 "Found ... in framework VINTF manifest"），
  **CWB 也工作**（`libsensor-boledalgo: size of cwb length 15, center 514, 190`），raw 流订阅在位（sensorservice：0x83f connections=1、pid=citsensorservice）。
- 但启动日志显示：`value of brightness -99999.000000`（启动瞬间读背光失败），
  `value of cali 24, 5, 0.000000, 0.000000, 0.000000`（部分标定为零），
  `value of coefs 9, -99999 ...`。
- 背光节点本身可读且随设置变化（`/sys/class/backlight/panel0-backlight/brightness` 41→4975，
  `/sys/class/mi_display/disp-DSI-0/brightness_clone` 38→4835）。
- 改变亮度后出现关键日志：**`W libsensor-boledalgo: display info won't handle!!!`** → 亮度通知到达但被丢弃，
  随后没有任何 `dbv:/lux:` 计算日志，CWB 也没再回调 → processed lux 恒 0。
- 残余 avc：`avc denied { read } system_prop`（1 条，citsensorservice 域）。
- 结论补充：闭环的"喂数据"环节没通 —— citsensor 认为 display info 不可处理（疑似 displayId/type 或
  `disp_feature` ioctl 返回值与 MIUI 框架下不同），而不是 HAL 缺失或 raw 订阅失败。下一步需要反编译
  `libsensor-boledalgo` 中 `display info won't handle` 分支的判据（或抓 MIUI 下的 disp_feature ioctl 参数）。
