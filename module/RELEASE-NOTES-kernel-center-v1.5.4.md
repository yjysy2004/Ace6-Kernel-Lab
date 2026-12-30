# Ace6 内核功能中心 v1.5.4（BBRv3 / BBRv1 互斥选择）

> 依赖内核同时编入 `CONFIG_TCP_CONG_BBR3`（bbr3）和 `CONFIG_TCP_CONG_BBR`（bbr）；`CONFIG_NET_SCH_FQ` 保持启用。默认 BBRv3。

## 本版改动

- 新增 **BBR 版本选择**：`BBRv3（默认）` / `BBRv1`，两者互斥，同一时间只写一个拥塞控制算法。
- BBR+FQ 开启时写所选版本 + `fq`；关闭仍恢复 `cubic` / `pfifo_fast`。
- 开机恢复按 `BBR_VERSION` 执行；若保存的版本在当前内核不可用，自动回退到可用版本。
- 状态增加 `BBR_VERSION` 和 `TCP_AVAILABLE`；WebUI 根据可用算法启用/禁用选项。
- 默认 V3 由内核 `CONFIG_DEFAULT_BBR3=y` / `CONFIG_DEFAULT_TCP_CONG="bbr3"` 保证；FQ 由 `CONFIG_NET_SCH_FQ=y` + `CONFIG_NET_SCH_DEFAULT=y` 默认。
- 保留 BBRv1，未移除；旧内核无 `bbr3` 时界面回退 BBRv1。

## 验证

- `node module/test-console.js`、`python3 -B module/validate.py`、`module/build.py` 和 ZIP 校验。
- 发布模拟已通过：run `52501092303`（`REHEARSAL_OK`）；随后发正式。
