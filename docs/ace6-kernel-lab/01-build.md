# 01 · 从基线到成品镜像

[返回索引](README.md) · [功能对照](../../R2-FEATURES.md) · [工作流](../../.github/workflows/r1.yml) · [构建脚本](../../baseline/build.sh)

## 先选对参照物

1. 确认完整固件号、`uname -r`、机型和活动槽。用同一固件的原厂 boot、vendor_boot、system_dlkm、vendor_dlkm 及两套 REC 做参照。记录分区文件与解包后 Image 各自的 SHA-256；同名文件不代表相同版本。
2. 一加公开树是起点，不保证等于 OTA。先定原厂导出符号和 CRC，再分别整理普通启动、双 REC、厂商驱动的需求。模块导入的符号可能来自另一个模块，不能全部当成内核缺失。
3. 固定[版本锁](../../baseline/upstream.lock.json)和[输入摘要](../../baseline/inputs.sha256)。一次只更新一个来源；检查候选差异、补丁上下文、接口及工具版本。`check` 和 `update-*` 不会自动迁移已锁定的构建。
4. 本项目用 Ubuntu 24.04、LLVM 18 云构建。每次换配置或补丁使用新 `WORK`，只复用 ccache。不要在手机上跑整核编译，不要复用其他配置的输出树、证书或签名私钥。

## 提交前与构建后

以下从仓库根目录执行。Python 3.11+，依赖以工作流安装步骤为准。校验清单路径是相对 `baseline` 的，**在根目录直接校验会整批报文件不存在**。遇到摘要不符先查输入来源，不要直接重算后放行。

```bash
git status -sb
git diff --check
(cd baseline && sha256sum -c --quiet inputs.sha256)
python3 -B baseline/test_abi.py
python3 -B baseline/test_upstream.py
python3 -B baseline/test_gki_policy.py
bash -n baseline/build.sh
shellcheck baseline/build.sh
python3 -B baseline/test_identity.py
```

确认远端提交号是目标版本，且没有同提交的在途任务。以下命令会消耗 Actions 分钟数；**按需发一次**。不要误选旧 `main`，也不要把 `release-beta3` 当普通编译入口。

```bash
gh workflow run r1.yml --ref r2-features -f mode=build -f profile=daily-root
gh run list --workflow r1.yml --branch r2-features --limit 3 \
  --json databaseId,headSha,status,conclusion,url
```

流量受限时只低频查目标运行号；结束后先下载 `diagnostics`，不要一上来拉全量日志和 Image。`RUN` 填 `databaseId`，不是页面的 `#9`。第 9 轮两份压缩包分别约 39 KB 与 15.7 MB。

```bash
gh run view "$RUN" --json status,conclusion,headSha,url
gh api "repos/{owner}/{repo}/actions/runs/$RUN/artifacts" \
  --jq '.artifacts[] | [.id,.name,.size_in_bytes,.expired,.digest]'
```

## 红灯查哪里

| 证据 | 本版预期 | 不通过时先查 |
|---|---|---|
| `source-coverage.json`、`objects.json` | 110 项源码覆盖；水位钩子导出且有调用，CRC `0xb74f2db0` | 缺声明、调用还是导出？只补空符号不算修好。 |
| `image-abi.json` | 早期启动 1541，原厂 REC 2862，Aera REC 2897，vendor_boot 2955，vendor_dlkm 2696 | 分组有重叠，去重后 3272；看 `missing` 和 `changed`，不要相加。 |
| 同一报告的 `stock` | 9116/9116 | [ABI 检查器](../../baseline/check_abi.py) 返回 2 表示扫描依赖失败，1 表示全表不符，0 仅代表该层通过。 |
| `task-layout.json` | `layout_match=true` | 检查最终 vmlinux 的 BTF，而非仅看源码或总长度。 |
| `requested-config.json`、`features.json` | 两份都匹配，Beta3 `daily-root` 为 90 项 | 对比 olddefconfig 和 Image 的内嵌配置，查 Kconfig 依赖、自动选择及互斥项。 |
| `gki-policy.json` | `policy_match=true`，6 项检查都为真 | [模块信任排查](02-wifi.md)。即使通过，`module_signatures_verified=false` 仍属正常：该任务没有拿设备模块做验签。 |
| `image.log`、`objects.log` | 无真实报错、无重复 ID 警告 | `error.o`、`error.h` 是文件名。找第一条实际错误，不只看最后的退出码。 |

CI 可能在某项检查失败后仍上传诊断 Image。`flash_approved=false`、`ANALYSIS-ONLY` 表示不得据此直接放行。不要只看附件存在或构建步骤变绿。

## 版本串、构建时间和管理器名字

从 2026-12-28 起的构建，`baseline/build.sh` 从 [plq110-identity.json](../../baseline/plq110-identity.json) 读取版本身份，而不是在脚本里另写一套：

| 字段 | 值 | 作用 |
|---|---|---|
| `localversion` | `-android15-8-ge10635625ae9-abogki577807702-4k` | 拼到 `6.6.118` 后，真实 `uname -r` 与原厂一致 |
| `build_timestamp` | `Fri Oct 23 14:59:05 UTC 2026` | `KBUILD_BUILD_TIMESTAMP`，`uname -v` 时间一致 |
| `build_version` | `1` | `KBUILD_BUILD_VERSION`，保持 `#1` |
| `build_user` / `build_host` | `kleaf` / `build-host` | 尽量对齐原厂 `/proc/version` |
| `manager_name` | `云卷云舒意` | FinaSU 本地分支前缀，进入 `KSU_VERSION_FULL` |
| `brand_prefix` | `ace6-r2` | 与原 `ace6-r2-daily-root-4k` 品牌拼接，保留当前名字 |

`build.sh` 在核对 FinaSU commit 后执行 `git checkout -B "云卷云舒意-ace6-r2-${PROFILE}-4k"`，所以 Kbuild 的 `KSU_VERSION_FULL` 为 `v2.2.3-b044a462@云卷云舒意-ace6-r2-daily-root-4k`。老 AK3 的 `v1.8.3-562c7719@三叶` 也是同一机制。不要改 FinaSU 源码来改显示名，也不要改锁定 commit；分支只存在于该次 `$WORK/FinaSU`。

构建状态的哈希现在包含 `build.sh`、`plq110-identity.json` 和 FinaSU 分支名；改这些也必须换新的 `WORK`。`features.py` 要求内嵌配置里的 `LOCALVERSION` 是上述原厂值，`LOCALVERSION_AUTO` 关闭。`/proc/version` 的编译器字段仍是 Ubuntu clang 18.1.3，原厂是 Android clang 18.0.0；这里只对齐版本串、构建时间和用户/主机，不伪称整行逐字一致。

刷入后需在 FinaSU 管理器把 SUSFS `SPOOF_UNAME` 恢复为 `default`/真实值，否则旧的 uname 伪装会盖住原厂版本串；内核保留 `SPOOF_UNAME` 能力。后续发布包的 `build-info.txt` 应同时记录原厂 `KERNEL_RELEASE` 和私有 `KERNEL_BRAND=ace6-r2-<profile>-4k`，不要把两者混为一谈。

## 四个值得保留的修复思路

**ABI 与实际布局分开查。** 早期旧包两套 REC 都缺 `__tracepoint_android_vh_mm_get_zone_mark`。R1.1 从 ACK 回移 51 组钩子及 7 个函数后还缺 `vendor_data_pad`。R1.2 补上动态任务数据，1024 是上限，不是每个任务默认多 1024 字节。对照[布局检查](../../baseline/check_layout.py)：本固件 `task_struct` 4800 字节，`dmabuf_info` 偏移 3576，`thread` 偏移 3648；SysV 复用 KABI 保留槽 6–8，不能挤动后续字段。

**先用非 Root 档定位增量。** `daily` 对照 `daily-root`；`full-root` 再加 SMB 客户端。不要把旧 `desktop-root`、`daily-root-compat` 当作当前选项。第 7 轮补回 [7 项配置](../../baseline/legacy.config)，检查数只从 81 到 87，因为 `USER_NS` 之前已检查为关闭。旧包 `MQ_IOSCHED_ADIOS=m` 缺实现、模块和加载证据，不算现成功能。

**版本号相同也要核对接口。** v2.2.2 曾因独立 path hide 引用缺失的 `susfs_is_fuse_dirent_sus_path` 而需要过临时兼容补丁；FinaSU v2.2.3 已在上游修复（`CONFIG_KSU_SUSFS_SUS_PATH=y` 时不再编译独立 path hide），仓库已删除该补丁且构建不再应用。升级时先看[上游更新手册](07-upstream-update.md)，不要机械叠旧补丁。完整 Git 历史会影响版本计算；当前为 33475 / UAPI 7。

**BTF 先比对，再去重。** 早于 Root 集成的第 1 轮就有警告。第 6 轮的 `seq_file`、`file`、`inode`、`task_struct`、`cgroup`、`vm_area_struct`、`path` 各有 3 份；递归比对 14 组副本一致。在 `pahole` 后、最终链接及 `resolve_btfids` 前使用 [libbpf 去重](../../baseline/btf_dedup.py)，不是过滤日志。第 8、9 轮类型数 144947 → 142314。若仍有同名冲突就停下，不能直接拿第一个 ID，也不要改已链接镜像。
