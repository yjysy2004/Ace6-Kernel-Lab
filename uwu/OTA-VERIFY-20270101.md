# uwu OTA 校验：uwuaosp-ktm-1798767580

- 版本：17.0.203（datetime 1798767580），OTA 包 SHA-256 `a64784f9645793741708e0de2b53880dae33331c0cab2e6e49994b9c15a2029a`
- 校验对象内核：`6.6.142-android15-8-4k-uwu`（Image SHA-256 `f34dd0eabde4f7a117ffd83458cd11d9f565d9381524c2225564a7a255ded0f9`）
- OTA boot 内核：`6.6.142-android15-8-4k-uwu`（Image SHA-256 `995a44c1df7e1e38f5f9881d65455ba751024a483845e340e7b5343d4c7c1425`），clang/构建时间见 boot 版本串

## 结果

- 整包/分片 SHA-256：通过
- payload FILE_HASH/METADATA_HASH：通过
- 分区解包校验：45 个通过；跳过 []
- 模块：991 个（{'vendor_boot': 399, 'vendor_dlkm': 497, 'system_dlkm': 95}）；imports 5578，exports 5374；vermagic ['6.6.142-android15-8-4k-uwu SMP preempt mod_unload modversions aarch64']
- ABI（我们的 Module.symvers 对新 OTA）：matched 4871 / mismatched 0 / missing-vendor 707 / unexplained 0
- 官方导出符号：16701；我们：17477；官方独有：0；CRC 变化：0；我们多：776
- HMBIRD 唯一符号名：官方 98 / 我们 98；官方独有 0 / 我们独有 0
- DTBO：12 个 overlay，`oplus,hmbird` 12 个，`HMBIRD_OGKI` 12 个
- sched-walt.ko 的 hmbird/walt 导入：3 个；非 match：[]
- config：官方独有/变化 9 项（预期外 0），我们多 167 项；HMBIRD/SCHED_WALT/HZ/PREEMPT 等：一致

## 失败 / 警告

- 失败：无
- 警告：无

## 说明

- 本报告由 `uwu/ota_verify.py` 在 GitHub Actions 上生成；手机只接收小报告，不再下载/解包 OTA。
- ABI 对比使用我们的内核构建产物 `Module.symvers`；旧基线为 `uwu/vendor-imports.json`。
