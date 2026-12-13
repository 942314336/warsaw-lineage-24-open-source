# 刷机记录：这台机器实际走得通的一条路

适用：REDMI K90 Ultra（warsaw），BL 已解锁，国行 HyperOS 首刷 LineageOS。
以下全部是 2026-12-11 晚在同一台机器上实测过的（证据等级 A，a/b 槽各走过一部分）。**别照抄别的机型的 recovery 流程，这台不一样。**

## 你要知道的三个事实（先读）

1. **sideload 在这台机器上不可靠。** 我们的 recovery 能起、`Apply from ADB` 页面能进、「not a robot」滑条也划了，传输仍然四次在起步阶段断开。不要把它当唯一安装路径。
2. **fastbootd 起不来，原厂系统下也起不来**（`fastboot reboot fastboot` 会落回 bootloader fastboot，`is-userspace: no`）。所有「刷逻辑分区必须进 fastbootd」的教程对这台无效。
3. **首刷必须擦三个分区：`userdata`、`metadata`、`misc`。** 只擦 userdata 的话，misc 里残留的 recovery 指令加 /metadata 里的旧加密元数据会让所有启动路径弹回 fastboot（症状：7 镜像明明刷成功了，`fastboot continue` 报 ABL `Load Error`）。这不是镜像坏了。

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

# 3. 三个清理动作（缺一个都可能卡 fastboot）
fastboot erase userdata
fastboot erase metadata
fastboot erase misc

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

## 后续更新建议

- 大版本/重刷：重走上面整条路（super.img 是幂等的）。
- 小版本 OTA sideload：理论可行（A/B 机制 + recovery 可用），但我们这台四次断连的账还没归因，**首发用户请优先用前者**。
