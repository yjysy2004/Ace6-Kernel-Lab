# 上游更新手册（FinaSU / OnePlus / 风驰 / ACK）

目标：上游更新时少改硬编码、少漏文件；版本号、证书摘要与证书长度只维护在 `baseline/upstream.lock.json`。

## 当前锁定

- FinaSU：`v2.3.0` / `34e9932b` / 33493 / UAPI 7 / 签名证书仍为原 FolkSU 证书（716 字节，`2d89…8458`）。
- OnePlus 源码：`65b954a7`（未变）；风驰补丁：`31a29dcb`（未变）。
- uwu 源码：`s81830531-design/resukisu_gki_kernel_oneplus_ktm_uwu` @ `cb5ec4f0`（2027-01-01 快照，含 in-tree HMBIRD；uwu-build 默认 `hmbird=true`）。
- ACK `android15-6.6`：仅作人工回移参考，不参与构建；上游有新提交时**不要**随手改锁，先单独评估是否要回移。

## 更新 FinaSU（常规流程）

1. 只读检查：
   ```sh
   mkdir -p /tmp/upd
   python3 -B baseline/upstream.py check --out /tmp/upd
   ```
2. 生成候选补丁（会下载 APK、校验官方签名与 UAPI、并把 `version_code` / `signer_size` 写入锁）：
   ```sh
   python3 -B baseline/upstream.py update-finasu --out /tmp/upd
   git apply --check /tmp/upd/update-finasu.patch && git apply /tmp/upd/update-finasu.patch
   ```
   若提示签名变化、UAPI 变化或非正式版，停下人工审查。
3. 如果 FinaSU 改了内核接口/兼容性（例如独立 path hide 与 SUSFS 的接口）：
   - 先看 `git diff` 与上游 release notes；确认 `baseline/finasu-drivers.patch` 是否仍可应用；
   - 旧的临时补丁（如已删除的 `finasu-compat.patch`）不要机械恢复；
   - 若必须新增补丁，加入 `baseline/inputs.sha256` 并在构建脚本里显式应用。
4. 版本号/证书长度已经自动从锁文件读取：`baseline/build.sh`、`uwu-build.yml`、`package_release.py`、`package_r2_bundle.py`、`uwu/package_ak3.py`、`test_identity.py`。**不需要**再手改 33467/2d89 等数字。
5. 只改文档中说明性的版本号：`README.md`、`R2-FEATURES.md`、`docs/ace6-kernel-lab/01-build.md`、`module/` 说明和当前预发布说明（可 `grep -rn 'v2\.2\.3\|33493\|b044a462'` 对照旧版本）。
6. 重新构建并过门禁：
   - R2：`gh workflow run r1.yml -f mode=build -f profile=daily-root`（看 9116/9116、3272/3272、layout、features、GKI policy）。
   - uwu：`gh workflow run uwu-build.yml -f config=ktm-baseline -f toolchain=ubuntu-22.1.8 -f hmbird=true -f r2feat=true`（看 4871 匹配 / 0 不匹配、`hmbird_sched=y`、System.map 有 HMBIRD 符号；旧源码才走 legacy HMBIRD 补丁）。
7. 用统一工作流打包发布：`ace6-release.yml`（输入 `r2_run_id`、`uwu_run_id`、`version`、`publish=true`），同一 Release 页输出 R2 内核、uwu 内核、Kernel Center ZIP、ChargeKit ZIP、`SHA256SUMS` 与说明；内核 AK3 不内嵌模块（FinaSU 拒绝含 `module.prop` 的 ZIP）。模块版本在 `module/ace6_kernel_center/module.prop`；如模块有改动记得先 `node module/test-console.js`、`python3 -B module/validate.py`、`python3 -B module/build.py`。
8. 新包发布后清理被取代的预发布（`gh release delete <tag> --yes --cleanup-tag`），并更新 README 的“当前预发布”列表。

## 常见坑

- **锁文件字段**：`validate` 要求 `uapi == 7`、`version_code`、`signer_size`；`finasu-pins` 输出 `ref tag signer 0x…size`，构建脚本依赖四个字段。
- **uwu 工作流**：FinaSU 版本从锁文件动态读取；不要再在 workflow env 里硬编码 `FINASU_TAG/COMMIT/SIGNER/SIZE`。
- **模块与内核分开**：统一发布走 `ace6-release.yml`，同页放 R2 内核、uwu 内核、Kernel Center 与 ChargeKit ZIP；**AK3 不内嵌模块**。FinaSU 拒绝含任何 `module.prop` 条目的 AK3（`module ZIPs are not AnyKernel3 packages`），打包用 `--split-modules` 并断言 ZIP 中无 `module.prop`；不要恢复内嵌模式。
- **兼容补丁**：FinaSU v2.3.0 已移除独立 path hide；`finasu-compat.patch` 已删除，`inputs.sha256` 中对应行也已移除。


## 参考模块上游（只读，不内嵌代码）

网络调优参考了 VANTA TCP 与 VinNet；它们只作思路/参数参考，仓库不复制其代码，因此单独用 `baseline/refs.lock.json` 跟踪，不混入 `upstream.lock.json`：

```sh
python3 -B baseline/refs.py check
python3 -B baseline/refs.py pins
python3 -B baseline/refs.py update-tcp-optimiser --out review   # 只生成候选锁
python3 -B baseline/refs.py update-vinnet --out review
```

- VANTA TCP：`fatalcoder524/TCP_Optimiser_Module`（v2.5，无 LICENSE，仅参考思路/参数，不复制脚本）。
- VinNet：`Vinzz1234567890/VinNet`（v1.2.8，Apache-2.0；上传的 VinNetPlus 是 CANGUE 的第三方适配版，以上游为准）。
- 更新后先看 release notes 与 compare 差异，再按[网络调优评估](08-network-tuning.md)判断是否要改 `control.sh` 的 `netprio` 端口/规则或 `weaknet` 的 sysctl 值；脚本不会自动改代码或应用补丁。
- `r1.yml` 的 `check` 任务会同时跑 `baseline/refs.py check` 与 `upstream.py check`，报告一起进 step summary。
