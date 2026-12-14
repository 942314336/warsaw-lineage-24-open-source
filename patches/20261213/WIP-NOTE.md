# WIP：2026-12-13 工作区改动（未提交、未编译、未装机）

生成方式：对基线 tag `warsaw-20261027` 状态的两棵树取 `git diff` + untracked 清单，时间 2026-12-13 22:13（Asia/Shanghai）。

**先说风险：** 生成这份快照时，产生这些改动的会话仍在活跃（`FanService.java` 最后 mtime 12-13 22:06，早于本快照仅 7 分钟）。这份 diff 可能是**中途状态**，不代表最终版本。要正式开源这些改动前，应回源树重新导出。

## 12-13 深夜更新（A 实测）

这份快照不是终态，两个方向在快照之后都已**实现并刷进手机**：

- **相机回补**：最终采用的是「放回 stock ODM 6 项」方案（`com.mi.node.fd.so`、`libvega_common*.so`、`facefocus_models/` 3 模型 + stock 版 `chiusecaseselector.so` + `camxoverridesettings.txt` 的 `FDEnableAttribute=2`），经 super-p1 永久写入，重启后相机预览/拍照/录像全过，谷歌相机 BSG 移植版实测可拍。本目录 blobs 清单与此一致。
- **风扇**：终态**不是独立 App**，而是 Settings 内置「散热风扇」页（六档 + 游戏自动加速 + 充电/夜间静音 + 运行状态显示，system uid 直写 sysfs、不需要 root），经 super-p3 刷入并实测；自动曲线 12-13 深夜改为「<40°C 停转，≥40°C 从 1 档起，45/52/60°C 升 2/3/4 档」。
- **`libvega_common_ecd.so` 重复的疑点解除**：与 stock 对比确认原厂就是两个逐字节相同的文件，不是复制错误（下方"已知可疑点"段按此作废）。
- 本快照**未包含**的后续修复：音频 `ro.boot.product.vendor.sku=sun`、SystemUI overlay `pixel_pitch=56.8`（锁屏指纹图标）、`/sys/devices/virtual/thermal` 读取 + sepolicy、KernelSU 内核集成。这些以设备树 diff 另行导出后再收进来。

## 12-14 下午更新（A 实测）

- **新增一项设备树未提交改动：`configs/sensors/sensors.mk` +1 行 `vendor.display.enable_cwb_notify_sensor=1`**——自动亮度修复（根因链与验证见 `agent-reports/als-citsensor-re.md` 和 README 结论 8）。已随 odm 重建刷入实机验证，重出二版包时随其他 WIP 一并提交。
- 本目录新增 `agent-reports/` 四份：快充认证链终裁（`pd-auth-chain-re.md`，含 E1/E2 实测与素材更正）、屏下光感逆向（`als-citsensor-re.md`）、内核 PD 配置对比（`kernel-pd-diff.md`，顶部有更正标注）、光感首轮逆向（`als-vsync-reverse.md`）。

## 与已装包的关系

已装机的是 2026-12-11 19:45 的包；这些改动全部晚于它，**没有进过任何编译产物**。别把它们当成手机上的功能。

## 改了什么

设备树（14 文件，+661/−91，`device-working.diff`）：

- **风扇应用重写**：`FanService.java`（+263）、`FanPreferences/FanPwmController/FanSettings`。新增能力从新字符串资源可读：六档风扇（关闭/静音/均衡/性能/极速/自动）、前台游戏或持续高负载自动加速、充电期间限静音档、夜间（23:00–07:00）限静音档、运行状态与调速原因显示，中英双语。
- **相机组件回补入口**：`camera.mk`、`proprietary-files.txt`（+6 条）、`extract/module-rules.json`（+111 行提取规则）——方向是把 lrqtech 在 `retire Vega` 提交里剔除的相机增强组件加回来。
- `vendor-bootconfig.txt` +1 行、`lineage_warsaw.mk` +5 行（产品挂载）。

vendor 树（5 文件，+134/−9，`vendor-working.diff`）：

- `Android.bp` +96 行：为回补的专有库补 `cc_prebuilt` 编译安装规则。
- `warsaw-vendor.mk` +7、`docs/payload-sha256.json` +32：打包与哈希登记。
- `camxoverridesettings.txt` 与 `com.qti.chiusecaseslector.so`：相机 override 与用例选择器的二进制/配置微调（LFS 指针变更）。

## 回补的二进制（blobs/，约 50 MB，小米专有）

`libvega_common.so`、`libvega_common_ecd.so`（各 23 MB）、`com.mi.node.fd.so`（964 KB）、`facefocus_models/`（4.8 MB，3 个 Vega 人脸模型）。路径为 vendor 树内 `proprietary/` 相对路径；应用时先按 `proprietary-files.txt` diff 核对清单。

~~已知可疑点~~（12-13 深夜已解除，A 实测）：`libvega_common_ecd.so` 与 `libvega_common.so` 哈希完全相同（`e26e9387…）——与 OS4.0.8 stock 对照后确认**原厂本来就是两个逐字节相同的文件**，不是复制错误。

## 怎么用

```bash
cd <源码树>
git -C device/xiaomi/warsaw apply device-working.diff
git -C vendor/xiaomi/warsaw apply vendor-working.diff
cp -a blobs/proprietary vendor/xiaomi/warsaw/   # 覆盖前核对 blob 哈希
```

之后按 BUILD.md 第 2 步重新跑 verify（新增文件会改变哈希清单），再编译。**预期未验证**：相机回补是否稳定、风扇新 UI 是否开机自启正常，都没有实测记录。
