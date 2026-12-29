#!/usr/bin/env python3
"""Package a flashable R2 daily-root release from a successful build run.

Reuses the verified checks and repacking logic in package_release.py, but takes
the run id, commit, release version and module version from arguments instead
of the old v1.0.0 constants.
"""
import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import package_release as base


def main(args):
    version = args.version
    if not version.startswith("v"):
        raise SystemExit("version must look like v1.0.1")

    base.COMMIT = args.commit
    base.BUILD_RUN = str(args.build_run)
    base.VERSION = version
    base.IMAGE_NAME = f"Ace6-R2-daily-root-{version}-AnyKernel3.zip"
    base.MODULE_VERSION = args.module_version
    base.MODULE_NAME = f"Ace6-Kernel-Center-{args.module_version}.zip"
    base.NOTES = f'''一加 Ace 6（PLQ110 / ossi / SM8750）· R2 daily-root {version}

**实验性构建，刷前先备份可恢复的 boot，并按验收单确认设备状态。**

- 真实内核版本：`{base.STOCK_RELEASE}`；构建时间对齐原厂 2026-10-23。
- 管理器 `Kernel build`：`{base.KSU_FULL}`。
- 内核提交：`{args.commit}`；构建运行：`#{args.build_run}`。
- 最新改动：FinaSU 升级到 v2.2.2（33467 / UAPI 7 / 提交 28f435b）；R2 daily-root 功能保持不变。
- 模块：`{base.MODULE_NAME}`（独立 FinaSU 模块，不塞进 AnyKernel3）。
- 构建运行中的离线门禁：9116 项原厂导出、3272 项驱动依赖、任务布局、
  配置检查和 GKI 策略均通过；离线通过不能替代驱动加载和真机验收。
- 内核 ZIP 只替换当前活动槽 `boot`；模块 ZIP 刷完后单独安装。
- SUSFS 的 `SPOOF_UNAME` 请设为 `default`，否则 `uname` 会显示旧伪装串。

尚未完成本版真机刷入、双 Recovery 与联网实测；不要把它当成已验证的稳定版。
'''

    base.main(argparse.Namespace(
        kernel_artifact=args.kernel_artifact,
        module_artifact=args.module_artifact,
        template=args.template,
        out=args.out,
    ))
    (args.out / "RELEASE-NOTES.md").write_text(base.NOTES, encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kernel-artifact", required=True, type=Path)
    parser.add_argument("--module-artifact", required=True, type=Path)
    parser.add_argument("--template", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--build-run", required=True)
    parser.add_argument("--module-version", required=True)
    main(parser.parse_args())
