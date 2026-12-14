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
| 装机验证 | 12-13 首次开机成功；当晚状态已远超本包（见下）。首刷实际写入的引导链为**修正版**（无 flag vbmeta + 单层稀疏 super），与 rom-prep 里 12-11 的原始产物存在差异 |
| 设备现状（12-14 下午） | boot=KernelSU Next 内核（`e7ab2936`，干净构建）、init_boot=修复版（音频 `vendor.sku=sun` + adb 免授权）、dtbo=**stock OS4.0.8**、super=**p3 重制版（`1d049637…`，odm 新增 `vendor.display.enable_cwb_notify_sensor=1` 修自动亮度）**、vbmeta=**`1f43d7e1…`（与新 super 匹配，dtbo 描述符=stock）**。上午封备的 warsaw-v1-20261214 与本包的差异仅此一个 odm 属性；二版发布集按同流程重出即可。43 项验收 PASS 36/FAIL 0；唯一硬伤：100W 原装快充认证未过（12-14 下午定界：ADSP 对 AP 驱动零应答，见 README 结论 8） |

## 发布集 warsaw-v1-20261214（12-14 封备，发布以此为准）

位置：构建工作区 `rom-prep/warsaw/release/warsaw-v1-20261214/`（5.4 GB，45 文件，`sha256sum -c MANIFEST.sha256` 45/45 通过）。**注（12-14 下午）：该封备口径保持到当天上午；下午手机上换入自动亮度修复版（super `1d049637…` + vbmeta `1f43d7e1…`，改动=odm 显示属性一行，设备树 `configs/sensors/sensors.mk` 未提交段）。二版发布集重出时纳入即可，其余 43 文件不变。**

| 内容 | 明细 |
| --- | --- |
| images | `super.img`（p3，`c4851dc2`，含相机 FD 修复/风扇页/Aperture/指纹修复）、`vbmeta_system.img`（`342489ae`）、`vbmeta.img`（干净重签版 `042122e1`）、`boot.img`（KernelSU 内核 `e7ab2936`）、`init_boot.img`（`a701033b`，音频 sku + adb 修复）、vendor_boot / dtbo（stock OS4.0.8）/ pvmfw / recovery、`images/device/`（实机 dd 全量分区备份） |
| source | 设备树完整快照 tar、vendor 元数据（不含 5.2 GB 闭源 blob，符合开源口径）、frameworks_base/Settings/device 树上游 diff、内核来源说明（上游仓 + base commit `c4127a25` + 构建目标 + KernelSU patch） |
| LEGAL-REVIEW.md | 发放办法备忘（内部工作记录）：img 里混着小米/高通私有驱动，**公开就只发源码+补丁**、私有件由用户从自己机器的原厂包提取；内核是我们重编的，源码与改动已附上；对外名走中性（如 `warsaw-aosp-<date>`），"LineageOS" 只在描述兼容时提 |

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

## 下载渠道

- **仓库地址（已定）**：https://github.com/942314336/warsaw-lineage-24-open-source
- GitHub Releases（主渠道）：**已挂链** https://github.com/942314336/warsaw-lineage-24-open-source/releases/tag/warsaw-v1-20261214 —— 只发源码+补丁（img 里混着私有驱动，刷机的人本来就自取原厂）：`warsaw-v1-20261214-source.tar.gz`（34.9 MB，SHA-256 `bf9061a91f5e77779103a7f3bc7968105a2c2301111f82c272ca4c54c16d45d4`）+ 封存集 MANIFEST（45 文件全量哈希，img 不上传、供本机备份对账）+ 发放办法备忘。可刷二进制整包等国内下载方案定了再挂（zip 4.1 GB 国内直下慢）。
- SourceForge：□ 待定（uwuAOSP 同款，国内友好度中等）
- 网盘：**进行中**——可刷整包二版已打包好（2026-12-15）：`warsaw-v2-20261215-flashable.zip`（内含 8 件可刷镜像 + recovery + 一键脚本 flash.bat/flash.sh（fastboot.exe 已内置）+ FLASHING.md + 先看我在.txt + SHA256SUMS.txt——格式对齐圈内 fastboot 一键包习惯），包与 zip 的全量哈希在 Windows `draft-03ee223e-…/rom-prep/warsaw/release/warsaw-v2-20261215-flashable*/`。上传网盘后把链接 + zip SHA-256 一并公示（酷安/B站帖子里同步 announce）。

发布检查单（12-15 更新）：把调试链的修复固化回源码树（音频 sku、sepolicy、`pixel_pitch` overlay、FD 回补、风扇 Settings 页、Aperture/MiuiCamera 取舍、可选 KernelSU、**自动亮度 CWB 开关（已在设备树未提交段，重出时一并提交）**）→ **重出二版整包**（12-15 已完成可刷版：v2 = v1 boot 链 + 含 CWB 开关的新 super/vbmeta，逐文件哈希对过真机在刷的那两个；设备树 +1 行 sensors.mk 仍未提交，随树一起入库时同步源码快照）→ 快充两个对照实验收口（p5 对照刷一次；E 盘回来跑全 stock 对照，实测 MIUI 下 `verified`）→ 门禁止刷/通话/银行回归 → 本目录四份文档终审 → 渠道挂链 → 酷安/XDA 发帖。
