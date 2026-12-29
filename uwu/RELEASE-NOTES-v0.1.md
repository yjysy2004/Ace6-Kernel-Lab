# Ace 6 · uwuAOSP 6.6.142 FinaSU 兼容测试包 v0.1

> **测试包，不是正式版。** 只替换当前活动槽 boot 内核；请先备份 boot 并确认可回滚。
> **不包含 HMBIRD 调度器本体。** 仅为 `sched-walt.ko` 补了 3 个兼容导出，风驰调度/boost 行为未实现。

## 内容

- 内核：uwuAOSP 6.6.142（`6.6.142-android15-8-4k-uwu`）
- Root：FinaSU 2.2.2（33467 / UAPI 7）+ SUSFS 2.4.0 Inline
- 功能：Droidspaces、NTSYNC、NTFS3、SquashFS、USER_NS、TMPFS、netfilter recent/LOG
- 基于当前 uwu 6.6.142 配置与 vendor 模块 ABI
- 构建：run 52474318259；AK3 打包：run 52475907617

## ABI 结果

- 991 个 vendor 模块
- 4871 个导入符号 CRC 匹配
- 0 个不匹配
- 707 个由其他 vendor 模块提供
- 0 个缺失（含 3 个 HMBIRD v2 兼容导出）

## AK3 行为

- 仅替换当前活动槽 `boot` 内核，保留 ramdisk
- `do.modules=0`；不写 `vendor_boot` / `vendor_dlkm` / `system_dlkm` / `dtbo` / `vbmeta`
- **没有 owner-AVB 签名**：若设备启动强制校验，可能启动失败；请先备份
- HMBIRD 仅为加载兼容层，不代表风驰功能可用

## 安装与回滚

1. 备份 boot；确认能否通过 recovery/fastboot 回滚；
2. 刷入 AK3，重启；
3. 覆盖安装官方 `FinaSU_v2.2.2_33467-release.apk`；
4. 自检 Wi-Fi、基带、充电、存储、FinaSU 管理器；
5. 异常时还原备份的 boot。

## 已知限制

- 没有 HMBIRD v2 调度器；风驰功能缺失
- 未做真机启动/双 REC/联网验收
- 充电仍走 uwu 原厂 OPLUS 栈；`Ace6 ChargeKit` 在 uwu 上的兼容性尚未验证

## 配套模块（独立安装，不在 AK3 内）

- `Ace6-Kernel-Center-v1.5.1.zip`：Kernel Center 模块，已补 uwu 6.6.142 / FinaSU 兼容说明与 HMBIRD 兼容导出提示；通过 FinaSU 管理器单独安装。
  - 目前未附带 `Ace6-ChargeKit`；ChargeKit 正在按“原厂 / uwu 原厂 / R2 / uwu FinaSU 自动匹配”改造。
