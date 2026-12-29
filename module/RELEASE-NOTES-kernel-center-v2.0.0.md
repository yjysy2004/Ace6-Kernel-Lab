# Ace6 内核功能中心 v2.0.0（去配对通用版）

- **Bridge 统一走 `/proc/stat` + `/proc/vmstat`**：删除 `/proc/ace6_health`、`reader.S`、reader pin、`reader.sha256`；模块不再需要 clang/随机 salt。
- `RECLAIMED` 口径对齐为 `pgsteal_kswapd + pgsteal_direct`，与旧 health 一致。
- BBR+FQ 开关跟随实际 `bbr3`/`bbr` + `fq`；关闭后 `BBR=off` 持久化，重启保持 `cubic/pfifo_fast`。
- 模块与内核解耦：改模块不用重编内核；改内核默认/能力，模块自动读取适应。
- CIFS/SMB 支持由内核 `CONFIG_CIFS=y` 提供，模块只显示已编入/未编入，不提供运行时开关。

**刷前备份 boot/dtbo；发布模拟已通过（run `52511695585`，`REHEARSAL_OK`），随后发正式。**
