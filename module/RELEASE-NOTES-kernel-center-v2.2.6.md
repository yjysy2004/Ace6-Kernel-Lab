# Ace6 内核功能中心 v2.2.6

- BBR 与 CAKE 不再互斥，且 CAKE 可以单独开启；按“CAKE 替换 fq”的语义工作：
  - BBR+FQ 开关逻辑不变：开启写 bbr3/bbr，CAKE 关闭时写 fq；关闭写 cubic，CAKE 关闭时写 pfifo_fast。
  - CAKE 可单独开启：BBR 未开时拥塞控制保持 cubic，默认队列直接设为 cake。
  - CAKE 开启时直接把默认队列设为 cake；即使 BBR+FQ 已开启也会把 fq 替换为 cake，BBR 拥塞控制保持不变。
  - CAKE 开启期间切换 BBR 只改拥塞控制，不覆盖 cake；关闭 CAKE 时按 BBR 状态恢复 fq（BBR 开启）或 pfifo_fast。
  - UI 不再在 BBR 开启时禁用 CAKE；BBR 开关的选中状态只看拥塞控制（bbr/bbr3），不会因 qdisc=cake 显示为关闭。
- 保留 v2.2.5 的状态读取修复与 v2.2.4 的无效开关/状态修复。
- 模块与内核仍同页分开发布；guide 58 项不变。
