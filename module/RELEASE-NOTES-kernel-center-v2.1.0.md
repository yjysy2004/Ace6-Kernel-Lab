# Ace6 内核功能中心 v2.1.0（使用归因）

- **`who` 扩展**：检查 `/dev/ntsync`、`/dev/kvm`、`/dev/net/tun`、`/dev/fuse`、`/dev/dri/card0`、`/dev/dri/renderD128`，显示持有者 `PID(进程名)`；无 fuser 时回退扫描 `/proc/*/fd`。
- **`modules` 模块依赖**：读取 `/proc/modules` 引用数与 `被` 依赖列表，列出引用数 > 0 的模块（前 24 个）。
- **`mounts` 挂载归因**：列出独立挂载命名空间进程；对 ntfs3/cifs/squashfs/外置存储/非系统 FUSE 挂载按“挂载点+类型”去重，显示 PID(进程名)/源。
- **`bpf` pinned 条目**：列出 `/sys/fs/bpf` 下 pinned 程序/映射（前 20 个）；无 bpftool 时说明未 pinned 程序不可列。
- **WebUI 新增“归因”面板**与对应控制台命令；只读 /proc 与 sysfs，展开采样一次。
- 保留：BBRv1 切换修复、纯 /proc Bridge、2.0 功能。
- 仓库发布模拟通过（run `52667682882`）后发正式。
