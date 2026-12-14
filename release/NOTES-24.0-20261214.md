# 发布说明 · warsaw-v1-20261214（2026-12-14）

GitHub Release：https://github.com/942314336/warsaw-lineage-24-open-source/releases/tag/warsaw-v1-20261214
（只发源码+补丁：`warsaw-v1-20261214-source.tar.gz` 34.9 MB，SHA-256 `bf9061a91f5e77779103a7f3bc7968105a2c2301111f82c272ca4c54c16d45d4`，另有 .sha256、发布集 MANIFEST、发放办法备忘）

**这一版包含**：干净重编内核 + KernelSU Next、首刷全链路（boot 链 7 件无 flag vbmeta + 单层稀疏 super）、相机 FD 回补、音频 sku 修复、风扇 Settings 页、锁屏指纹图标修复。

**状态**：43 项验收 PASS 36 / FAIL 0；指纹人脸实测正常；自动亮度 12-14 下午已在实机修好（CWB 开关，二版包收录）；唯一未解 = 100W 快充（现约 8W，卡在小米协处理器认证，详见 README 结论 8）。

**刷机**：FLASHING.md 十条铁律（bootloader 直刷，这台没有 fastbootd；format 不是 erase；失败先 `set_active a`）。

**下一版（gen-2）**：自动亮度开关随源码树提交后重出 user 变体整包；快充待 p5/全 stock 对照定案。
