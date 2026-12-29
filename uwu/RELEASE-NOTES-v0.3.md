# Ace 6 · uwuAOSP 6.6.142 FinaSU 兼容测试包 v0.3

> **测试预发布。** 只替换当前活动槽 boot 内核；备份 boot。HMBIRD 仍只是兼容导出，不含调度器本体。

## 本版新增

- **SMB/CIFS 客户端编入**：`CONFIG_CIFS=y` + `CIFS_XATTR/POSIX/DFS_UPCALL`；Kernel Center 会显示“已内建”；`mount -t cifs` 可用 SMB2/3。
- **Kernel Center v2.0.0**：纯 `/proc` Bridge，去配对/reader/pin；BBRv3/BBRv1 互斥，默认 V3；`RECLAIMED` 已对齐。
- 内核构建去掉了旧的 `/proc/ace6_health`（uwu 本来没有）；R2/模块可独立更新。
- 继承：BBRv3+FQ 默认、FinaSU 2.2.2、SUSFS 2.4.0、Droidspaces/NTSYNC/NTFS3/SquashFS/USER_NS/netfilter；ABI 4871/0/707/0。
- 构建：run 52512016904。

## 限制

- CIFS 是内建文件系统，没有运行时开关；只在 Kernel Center 显示已编入/未编入。
- HMBIRD 调度器未包含；无 owner-AVB 签名；真机启动/AVB/CIFS 实测未验收。
