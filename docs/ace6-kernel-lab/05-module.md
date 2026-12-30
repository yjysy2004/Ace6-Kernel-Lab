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

WebUI 显示真实 `/proc/version`、`/proc/sys/kernel/osrelease`，以及 TCP 拥塞控制、qdisc、Wi-Fi 驱动、Droidspaces 模块、NTSYNC 驱动/节点、ZRAM 压缩和 MGLRU。它把内核功能分为“已内建 / 可切换 / 系统自动 / 未编入”几类，并写明需要哪些软件。

可切换项只有两个：

- **BBR + FQ**：开启写 `net.ipv4.tcp_congestion_control=bbr`、`net.core.default_qdisc=fq`；关闭恢复 `cubic` 和 `pfifo_fast`。立即生效，但不保证已有连接立刻换算法，也不是游戏加速开关。
- **NTSYNC 节点（实验性）**：从 `/proc/misc` 读取 ntsync 主次设备号，创建 `/dev/ntsync` 并设置 `0666`。默认关闭；只创建节点，不能卸载内核驱动，应用是否可访问仍受 SELinux 和 ueventd 限制。

FinaSU/SUSFS、NTFS3、SquashFS、USER_NS、Netfilter、HMBIRD、KVM、binfmt_misc、USB gadget 等是内核编译或系统层能力，模块内只读展示，不提供假开关。SUSFS 的具体开关继续在 FinaSU 管理器里管理，避免两套配置冲突。

## CI 编译与验证

工作流在 `mode=build` 时增加独立 `module` job。它不参与内核编译，但会：

1. 运行 `python3 -B module/validate.py`：检查 `module.prop`、9 个固定文件、Shell 语法、WebUI 本地资源和 `ksu.exec` 接口、固定动作关键字；有 Node 时执行 `node --check`。
2. 运行 `python3 -B module/build.py --out "$RUNNER_TEMP/module"`：生成确定性 ZIP，保留脚本执行位，并回读验证。
3. 执行 `sha256sum -c module.sha256`。
4. 上传 `ace6-kernel-center-module-<attempt>` 产物，包含 `Ace6-Kernel-Center-vX.Y.Z.zip` 和 `module.sha256`，保留 7 天。

命令也可以在本地按同样顺序运行；不编译 C 代码、不写设备、不加载模块。

## 随内核单包发布（2026-12-30 起）

Kernel Center 与 ChargeKit 不再作为独立附件发布，而是由打包工作流打进同一个 AnyKernel3 单包：

```text
Ace6-R2-daily-root-<version>-AnyKernel3.zip
Ace6-uwuAOSP-6.6.142-FinaSU-<version>-AnyKernel3.zip
```

- 打包脚本：`baseline/package_r2_bundle.py`（R2）与 `uwu/package_ak3.py`（uwu），共同调用 `ak3_bundle.py`；从 `module/build.py` 与 ChargeKit `build.sh` 取模块 ZIP，解包到 `modules/<id>/` 并追加 `install_bundled_modules` 钩子（开机状态写 `/data/adb/modules_update`，恢复环境写 `/data/adb/modules`；设置权限/上下文并建 `installed`）。
- 发布前核对：内核门禁（R2 9116/3272/布局/功能/GKI；uwu 4871/0）、单包内 `anykernel.sh` 钩子、模块清单与 `.sha256`。**FinaSU 的 AnyKernel3 校验会拒绝任何名为 `module.prop` 的 ZIP 条目**（`anykernel3.rs`），所以随包 `module.prop` 在 ZIP 内存为 `module.prop.bundled`，安装钩子复制后再还原成 `module.prop`；打包脚本会断言 ZIP 中没有 `module.prop` 条目。
- `mode=build` 的 `module` artifact 仅供检查，不再是发布资产；旧版独立模块 ZIP（≤v2.2.1）只作历史，不要恢复两附件模式。

## 使用边界

- 模块的 WebUI 以 Root 身份运行固定命令，仍须只装可信来源；不要在 WebUI 里拼接未知命令。
- Browser 直接打开 `webroot/index.html` 或普通浏览器没有 `window.ksu` 桥接，页面会提示从 FinaSU 管理器打开。
- NTSYNC 节点默认关闭，打开后也可能被 SELinux 拒绝；它不能让不支持 NTSYNC 的 Wine 突然支持。
- 模块状态、内核开关和安装包都不替代实机验收；每次内核更新后先确认内核报告和 Root 状态，再打开模块。
