# R2 非 root ABI guard 修复验证（2026-12-31）

- 修复：`4d42bf4` 将 `fix_abi_layout.py` 从 `WITH_FINASU` 分支移出，所有 R2 profile 都执行。
- R2 `control` 构建 run `52909085968`（commit `4d42bf4`）：**success**
  - `features.json`：profile control，65 项，`differences={}`
  - `image-abi.json`：stock **9116/9116**，all_scanned 3272/3272，`changed=[]`
  - `task-layout.json`：`layout_match=true`，无差异
  - `gki-policy.json`：`policy_match=true`，全部检查 true
  - Image SHA256 `e111f35eaacb79662574009c5abe60ab3f80e316451b7d48118c6aea8d5462d8`
- 后续：storage run `52912174944` 进行中；通过后串行 containers、games。
