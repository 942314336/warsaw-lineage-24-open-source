# 从零复现这个包

目标：在一台新机器上，从公开源码编出与已装机 `20261211` 包一致的产物。全程只需要 lrqtech 的公开仓库 + LineageOS 上游，没有任何私有代码。

## 0. 环境要求（都是实测底线）

| 项 | 底线 | 我们用的 | 说明 |
| --- | --- | --- | --- |
| 系统 | Linux（含 WSL2） | Ubuntu 24.04 WSL2 | 作者 BUILD.md 也是 Linux 口径 |
| CPU | ≥8 核 | 12 核 | 全量编译约 20 万动作，核越多越省时间 |
| 内存 | **≥32 GB，推荐 48 GB** | 48 GB + 16 GB swap | `soong_build` 分析阶段峰值 25–30 GB；24 GB 配置被 OOM 杀过两次（A） |
| 磁盘 | **≥600 GB 空闲** | 宿主盘余量 300 GB+（调 .wslconfig 后） | `.repo` 96 GB + checkout ~200 GB + out 150 GB 级；WSL 用户注意 vhdx 会把宿主盘吃穿 |
| 工具 | git-lfs、repo、python3 | apt + 清华镜像 | vendor 有 5559 个 LFS 对象 |

WSL 两个额外建议：`wsl --manage <发行版> --set-sparse true` 让 vhdx 能自动回收空间；`.wslconfig` 里给 memory 写明 48GB 再开工。

## 1. 用快照初始化源码

`source/snapshot.xml` 钉死了全部 1241 个仓的具体 revision（`repo manifest -r` 产物，12-11 之后源码没动过——两棵 warsaw 树 HEAD 仍是 tag `warsaw-20261027` 状态）。[A]

```bash
mkdir -p ~/android/warsaw && cd ~/android/warsaw
repo init -u /绝对路径/snapshot.xml
repo sync -c -j4
```

snapshot.xml 内嵌的 remote：AOSP 走清华 TUNA 镜像，其余走 github（lrqtech 两棵树可能经 gh-proxy 加速）。大陆网络直接用即可；海外用户可把 TUNA 前缀替换为 `https://android.googlesource.com/`，速度反而更快。

## 2. vendor LFS 与文件校验

```bash
git -C vendor/xiaomi/warsaw lfs pull
git -C vendor/xiaomi/warsaw lfs fsck
```

然后按设备树 `docs/BUILD.md` 的脚本跑文件校验（verify-files，对象清单含每文件 SHA-256）。这一步不过就不要往下走。

## 3. 36 个平台补丁

补丁与「基线 commit + 每补丁哈希」清单都在设备树的 `patches/platform/`。按作者 BUILD.md 逐条打；一条失配就停下对 rev，别跳。

## 4. 编译

```bash
source build/envsetup.sh
lunch lineage_warsaw-cp2a-userdebug   # 想发公众：lunch lineage_warsaw-cp2a-user
bacon
```

作者要求**不要跳过 soong 测试**（BUILD.md 明文），这会让动作数接近 20 万、首轮明显变慢，是正常现象不是卡死。

## 5. 产物

`out/target/product/warsaw/` 下关注：

- `lineage-24.0-<日期>-UNOFFICIAL-warsaw.zip` —— OTA 格式包（sideload/更新用）
- `super.img` —— 首刷直刷用（5 GB 级；我们的 super.img 是在 zip 产出之后增量编出来的，确切目标名以作者 BUILD.md 为准）
- boot 链 7 件：`boot.img init_boot.img vendor_boot.img dtbo.img pvmfw.img vbmeta.img vbmeta_system.img`

## 6. 三个已知坑的完整复盘

1. **网络**：`android.googlesource.com` 直连被掐 → AOSP remote 切 TUNA，同步从卡死到 5 GB/分钟。（snapshot.xml 已内置该配置。）
2. **内存**：soong 分析 OOM 两次 → 48 GB 配置后一次通过。
3. **磁盘/EIO**：宿主盘挤爆触发文件系统 I/O 错误，`out/` 被写下 8726 个零字节文件 + 若干截断库（报错形如 `libplatformprotos.a: file truncated`）。逐个排雷成本高，直接清 `out/soong/.intermediates out/target out/host`（保留 soong 分析图）再全量重编，一次通过。EIO 之后**不要信任旧 out/**。
