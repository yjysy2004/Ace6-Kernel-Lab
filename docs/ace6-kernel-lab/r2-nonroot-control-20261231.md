# R2 非 root ABI guard 修复验证（2026-12-31）

- 修复：`4d42bf4` 将 `fix_abi_layout.py` 从 `WITH_FINASU` 分支移出，所有 R2 profile 都执行。
- R2 `control` 构建 run `52909085968`（commit `4d42bf4`）：**success**
  - `features.json`：profile control，65 项，`differences={}`
  - `image-abi.json`：stock **9116/9116**，all_scanned 3272/3272，`changed=[]`
  - `task-layout.json`：`layout_match=true`，无差异
  - `gki-policy.json`：`policy_match=true`，全部检查 true
  - Image SHA256 `e111f35eaacb79662574009c5abe60ab3f80e316451b7d48118c6aea8d5462d8`
- 后续：storage run `52912174944` 进行中；通过后串行 containers、games。

## R2 storage 验证
- run `52912174944`（commit `cfe22f2`）：**success**
  - features profile storage 75 项，`differences={}`；stock **9116/9116**，all_scanned 3272/3272；layout/GKI `true`
  - Image SHA256 `c9388534c22a80f6b03983b3349c957bd3b1467daf8068325ad009d53c9703b6`
  - 后续 `containers` run `52913858422` 进行中，之后 `games`。

## R2 containers 验证
- run `52913858422`（commit `86abec8`）：**success**
  - features profile containers 78 项，`differences={}`；stock **9116/9116**，all_scanned 3272/3272；layout/GKI `true`
  - Image SHA256 `6168f7b31edf7c4dbcaf7f49fa03339323378badc041fa27365e3b1f503826f1`
  - 后续 `games` run `52917503508` 已触发（in-progress）。

## R2 games 验证
- run `52917503508`（commit `d55c27b`）：**success**
  - features profile games 66 项，`differences={}`；stock **9116/9116**，all_scanned 3272/3272；layout/GKI `true`
  - Image SHA256 `5b41299b97c761831f3c69f6d6ee9ac779b643a63d771712555fc4d57e29a660`

## R2 四 profile 汇总
| profile | run | 结果 | features | stock | all_scanned | layout/GKI | Image SHA256 |
|---|---|---|---|---|---|---|---|
| control | 52909085968 | success | 65 | 9116/9116 | 3272/3272 | true/true | e111f35e… |
| storage | 52912174944 | success | 75 | 9116/9116 | 3272/3272 | true/true | c9388534… |
| containers | 52913858422 | success | 78 | 9116/9116 | 3272/3272 | true/true | 6168f7b3… |
| games | 52917503508 | success | 66 | 9116/9116 | 3272/3272 | true/true | 5b41299b… |

结论：`fix_abi_layout.py` 移出 `WITH_FINASU` 后，四个非 root profile 全部满足 9116/9116 与 layout/GKI；R2 非 root ABI 修复完成。
