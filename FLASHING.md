# 刷机记录：这台机器实际走得通的一条路

适用：REDMI K90 Ultra（warsaw），BL 已解锁，国行 HyperOS 首刷 LineageOS。
以下全部是 2026-12-11 晚在同一台机器上实测过的（证据等级 A，a/b 槽各走过一部分）。**别照抄别的机型的 recovery 流程，这台不一样。**

## 这台机器的十条铁律（先读，全是三个通宵换来的）

1. **vbmeta 不带 disable-flags 刷。** 全套自签镜像 + 原版 vbmeta（不加 `--disable-verity/--disable-verification` 之类的 flag）时，解锁态的 ABL 按描述符校验、放行 OKAY。第一轮失败就是因为带了 flag。[A，A/B/A 对照复证]
2. **`super.img` 只用构建目录的单层稀疏原件。** 对已经稀疏的镜像再套一层 img2simg（双重稀疏）灌进去，liblp 读不出逻辑分区，症状是 logo 循环重启，跟镜像内容无关。别用中间转出来的 `super-sparse.img`。[A]
3. **每次启动失败之后，先 `fastboot set_active a` 再做下一次尝试。** 失败若干次后 ABL 会把 slot a 标成不可引导，此后任何加载都报 Load Error——一整轮"镜像被拒"的假结论都是这个状态造成的。恢复动作：`set_active a`（必要时配擦/刷 misc）。[A]
4. **sideload 在这台机器上不可靠。** recovery 能起、`Apply from ADB` 页面能进、「not a robot」滑条也划了，传输仍四次在起步阶段断开。不要把它当唯一安装路径。
5. **fastbootd 起不来，原厂系统下也起不来**（`fastboot reboot fastboot` 落回 bootloader fastboot，`is-userspace: no`）。所有「刷逻辑分区必须进 fastbootd」的教程对这台无效。
6. **`userdata`/`metadata` 要用 `format`，不是 `erase`。** `erase userdata` 0.6 秒就 OKAY，但那只是清标记，512 GB 旧数据还在（fastboot 自己会提示 "Did you mean to format this f2fs partition?"）。旧包数据残留会让 PMS 报 `There must be exactly one installer` 并崩在开机动画。首刷统一用 `fastboot format userdata` / `format metadata`。[A，12-13 实证]
7. **重打包 super 必须单层稀疏且块大小 4096。** 对已修好内容的 sparse 若用 `-b 512` 重打，ABL 直接 `Writing 'super' FAILED (Invalid Parameter)`，且随后 ABL 的 USB 通道会卡死（需断电重进 fastboot）。[A]
8. **改 boot 镜像后重签 AVB footer，必须保留原 salt 和内嵌 vbmeta 的 props**（os_version / fingerprint / security_patch 三项）。缺任何一项 ABL 报 `Invalid Parameter`；补齐后 `continue` 立即 OKAY。[A，12-13 实证]
9. **进 recovery 用 `fastboot reboot recovery`。** 靠刷 misc 写 BCB 的 `boot-recovery` 命令在这台经常写不进去（症状：怎么按键都只进系统）；ABL 原生命令一次成功。[A]
10. **写 5 GB 级 super 前保证电量充足（实测需 ≥3.6V 静态）。** 低电量下大写入会把电压拉到保护点、设备复位、传输中断，症状酷似线材问题。[A]

关于擦分区：首刷前擦 `userdata` + `metadata` 是必须的；`misc` 在卡状态时的补救动作是"刷入一个干净的带槽位 BCB"或擦除后由下一次 `set_active` 重建，两种都验证过能脱离 fastboot 循环。

## 最短可用路径（我们最终成功用的）

前置：`fastboot devices` 能看到设备；`fastboot getvar unlocked` 为 yes；备份手机数据（以下操作清空全部数据）。

在 **bootloader fastboot**（不是 fastbootd）下执行：

```
# 1. boot 链 7 件（对应构建产物 out/target/product/warsaw/）
fastboot flash boot        boot.img
fastboot flash init_boot   init_boot.img
fastboot flash vendor_boot vendor_boot.img
fastboot flash dtbo        dtbo.img
fastboot flash pvmfw       pvmfw.img
fastboot flash vbmeta      vbmeta.img
fastboot flash vbmeta_system vbmeta_system.img

# 2. 整块超级分区（system/vendor/product/system_ext/odm/dlkm 全在里面）
fastboot flash super       super.img        # 5.16 GB，约 5–10 分钟

# 3. 清理动作（卡状态时 misc 也擦；日常首刷前两个必须）
fastboot erase userdata
fastboot erase metadata
fastboot erase misc          # 若之前卡过 fastboot 循环

# 4. 启动
fastboot reboot
```

首开时间较长，耐心等；起来后 `getprop ro.lineage.version` 应为 `24.0-<日期>-UNOFFICIAL-warsaw`。

> bootloader fastboot 能不能直接 `flash super`？这台可以（物理分区）。个别小米机型 bootloader 拒绝写 super——那就是另一台机器的故事了，回来讨论。

## 翻车记录（供对照症状）

| 症状 | 根因 | 出路 |
| --- | --- | --- |
| 刷完 7 镜像后永远回 fastboot，A 槽原厂也一样 | misc 指令残留 + metadata 旧钥匙 | 擦 metadata + misc（我们靠这个救回原厂，再走上面的路） |
| sideload 传输秒断 | 未完全定位；recovery 的 adb 面不稳 | 改 super.img 直刷，或 recovery 内 push + 本地安装路线 |
| `fastboot reboot fastboot` 落回 bootloader | 这台无 fastbootd（原厂也一样） | 逻辑分区一律走 super.img |
| recovery 起不来掉回 fastboot | 内核 6.6.118 与 super 内残留 HyperOS dlkm 模块不匹配 | dlkm 与 boot 链必须和 super 同批产物（我们的 super 已含配套 dlkm） |
| 刷入没问题但永远三个白点转圈 | `ro.boot.product.vendor.sku` 为空 → 音频 HAL 启动即崩 → Watchdog 反复杀 system_server | 属性设 `sun`（已写死在调试 init_boot；待固化设备树 bootconfig） |
| `erase` 后 PMS 崩溃照旧、日志全是 "signature changed; retaining data" | `erase userdata` 只清标记，数据没清 | `fastboot format userdata`（真格式化，见铁律 6） |
| 重打包 super 刷入 `FAILED (Invalid Parameter)` | sparse 块大小 512（ABL 只收 4096） | `img2simg -b 4096`（见铁律 7） |
| 自改 boot 刷入被拒 `Invalid Parameter` | 重签 footer 丢了原 salt 与内嵌 vbmeta props | 按原版参数重签（见铁律 8） |
| adbd 起了但一直 `unauthorized` | `/system_ext/etc/build.prop` 的 `ro.adb.secure=1` 覆盖 system 里的 0（属性文件后载覆盖先载，连 ro. 也覆盖） | init_boot ramdisk 放 `/force_debuggable`+`/adb_debug.prop`（最后加载，优先级最高） |
| 按键组合永远进不了 recovery | misc 的 BCB 写入经常不生效 | `fastboot reboot recovery`（铁律 9） |

## 后续更新建议

- 大版本/重刷：重走上面整条路（super.img 是幂等的）。
- 小版本 OTA sideload：理论可行（A/B 机制 + recovery 可用），但我们这台四次断连的账还没归因，**首发用户请优先用前者**。
