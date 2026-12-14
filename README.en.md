# LineageOS 24 on REDMI K90 Ultra (warsaw) — one device, built from source, flashed the hard way

Chinese is the primary language of this repo; this file is a faithful summary. See `README.md` for the full text and `STATUS.md` for the plain-language feature ledger.

**What this is.** A complete record of building LineageOS 24 (Android 17, CP2A) for the Chinese-market REDMI K90 Ultra (codename `warsaw`, SM8750, M332BF) and getting it to boot and daily-drive — source identity, build environment, every pitfall, the flashing procedure that actually works on this device, artifact hashes, and what still doesn't work.

**Five headline results (as of 2026-12-14):**

1. The installed build is 100% reproducible from lrqtech's public device/vendor/kernel trees (tag `warsaw-20261027`), 36 platform patches and our `source/snapshot.xml` (all 1241 repos pinned). No private source changes.
2. Flash rules for this device (learned over three all-nighters, evidence-graded A): flash vbmeta **without** disable-flags; super must be single-layer sparse with 4096-byte blocks; after any failed boot run `fastboot set_active a` (ABL marks the slot unbootable); use `format` not `erase` for userdata/metadata; there is **no fastbootd** and sideload is unreliable — install via bootloader fastboot + full `super.img`. Details: `FLASHING.md` (10 rules).
3. Boot-loop root cause: empty `ro.boot.product.vendor.sku` → audio HAL crash → watchdog kills system_server forever. Fix: set it to `sun` (currently in our debug init_boot, shipped in the release set).
4. Camera "can't connect" root cause: the author's tree retired the Xiaomi FD chain while usecases still referenced it → provider abort at stream config. Fix: restore 6 stock ODM files (permanent, in-ROM). GCam port verified working.
5. Release set `warsaw-v1-20261214` (45 files, all hashes verified) matches the device byte-for-byte: clean kernel + KernelSU Next (zero symbol-CRC delta), stock OS4.0.8 dtbo, fan-in-Settings page, fingerprint icon fix. 43-item automated acceptance: 36 PASS / 0 FAIL. Two open issues, both bounded: 100W charging gated in Xiaomi's ADSP/TEE chain (~8W only), auto-brightness gated in a proprietary under-display-ALS algorithm branch (manual brightness meanwhile).

**Publishing stance** (legal self-review, not legal advice): ship source + patches + build instructions; do not redistribute proprietary Xiaomi/Qualcomm blobs — users extract from their own firmware. GPL kernel source obligation satisfied.

License: Apache-2.0 for our docs/patches; upstream and Xiaomi blobs keep their own terms (`LICENSE-NOTES.md`).

Timeline, environment gotchas (TUNA mirror, 48 GB RAM, EIO recovery) and the flashing tables are in `README.md`; paste-able commands in `FLASHING.md`; reproduce steps in `BUILD.md`.
