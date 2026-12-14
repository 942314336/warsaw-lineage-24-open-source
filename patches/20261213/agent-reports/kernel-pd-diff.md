# 内核 PD/UCSI 配置对比 — 快充认证失败归因（agent 报告，2026-12-14）

> **阅读前更正（12-14 下午，见 pd-auth-chain-re.md §9.5B）**：本报告引用的"原厂 system"素材
> （`/home/dong/t18/stock-sys`、`vmix/*`）build.prop 实为我方自建（eng.dong），非真 MIUI——
> "原厂 system 无小米认证组件"结论**作废**；内核 config 零差异一节不受影响。
> 另外"ADSP 5ms 判负"已被证伪：那是 batterysecret 自撤，ADSP 未参与（pd-auth-chain-re.md §2）。

## 结论（TL;DR）

**内核配置层面无差异。** 原厂 Image 与我们在跑内核（boot-ksu）的完整 `.config` 逐行 diff 只有 **39 行**，
全部落在三类：① KUNIT 测试项（作者 "gki-no-kunit" 变体刻意剔除，19 个符号）；② KernelSU 新增
（`CONFIG_KSU=y` 等）；③ `CONFIG_ARM64_ERRATUM_4118414=y`（仅原厂有，CPU 勘误 workaround，与 PD 无关）。
**UCSI / TYPEC / TCPM / DWC3 / GLINK / charger 全家族符号逐一比对：零差异**，且关键项双方同为
`CONFIG_TYPEC_UCSI=y`、`CONFIG_TYPEC_TCPM=y`、`CONFIG_TYPEC_TCPCI=y`、`CONFIG_TYPEC=y`、
`CONFIG_USB_DWC3_QCOM=y`、`CONFIG_USB_ROLE_SWITCH=y`。
→ "ADSP 不发 Discover Identity / 5ms 内 verify_process 归零"**不能用内核 config 差异解释**，
不触发 kleaf 重编 A/B（任务第 4 步条件不成立）。设备保持 boot-ksu 现状，未做任何刷机。

## 1. 素材与方法

| 侧 | 来源 | 取得方式 | sha256(前缀) |
|---|---|---|---|
| 我方（在跑） | 设备 b53c187d `/proc/config.gz` | `adb pull` + `gunzip` | 7fcc27e9…（211222B, 7737 行） |
| 我方交叉验证 | `debug/boot-ksu.img` 内 kernel → `extract-ikconfig` | kleaf 树 `ws/common/scripts/extract-ikconfig` | 与设备 config.gz **逐字节一致** |
| 原厂 | `rom-prep/warsaw/stock/boot.img`（OS4.0.8.0）kernel(36801024B, sha `1073400e…`) → `extract-ikconfig` | 同上 | 9aa0063c…（211882B, 7756 行） |
| 参考 | `vendor/xiaomi/warsaw/boot/gki-no-kunit/kernel.config`（作者构建输入） | 直接读 | 5fc72b8c… |

原厂 config **可得**（stock Image 带 IKCONFIG，`Linux/arm64 6.6.118` 头一致，clang r510928）。
我方在跑 kernel Image sha `593cbedd…`（= AGENTS 记录的 boot-ksu 内核）。
设备 config.gz 与 boot-ksu 提取件 diff 为空 → 三份"我方"口径统一。

复现脚本（WSL）：`rom-prep/warsaw/kpd/kpd1..5.sh`；产物快照：`kpd/config-stock.txt`、
`kpd/config-ourboot.txt`、`kpd/config-stock-vs-ours.diff`、`kpd/pd-values-stock.txt`、`kpd/config-sha256.txt`。

## 2. 完整 config diff（stock `<` vs ours `>`，共 39 行）

- 仅原厂有（`<`，19 符号）：`CONFIG_KUNIT`(m) 及其全部 *_KUNIT_TEST 衍生
  （CLK/EXT4/FAT/HID/IIO_FORMAT/INPUT/NETDEV_ADDR_LIST/REGMAP/REGMAP_RAM/RTC_LIB/
  SND_SOC_TOPOLOGY(_BUILD)/SND_SOC_UTILS/TIME/CLK_GATE/EXAMPLE 等）+ `KUNIT_DEBUGFS=y`、
  `KUNIT_TEST=m`、`KUNIT_DEFAULT_ENABLED`、`KUNIT_ALL_TESTS`、`DM/DRM/KASAN/KFENCE/NET_HANDSHAKE_KUNIT_TEST is not set`
  —— 即作者 "no-kunit" 剪裁；`REGMAP_BUILD is not set` 行随之消失。
- 仅原厂有（`<`，1 符号）：`CONFIG_ARM64_ERRATUM_4118414=y`（我们源码 commit c4127a25 早于该勘误回合；纯 CPU 勘误，非 PD 路径）。
- 仅我方有（`>`）：`CONFIG_KSU=y`、`# CONFIG_KSU_DEBUG/ Disable_MANAGER/ Disable_POLICY is not set`（KernelSU Next 集成）。

符号名级并集核对（comm）：stock 独有 19 个、我方独有 1 个，**全部为上述 KUNIT/KSU**，无其它任何符号增删。

## 3. PD/UCSI 重点符号对比表（两侧值完全相同）

| 符号 | stock | ours | 备注 |
|---|---|---|---|
| CONFIG_TYPEC | =y | =y | |
| CONFIG_TYPEC_TCPM | =y | =y | PD 协议栈（TCPM）在内核内 |
| CONFIG_TYPEC_TCPCI | =y | =y | |
| CONFIG_TYPEC_UCSI | =y | =y | **UCSI 使能（含 GET_CABLE_PROPERTY/GET_CONNECTOR_STATUS 路径）** |
| CONFIG_TYPEC_DP_ALTMODE | =y | =y | altmode 能力已编入 |
| CONFIG_UCSI_CCG / UCSI_STM32G0 | not set | not set | 无关 driver |
| CONFIG_QCOM_PMIC_GLINK | **not set** | **not set** | pmic_glink 不在 Image 内（两侧一致；PD 走 mca_* 模块，vendor_dlkm 已证与原厂逐字节一致） |
| CONFIG_TYPEC_QCOM_PMIC | not set | not set | 同上 |
| CONFIG_RPMSG_QCOM_GLINK_RPM | not set | not set | |
| CONFIG_QCOM_PDC / RESET_QCOM_PDC | not set | not set | （PDC≠PD，电源 deadlines） |
| CONFIG_USB_PD* / CONFIG_PMIC_GLINK* / CONFIG_QCOM_ADSP_PD | 不存在 | 不存在 | 该内核无这些 Kconfig 符号（ADSP-PD 逻辑在 mca vendor 模块，非 Image） |
| CONFIG_USB_DWC3(+QCOM/+OF_SIMPLE/+DUAL_ROLE/+HAPS) | =y | =y | DWC3_GADGET/HOST not set（DUAL_ROLE 生效） |
| CONFIG_USB_ROLE_SWITCH | =y | =y | |
| CONFIG_QCOM_SPMI_*CHARGER* 等 CHARGER_* | not set | not set | 充电栈全在 vendor 模块/私有 ko |

`grep -E 'PD|UCSI|TYPEC|TCPM|GLINK|DWC3'` 全量并集 diff：**ZERO DIFF**。
`nm --defined-only` 对两个 raw Image 均取不到符号表（arm64 Image 无 ELF symtab，kallsyms-only，
两侧同为 0 行 → 判读无意义，非"符号缺失"证据）；改用设备侧实证：
`/proc/kallsyms` 中 ucsi 命中 **246** 个符号、typec/altmode/tcpm 函数俱在 → UCSI 驱动确实编入并运行。
另 kallsyms 出现 `mca_pd_auth`/`mca_strategy_pd_auth`（由 vendor_dlkm 提供，与原厂逐字节一致）。

## 4. 判读：这些差异能否解释认证失败？

- UCSI/TCPM/altmode/DWC3/GLINK 符号与取值**完全相同** → "内核没把 VDM/SVID 能力编进去"、
  "UCSI 线缆属性查询未使能" 两个假设均被否。
- KUNIT 是纯测试代码，不参与运行时；KernelSU 是 LSM/hooks，此前 stock dtbo+clean 内核实验
  （boot-clean 48f53c5e，无 KSU）同样 pd_verifed=0，已排除 KSU 影响。
- 唯一功能性差异 `ARM64_ERRATUM_4118414`（Cortex 勘误，缺 workaround 至多引发随机性
  speculative access 类问题）无法解释**稳定的、5ms 定时的** PD 认证拒绝；且 clean 内核（同缺该
  勘误）与 ksu 内核表现一致。
- 结合既有证据（request_vdm_cmd 写后读回 "0,Null"、adapter_id=00000001 默认、is_pd_adapter 由
  ADSP 侧 mca_pd_auth 上抛）：**门控在 ADSP 固件/其 PD 身份识别（VDM Discover Identity 未发起）**,
  内核 Image 配置层不是变量。

## 5. A/B 实验

未执行（任务规定"仅在发现可疑差异时"重编）。`CONFIG_ARM64_ERRATUM_4118414` 可列为极低优先级
可选项（重编加回该 symbol 做对照），但对 PD 判读力预期≈0。

## 6. 刷机与设备状态

- 本轮 **0 次 fastboot 刷写**，无回滚事件；super/vbmeta/vbmeta_system 未动。
- 设备 b53c187d：boot-ksu 正常，`sys.boot_completed=1`；当前为 USB(adb) 供电 5V/0.5A
  （`dumpsys battery`: USB powered, status=2），`mca_strategy_pd_auth` 现值
  `is_pd_adapter=false / adapter_svid=0000`（适配器基线，100W 充电测试结果不变——如需复测
  需用户插原装 100W 充电器：插 100W → 读 `/sys/devices/platform/soc/soc:mca_strategy_pd_auth/{is_pd_adapter,adapter_svid,verified,verify_process}` + dmesg `adsp_pd_protocol_set_verify_process`）。

## 7. 下一步最小实验建议

1. **终极对照（最便宜、判读力最高）**：原厂 boot.img（原厂内核）+ 现 super 整套跑一轮——
   AGENTS 已证原厂 boot 会触发 fs_config 版本不匹配的 20s fastboot 机制，但那是 vendor_boot 侧；
   仅换 boot（boot 是 chain 分区、原厂 vbmeta 描述符 hash=原厂 boot 本来就对得上 stock vbmeta；
   若配我们的 vbmeta-adbdebug2 系列则 boot 描述符需换原厂 boot hash）。
   预期：若原厂 boot 下 pd_verifed 仍=0 → 内核连二进制层都排除，门控坐实 ADSP/TEE 侧（H2 方向）。
   注意 vermagic：vendor_dlkm 的 394 个 ko 与我方内核 vermagic `6.6.118-android15-8-g134cd5061013` 
   绑定，原厂 boot（`ab16143355` build，同 6.6.118-android15-8 但版本串含本地 hash/-dirty 差异时
   `snd_event_hook`/glue 模块可能 insmod 失败）——刷前先在 recovery/fastboot 里不验证、开机后
   `dmesg | grep -i 'version magic\|disagrees'` 检查；失败即回滚 `debug/boot-ksu.img`。
2. 若 1 仍 0：走 H2（ADSP 认证运行时，miweaver/authsecret 与 TEE），与内核无关，内核线可关闭。

## 附：关键 sha256

- stock boot.img kernel Image: `1073400e04a4cf94…`（36801024B）
- boot-ksu kernel Image: `593cbedda7d28b92…`（= AGENTS 记录）
- config-stock.txt: `9aa0063c296300a8…` / config-ourboot.txt(=设备 config.gz): `7fcc27e92e1c48bb…`
- 作者 kernel.config 输入: `5fc72b8c3948c879…`

---

# 追加（2026-12-14 第二轮）：终极内核对照 + 系统侧认证件排查

## 8. 终极内核对照（原厂 boot.img 单刷 boot_a）——实验有效，100W 复测待用户

流程与结果（slot 全程 _a，未碰 super/vbmeta/vbmeta_system）：

| 步 | 命令/检查 | 结果 |
|---|---|---|
| 基线 | boot-ksu, boot_completed=1, USB 供电 5V/0.5A(adb 主机), is_pd_adapter=false | ✔ |
| 刷入 | `fastboot flash boot_a rom-prep/warsaw/stock/boot.img` | OK 2.8s，无中断 |
| 开机 | `sys.boot_completed=1` | ✔ ~80s |
| 内核 | `uname -r` = `6.6.118-android15-8-g0908354dac1b-ab16143355-4k` | 确为原厂内核 |
| **mca 模块** | `lsmod` 55 个 mca_*；`/proc/modules` 48 行且 `mca_pd_auth … Live`；sysfs 节点齐全；dmesg `[qcom_adsp_pd]adsp_pd_protocol_probe:565 probe ok` | **加载正常** |
| vermagic | `modinfo mca_pd_auth.ko` vermagic=`6.6.57-android15-8-gbc807ab2c5a8-4k`（第三个版本串）；dmesg `disagrees/invalid module`=**0** | 该组合本就不校验 vermagic（我方内核下同一批 ko 同样这样加载），对照**有效** |
| 副作用噪音 | dmesg: `cfg80211/btpower: Unknown symbol rfkill_*（err -2）` | 我方 system_dlkm 与原厂内核不匹配（Wi-Fi/BT 在原厂 boot 下可能不工作）；不影响 PD 路径判读 |
| 充电器 | 100W 不在位（当时仅 USB host，`adapter_id=00000001` 默认值） | 按规则记录基线后回滚，**需用户插 100W 充电器完成最后判读** |
| 回滚 | `fastboot flash boot_a debug/boot-ksu.img` → 开机 ~45s，`uname -r`=`6.6.118-…g134cd5061013-dirty-4k`、mca 48 模块、boot_completed=1 | ✔ |
| 收尾 | 回滚确认约 10 分钟后设备脱离 USB（adb/fastboot/Windows PnP 均不见，wireless 5555 拒绝连接） | 掉线前最后状态=正常开机；属外部拔线/关机，非本实验引发 |

**判读**："原厂内核 + 我们的模块"组合可运行、mca_pd_auth 正常 probe → 终极对照并未被判无效；
唯一缺口 = 100W 适配器不在位，**内核二进制是否影响 PD 认证尚未最终定案**。
补测配方：boot_a 刷 `rom-prep/warsaw/stock/boot.img` → 开机 → 插原装 100W →
读 `/sys/devices/platform/soc/soc:mca_strategy_pd_auth/{is_pd_adapter,adapter_svid,verified}` + dmesg
`adsp_pd_protocol_set_verify_process` → 无论结果回滚 boot-ksu。（注意此环境下 Wi-Fi 可能失效，属预期。）

## 9. 系统侧小米认证件排查（静态，stock system/system_ext/product vs 我方 out）

素材：`/home/dong/t18/stock-sys`（原厂 system 完整解包；system_ext/product 目录为空）、
`/home/dong/t18/agentE/stock_vendor|stock_odm`、`/home/dong/t18/vmix/*_{a,b}.img`（含 product_a 578MB/system_ext_a 342MB）、
我方 `out/target/product/warsaw/`。脚本 `kpd/kpd6-scan.sh`~`kpd8-scan.sh`，原始输出 `kpd/sys-scan{,2,3}.txt`。

**核心发现：系统侧根本没有"小米认证件"可缺。**

1. **原厂 system 分区是纯 AOSP**：app/priv-app 里没有任何 miui 包；全分区文件名扫描
   `authsecret|miweaver|micharge|batterysecret|antiaging|quickcharge` **零命中**（无 APK/JAR/rc 命中）。
2. **framework 侧唯一命中=标准 AOSP**：stock `services.jar` 的 authsecret/weaver 字符串全部来自
   `com.android.server.locksettings.*`（AuthSecretHidlAdapter/WeaverHidlAdapter/SyntheticPassword），
   我方 services.jar 同样包含——**两侧 system 都没有 micharge/miweaver 的 framework 客户端类**。
   其余 framework jar 零命中。
3. **vintf 矩阵两侧一致**：我方 system matrix 已声明
   `vendor.xiaomi.hardware.micharge` / `vendor.xiaomi.hardware.miauthsecretd` /
   `vendor.xiaomi.hardware.batteryantiaging` / `android.hardware.authsecret`，与 stock 相同（无缺失声明）。
4. **认证链全在 vendor 侧且两侧逐字节一致**（前轮已证）：
   `batterysecret`（我方 vendor out 也在：`vendor/bin/batterysecret` + `init.batterysecret.rc`，
   `on property:sys.boot_completed=1 → start batterysecret`，class last_start/disabled/seclabel batterysecret）、
   `vendor.xiaomi.hardware.micharge-service`（AIDL `vendor.xiaomi.hardware.micharge.IMiCharge/default`）、
   batteryantiaging。
5. **batterysecret 零系统侧依赖（strings 实证）**：它只碰
   `/sys/class/xm_power/typec/strategy_pd_auth/{adapter_svid,request_vdm_cmd}`、
   `/sys/class/qcom-battery/{pd_verifed,request_vdm_cmd,verify_process}`（stock rc 在 boot_completed 时
   chmod 0664）+ props `persist.vendor.region.charger/ro.boot.hwc/ro.product.*`；
   含 `USBPD_UVDM_CMD_NAK` 字符串——它与 ADSP 的交互完全走 sysfs/ko，不经任何 system 服务。
6. 与我方 diff 出的唯一"充电相关系统组件"反而是**我们自己加的**
   `system_ext/priv-app/WarsawPowerKeeperBridge`（dex 仅引用 camera/settings，与认证无关）。

**结论**：stock 的 system/system_ext/product 里不存在"原厂有、我们没有"且可能门控 PD 认证的组件
（MIUI 的 Settings/SystemUI 即便消费 IMiCharge，也是**只读消费者**，不在 batterysecret→sysfs→ADSP
认证链路上）。task A3 的 strace（is_pd_adapter=false 即短路"connect with phone not do authentic"、
全程不调 IMIAuthSecret）与此完全吻合。

**最小补齐清单**：空。无文件可从原厂 system 侧补齐；把 stock product/system_ext 的 MIUI APK 搬过来
对 PD 认证预期收益为零、且引入签名/依赖风险，不建议做。

## 10. 下一步建议（优先级序）

1. **内核二进制收尾（成本最低）**：原厂 boot_a + 用户插 100W → 读 pd_auth 节点（配方见 §8）。
   若原厂内核下仍 `is_pd_adapter=false/verified=0` → 内核线彻底关闭。
2. 若 1 仍失败：剩余变量收敛到 **H2 = ADSP 认证运行时/TEE 侧**（vendor 已换过原厂含 ADSP 固件仍无效；
   authsecretd 的 `persist.vendor.remoteauth.config` 双方默认空）→ 抓 ADSP/diag 日志与
   `warsaw_runtime_compat.te` avc，查设备证书/provisioning 差异（可能超出 ROM 可控范围）。
3. 设备回线后顺手补做（1 分钟）：`ps -A | grep batterysecret`（确认我方系统里服务在位，预期在）、
   `getenforce`（预期 Enforcing）。

## 11. 一键复测脚本（2026-12-14 第三轮，纯交付不刷机）

**产物**：`rom-prep/warsaw/pd-stockboot-test.sh`（Git Bash 运行；`bash pd-stockboot-test.sh`）。
把 §8 的"原厂 boot + 插 100W + 读节点 + 回滚"整链做成无人值守脚本。

**流程**：前置检查（adb 序列号 `SERIAL`，默认 b53c187d；原厂 boot=`stock/boot.img`，缺失自动退到
`images/boot.img`；回滚件=`release/warsaw-v1-20261214/images/boot.img`，缺→报错退出）
→ **A** 刷原厂 boot → 轮询 boot_completed(180s) → **B** 每 3s 读 `/sys/class/power_supply/usb/type`
等 `*PD*`（默认 300s，`WAIT_PD=` 覆盖）→ **C** 采样 3 次（usb/battery/pd_auth 五节点/ucsi-source-psy/dmesg 尾 20）
→ 判定 → **D 无条件回滚**发布 boot + 确认开机 + 关自动亮度并设 120。

**判定**：`is_pd_adapter=true` 或 `adapter_svid≠0000` → **PASS=“原厂内核下 PD 认证正常 → 内核二进制是凶手”**（exit 0）；
仍 false/0000 → **FAIL=“内核线关闭，转 ADSP/TEE”**（exit 2）；无 PD 数据 → UNKNOWN（exit 3）；环境/fastboot 死锁 → exit 1。
结果落 `pd-stockboot-result.txt`，过程日志 `pd-stockboot-log-<ts>.txt`。

**健壮性要点**：
- 所有 fastboot 用 `timeout 60` 包裹；60s 无响应 → 打印 "ABL USB 死锁: 长按电源 15s 后重跑" 并**退出不重试**（刷写中不断）。
- **拔线测 100W 的传输问题**：脚本在开机后尽力 `adb tcpip 5555` 建无线通道；同时把采样器
  `pdlogger.sh` push 到 /data/local/tmp 端上后台跑（每 2s 记一条，PD 确认后 +3 条，含 dmesg 尾巴）——
  即便原厂内核下 Wi-Fi 挂（§8 的 rfkill 症状）导致主机读不到设备，端上日志仍在记，
  用户把数据线插回后脚本自动 pull 日志并出判定（阶段 D 也有 300s 等回线）。
- Git Bash 下 fastboot/adb 为主机路径统一 `cygpath -w` 转换。
- 不碰 super/vbmeta/vbmeta_system。

**自检结果**：`bash -n` 语法 OK；`--dry-run` exit=0，检查全过（stock=OK sha 前缀 `3236645f`，
rollback=OK sha 前缀 `e7ab2936`——与 release 发布件/boot-ksu 一致，dry-run 未触碰设备）；
shellcheck 本机(Git Bash)与 WSL 均未安装（可选项，未跑）。

## §12 终极对照实测结果（2026-12-14 13:3x，结论：内核彻底排除）

原厂内核（`6.6.118-android15-8-g0908354dac1b-ab16143355-4k`）下插原装 100W 两次，
dmesg 记录（拔线后从内核环形缓冲读出，时间戳为设备 wall）：

```
[ 70.964035] update_usb_pd_type: real_type changed: 0 => 10          # PD 接入
[ 70.971567] adsp_pd_protocol_set_verify_process: verify_process: 1
[ 70.973374] adsp_pd_protocol_set_verify_process: verify_process: 0   # 2ms 即放弃
[ 70.983691] adsp_pd_protocol_set_pd_verifed: set pd_verifed: 0
[478.658238] real_type changed: 0 => 10                              # 第二次插拔，同样
[478.669326] verify_process: 1
[478.673518] verify_process: 0
[478.673881] set pd_verifed: 0
```

**结论**：原厂内核二进制下同样 `pd_verifed=0`；结合 config 零差异、vendor 分区对照、vendor_dlkm 字节一致、
dtbo 原厂，**AP 侧（内核+模块+分区+用户态）已全部排除**。快充认证的门控在 **ADSP PD 固件/TEE 认证链**，
需要小米的设备证书/授权链路（miweaver/authsecret/remoteauth），非本 ROM 可配置解决。
测试后已回滚 `boot_a = release boot (e7ab2936)`，22s 开机，设备正常。
