# Ace6 内核功能中心 v1.5.5（BBR 开关跟随实际状态）

- BBR+FQ 开关不再只读保存的 `BBR=on`，而是根据实际 `TCP_CONGESTION`（bbr3/bbr）+ `DEFAULT_QDISC=fq` 显示：内核默认 bbr3+fq 时默认显示开启。
- 关闭 BBR+FQ 后保存 `BBR=off`；`service.sh` 开机显式写 `cubic`/`pfifo_fast`，重启不会再被内核默认 bbr3/fq 顶回。
- 手动选择的 BBR 版本仍保存为 `BBR_VERSION`，互斥不变；默认 V3。
- 发布模拟已通过：run `52508365052`（`REHEARSAL_OK`）；随后发正式。
