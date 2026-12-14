# warsaw v2 可刷整包（2026-12-15）

按日期发布的第二版，这版是**下载即刷**的镜像整包（v1 只发了源码+补丁）。

## 内容

8 件可刷镜像（boot 链 7 件 + super）+ recovery.img + FLASHING.md + 包内说明 + SHA256SUMS.txt，外加**一键刷机脚本**：`flash.bat`（Windows，双击跑，附赠 `tool/` 里的 fastboot.exe + USB 库，用户不用自己装 SDK）和 `flash.sh`（Linux/macOS）。
位置：`rom-prep/warsaw/release/warsaw-v2-20261215-flashable/`，压缩包 `warsaw-v2-20261215-flashable.zip`（哈希见同目录 `.sha256`）。

## 相对 v1 的唯一功能变化

**自动亮度修复**：屏下光感的算法（citsensorservice 内静态链的 boledalgo）需要显示系统经 binder 喂一路 CWB"屏幕当前亮度"记录，v1 里这路记录全 `-1` 被拒收，lux 冻结。修复 = ODM 属性 `vendor.display.enable_cwb_notify_sensor=1`（设备树 `configs/sensors/sensors.mk` +1 行），已编进 v2 的 super.img + vbmeta.img。

换的文件只有这两个，其余 7 件与 v1 逐哈希相同：

| 文件 | SHA-256 |
|---|---|
| super.img | `1d049637ba930184d8c32e31d72bc5d12dd127404eb40a15d1410e4764033b7d` |
| vbmeta.img | `1f43d7e17f7d14a12178050e5de1bc10f77ecdb38c14307d1524ae97616794ad` |

这两个哈希 = 12-14 14:52 刷进真机并当场验证自动亮度正常（`mAmbientLux` 实时刷新、boledalgo `dbv/lux/CWB` 流正常）的那一对，**包内文件与在刷设备逐字节一致**。

## 说明

- 已知遗留不变：原装 100W 快充 ~8W（卡在小米充电器认证，见 STATUS.md §四）；门禁止刷/银行人脸未逐项验证。
- 设备树里那 +1 行 sensors.mk 改动尚未提交（树还有一批调试段 M 文件待整理），源码快照下轮随树一起更新。
- 二进制走网盘分发（GitHub 只挂源码的口径不变），链接定了公示。
