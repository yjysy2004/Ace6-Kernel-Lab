# 03 · AnyKernel3 打包与低流量发布

[返回索引](README.md) · [Beta3 打包程序](../../baseline/package_beta3.py) · [Actions 工作流](../../.github/workflows/r1.yml)

## 先分清安装失败和内核启动失败

Beta1 在 Android 17 的 FinaSU 管理器中报 `busybox: not executable: 32-bit ELF file`。当次停在 `update-binary` 初始化，尚未执行 `anykernel.sh`，没有写入分区。**这条结论来自该次执行位置，不能套到别的报错。** 其他失败先核查安装日志最后一个成功阶段，再决定回退，不能看到报错就假定没写入。

Beta2 沿用同一 Image，更换了全部 7 个二进制工具，而不是只换 busybox。来源：[AnyKernel3 arm64-tools 固定提交](https://github.com/osm0sis/AnyKernel3/tree/cc7d2cee9b1b4298f6ab8666eb4486dea342748c)。检查 ELF64、小端、AArch64（`e_machine=183`）、执行位和 ZIP 目录层级。Beta3 继续使用这套工具。

| 安装包 | SHA-256 | 说明 |
|---|---|---|
| Beta1 | `3bf5d29bb54a32c9bb6bf13d442c6de47fbf9699c886ffb7da3ec0a1cdb7613d` | 废弃，32 位工具不适配本次安装环境。 |
| Beta2 | `f591309d1c1165ad334adde176f5e5599f7f8d62807a8f0428af4619c11e466f` | 只作为已核对的 ARM64 模板来源，不能把其旧内核带到新包。 |
| Beta3 | 见[版本身份](README.md) | 复用 #9 的 Image，#11 上传。无管理器 APK、无 rootfs，不是完整 ROM。 |

## 发布前逐项核对

1. 锁定仓库、分支、运行 ID、尝试次数、源码提交、配置档。确认运行成功、附件未过期。**同一个提交重新编译可能产生不同密钥与摘要**，不能偷偷重编后沿用旧摘要。
2. 分别校验模板 ZIP、Actions 产物 ZIP、内部 Image、最终刷机 ZIP。四个摘要对应不同对象。检查 `image-abi.json`、`task-layout.json`、`features.json`、`gki-policy.json`，对实际 Image 再读取内嵌配置和策略。发现不一致立即停。
3. 使用已审核的模板，更新 Image、`image.sha256`、`build-info.txt`、刷机说明和显示版本。逐项核对权限、文件清单和 ARM64 工具。不要在打包机执行安装脚本。模板中的 `do.devicecheck=0` 表示**不会自动拦截错误机型**。
4. 本版安装边界：`BLOCK=boot`、`IS_SLOT_DEVICE=1`、`do.modules=0`、`do.systemless=0`；`split_boot` 后 `flash_boot`，不走额外的 `write_boot` 分支。仅替换当前活动槽 boot 内核，保留 ramdisk。不要把修复模块信任误解成要刷入或替换 DLKM 分区。
5. 新标签指向**实际内核源码提交**，草稿与 ZIP 均使用新版本名。上传后核对 `state=uploaded`、文件名、大小和 GitHub 的 `digest`，与云端打包日志及说明三方一致后再转成预发布。复查 `draft=false`、`prerelease=true` 和标签指向。不要覆盖旧附件或移动已发布标签。

## 本次为何分两步发布

第 10 轮两次都在 `gh release create` 收到 `HTTP 403: Resource not accessible by integration`。同一任务已能读取产物、打包且摘要相同。日志显示 `contents: write`，预建标签后依然失败，**不能断定是标签权限，也不能说 ZIP 有问题**。

实际成功流程：授权仓库账号建立标签和空的预发布草稿 → Actions 读取同一私有仓库里的模板和第 9 轮产物 → 校验并打包 → 只向指定空草稿上传 → 仓库账号核验资产并发布。无须将个人令牌写进工作流，也没有让手机中转大文件。

**`release-beta3` 是一次性流程，不是通用的“发布最新版”按钮。** 它锁死了 Beta2 资产 ID、第 9 轮产物 ID、摘要、草稿 ID 和 Beta3 文件名。草稿已经发布，旧产物也会过期。下一版要建立新的审核记录、标签、草稿和输入锁；先计算新 ZIP 摘要，再独立复核并授权上传。不要仅替换版本号、取消摘要检查或在 `403` 后盲目重试。失败先确认是否已有草稿、标签和部分附件。

## 低流量复查（只读）

```bash
repo=yjysy2004/Ace6-Kernel-Lab
tag=r2-daily-root-beta3
gh api "repos/$repo/git/ref/tags/$tag" --jq '.object | [.type,.sha]'
gh api "repos/$repo/releases/tags/$tag" \
  --jq '{tag_name,draft,prerelease,published_at,assets:[.assets[]|{name,size,state,digest}]}'
```

只有需要独立复核 ZIP 内容时才下载。对已经在本地的包，使用 `sha256sum "$ZIP"`、`unzip -t "$ZIP"`、`unzip -p "$ZIP" Image | sha256sum`，分别核对外层、完整性和内核身份。不要用文件名代替验证。

2026-12-30 起统一为**一个 Release 页**：`ace6-release.yml` 同页发布 R2 内核 AK3、uwu 内核 AK3、`Ace6-Kernel-Center-vX.Y.Z.zip`、`Ace6-ChargeKit-*.zip`、`SHA256SUMS` 与 `RELEASE-NOTES.md`。内核 AK3 **不内嵌模块**：FinaSU 的 AnyKernel3 校验会拒绝任何含 `module.prop` 的 ZIP；模块与内核同页、版本对应，刷完内核重启后在 FinaSU 管理器 → 模块分别安装。详见 [05-module.md](05-module.md)。旧版独立模块 Release 已清理，历史页面仅作回退记录。
