# Ace6 内核功能中心 v2.1.1（per-app 读时快照）

- 新增 `perapp` 命令并加入“归因”面板：
  - 若存在 `/dev/memcg/apps` 或 `/sys/fs/cgroup/apps`：按 `uid_*` 聚合 per-app `memory.stat` 的 `swap` / `anon`，按 swap 排序前 8；支持 `uid_*/pid_*/memory.stat` 或 `uid_*/memory.stat`。
  - 按 `/proc/net/tcp{,6}`、`/proc/net/udp{,6}` 的 uid 列统计每个 UID 的套接字数量（前 8），用 `/data/system/packages.list` 映射包名。
  - 路径/映射不可读时明确提示，不编造。
- 仍不做的：用 kprobe/ftrace/eBPF 读时挂载采样。设备有 `CONFIG_KPROBES/KPROBE_EVENTS/FTRACE/BPF_SYSCALL/BTF`，但没有 bpftool、tracefs 在当前环境不可写，且语义上无法把 BBR/MGLRU/PSI/DAMON 准确归因到单应用；模块保持纯 /proc + sysfs 读取，不带二进制/不挂内核钩子。
- 仓库发布模拟通过（run `52668498015`）后发正式。
