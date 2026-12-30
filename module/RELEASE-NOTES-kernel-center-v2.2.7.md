# Ace6 内核功能中心 v2.2.7

- 修复 FinaSU 模块安装后文件权限：`bin/nft`、`bin/nft.bin`、`lib/ld-musl-aarch64.so.1`、`scripts/veth-bridge.sh` 被解成 644，导致自带 nft 与 veth 脚本不可执行。`customize.sh` 安装时与 `service.sh` 开机时都会补 `chmod 755`。
- 真机验证：module 的 nft 1.0.9 可以 `add/list/delete table inet`（网表操作正常）。
- 包含 v2.2.6 的 BBR+CAKE/CAKE 单独开启，以及 v2.2.5/v2.2.4 状态修复。
