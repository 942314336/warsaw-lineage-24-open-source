# 发布信息：lineage-24.0-20261211-UNOFFICIAL-warsaw

## 成品

| 字段 | 值 |
| --- | --- |
| 文件名 | `lineage-24.0-20261211-UNOFFICIAL-warsaw.zip` |
| 大小 | 4,126,990,363 字节（4.1 GB） |
| SHA-256 | `7a1d1d0041195875942343a36580a63a233c7576f32df976a7fddb426146224e` |
| flavor | `lineage_warsaw-userdebug`（对外发布前建议重出 `user`） |
| 系统标识 | Android 17，`CP2A.260605.016 test-keys`，`ro.lineage.version=24.0-20261211-UNOFFICIAL-warsaw`（真机 getprop 核验） |
| 设备 | REDMI K90 Ultra（warsaw），SM8750，M332BF |
| 装机验证 | 12-13 首次开机成功并在用（固件 OS4.0.8.0.XHPCNXM 基线）。当晚 adb 核验：Wi-Fi 已连网取得 DHCP、SIM `LOADED`、指纹/NFC feature 声明正常。首刷实际写入的引导链为**修正版**（无 flag vbmeta + 单层稀疏 super），与 rom-prep 里 12-11 的原始产物存在差异，正式发布前会重新出一套对齐的镜像清单 |

## 源码身份

- 三件套 tag：`warsaw-20261027`（lrqtech，device/vendor/kernel）
- 平台快照：`../source/snapshot.xml`（1241 仓全钉 revision，SHA-256 见 SHA256SUMS.txt）
- 平台补丁：36 个，清单 `patches/platform/series.json`（在设备树内）
- 本包不含任何私有提交（两棵树 HEAD 均为 lrqtech 作者提交，A 级核验）

## 产物位置

| 物 | 位置 |
| --- | --- |
| zip / ota zip / super.img | WSL `/home/dong/android/lineage-warsaw/out/target/product/warsaw/` |
| 可刷镜像 15 件（boot 链 7 + recovery + dlkm×2 + 逻辑分区 5） | Windows `draft-03ee223e-…/rom-prep/warsaw/images/`（哈希见 SHA256SUMS-images.txt） |

## 下载渠道（发布时填）

- GitHub Releases：□ 待定（zip 4.1 GB，单文件限额内但国内下载慢）
- SourceForge：□ 待定（uwuAOSP 同款，国内友好度中等）
- 网盘：□ 待定（补链接 + SHA256 一并公示）

发布检查单：重出 user 变体 → 相机/NFC/指纹/通话过一轮 → 本目录四份文档终审 → 渠道挂链 → 酷安/XDA 发帖。
