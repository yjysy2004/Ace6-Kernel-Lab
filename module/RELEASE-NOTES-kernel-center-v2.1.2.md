# Ace6 内核功能中心 v2.1.2（BPF/BTF 可读性）

- `bpf` 报告扩展（面板与控制台都能看到）：
  - **BTF**：读 `/sys/kernel/btf/vmlinux` 大小、魔数（0xeb9f）、版本；列 `/sys/kernel/btf` 下模块 BTF 数量与前 8 个名称。
  - **活动 LSM**：读 `/sys/kernel/security/lsm` 并标出是否含 `bpf`（文件不可读时明说）。
  - **sysctl**：`unprivileged_bpf_disabled`、`bpf_stats_enabled`。
  - **bpffs**：`/sys/fs/bpf` pinned 条目（前 20），空则说明已挂载但为空。
  - 无 `bpftool` 时说明：未 pinned 的运行中程序/映射无法用纯 shell 枚举。
- 本机实测：vmlinux BTF 可读（约 6.3MB，魔数 0xeb9f，版本 1），模块 BTF 53 个；bpffs 已挂载但为空；`/sys/kernel/security/lsm` 在当前环境不可读；无 bpftool。
- 仓库发布模拟通过（run `52670151405`）后发正式。
