# P0 功能补全与 uwu 对齐验证记录（2026-12-31）

- 基线：`8eef197`；实现提交：`1b9a04b`、`31201c9`、`7f7f371`、`1340d91`、`7860ed0`
- 范围：仅 P0 常规功能与 uwu 对齐；P1 NFT、ABI 排除项、风驰/HMBIRD、OPLUS 充电驱动均未改。

## 结果
- R2 daily-root 构建：[run 52892275291](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52892275291) `success`
  - 输入完整性 `inputs.sha256` 通过；编译成功；Image SHA256 `e938d0da...`。
  - 9116 项原厂导出/CRC：9116/9116 匹配，0 changed；全部扫描 3272/3272 匹配。
  - `features.json`：116 项检查，differences `{}`；P0 NFSv4/ACL/nft/tc/CIFS 实际进入最终 config。
  - `task-layout.json`：`layout_match=true`，differences `{}`。
  - `gki-policy.json`：`policy_match=true`，全部检查 true。
- uwu 构建：[run 52892336277](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52892336277) `success`
  - `uwu/check_features.py`：P0 23/23、依赖 23/23、forbidden 0、`hmbird_sched=absent`。
  - vendor ABI：matched 4871 / mismatched 0 / missing vendor-provided 707 / unexplained 0。
  - `r2feat=true`、`hmbird=false` 策略断言通过；3 个 HMBIRD compat 导出保留。
- R2 full-root（NAS 配置）：[run 52898802865](https://github.com/yjysy2004/Ace6-Kernel-Lab/actions/runs/52898802865) `success`：features 117 项、differences `{}`；9116/9116、3272/3272；layout/GKI 通过；Image SHA256 `2a12dfce...`。
- 未执行：R2 control/containers/games/storage 等其余 profile 单独构建；真机刷入与 NFSv4/ACL/nft/tc/CIFS/DAMON 实测；这些不标记通过。
