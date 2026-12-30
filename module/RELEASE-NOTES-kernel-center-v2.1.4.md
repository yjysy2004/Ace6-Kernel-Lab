# Ace6 内核功能中心 v2.1.4（动态徽标与细节优化）

- **功能列表徽标动态化**：读取过配置后，按实际 `CONFIG_*` 计算徽标：`已编入` / `未编入` / `模块化` / `已编入 + 模块` / `部分编入`；未读到配置时沿用内置说明。覆盖 HMBIRD、MGLRU、ZRAM、PSI、KSM、ZSWAP、OSNoise、Timerlat、FQ-CoDel、WireGuard/TUN、Netfilter recent/LOG、F2FS 压缩、NTFS3/exFAT、SquashFS/EROFS、OverlayFS、EXT4/F2FS/UFS、BINFMT_MISC、USB Gadget、KVM、SELinux、BPF LSM/BTF。
- **公共流程抽取**：`beginAction()` 统一 BBR / NTSYNC / DAMON 的 busy + 禁用 + 日志行为，减少重复代码。
- **已加载模块列表压缩**：`snapshot` 输出 `LOADED_COUNT` + 前 80 个模块名，不再把几百个模块名塞进页面；完整依赖看 `modules`。
- **挂载归因降噪**：`mounts` 跳过 PID 1 和系统挂载点（/vendor、/system、/data、/apex 等），只留非系统进程看到的 ntfs3/cifs/squashfs/外置存储/非系统 FUSE 等。
- `who` 的 fd 回退排序改为 `sort -u`，兼容性更好。
- 仓库发布模拟通过（run `52672947156`）后发正式。
