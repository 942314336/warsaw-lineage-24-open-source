# LineageOS 24 on REDMI K90 Ultra（warsaw）—— 一台国行机器的自编与首刷记录

English: see [README.en.md](README.en.md).

这不是一份 ROM 介绍，是「我们从零把 LineageOS 24 在 K90 Ultra 上编出来并刷进手机」这件事的完整交代：源码身份、构建环境、踩过的坑、实际走通的刷机路径、产物哈希，以及现在还没通过的东西。

## 最值得看的结论

1. **手机上现在跑的包**（`lineage-24.0-20261211-UNOFFICIAL-warsaw.zip`，4.1 GB，SHA-256 `7a1d1d00…`）可以用 lrqtech 公开的三件套源码 + 36 个平台补丁 100% 复现，不需要任何我们私有的源码改动。[A 实测 + B 可复现]
2. **国行这台机器（固件 OS4.0.8.0.XHPCNXM）能跑基线为 OS4.0.0.15 的设备树**——目前只有一台机器、一次开机作证。[C 单次]
3. **这台机器的 LineageOS Recovery 能起来、能进 sideload 页面，但 sideload 四次断开**；fastbootd 在原厂系统下也起不来。最终可用的安装路径是 bootloader fastboot 直刷 boot 链 + 整块 `super.img`（见 FLASHING.md）。[A 实测]
4. **首刷经历了两个通宵、四层根因才点亮**（按发现顺序）：a) vbmeta 带 disable-flags 刷入会让 ABL 拒载整条链——全套无 flag 自签即可；b) `super` 曾被双重稀疏化（对已稀疏的 img 又套一层 img2simg），liblp 读不出逻辑分区，表现为反复重启；c) 启动失败若干次后 ABL 会把 slot a 标成不可引导，此后**任何**启动都报 Load Error——每次失败后必须先 `set_active a`；d) 早期那次卡 fastboot 循环则是 misc/metadata 状态残留。12-13 白天完成首次开机。[A 实测]
5. **源码树里有未提交的工作区改动**（风扇服务重写、相机 Vega/FD 组件回补，约 1400 行），产生于 2026-12-13。**12-13 深夜这两个方向都已落地进手机**（相机以 P1 方案永久刷入、风扇以 Settings 内置页刷入），见 `patches/20261213/WIP-NOTE.md` 的更新段。改动仍不在 20261211 原始包里。[A 实测]
6. **12-13 白天出现的「无限转圈」卡开机已定案修复**：`ro.boot.product.vendor.sku` 为空 → `libar-pal` 找错音频配置路径 → 音频 HAL 启动即崩 → audioserver 死 → system_server 的 AudioService 卡 65 秒 → Watchdog 反复杀 system_server。修复 = 该属性设为 `sun`（现在写死在调试 init_boot 里，尚待固化进设备树 bootconfig）。[A：strace 抓到 ENOENT 实证]
7. **相机「无法连接到相机」已根治**：作者把小米 FD 链整条退役（删 `com.mi.node.fd.so`/libvega/模型），usecase 表仍挂 FD 节点 → 回退高通 CDK 节点协商失败 → 配置预览流时 SIGABRT 整个 camera provider。修复 = 把 stock ODM 的 6 项文件放回（super-p1 永久写入），重启稳定；BSG 谷歌相机移植版实测可拍。[A 实测]
8. **发布集 `warsaw-v1-20261214` 上午封备（45 文件校验全过、只发源码+补丁口径），下午手机上换过一次修复包**：干净内核 + KernelSU Next v3.4.2（导出符号 CRC 零变化，管理器图标此前"消失"系误判）、stock OS4.0.8 dtbo、风扇 Settings 页、相机 FD 修复、指纹 `pixel_pitch` 修复；43 项验收 PASS 36 / FAIL 0。下午两件事：
   - **自动亮度已修复**：屏下光感算法需要显示栈喂"面板自身亮度"数据（CWB 通知，12-14 逆向定案：`citsensorservice` 的 `display info won't handle` 是稀疏记录全 -1 拒收，stock 由显示组件喂、Lineage 无人喂）。修法 = ODM 显示配置打开原厂开关 `vendor.display.enable_cwb_notify_sensor=1`（设备树 `configs/sensors/sensors.mk`，未提交段）。重建 odm 重打 super（`1d049637`）+ 重签 vbmeta（`1f43d7e1`）14:52 刷入，14:59 实测 `dbv:1041,lux:106.4…` 正常滚动、`mAmbientLux` 更新、自动亮度开启在用。二版发布包重出时带上。[A 实测]
   - **快充定界再深一层**：逆向实证 dmesg"2ms 判负"是 `batterysecret` 自撤（谓词 `is_pd_adapter=="false"` 短路，ADSP 根本没参与那次握手）；bind-mount 伪装判据后 batterysecret 确实 kick 认证、但 **ADSP 的 mca PD-auth/UVDM 引擎对 AP 全部驱动零应答**（VDM 命令状态槽恒 `0,Null`、verify_process 保持不被清、连 `is not support` 日志都没有；glink 通道本身活）。TEE/设备证书嫌疑解除——适配器认证走 bq27z561 电量计出厂密钥（NVRAM 在位），不经 TEE。**更正**：此前"原厂 system 无认证组件"的对照素材实为我方自建（vmix），真 MIUI system 未比对，MIUI 系统层触发者假设恢复。剩余变量两个：ADSP 固件内部策略（对照包 p5=stock boot+stock vendor+我方 system 已备好未刷）或 MIUI system 触发。[A 实测]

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
| `README.en.md` | 英文版摘要 |
| `LICENSE` | Apache-2.0（本仓库文档与补丁；blob 例外，见 LICENSE-NOTES） |
| `NOTICE` | 第三方归属清单（上游仓库、GKI 预编译件、商标使用声明） |
| `scripts/` | 校验/对账小工具（`verify-checksums.sh`：仓库哈希 + 发布集 45 文件 MANIFEST 对账） |
| `STATUS.md` | 功能状态的大白话记录：我们加的增强 · 能用的 · 修好的 20 项（含哪些已焊进系统、哪些待固化） · 还不行的 |
| `BUILD.md` | 从 snapshot.xml 复现整包（含环境要求与国内镜像坑） |
| `FLASHING.md` | 实际走通的刷机路径与三次翻车记录 |
| `LICENSE-NOTES.md` | 许可与署名：哪些代码什么证，哪些是小米专有二进制 |
| `source/snapshot.xml` | 源码快照（SHA-256 `6687e3b5…`，见 release/SHA256SUMS） |
| `patches/20261213/` | WIP 未提交改动：两棵树的工作区 diff + 需回补的相机 blob（约 50 MB）；`agent-reports/` 为快充认证链与屏下光感两份逆向定案报告及配套对比报告 |
| `release/` | 成品包信息：SHA256SUMS、RELEASE-INFO、每期发布说明（`NOTES-<版本>-<日期>.md`，当前为 `NOTES-24.0-20261214.md`） |

## 时间线

| 日期 | 事件 |
| --- | --- |
| 10-15 ~ 10-27 | 上游：lrqtech 三件套提交，发布 tag `warsaw-20261027` |
| 12-10 | 源码同步（200 GB，googlesource 掐死后改走 TUNA）；构建 #1/#2 死於 OOM，#3 死於磁盘挤爆引发的 EIO |
| 12-11 19:45 | 出包成功：`lineage-24.0-20261211-UNOFFICIAL-warsaw.zip`（全程含排障约 3h55m） |
| 12-11 晚 | 首刷（7 镜像）失败卡 fastboot → 探明 misc/metadata 状态残留 → 回 HyperOS 救砖成功 → 21:48 增编 `super.img` |
| 12-12 深夜 ~ 12-13 | 两个通宵排障：super 整块直刷 → ABL 拒载（disable-flags 元凶）→ 全套无 flag 自签链加载 OKAY → 循环重启（双重稀疏 super 元凶）→ 修正后暴露 slot 不可引导状态陷阱（`set_active a` 铁律）→ 12-13 白天**首次开机成功**，当晚 Wi-Fi 连网、SIM 识别验证通过 |
| 12-13 白天 | 重刷/清数据后出现「无限转圈」：查明 `format` ≠ `erase`（erase 只清标记，旧包数据导致 PMS 安装器崩溃假象）；adbd 免授权被 `/system_ext/etc/build.prop` 的 `ro.adb.secure=1` 顶掉（用 init_boot 的 force_debuggable 机制绕过）；晚间 strace 定位真卡点=音频 `vendor.sku` 属性为空（第 6 条结论），修复后冷启动 20 秒开机 |
| 12-13 傍晚 | 相机崩溃定案（FD 链退役，第 7 条结论）；overlay 验证通过后以 super-p1 永久写入；BSG 谷歌相机装上可拍；43 项无人值守验收 PASS 36/FAIL 0 |
| 12-13 晚 ~ 深夜 | 干净内核 + stock OS4.0.8 dtbo 刷入（快充排查 A/B）；KernelSU Next 集成（ABI 零变化）；风扇做成 Settings 内置页（六档/游戏加速/充电与夜间静音，super-p3）；锁屏指纹图标 `pixel_pitch` 缺失修复；Edge/应用宝安装。本开源目录当晚整理生成（快照 22:10） |
| 12-14 凌晨 ~ 上午 | 指纹修复随 super-p3（`c4851dc2`）焊进系统；KSU 管理器图标系误判（实际正常）；**发布集 `warsaw-v1-20261214` 封备**（45 文件校验全过）+ 发放办法备忘 LEGAL-REVIEW；两大坑收敛定界——快充：AP 侧（内核 config/模块/vendor/系统组件/dtbo）全部实测排除；自动亮度：屏下光感的厂商算法分支拒收 display info（`display info won't handle`），自动亮度暂关、手动 120 顶；一夜 ABL 刷写卡死的物理恢复走通（长按电源 + recover-release.sh） |
| 12-14 下午 | 两条逆向报告落地（`agent-reports/{pd-auth-chain-re,als-citsensor-re}.md` 等四份，在本仓 `patches/20261213/agent-reports/`）。**自动亮度治好**：定案 CWB 面板亮度喂数缺失 → 设备树开 `vendor.display.enable_cwb_notify_sensor=1` → 重建 odm/super（`1d049637`）+ 重签 vbmeta（`1f43d7e1`）14:52 刷入 → 14:59 lux 恢复、自动亮度启用。**快充终裁（E1/E2）**：batterysecret 判据伪装成功但 ADSP 对 AP 驱动零应答；TEE 嫌疑解除（电量计密钥）；发现"原厂 system"对照素材错用自建 → p5 对照包（stock boot+stock vendor）备好未刷，真 MIUI 对照待 E 盘 |

## 1. 设备与来源

设备：REDMI K90 Ultra（warsaw），SM8750，BL 已解锁。首刷前系统为 HyperOS **OS4.0.8.0.XHPCNXM**（production，已 root）。[A]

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

## 6. 当前边界（12-13 深夜口径）

**已实测可用**（43 项无人值守验收 PASS 36 / FAIL 0，另有 5 项需人工实际操作确认）[A：uptest RESULTS，2026-12-13 18:16–18:45]：

- 冷启动 20 秒进系统、20 分钟稳定性采样零崩溃、SELinux Enforcing 零 denial
- 相机：预览/前后切换/拍照/录像全部通过，谷歌相机（BSG MGC 9.8.102 V7）可用；FD 修复已永久写入 ROM
- 蜂窝（联通 NR_SA 在服）、Wi-Fi、蓝牙、NFC（mState=on）、GPS 注册、87 传感器、红外节点
- 风扇 Settings 页六档 + 自动曲线实测生效；**指纹与人脸已录入并实际解锁正常（12-14 机主实测）**；麦克风（录像带 AAC 音轨）
- **自动亮度正常工作（12-14 下午修复）**：ODM 打开 `vendor.display.enable_cwb_notify_sensor=1` 后 boledalgo 恢复 `dbv/lux` 输出、`mAmbientLux` 正常更新、自动亮度模式在用；修复原理与根因链见 README 结论 8 与 `patches/20261213/agent-reports/als-citsensor-re.md`
- 应用安装正常（应用宝、Edge、京东/淘宝/支付宝等已装；系统无 GMS）

**还没通过 / 没结案**：

- **100W 原装快充（12-14 下午定界后仍开着，唯一未解项）**：PD 协商正常（`type=USB_PD`、`PD PD_PPS`，partner 能力 20V/3.25A 可见），但小米厂商认证从未发生（`adapter_svid=0000`、`request_vdm_cmd="0,Null"`、`pd_verifed=0`），实际 5V/1.59A（充电头约 8W）。12-14 全天实测定界：内核 config 零差异（仅 KUNIT/KSU/勘误）、原厂内核实测同败、vendor 分区换原厂无变化、vendor_dlkm 394 模块逐字节同；E1 探针=ADSP 对合法 VDM 格式零反应；E2 伪装 `is_pd_adapter` 判据（bind-mount sysfs 文件可行）→ batterysecret 正常 kick（verify_process 保持 1、等待态）但 **ADSP 引擎始终不应答**，拔插复测与强制复跑判据全阴。**TEE 嫌疑解除**（适配器摘要认证走 bq27z561 电量计 NVRAM 出厂密钥，不经 TEE；authsecretd/mrmd 在位、lazy HAL stopped 属正常态）。剩余两变量：① ADSP 固件内部策略（dsp 分区未动过；对照包 p5=stock boot+stock vendor+我方 system 已构建未刷）；② **真 MIUI system 的触发者**（此前"原厂 system"对照素材错用自建，假设恢复；E 盘离线待验）。取证下一档：刷 p5 / 全 stock 实测 MIUI 下 `verified` 是否为 1 / 起 diag 抓 ADSP 日志。[A 实测；证据链 `patches/20261213/agent-reports/pd-auth-chain-re.md`]
- ~~自动亮度~~：**12-14 下午已修复**（移入上一节）。根因：`citsensorservice` 内静态链入的 boledalgo 需要显示栈经 binder 喂面板亮度/power-state（CWB 通知），Lineage 无喂数方 → 稀疏记录全 -1 → `display info won't handle` 拒收、lux 冻结；修法=原厂开关一个（见结论 8）。
- 设备树提交仍未整理：全部修复目前以**发布集镜像 + patches diff** 形态封存（重编可复现），但尚未形成干净的 upstream-style commit 序列。[A]
- ~~KernelSU 管理器图标缺失~~：12-14 复查系误判，App 正常打开、图标在抽屉里；root 功能验收仍未做。[A]
- 需人工回归：耳机/USB 音频、通话、无线充、门禁止刷、银行人脸与支付（指纹/人脸录入与解锁已实测正常，见上）。[C 未测]
- 稳定性：无 72 小时以上连续使用记录；观察项 loadavg 持续 ~12（CPU 空闲，疑记账异常）。[未结]
- 更新链路：sideload 仍不可靠（第 4 节），大版本更新建议重走 super.img；修复目前只在 a 槽。[D]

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
