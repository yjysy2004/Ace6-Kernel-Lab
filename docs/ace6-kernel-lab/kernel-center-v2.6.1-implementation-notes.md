# Kernel Center v2.6.1 实现记录

配套总览：`docs/ace6-kernel-lab/2026-12-31-session-distillation.md`。源码工作副本在 `/root/ktm-klab-work/kc-2.6.1/`，原始 v2.6.0 保持 `module/ace6_kernel_center` 未动。

## 文件改动
- `scripts/control.sh`：可覆盖路径/状态层、原子配置、`state.tx` 事务恢复、统一结果协议、BBR/CAKE 队列管理、weaknet 事务、NAT/FWD 原子替换、IP 转发 owner、`restore-all`、`diagnose`、`ipfwd`、`weaknet_now`、`single-feature` 恢复。
- `service.sh`：只恢复启用的特性、失败写日志、不再无条件 cubic/fq/pfifo_fast。
- `uninstall.sh`：调用 `restore-all`，只清自有状态/规则/节点/临时文件。
- `scripts/veth-bridge.sh`：NAT 使用 `control.sh ipfwd acquire/release veth` 共享 owner。
- `webroot/index.html`/`style.css`/`app.js`：五页导航、逐项状态明细、独立进度/恢复按钮、诊断摘要、原始值展示、恢复按钮、失败回滚提示；旧控件 ID 全部保留。
- `module.prop`、`README.md`、`RELEASE-NOTES-kernel-center-v2.6.1.md`；`tests/test-control.sh`（工作副本）。

## 测试
- `python3 validate.py`：22 文件通过（禁危险命令/WebUI eval/innerHTML、JS 语法、必需 token）。
- `node test-console.js`：通过；新增 10 个控件点击“恢复此项”测试，验证命令/进度/ok 样式与失败路径 mock。
- `sh tests/test-control.sh`：94 项 mock，覆盖：
  - BBR/CAKE 共享队列、原始非 fq qdisc 恢复、不支持 BBR、qdisc/CC 写失败回滚、配置写失败回滚、SIGKILL 中途注入（bbr/cake）、中断 restore 重试；
  - weaknet 全参数只读矩阵、部分缺失、写失败回滚、重复开启幂等；
  - NAT/FWD 原子失败保留旧表、IPv4 校验、IP 转发 owner/只读、veth NAT mock、nft 缺失；
  - restore-all 单项/组合失败矩阵（CC/qdisc/weaknet/ipfwd/nft）、修复重试；restore-all 最终清理；
  - diagnose 只读。
- 真机写冒烟结果见总览；未做 SELinux/NFS-CIFS 真机项。

## 已知限制与未完成
- `EFFECTIVE` 一律 `unknown`（无业务实测证据），`VERIFIED` 只表示写入后回读。
- 五页 UI 是导航级+逐项状态/进度/恢复/诊断摘要；没有对每个控件做完全独立的重写（如独立恢复历史/更细进度条）。
- SELinux `Disabled`（无 enforce 节点）；NFS/CIFS 无服务端；未刷机。
- 升级自 v2.6.0 时首次开启记录的“原始值”是升级后的当前值（旧版无原始值记录）。

## 发布
- 测试预发布：`kernel-center-v2.6.1-test`（pre-release），资产模块/源码/报告/SHA256SUMS/原 v2.6.0 校验清单。
- 产物路径：`/storage/emulated/0/dsh工作站/03-输出/Ace6内核充电协议研究-20261228/KernelCenter-v2.6.1/`。
