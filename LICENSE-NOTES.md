# 许可与署名

这个发布物是四种性质代码的混合，各按各的证：

| 成分 | 许可 | 出处/口径 |
| --- | --- | --- |
| LineageOS 24 / AOSP 平台（snapshot.xml 里的 1241 仓） | Apache-2.0 及各仓自带 | 上游原样 |
| lrqtech 三件套（device / vendor / kernel 树） | **以上游仓库自带 LICENSE/NOTICE 为准** | 设备树根目录有 `LICENSE`；`docs/PROVENANCE.md` 声明保留全部版权与 SPDX 标识 |
| 36 个平台补丁 | 随 lrqtech 树发布，从其条款 | 设备树 `patches/platform/` |
| vendor blobs（5559 个 LFS 文件；`patches/20261213/blobs/` 下约 50 MB 亦同类） | **小米专有，非开源** | 从 HyperOS OS4.0.0.15.XHPCNXM 固件提取的二进制；AOSP 设备树的通行做法是 binary-only 随树提供，归小米及其许可方条款约束 |

署名要求（发布时逐项打钩）：

- [ ] README 中链接 lrqtech 三个仓库与 tag `warsaw-20261027`
- [ ] 保留三件套内的 LICENSE / NOTICE / SPDX 文件，不删不改
- [ ] 明确写「vendor 部分为小米专有二进制」
- [ ] 明确写「本包非 LineageOS 官方支持」（上游 `OFFICIAL_SUPPORT.txt` 原话）

本次会话自己的产出（README / BUILD / FLASHING / 工作区 diff / 文档配图）的对外许可**待定**：建议随大流用 Apache-2.0（与 AOSP 生态一致），风扇服务的 UI 改动如果想更保守可以选 3-clause BSD。定了就补 LICENSE 文件。
