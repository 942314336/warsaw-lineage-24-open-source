# WIP：2026-12-13 工作区改动（未提交、未编译、未装机）

生成方式：对基线 tag `warsaw-20261027` 状态的两棵树取 `git diff` + untracked 清单，时间 2026-12-13 22:13（Asia/Shanghai）。

**先说风险：** 生成这份快照时，产生这些改动的会话仍在活跃（`FanService.java` 最后 mtime 12-13 22:06，早于本快照仅 7 分钟）。这份 diff 可能是**中途状态**，不代表最终版本。要正式开源这些改动前，应回源树重新导出。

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

**已知可疑点（A 实测）**：`libvega_common_ecd.so` 与 `libvega_common.so` 哈希完全相同（`e26e9387…`），是逐字节副本。原厂固件里这两个库大概率内容不同——这更像 WIP 阶段复制错了文件，不是最终态。用这批 blob 前先从 HyperOS 固件重新提取核对。

## 怎么用

```bash
cd <源码树>
git -C device/xiaomi/warsaw apply device-working.diff
git -C vendor/xiaomi/warsaw apply vendor-working.diff
cp -a blobs/proprietary vendor/xiaomi/warsaw/   # 覆盖前核对 blob 哈希
```

之后按 BUILD.md 第 2 步重新跑 verify（新增文件会改变哈希清单），再编译。**预期未验证**：相机回补是否稳定、风扇新 UI 是否开机自启正常，都没有实测记录。
