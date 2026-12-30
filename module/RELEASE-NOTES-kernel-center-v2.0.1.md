# Ace6 内核功能中心 v2.0.1（BBRv1 切换修复）

- **修复 BBRv1 切不过去**：`control.sh` 的 `bbr` 分发只传了 `on/off`，把版本参数丢掉，导致 `bbr on bbr` 实际写回保存的 `bbr3`；WebUI 回读不一致后报“操作失败”并把下拉框弹回 BBRv3。现在 `bbr "$2" "$3"` 正确传递版本。
- **BBR 关闭时保留选择**：新增 `control.sh bbr_version <bbr3|bbr>`，关闭状态下选择 BBRv1 会保存 `BBR_VERSION=bbr`，刷新/重开不再跳回 bbr3；开启 BBR+FQ 时按所选版本生效。
- 保留 v2.0.0：纯 `/proc` Bridge、无 reader/pin、BBR 开关跟随实际状态、`RECLAIMED=pgsteal_kswapd+pgsteal_direct`。
- 仓库发布模拟通过（run `52659594480`）后发正式。
