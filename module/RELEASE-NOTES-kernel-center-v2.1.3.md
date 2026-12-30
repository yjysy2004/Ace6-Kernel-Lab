# Ace6 内核功能中心 v2.1.3（整理与提速）

- **归因面板合并为一次调用**：新增 `control.sh attribution`，一次输出 who + modules + mounts + bpf + perapp；WebUI 归因面板由 5 次 shell 调用降为 1 次，控制台也支持 `attribution`。
- **去重**：`usage` 移除与 `modules` 重复的模块引用数一行；删除未文档化的 `modholders` 别名；`perapp` 排序去掉不必要的第三键（兼容性更好）。
- **文案修正**：
  - 功能说明里的“不触发配对核验/健康配对”改为现行表述（模块已无配对/reader）；
  - ZRAM 徽标从“已内建”改为“已支持（模块或内建，以实际 config 为准）”；
  - 功能列表提示补充“是否编入以当前内核能力实际 config 为准”。
- 补齐 README 的 WebUI 显示说明（who/modules/mounts/bpf/perapp/attribution）。
- 仓库发布模拟通过（run `52671816565`）后发正式。
