# 05 · Ace6 内核功能中心模块

[返回索引](README.md) · [模块用户说明](../../module/ace6_kernel_center/README.md) · [验证器](../../module/validate.py) · [打包器](../../module/build.py)

`Ace6 内核功能中心` 是一个独立的 KernelSU/FinaSU 模块（ID `ace6_kernel_center`）。它不进入 AnyKernel3 内核包，不修改 `boot`、系统分区或 SELinux；安装、更新、卸载都通过 FinaSU 管理器完成。

## 文件与接入

| 文件 | 作用 |
|---|---|
| `module.prop` | 模块名称、版本、作者和说明 |
| `customize.sh` | 安装时确保脚本可执行 |
| `service.sh` | 开机按配置恢复 BBR/FQ 和 NTSYNC 节点 |
| `scripts/control.sh` | WebUI 调用的固定动作：`status`、`bbr on/off`、`ntsync on/off` |
| `webroot/index.html`、`style.css`、`app.js` | 本地 WebUI；通过 FinaSU 的 `window.ksu.exec` 读取状态和执行固定命令 |
| `uninstall.sh` | 删除本模块设置和本模块创建的 NTSYNC 节点 |

设置写在 `/data/adb/ace6_kernel_center.conf`，不随模块更新覆盖。NTSYNC 节点只在模块成功创建时写标记 `/data/adb/ace6_kernel_center.ntsync`，卸载或关闭时只删除有标记的节点，避免动到用户自己创建的节点。

## 功能说明与开关

WebUI 显示真实 `/proc/version`、`/proc/sys/kernel/osrelease`，以及按三组展示的 16 项状态（含 Wi-Fi 厂商模块说明）。网络页提供 BBR/CAKE、低延迟/优先应用、弱网、容器 NAT、IP 转发、端口转发与网络诊断；性能页提供 NTSYNC/DAMON；内核能力页提供 binfmt_misc、功能指南与配置；监控页提供控制台、内核计数、进程证据与归因。它把内核功能分为“已内建 / 可切换 / 系统自动 / 未编入”几类，并写明需要哪些软件。

当前开关（均在对应页面，带回读与恢复）：BBR 拥塞控制、CAKE 默认队列、低延迟优先/优先应用、弱网优化、容器 NAT、IP 转发、端口转发、NTSYNC、DAMON 回收/排序、binfmt_misc。IP 转发由独立开关、容器 NAT、端口转发按 owner 共享，关闭只释放自己的 owner；接管前为 1 时保持原值。详见模块 README 的开关表。

FinaSU/SUSFS、NTFS3、SquashFS、USER_NS、Netfilter、HMBIRD、KVM、binfmt_misc、USB gadget 等是内核编译或系统层能力，模块内只读展示，不提供假开关。SUSFS 的具体开关继续在 FinaSU 管理器里管理，避免两套配置冲突。

## CI 编译与验证

工作流在 `mode=build` 时增加独立 `module` job。它不参与内核编译，但会：

1. 运行 `python3 -B module/validate.py`：检查 `module.prop`、22 个固定文件、Shell 语法、WebUI 本地资源和 `ksu.exec` 接口、固定动作关键字；有 Node 时执行 `node --check`。
2. 运行 `python3 -B module/build.py --out "$RUNNER_TEMP/module"`：生成确定性 ZIP，保留脚本执行位，并回读验证。
3. 执行 `sha256sum -c module.sha256`。
4. 上传 `ace6-kernel-center-module-<attempt>` 产物，包含 `Ace6-Kernel-Center-vX.Y.Z.zip` 和 `module.sha256`，保留 7 天。

命令也可以在本地按同样顺序运行；不编译 C 代码、不写设备、不加载模块。

## 同页分开发布（2026-12-30 起）

`ace6-release.yml` 把两种内核与配套模块放在同一个 Release 页（tag `ace6-<version>`）：

```text
Ace6-R2-daily-root-<version>-AnyKernel3.zip
Ace6-uwuAOSP-6.6.142-FinaSU-<version>-AnyKernel3.zip
Ace6-Kernel-Center-vX.Y.Z.zip
Ace6-ChargeKit-<ck-version>.zip
SHA256SUMS
RELEASE-NOTES.md
```

- **内核 AK3 不内嵌模块**：FinaSU 的 AnyKernel3 校验（`userspace/ksud/src/anykernel3.rs`）会拒绝任何包含 `module.prop` 条目的 ZIP，内嵌会被判成模块 ZIP 并报 `module ZIPs are not AnyKernel3 packages`。打包脚本已改为 split 模式（`--split-modules`），ZIP 内不出现任何 `module.prop` 路径。
- 安装顺序：刷任一内核 AK3 → 重启 → 在 FinaSU 管理器 → 模块 分别安装 Kernel Center 与 ChargeKit ZIP → 重启。内核与模块同页发布、版本对应，请成对更新。
- 发布前核对：内核门禁（R2 9116/3272/布局/功能/GKI；uwu 4871/0）、AK3 内 `anykernel.sh`/`update-binary`/`tools/ak3-core.sh` 完整且无 `module.prop`、模块 ZIP 的 `module.prop`/WebUI、`SHA256SUMS`。
- `mode=build` 的 `module` artifact 仅供检查，不作为发布资产；旧版独立模块 Release 已清理。

## 使用边界

- 模块的 WebUI 以 Root 身份运行固定命令，仍须只装可信来源；不要在 WebUI 里拼接未知命令。
- Browser 直接打开 `webroot/index.html` 或普通浏览器没有 `window.ksu` 桥接，页面会提示从 FinaSU 管理器打开。
- NTSYNC 节点默认关闭，打开后也可能被 SELinux 拒绝；它不能让不支持 NTSYNC 的 Wine 突然支持。
- 模块状态、内核开关和安装包都不替代实机验收；每次内核更新后先确认内核报告和 Root 状态，再打开模块。


## v2.6.19 测试与验证说明

- Host 模拟：`module/tests/test-control.sh` 增至 239 项，覆盖多进程配置/owner 并发、锁等待与超时、binfmt 注册成功（FIFO 模拟内核创建条目）/失败、`diagnose` 的 binfmt/ntsync/DAMON 一致性。
- 隔离环境：`unshare -n` 下用模块自带 nft 实测 nat/fwd/prio 规则建表/列出/删除；真实 `/proc/misc` 的 ntsync minor 做临时 mknod/删除。
- 未覆盖：SELinux、FinaSU WebView 实机表现、触控手感、真实网络/流量（需真机与 AERA 恢复环境）。

## v2.6.20 测试与验证说明

- WebUI 五页（总览/性能/网络/监控/内核能力）新增左右滑动切页；只认明显水平滑动（≥60px、|dx|>1.5×|dy|、≤700ms），排除按钮/链接/输入/选择/标签/pre/code/开关/横向滚动区与屏幕边缘 24px；仅 passive touch 事件，不拦截纵向滚动与点击标签。
- Host 测试：`node module/test-console.js`、`python3 -B module/validate.py`、`sh module/tests/test-control.sh`（239 项）通过；临时 Node 触摸手势自测（5 页/+首尾/边界/排除项/passive 监听）通过；`module/build.py` 打包与 module.sha256 校验通过。
- 未覆盖：真机 WebView 手势手感、与系统返回手势的边界；需在 FinaSU WebUI 实机确认。
