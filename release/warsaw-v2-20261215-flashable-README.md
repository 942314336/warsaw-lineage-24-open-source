# warsaw v2（2026-12-15）可刷整包 — 先看这个

红米 K90 至尊版（warsaw）LineageOS 24 自编整包，下载解压后**直接 fastboot 刷入就能用**，不需要自己编译。

## 这个包里有什么

| 文件 | 刷到哪 |
|---|---|
| boot.img | boot |
| init_boot.img | init_boot |
| vendor_boot.img | vendor_boot |
| dtbo.img | dtbo |
| pvmfw.img | pvmfw |
| vbmeta.img | vbmeta（**裸刷，千万别加 --disable-verity 之类的 flag**） |
| vbmeta_system.img | vbmeta_system |
| super.img | super（整块超级分区，约 5G，普通数据线 2 分钟左右） |
| recovery.img | recovery（可选，日常用不到） |
| flash.bat | **Windows 一键刷**：手机进 fastboot 后双击就行，全程有提示 |
| flash.sh | Linux/macOS 一键刷（`sudo ./flash.sh`） |
| tool/ | Windows 用的 fastboot.exe + USB 接口库（脚本自动调用，不用单独装 SDK） |
| FLASHING.md | 完整刷机说明（十条铁律都在里面，动手前通读一遍） |
| SHA256SUMS.txt | 全部文件的 SHA-256 校验值 |

## 懒人路线

Windows：解压 → 手机关机按 音量下+电源 进 fastboot → 双击 `flash.bat` → 两次回车确认 → 等它刷完自动重启。首次开机 2-3 分钟。

下面是手动流程（Linux/macOS 或想自己盯着刷的）。

## 快速刷机顺序（细节以 FLASHING.md 为准）

前置：Bootloader 已解锁；电量 60% 以上；数据线直插机箱后面板。**解锁和刷机都会清空全部数据，先备份。**

```
fastboot flash boot        boot.img
fastboot flash init_boot   init_boot.img
fastboot flash vendor_boot vendor_boot.img
fastboot flash dtbo        dtbo.img
fastboot flash pvmfw       pvmfw.img
fastboot flash vbmeta      vbmeta.img
fastboot flash vbmeta_system vbmeta_system.img
fastboot flash super       super.img
fastboot format userdata
fastboot format metadata
fastboot reboot
```

这机器起不来 fastbootd，以上全部在 bootloader fastboot（关机按 音量下+电源 进入）里刷。
首次开机约 2-3 分钟。刷完进 `设置 → 关于` 看到 LineageOS 24.0 版本号即成功。

**翻车自救**：反复启动失败后槽位会被标"不可引导"，之后刷什么都报 Load Error——先 `fastboot set_active a` 再试；刷写中途被打断引导界面装死，长按电源 15 秒重启即可。

## 校验下载完整性

解压后在同目录执行（Git Bash / Linux）：

```
sha256sum -c SHA256SUMS.txt
```

Windows PowerShell 单个文件可用：`Get-FileHash .\super.img -Algorithm SHA256`

## v2 相对 v1 的变化

- **自动亮度修好了**：屏下光感需要显示系统喂一路"屏幕当前亮度"数据（CWB），v1 缺这路数据导致自动亮度数值冻住；v2 的 super.img + vbmeta.img 已把开关焊进 ODM 分区，刷机即带。其余镜像与 v1 相同。
- 已知遗留：原装 100W 快充目前约 8W（卡在小米充电器认证）；门禁/银行人脸等未逐项验证。

## 说明

- 这是个人自编包（UNOFFICIAL），适配上游源码来自 lrqtech 的开源设备树，踩坑全记录与源码见：
  https://github.com/942314336/warsaw-lineage-24-open-source
- 刷机造成的任何后果自负（包括但不限于变砖），听劝。
