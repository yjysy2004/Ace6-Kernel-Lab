# Ace 6 · uwuAOSP 6.6.142 FinaSU 兼容测试包 v0.2

> **测试预发布。** 只替换当前活动槽 boot 内核；备份 boot。HMBIRD 仍只是 3 个兼容导出，不含调度器本体。

## 本版新增

- 默认 **BBRv3 + FQ**：`DEFAULT_TCP_CONG="bbr3"`、`DEFAULT_FQ=y`、`DEFAULT_NET_SCH="fq"`；保留 BBRv1。
- 提供 **Kernel Center v1.5.4**：BBRv3/BBRv1 互斥选择，默认 V3；Bridge 通用 /proc 回退；ZRAM 文案修正。
- 继承 v0.1：FinaSU 2.2.2、SUSFS 2.4.0、Droidspaces/NTSYNC/NTFS3/SquashFS/USER_NS/netfilter；ABI 4871 匹配/0 不匹配/707 模块间/0 缺失。
- 构建：run 52503780351；AK3 打包：见 Actions。

## 限制

- HMBIRD 调度器未包含；`sched-walt` 通过兼容导出加载；风驰不完整。
- 无 owner-AVB 签名；真机启动/AVB/BBRv3 实机未验收；先备份 boot，异常回滚。
