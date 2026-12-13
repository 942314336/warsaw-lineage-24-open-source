# LineageOS 24 on REDMI K90 Ultra（warsaw）—— 一台国行机器的自编与首刷记录

English: 待同步。

这不是一份 ROM 介绍，是「我们从零把 LineageOS 24 在 K90 Ultra 上编出来并刷进手机」这件事的完整交代：源码身份、构建环境、踩过的坑、实际走通的刷机路径、产物哈希，以及现在还没通过的东西。

## 五条最值得看的结论

1. **手机上现在跑的包**（`lineage-24.0-20261211-UNOFFICIAL-warsaw.zip`，4.1 GB，SHA-256 `7a1d1d00…`）可以用 lrqtech 公开的三件套源码 + 36 个平台补丁 100% 复现，不需要任何我们私有的源码改动。[A 实测 + B 可复现]
2. **国行这台机器（固件 OS4.0.8.0.XHPCNXM）能跑基线为 OS4.0.0.15 的设备树**——目前只有一台机器、一次开机作证。[C 单次]
3. **这台机器的 LineageOS Recovery 能起来、能进 sideload 页面，但 sideload 四次断开**；fastbootd 在原厂系统下也起不来。最终可用的安装路径是 bootloader fastboot 直刷 boot 链 + 整块 `super.img`（见 FLASHING.md）。[A 实测]
4. **首刷经历了两个通宵、四层根因才点亮**（按发现顺序）：a) vbmeta 带 disable-flags 刷入会让 ABL 拒载整条链——全套无 flag 自签即可；b) `super` 曾被双重稀疏化（对已稀疏的 img 又套一层 img2simg），liblp 读不出逻辑分区，表现为反复重启；c) 启动失败若干次后 ABL 会把 slot a 标成不可引导，此后**任何**启动都报 Load Error——每次失败后必须先 `set_active a`；d) 早期那次卡 fastboot 循环则是 misc/metadata 状态残留。12-13 白天完成首次开机。[A 实测]
5. **源码树里有未提交的工作区改动**（风扇服务重写、相机 Vega/FD 组件回补，约 1400 行），产生于 2026-12-13，**不在已装的 20261211 包里，也没编译过**。本仓库把它作为 WIP 补丁收在 `patches/20261213/`，不要与已装包混谈。[A 实测]

## 本文用词

| 词 | 含义 |
| --- | --- |
| warsaw | REDMI K90 Ultra 的设备代号（SM8750，骁龙 8 Elite，机型型号 M332BF） |
| 三件套 | lrqtech 的 device / vendor / kernel 三个 GitHub 仓库（`*_xiaomi_warsaw_lineage24`） |
| 36 补丁 | 打在 LineageOS 平台源码上的配套补丁，清单见三件套里的 `patches/platform/series.json` |
| snapshot.xml | `repo manifest -r` 生成的钉死全部 1241 仓 revision 的源码快照，本包的身份证明 |
| boot 链 | 进 fastboot 直刷的 7 个小镜像：boot / init_boot / vendor_boot / dtbo / pvmfw / vbmeta / vbmeta_system |
| super.img | 打包全部逻辑分区（system/vendor/product/system_ext/odm/dlkm）的单盘镜像，5.16 GB |
| 证据等级 | A 本机实测 · B 可复现 · C 单次观察 · D 推断 |

## 这个目录里有什么

| 文件 | 内容 |
| --- | --- |
| `README.md` | 本文件 |
| `BUILD.md` | 从 snapshot.xml 复现整包（含环境要求与国内镜像坑） |
| `FLASHING.md` | 实际走通的刷机路径与三次翻车记录 |
| `LICENSE-NOTES.md` | 许可与署名：哪些代码什么证，哪些是小米专有二进制 |
| `source/snapshot.xml` | 源码快照（SHA-256 `6687e3b5…`，见 release/SHA256SUMS） |
| `patches/20261213/` | WIP 未提交改动：两棵树的工作区 diff + 需回补的相机 blob（约 50 MB） |
| `release/` | 成品包信息：SHA256SUMS、RELEASE-INFO |

## 时间线

| 日期 | 事件 |
| --- | --- |
| 10-15 ~ 10-27 | 上游：lrqtech 三件套提交，发布 tag `warsaw-20261027` |
| 12-10 | 源码同步（200 GB，googlesource 掐死后改走 TUNA）；构建 #1/#2 死於 OOM，#3 死於磁盘挤爆引发的 EIO |
| 12-11 19:45 | 出包成功：`lineage-24.0-20261211-UNOFFICIAL-warsaw.zip`（全程含排障约 3h55m） |
| 12-11 晚 | 首刷（7 镜像）失败卡 fastboot → 探明 misc/metadata 状态残留 → 回 HyperOS 救砖成功 → 21:48 增编 `super.img` |
| 12-12 深夜 ~ 12-13 | 两个通宵排障：super 整块直刷 → ABL 拒载（disable-flags 元凶）→ 全套无 flag 自签链加载 OKAY → 循环重启（双重稀疏 super 元凶）→ 修正后暴露 slot 不可引导状态陷阱（`set_active a` 铁律）→ 12-13 白天**首次开机成功**，当晚 Wi-Fi 连网、SIM 识别验证通过 |
| 12-13 | 树上出现未提交 WIP（风扇服务重写、相机组件回补）；本开源目录当晚整理生成（快照 22:10） |

## 1. 设备与来源

设备：REDMI K90 Ultra（warsaw），SM8750，BL 已解锁。首刷前系统为 HyperOS **OS4.0.8.0.XHPCNXM**（production，无 root）。[A]

上游源码：lrqtech 的三个仓库，公开分支 `lineage-24.0`，协调发布 tag `warsaw-20261027`。参考固件基线 **OS4.0.0.15.XHPCNXM**，构建 `17OS4.0.260920.220420124.QCPECN.S`（出处：设备树 `docs/PROVENANCE.md`）。lrqtech 本人声明该树**非官方**、未过 LineageOS 官方设备审核（`docs/OFFICIAL_SUPPORT.txt`）。

一个已知错位：我们的手机固件是 0.8，树基线是 0.15。这台跑得动；换 0.8 之外固件的人需要自行对齐（见第 10 节给维护者的问题）。[C]

## 2. 这个包由什么组成

```
LineageOS 24 平台（Android 17, CP2A）           ← snapshot.xml 钉死 1241 仓 revision
  + 36 平台补丁（lrqtech 提供，基线哈希在 series.json）
  + 三件套 device/vendor（tag warsaw-20261027 状态，vendor 含 5559 个 LFS blob）
  + 预编译 GKI 内核 Image + 78 个签名模块（vendor 树自带，无需 Kleaf 工作区）
  → bacon → lineage-24.0-20261211-UNOFFICIAL-warsaw.zip + 15 个可刷镜像
```

已装包与上述源码一一对应，**树里没有我们的提交**。[A：`git log` 两棵树的 HEAD 全部作者是 lrqtech]

## 3. 构建：环境与三个真实的坑

环境：WSL2 Ubuntu 24.04，12 核，内存调至 48 GB + 16 GB swap，磁盘余量 300 GB 以上。lunch 目标 `lineage_warsaw-cp2a-userdebug`，作者要求不跳过 soong 测试（构建动作近 20 万个）。

坑一，网络：`android.googlesource.com` 直连被掐。把 manifest 里 AOSP remote 整体改走清华 TUNA 镜像后，同步速率从卡死变成 5 GB/分钟级。[A]

坑二，内存：`soong_build` 分析阶段峰值 25–30 GB。第一次 24 GB 配置被 OOM 杀两次。[A]

坑三，磁盘：WSL vhdx 随 `out/` 膨胀挤爆宿主盘，文件系统报 EIO，留下 **8726 个零字节文件**和若干「非零但截断」的中间产物（例如 `libplatformprotos.a` 报 truncated）。逐个排雷不可行，最终做法：删光 `out/soong/.intermediates`、`out/target`、`out/host`，**只保留 Soong 分析缓存**（省回每次 40 分钟），全量重编一次通过。[A]

## 4. 安装：为什么最后走 super.img

翻车与根因（完整复盘见 FLASHING.md 铁律清单）：

- recovery 能进、sideload 页面能显示，但 4 次传输秒断（滑条确认后仍然断）。[A]
- `fastbootd`（逻辑分区写入所需）在原厂 HyperOS 下也起不来，「进 fastbootd 刷逻辑分区」这条路对这台机器不存在。[A]
- **vbmeta 不能带 disable-flags**：全套自签链 + 无 flag vbmeta 时 ABL 加载 OKAY（解锁态校验描述符、不校验密钥）；第一轮失败正是 disable-flags 毁的。[A，A/B/A 对照复证]
- **super 必须单层稀疏**：误刷双重稀疏的 `super-sparse.img` 后 init 挂 logo 循环重启，换回构建目录的单层稀疏 `super.img` 立即解决。[A]
- **slot 状态陷阱**：启动失败若干次后 ABL 把 slot a 标为不可引导，之后一切加载报 Load Error——之前一整轮"镜像被拒"结论都是这个状态造成的假象。铁律：每次失败后先 `fastboot set_active a`。[A]

最终路径：bootloader fastboot 直刷 boot 链 7 件（vbmeta 无 flag）+ `fastboot flash super super.img`（单层稀疏）+ 擦 userdata/metadata。12-13 白天首次开机成功。

## 5. 已装包 ↔ 源码的关系

| 问题 | 回答 | 证据 |
| --- | --- | --- |
| 已装包含不含我们的源码改动？ | 不含。两棵树 HEAD = lrqtech 10-27 提交 | A：git log |
| 第三方能复现吗？ | 能：snapshot.xml + BUILD.md | B（我们本身就是从公开源复现的一方） |
| 树上未提交改动在包里吗？ | 不在。改动 mtime 12-13 18:25–22:06，包产出 12-11 19:45 | A：stat 时间线 |

## 6. 当前边界（还没通过的）

- **已实测可用**：Wi-Fi 连接路由器并取得 DHCP 地址、SIM 识别（`gsm.sim.state=LOADED`）、系统声明指纹与 NFC（ese/uicc/hce）feature、常用 app 安装运行。[A：2026-12-13 真机 adb 核验]
- 相机：基线包按作者设计剔除了 Vega/SenseTime 增强组件，出片与 HyperOS 有差距；12-13 的回补尝试未编译未验证。[A：边界确认；D：回补效果未知]
- NFC 门禁刷卡 / 双卡 VoNR 通话 / 微信支付与银行人脸：未在国行实际场景逐项回归。[C 未测]
- 稳定性：无 72 小时以上连续使用记录。[未测]
- 更新链路：A/B OTA sideload 的可靠性存疑（参见第 4 节），下次大版本更新建议直接重走 super.img 路径。[D]

## 7. 产物清单

| 产物 | 大小（字节） | SHA-256 | 备注 |
| --- | --- | --- | --- |
| lineage-24.0-20261211-UNOFFICIAL-warsaw.zip | 4,126,990,363 | `7a1d1d0041195875942343a36580a63a233c7576f32df976a7fddb426146224e` | 已装机；userdebug |
| super.img（同构建） | 5,160,482,116 | 见 release/SHA256SUMS | 首刷实际写入物 |
| boot 链 7 件 + recovery.img + dlkm×2 + 逻辑分区 5 件 | 各 8 KB ~ 2.85 GB | 见 release/SHA256SUMS | 清单在 release/ |

包内 flavor：`lineage_warsaw-userdebug`；Android ID `CP2A.260605.016 test-keys`；内部版本串 `24.0-20261211-UNOFFICIAL-warsaw`（均在真机 `getprop` 核验）。[A]

**对外发布前建议重出 `user` 变体**：userdebug 带 su 与宽松调试面，不适合直接发给公众。

## 8. 许可与署名

三件套代码的许可、NOTICE 与 blob 说明以 lrqtech 仓库为准（设备树含 LICENSE 文件；`PROVENANCE.md` 声明保留全部版权与 SPDX 标识）。本目录不改变任何上游许可；`patches/20261213/blobs/` 下约 50 MB 是**小米专有二进制**，不是开源代码。完整口径见 LICENSE-NOTES.md。

## 9. 复现

入口在 BUILD.md，三步概括：`repo init` 用 `source/snapshot.xml` → LFS 拉取校验 → 36 补丁 + `bacon`。

## 10. 给上游/维护者的问题

1. uwuAOSP 移植的 diff（你在酷安说「不发包」的那个）会开源吗？会的话本目录 WIP 可与其合并。
2. 设备树基线 OS4.0.0.15：0.8 固件我们实测能跑，树文档是否应记录 0.8 兼容边界？
3. 相机 Vega/FD 组件回补（本目录 WIP 方向）：作者当初剔除是稳定性原因还是纯粹瘦身？
4. LineageOS 官方收录 warsaw 有无大致路线图信号？

## 借鉴与感谢

lrqtech（加拿大，个人项目）：三件套源码、36 补丁、首装文档与 BUILD.md；LineageOS 上游平台；uwuAOSP（作者自用线，闭源）；酷安 K90 Ultra 机型页各位坛友。
