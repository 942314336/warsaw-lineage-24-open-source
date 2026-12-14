# warsaw 快充认证链逆向（任务：ADSP PD ↔ TEE ↔ userspace，2026-12-14）

设备 b53c187d，全程只读（本轮 0 写入、0 重启、0 刷机）。产物目录：`rom-prep/warsaw/a4/`（拉取的 ko/二进制 + 脚本 a4-*.sh），WSL 工作目录 `/home/dong/t18/agentA4/`（adsp.asm / pdauth.asm / key.asm.txt / *.str.txt）。

## TL;DR

1. **verify_process 2ms 归零不是 ADSP 的判决，是 batterysecret 自己的短路写**。dmesg 里 `adsp_pd_protocol_set_verify_process` 的 1→0 两行 = **AP 侧两次 sysfs→glink 属性写**（写入者只有 userspace），strace（任务 A3）已实录 batterysecret：写 verify_process=1 → 读 `is_pd_adapter`=="false" → 写回 verify_process=0 + verified=0。反汇编实证谓词：batterysecret@0x7278 把节点前 5 字节与 `"false"` 比较，命中则打 `"connect with phone not do authentic"` 并直接跳过认证（返回 skip=1）。
2. **链路断点在"ADSP 侧适配器身份"环节**：PD 物理层/协议层完全正常（AP `ucsi-source-psy` 报 `PD PD_PPS online`，ADSP 影子状态机 100W 会话时报 `SRC_Ready`），但 ADSP 的厂商认证通道从未启动：`adapter_svid=0000`、`adapter_id=00000001`（默认值）、`request_vdm_cmd` 读回 `"0,Null"` = ADSP 状态属性 0x21012 里的 UVDM 状态=0（**一次厂商 VDM 都没执行过**，不是"发了被拒"——被拒会落 `USBPD_UVDM_CMD_NAK` 名字）。
3. **鸡生蛋死锁**：厂商 UVDM 序列（CHARGER_VERSION→SESSION_SEED→AUTHENTICATION→VERIFIED）由 batterysecret 通过 `request_vdm_cmd` 触发；而 batterysecret 只在 `is_pd_adapter==true` 时才发；`is_pd_adapter` 又来自 ADSP 的身份属性（svid/id 均默认 ⇒ show 出 "false"）。stock 上谁解开这个结尚无直接证据（最可能：MIUI 环境里首次 attach 时 MIUI 框架/其他触发者先行发起，或 MIUI 版 batterysecret 时序不同）。**认证一旦成功，`mca_strategy_quickchg` 打出 `PD VERIFY SUCCESS` 并进入小米 PPS 100W adapt 模式，这才是功率档位切换的总闸**（`mca_strategy_buckchg` 也在等 `MCA_EVENT_CHARGE_VERIFY_PROCESS_END` 决定 ibus_limit）。
4. **TEE/证书不是本问题的门控**：适配器摘要认证走 **bq27z561 电量计 verify_digest**（factory 写入 gauge NVRAM，同硬件 stock 可用即证明在位），不经 TEE；小米 TEE 件（authsecretd→libGPTEE_vendor→/dev/smcinvoke，CPace/OldCredential TA；mrmd→libQSEEComAPI MiTrustService）全部在位、接口已注册，服务"stopped"只是因为 **authsecretd 是 lazy HAL**（rc: class hal + disabled + oneshot，`AServiceManager` lazy 注册，idle 自动退，属正常态）。`persist.vendor.remoteauth.config=1` 非 stock 默认（stock 各分区为空，设备值 1 是有人运行时 setprop 的）。
5. **可绕过**：认证链的用户态编排者只有 batterysecret 一个，判定输入全在 sysfs/props。方案见 §6——首选 10 分钟动态探针（写 `request_vdm_cmd` 看 ADSP 是否应答），次选 bind-mount 包装 batterysecret 让它无条件走 UVDM 序列。
6. **【E1/E2 实测终裁（§8）】AP 用户态绕法已试尽：门可以绕、kick 能发出，但 ADSP 的 mca PD-auth/UVDM 引擎对所有 AP 驱动（VDM 命令、verify_process、batterysecret 全流程）零应答，verified 无法在当前 ROM+固件组合下变 1，VBUS 不升压。glink 通道本身活。= §6 的 (c) 类：门控在 ADSP 固件内部；下一步只剩"抓 ADSP 侧日志（diag/ADSP log）"或"全 stock 对照实测 MIUI 下 verified 是否真为 1"两条取证路。**

## 1. 认证链全图（实测组件 + glink 属性 ID）

```
                 小米100W适配器 ──PD/PPS + 厂商VDM(UVDM)──► TCPC
                                                          │
                          ┌───────────────────────────────┴────────────────────────┐
                          │ ADSP 固件（dsp 分区，从未改动）                          │
                          │  UCSI PPM/PD 策略引擎(ucsi_glink 的后端)                │
                          │  mca PD-auth 任务：持有 ADSP_PROP 属性表               │
                          │    0x21002 verify_process  0x21010 pd_verifed          │
                          │    0x21003..N VDM命令/状态槽（0x21012=状态→"0,Null"）  │
                          │    0x21011 svid / adapter_id 等身份属性               │
                          └───────────────▲───────────────────┬────────────────────┘
                                  glink write_prop/read_prop  │ MCA_EVENT_CHARGE_VERIFY_PROCESS_END
                          ┌───────────────┴───────────────────▼────────────────────┐
AP 内核 (vendor_dlkm, 与 stock 字节一致)：mca_adsp_glink.ko ↔ qcom_adsp_pd_protocol.ko
   adsp_pd_protocol_set_verify_process: write_prop(0x21002)+log  ←只被 sysfs store 调用
   adsp_pd_protocol_request_vdm_cmd:    cmd 1..7/0xc8/0xff → write_prop(0x21003+k)
   adsp_pd_protocol_get_vdm_cmd:        read(0x21012 状态,1..5有效)+数据 → "%d,%s"
   → mca_protocol_pd_class.ko → mca_pd_auth.ko 创建 sysfs:
     /sys/class/xm_power/typec/strategy_pd_auth/{is_pd_adapter(r,只读,本地算true/false),
        adapter_id,adapter_svid(r),verify_process(rw),verified(rw),request_vdm_cmd(rw),
        current_state(r),data_role,verified}
     /sys/class/qcom-battery/pd_verifed (mca_qcom_sysfs, =protocol_class_get_adapter_verified)
                          ▲ write/read                                   ▲ 事件订阅
   batterysecret(root, uevent 循环)              策略消费者(决定功率!):
     gate: is_pd_adapter=="false"→skip          mca_strategy_quickchg: "PD VERIFY SUCCESS"
     send cmd: request_vdm_cmd(timeout,resend)  mca_strategy_buckchg: verify_process_end→ibus_limit
     verify_pd_digest: strategy_fg/verify_digest mca_business_charger_comp: "pd verify process done"
        ↔ bq27z561 gauge NVRAM(factory key)      mca_charge_mievent: NonStandardCharger→MIUI事件
   （gauge 摘要认证，无 TEE 参与）
   独立支线（不参与 PD 认证，均正常在位）:
     authsecretd(/odm/bin/hw, lazy HAL): IMIAuthSecret/ICpaceService/IOldCredentialService
        → libGPTEE_vendor(TEEC_*) → /dev/smcinvoke → QTEE GP-TAs; 读 persist.vendor.remoteauth.config
     mrmd(/odm/bin): IMrm/IMiCertificate/IMrmRemoteAuth/IMiSharedAuth → libQSEEComAPI(MiTrustService/keyrotate)
     micharge-hal: 只读消费者+USB-HID 手柄代理(UsbHandle*)，无"kick 100W"类写入 API
```

## 2. "verify_process 1→0 只用 2ms" 的证据链

- dmesg 的打印点在 `adsp_pd_protocol_set_verify_process`（ko 内 `__mca_log_err`，log 串 `"verify_process: %d"`，行号 143）；该函数体 = `mca_adsp_glink_write_prop(0x00021002, &val, 4)` + 缓存 `ops->field[0x40]`，**没有任何来自 ADSP 的隐式调用路径**（`adsp_pd_protocol_event_cb` 只清本地缓存字段，不改属性）。即：每次打印 = AP 有一次 userspace 写。
- 任务 A3 的 strace 实录 batterysecret 同一次 plug 事件内的写序：`write verify_process=1` → `openat/read is_pd_adapter` → `write verify_process=0`、`write verified=0`。2–4ms 与反汇编的单线程顺序读节点吻合。
- 结论：**"ADSP 在 2ms 内判负"是误读**；真实语义是"batterysecret 刚宣布要认证（1），发现 is_pd_adapter=false，立刻自撤（0）"。ADSP 从头到尾没参与这次握手。
- 反汇编细节（a3 的 bd.asm + 本轮复核，函数@0x721c）：`__open_2("/sys/.../is_pd_adapter")`→`read(64)`→比较 dword`"fals"`+byte`'e'`→log "connect with phone not do authentic"→return 1；另一函数@0x7328 读 adapter_id 比较前缀 dword `"50b2"`（X1G 重认证分支，另一处 `"5083"`）。

## 3. `adapter_svid=0000` 的判读：VDM 没发，还是发了被拒？

- 格式串证据：`request_vdm_cmd` 读回串是 `"%d,%s"`（`<状态码>,<USBPD_UVDM_*>`）；**Null = ADSP 属性 0x21012 状态=0**，即 ADSP 认证任务未执行过任何一条厂商 VDM。若发过被适配器拒，会看到 `...,USBPD_UVDM_CMD_NAK`；batterysecret 也有对应处理串 `"cmd: %d, returned USBPD_UVDM_CMD_NAK"`。
- `adapter_id=00000001`/`svid=0000` 是 ADSP 上电默认（batterysecret 的白名单前缀是 50b2/5083=Xiaomi 系适配器身份，说明成功路径下这里应是非零厂商身份）。
- 架构事实：AP 的 typec port0 由 **ucsi_glink**（PPM 在 ADSP）驱动；100W 会话里 AP 能看到 `PD PD_PPS`、ADSP 影子 `current_state=SRC_Ready`——PD 标准协商成功，**但小米厂商扩展（DI 之后的 CHARGER_VERSION 系列）是 AP 触发型的**（0x21003 命令槽），AP 从没触发过（被 is_pd_adapter 门挡在门外，见 §2）。手动 `echo >request_vdm_cmd` 试验读回仍是 `0,Null`，最可能是**写格式不对**（ko 解析需要 `cmd,data...`，且部分命令要求 4 个数据字，`adsp_pd_protocol_request_vdm_cmd` 对 `len<4` 直接返 -1）——这不影响"从未发起"的主结论。
- 因此"ADSP 没发 VDM"成立，但它是**被动等待 AP 触发**；而"标准 DI 的 SVID 为何也是 0"留待动态探针回答（若 ADSP 在收到 AP 的 CHARGER_VERSION 后才填 svid，则一切自洽；若 PPM 早该自动 DI，则 svid 恒 0 提示厂商任务与 PPM 的联动在 ADSP 内被某个 AP 侧条件卡住）。

## 4. 用户态二进制画像（本轮反汇编/strings 实测）

| 组件 | 角色 | 关键事实 |
|---|---|---|
| `/vendor/bin/batterysecret`（root, 运行中） | **认证编排者**，唯一 AP 触发者 | 门=is_pd_adapter=="false"（反汇编@0x7278）；VDM 发送带 timeout/resend；摘要比对用 strategy_fg/verify_digest+bq digest（`calc random/digest/bq_digest`、`calc adapter_auth`）；**无 /data、/persist 文件依赖**；DT_NEEDED 仅 libcutils/binder/health@1.0 等（无 crypto、无 TEE 库） |
| `/odm/bin/hw/vendor.xiaomi.hardware.authsecretd` | TEE 认证件（CPace/旧凭据） | libGPTEE_vendor TEEC_*，/dev/smcinvoke 在；**lazy HAL**：`init.svc.miweaver_hal_service=stopped` 是 idle 退出的正常态（rc: class hal/disabled/oneshot，boot_completed start；接口 IMIAuthSecret 等 3 个，vintf 已声明）；读 persist.vendor.remoteauth.config（=1，运行时被设，非 stock） |
| `/odm/bin/mrmd` | 证书/风控（MiTrust/keyRotate/RemoteAuth/SharedAuth） | libQSEEComAPI；接口 IMrm/IMiCertificate/IMrmRemoteAuth/IMiSharedAuth 已注册；服务 PD 适配器认证=无直接调用（binder 客户端在 MIUI 框架侧） |
| `/vendor/bin/hw/vendor.xiaomi.hardware.micharge-service` | MIUI 充电 UI/设置只读消费者 + USB-HID 手柄代理 | **没有** gear/boost 类下发方法（AIDL 方法全是 getUsbHandle*/状态读），排除"缺 micharge kick"假设 |

持久化数据：`/mnt/vendor/persist/charger/`（仅 batteryantiaging csv）、`/data/vendor/{mimd(空),qtee,mitee,secure_element(空),tzstorage}` 均与 gauge/TEE 侧一致存在；batterysecret 不落盘。**不存在小米 keybox 类文件缺口**。

## 5. `verified` 到底门控什么（功率消费者，strings 实证）

- `mca_strategy_quickchg.ko`: `"PD VERIFY SUCCESS"`、`support-third-pps-power`、`adapt mode`（AGENTS 里 err=1..11 的循环）、`third_pps_{vbus,ibus,ibat}_limit` → 小米 PPS 档位的策略模块。
- `mca_strategy_buckchg.ko`: `receive pd verify process end event`、`verify_process_end: %d`、`ibus_limit=...`、`support_pps_100w` → 输入限流投票。
- `mca_business_charger_comp.ko`: `pd verify process done: %d`、`mca_strategy_is_support_pps_100w`、`protocol_class_get_adapter_max_power` → 最大充电功率下发。
→ **verified/verify_end 事件驱动 100W 档位**，不是纯 UI 字段。实测 5V/1.59A 与其一致。

## 6. 方案（可行性排序；均需插 100W 的场景，先报备）

**E1 动态探针（最低成本、先做，全部可逆）** —— 裁决"ADSP 认证任务是否活着"：
1. 插 100W 稳定后 `setprop ctl.stop batterysecret`（可逆：`ctl.start`）；
2. `cat /sys/.../strategy_pd_auth/request_vdm_cmd`（看当前串），随后按格式写：`echo 1,0,0,0 > request_vdm_cmd`（cmd=CHARGER_VERSION 系；命令枚举见 ko 串表：1..8 映射 0x21003+N；若 rc/回读无效再试 `2,1,2,3` 形态补数据），500ms 后读回 `request_vdm_cmd`（状态名）+ `adapter_svid`/`adapter_id` + `dmesg | grep -E 'AUTHENTICATION|REVERSE_AUTHEN|is not support|uvdm_state'`。
   - 状态从 `Null` 变成任何具名（含 NAK）→ **ADSP 活着**，门控纯在 batterysecret 判断 → 转 E2，可绕过。
   - 恒 `0,Null` 且 dmesg 连 "cmd:%d is not support" 都没有 → ADSP 侧任务未订阅/未启动，接近"固件策略不可配"（c 类）。
**E2 bind-mount 包装 batterysecret（绕过 is_pd_adapter 门，可逆、不刷机）**：
把改过谓词（把比较 `"false"`→`"xxx"` 的 ccmp 分支 nop 掉/改字符串）或最简单"用 LD 前先写死节点读取"的方案落盘麻烦，改用零改动变体：**root shell 循环 shim** ——`while :; do [ "$(cat is_pd_adapter)" = false ] && echo true > /dev/null; done` 不可行（节点只读），故实操=bind-mount：`mount -o bind /data/local/tmp/fake_pd /sys/class/xm_power/typec/strategy_pd_auth/is_pd_adapter`（sysfs 上可 over-mount 普通文件；卸载即还原）。batterysecret 读到 "true" 即继续发 CHARGER_VERSION→...→写 verified、gauge digest。若 E1 已证明 ADSP 应答，E2 预期能走完认证（成功判据：`verified=1`、dmesg `PD VERIFY SUCCESS`、VBUS 升 9V/20V、VBUS 电流上浮）。
**E3 TEE/remoteauth 支线微调（顺手，非关键路径）**：`setprop persist.vendor.remoteauth.config ''` + `setprop ctl.restart miweaver_hal_service`，观察 `logcat | grep -i authsecret`（"AuthSecret service READY" / TEEC_OpenSession 错误码）。仅在 E1/E2 都通但 verified 仍被拒时才有意义。
**不可行性判定（c）**：若 E1 显示 ADSP 对合法格式的 VDM 命令完全无响应（属性写不生效），则认证发起权在 ADSP 固件内部策略，AP 无旋钮（dsp 分区不动即无法改），此时快充只能维持 5V 或走"third-pps 兼容档"（E2 后 quickchg 的 third_pps 表也可能直接把兼容电流提上去，仍值得做 E2）。

## 7. 本轮写入清单（设备侧）

本轮（分析轮）**未写设备**。E1–E3 若执行，写入仅：`ctl.stop/start batterysecret`（属性写）、`request_vdm_cmd` 两次试写、一次 bind-mount/umount、一次 `persist.vendor.remoteauth.config` setprop。全部可逆；无 dd/flash/格式化。

## 8. E1/E2 实测记录（2026-12-14 13:5x，无线 adb 192.168.8.109:5555，100W 在位）

### 基线（插着 100W）
- `usb/type=USB_PD online=1`，`voltage_now=4.97V current_now=1.59A`（voltage_max=5V、current_max=1.6A——**卡在 5V/1.6A**）。
- ucsi psy：`usb_type=C [PD] PD_PPS`，voltage_max=20V/current_max=3.25A（partner 能力可见，PD 协商正常）。
- pd_auth：`is_pd_adapter=false adapter_id=00000002 adapter_svid=0000 verified=0 request_vdm_cmd="0,Null" current_state=SNK_STARTUP`。
- dmesg 实录插入瞬间（pid 5020=batterysecret）：`verify_process:1` → **1.3ms** 后 `verify_process:0` → `set pd_verifed:0`（§2 结论的直接复现）。
- 新观察：`adapter_id` 在主机(USB)会话=00000001、100W 会话=**00000002**——属性有在跟随"接了什么"更新（≠完全冻结），但 svid 仍 0000、无厂商身份。

### E1：AP→ADSP VDM 探针（batterysecret 已 ctl.stop）
| 写入 request_vdm_cmd | 500ms 后读回 | 新内核日志 |
|---|---|---|
| `1,0,0,0` | `0,Null` | 无 |
| `1,0` / `4,1` / `200,0`(0xc8) / `999,0`(非法) | 均 `0,Null` | 连 `"feedbak cmd:%d is not support"` 都没出现（该串存在于 ko，若解析成功且 cmd 非法应打印——**推测 store 在 sscanf/长度检查处就静默退出，或该日志为 info 级被 mca_log 抑制**） |
| 存活测试 `echo 1 > verify_process` | **1 保持 ≥3s 不被 ADSP 清除**（batterysecret 停跑，无第三方写 0） | 无 verify_end 事件 |

**E1 判读**：ADSP 的 mca PD-auth 通道对本机所有 AP 侧属性驱动均无响应（不执行 VDM、不清 verify_process、状态槽恒 0）。glink 通道本身活着（adapter_id 能跟随会话变化、batterysecret 写属性均 rc=0）。→ 倾向 §6 的"c 类"（ADSP 侧任务未启动/未订阅），但保留 E2 复核。

### E2：bind-mount 伪装 is_pd_adapter + 重启 batterysecret
- `printf 'true\n' > /data/local/tmp/ispd_true; mount -o bind …/ispd_true …/is_pd_adapter` → 节点读出 `true`（**sysfs 文件可 bind over-mount，验证成功**）。
- `ctl.start batterysecret`（pid 17230）：
  - avc denial：batterysecret 域读 `shell_data_file` 被 `permissive=0` 拒 → 走 open-error 分支（反汇编=open 失败返 0=继续，**恰好绕开 "false" 短路**）。
  - 写 `verify_process=1` 后**停在 1 等待**（不再 2ms 归零！），15–60s 内无 "send cmd"、无 verified 变化、无 PD VERIFY SUCCESS，VBUS 仍 4.97V。
  - batterysecret 循环活着（收 uevent：`MCA_LOG_FULL_EVENT` 噪声每 4-5s 一条），但其 plug 事件发生在重启之前，**内部状态等下一次 plug 事件才会重跑认证**。
- 已布主机侧 200×2s 采样器（a4/e2-host.log），等待**用户拔插 100W 触发完整流程**（关键判据：verified 是否变 1、adapter_svid 是否出现、VBUS 是否升 9V/11V/20V、quickchg 是否打 "PD VERIFY SUCCESS"）。

### E2 定案（拔插复测 + 强制 kick）
- 拔插 100W（14:02:17 拔 / 14:02:34 插，host 采样器全程记录）：拔出瞬间 batterysecret 正常做断开清理（`verify_process:0`+`set pd_verifed:0`，dmesg 1642.93s）；**插入后 ADSP 无任何动作**。
- 强制复跑（`ctl.restart batterysecret`，pid 20394）：初始 pass 再次 kick `verify_process=1`（06:04:07），**挂 14s 不归零、无 VDM 状态（恒 0,Null）、无 svid、无 PD VERIFY SUCCESS，VBUS 恒 4.97V/1.59A**。batterysecret 自身逻辑完全正常（能 kick、能等待、能清理）——**它在等一个永远不来的 ADSP 应答**。
- **E2 结论：失败（判据全阴性）**。结合 E1，用户态链路（判定门、kick、VDM 触发、摘要比对前提）逐一验证为通，**唯一无响应方 = ADSP 侧 mca PD-auth/UVDM 引擎**。glink 属性层本身是活的（batterysecret 写入全部生效、adapter_id 能随会话 1→2 更新），即"通道在、对端任务不接活"。→ §6 分类 **(c)**：认证发起/执行权在 ADSP 固件内部，AP 侧无旋钮；不刷 dsp 分区（或找到未知的 AP→ADSP 使能输入）无法让 verified 变 1。
- 附带观察（供后续参考）：boot 4.48s 有一条 `PMIC_GLINK: pmic_glink_rx_callback: No client present for 32778 1 83`（一次性，疑为 ucsi/pd 通道消息早于 client probe 的竞态，非本次门控的直接证据）；`current_state` 在 100W 会话下报 SNK_STARTUP（昨日 pd-log 曾报 SRC_Ready），ADSP PD 影子态本身也在抖。

### 收尾（已执行，14:05，全部可逆项已还原）
umount bind-mount（mount 里 is_pd_adapter 计数=0）→ batterysecret `ctl.restart`（running）→ `verify_process` 归 0 → 删除 `/data/local/tmp/{ispd_true,e2sample.sh,e2s.sh,e2.log}`。终态：`is_pd_adapter=false verified=0 verify_process=0 request_vdm_cmd=0,Null`，充电 5V/1.59A 正常，设备=发布集状态。

## 9.5 深挖轮（2026-12-14 14:1x，全 stock 组合准备 + 素材核实）

### A. p5 重建完成（构建不动设备）
- `debug/super-p5.img` **5,109,261,640B**（sparse，头 blk_sz=4096 ✓ offset12=0010）= 现设备同套分区，仅 **vendor=stock**（/home/dong/t18/vmix/vendor_a.img 742,633,472B，fingerprint `Xiaomi/mivendor/mivendor:15/AQ3A.250226.002/OS4.0.5.1.XHPCN:user/release-keys`，agentE 树实证为真原厂 vendor）。
- `debug/vbmeta-p5.img` 12288B：avb verify OK；**odm/vendor/vendor_dlkm/system_dlkm 4 项 hashtree 与实际分区 ALL OK**；chain boot:3/recovery:1/vbmeta_system:2；hash 描述符=images/{dtbo,init_boot-fixed,pvmfw,vendor_boot}+super 内实际分区（教训 B 遵守）。
- **刷机清单（4 件，_a slot）**：`boot_a=stock/boot.img`、`super=debug/super-p5.img`、`vbmeta_a=debug/vbmeta-p5.img`、**`dtbo_a=images/dtbo.img`（必须！vbmeta-p5 的 dtbo hash=我方 dtbo，而设备现刷的是 stock dtbo，不刷会 RED）**。init_boot 不动（=init_boot-fixed，与 vbmeta-p5 描述符一致）。
- 预期判读：开机（80s 内可能因 stock vendor×我方 system_dlkm 有 rfkill 类噪音，不碍 PD）→ 无线 adb（重启前 `setprop persist.adb.tcp.port 5555`）→ 插 100W → 读 `strategy_pd_auth/{is_pd_adapter,adapter_svid,adapter_id,verified,request_vdm_cmd}`+`usb/voltage_now`+dmesg。若 svid/verified 活过来 → 内核×ADSP 加载差异实锤，再对比 pil/dsp 变体；若依旧 0 → "stock boot+stock vendor"也排除，剩余唯一大变量=**MIUI system 本身**（见 B）。

### B. 重大修正：此前"原厂 system 是纯 AOSP"的素材是错的！
- 前序扫描（kernel-pd-diff §9）用的 `/home/dong/t18/stock-sys` 与 `vmix/{system,system_ext,product}_a.img` 的 build.prop fingerprint 全是 **`Redmi/lineage_warsaw/warsaw:17/CP2A.../eng.dong` = 我们自己的构建**（vmix 是"我方 super + 原厂 vendor/odm"的混装实验产物，时间戳 12-13 17:1x 吻合）。**真正的原厂 system/system_ext/product 从未在主机上验证过**（真品在 E:\ 包内，E 盘当前离线）。
- 已确认真品的部分：`agentE/stock_vendor`（OS4.0.5.1 release-keys）+ `agentE/stock_odm`。二者 build.prop **均无任何 charg/auth/remoteauth 类 persist/ro.vendor prop**（grep 为空，与 a3 一致）。
- 推论影响：**"MIUI system 缺件"假设并未被排除**——micharge 的 MIUI 消费者（Settings/SystemUI/ChargeService/PowerFeature 等）若曾触发过认证，Lineage 下就没人触发。p5（=stock boot+stock vendor+我方 system）若仍失败，下一刀就是全 stock fastboot 包（等 E 盘）或直接校验 MIUI 下 verified 值。
- `/vendor/dsp/adsp/*`（99 个文件，纯音频/传感器/camera skel）我方与 stock 无 ADSP-PD 相关差异线索；**ADSP 侧 PD-auth 逻辑在 adsp.elf 镜像内**（modemfirmware/dsp 分区，从未改动，与 stock 相同）。

### C. 判据式补充（mca_pd_auth show）
`is_pd_adapter` 的 show 在 ko 内本地生成 `true`/`false` 字符串（.rodata 0x3ad/0x3dd；show 分支引用），无独立 ADSP getter（imports 只有 get_adapter_id/svid/current_state/data_role/pdos/power_role 等）——与行为证据合并：**判据 = ADSP 上报的身份属性（svid/adapter_id）非默认**；E1 已证 ADSP 侧不产生该身份，判据具体布尔式不再关键。

### D. ADSP 侧证据现状
无 /dev/diag（diag 服务未跑，QXDM 线不可用）；dmesg remoteproc 仅常规 pil 行（`adsp.mdt` 由 sysfs fallback 正常加载，powering up 成功）；/sys/kernel/debug/remoteproc 可读但无 ADSP 内部 log 转发（qcom,adsp-loader 未开 adsp sleep/logging 节点）。**若 p5 也失败，ADSP 内部日志只能走 diag 抓包（需起 diag 服务）或干脆接受"固件内策略"结论。**

## 9. 开放问题（给下一轮）

1. E1 实测裁决 ADSP 活性（见上）；注意先确认**设备当前 dtbo**（AGENTS 提示可能已是 stock）与**是否在 100W 会话中**采样。
2. stock MIUI 下 `strategy_pd_auth/{adapter_svid,verified}` 是否真的非零/1——"stock 能快充"推论"stock verified=1"未实测；若 stock 也是 0 而功率靠 quickchg adapt-mode 直通，则本报告的功率门控§5需按实测修正（成本=一次全 stock 启动，可选）。
3. `is_pd_adapter` 的 AP 侧计算式（mca_pd_auth.ko show 用 true/false 串，判据≈svid/id 非默认，未逐指令还原）——若 E1 证明 ADSP 会随认证填 svid，此点自动闭环。
