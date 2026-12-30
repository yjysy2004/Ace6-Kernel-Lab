# Ace6 内核功能中心 v2.2.3

- 发布方式改回**同页分开**：内核 AK3 不内嵌模块；同一 Release 页同时发布 R2 内核、uwu 内核、Kernel Center ZIP、ChargeKit ZIP、SHA256SUMS 与说明。
- 原因：FinaSU 的 AnyKernel3 校验（`anykernel3.rs`）会拒绝任何包含 `module.prop` 条目的 ZIP；内嵌模块会被判为模块 ZIP，报 `module ZIPs are not AnyKernel3 packages`。
- 安装：刷完内核重启后，在 FinaSU 管理器 → 模块里分别安装 Kernel Center 与 ChargeKit ZIP，再重启。
- 功能沿用 v2.2.1/v2.2.2：CAKE 开关、veth-bridge.sh（可当作 IPVLAN L3S 替代）、自带 nft 1.0.9、58 项 guide、ABI 排除说明。
