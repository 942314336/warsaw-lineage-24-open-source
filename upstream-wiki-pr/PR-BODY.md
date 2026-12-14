# PR 草稿：Add REDMI K90 Ultra (warsaw) device data + stub pages

**目标仓库**：LineageOS/lineage_wiki（提 PR 前先 fork）
**改动**：新增 `_data/devices/warsaw.yml` + `pages/{info,install,update}/warsaw.md` 三个桩页 + `images/warsaw.png`（待补图）

---

## PR 标题

`warsaw: add REDMI K90 Ultra device entry (lineage-24.0)`

## PR 正文（英文）

> Adds the REDMI K90 Ultra (`warsaw`, SM8750 / Snapdragon 8 Elite, model M332BF, Chinese market) to the device data with `current_branch: 24.0`.
>
> Status: the device trees live at `lrqtech/android_{device,vendor,kernel}_xiaomi_warsaw_lineage24` (branch `lineage-24.0`, coordination tag `warsaw-20261027`). The port currently runs **unofficially**; this PR is prepared ahead of official tree hosting/merge. First public build was verified on a Chinese-market unit (firmware `OS4.0.8.0.XHPCNXM`): 43-item automated acceptance 36 PASS / 0 FAIL — calls, 5G NR, Wi-Fi, NFC, in-display fingerprint & face unlock, camera (preview/photo/video), 165 Hz, under-display ALS with auto-brightness.
>
> Device quirks worth encoding in install instructions:
> - `fastbootd` is not reachable on this device; everything is flashed from bootloader fastboot (boot chain + full `super.img`);
> - vbmeta must be flashed **without** `--disable-verity/--disable-verification` flags (unlock-state ABL accepts our self-signed chain, rejects the flag variant);
> - `super.img` must stay single-layer sparse (4096-byte blocks);
> - after any failed boot run `fastboot set_active a` (ABL marks the slot unbootable);
> - use `format` (not `erase`) for userdata/metadata;
> - recovery sideload is unreliable — updates go through full image reflash.
>
> Spec fields were cross-checked against the CN spec database (PConline product 2860531) and the launch-day press coverage; biometrics/charging/screen numbers match the device itself (design capacity 8550 mAh, 1280x2772 @ 165 Hz read live). Remaining TODOs: required stock firmware baseline, device image asset, GKI kernel version string. The device has an active cooling fan (no standard vocabulary term; noted here rather than in `peripherals`).
>
> Happy to iterate on field formatting to match review conventions.

## 提 PR 前要办的事

1. ~~TODO 字段~~ 已核：摄像头（50MP 主摄 f/1.68 OIS + 8MP 超广角 + 20MP 前摄）、6.83″ AMOLED、2026-06-30、Wi-Fi 7（802.11be 2x2 MIMO）、蓝牙 5.4、12/16GB LPDDR5X、256/512GB UFS 4.1、162.91×77.93×8.18mm/227g、IP66/68/69（来源：太平洋电脑网详细参数表 + IT之家发布文，两源一致）
2. `maintainers:` 换成 LineageOS 侧有效账号（需要 LineageOS Gerrit + 签名 CLA；建议先把 lrqtech 拉进来——树是他的，官方收录一般要他点头）
3. 补 `images/warsaw.png`（官方渲染图或干净实拍）
4. 现实预期：wiki 收录跟随官方设备树（LineageOS GitHub org 收录 + 官方 build 上线）走；在 lrqtech 同意并入驻前，这个 PR 可以先开 draft，或在 PR 里注明 "unofficial port, entry prepared ahead of official support"——大概率 maintainer 会让等官方 merge，别当拒绝

## 顺手可做的上游联动

- 在 lineage_wiki 的 PR 里引用 lrqtech 三个仓库 + 我们的 open-source repo 作为 port 状态证据
- 我们仓库 `STATUS.md` 的功能矩阵以后就是 wiki `peripherals` 勾选的事实来源
