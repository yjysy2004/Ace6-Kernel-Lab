# Ace 6｜Gunyah 与通用虚拟化兼容性

2026-12-28 · PLQ110 / SM8750 · 独立研究项，未解决，不阻塞日用版。

日用版保留 CONFIG_VIRTUALIZATION=y 和 CONFIG_KVM=y。不改变启动参数、固件、虚拟化后端或设备权限。控制台应分别显示编译支持、设备注册、访问结果及运行验证；不提供未经验证的强制启用开关。

## 本轮证据

| 层次 | 观察 | 结论边界 |
|---|---|---|
| 内核 | 实机配置含上述两项，/sys/module/kvm 可见；命令行含 kvm-arm.mode=protected | 配置和启动意图不证明 pKVM 接管了 EL2 |
| KVM | /proc/misc 无 kvm，/sys/class/misc/kvm/dev 不存在；恢复终端前后打开 /dev/kvm 都返回 ENOENT | 当前会话无法使用 KVM。测试止于 open，未执行版本查询、创建 VM 或初始化 vCPU |
| Gunyah | 设备树声明 qcom,gunyah-hypervisor-1.0；misc 注册 gunyah、qgunyah | 有驱动证据，不能证明可创建普通 VM，也不能据此断言固件拒绝了本机请求 |
| AVF | bootconfig 仅观察到 androidboot.hypervisor.protected_vm.supported=true，未发现普通 vm.supported 声明 | 受保护与普通虚拟机是两项独立能力。未看到属性不等于已读到 false |
| 终端 | 用户已恢复应用；后一次观察到 com.android.virt、VmTerminalApp.apk、crosvm、virtmgr、virtualizationservice。包状态查询与 vm info 均在 5 秒超时 | 文件存在不证明服务运行或应用已启用。未取得原生 Debian 启动结果；不能把前后可见性差异归因于恢复操作 |

启动日志筛选未得到明确的 EL2 / KVM 失败原因。公开报道与现象一致，但尚不能定位到高通、OEM 固件、ROM 配置或当前操作环境中的某一层。Droidspaces 等容器不依赖 KVM。

## 验收顺序

1. 记录 ROM、实际内核身份与执行环境。通过系统原生环境复核两个 ro.boot.hypervisor 属性及 AVF capabilities；将缺失、false、权限拒绝、超时分开记录。
2. 独立测试 Android 终端：记录开发者选项、启动阶段和原始错误。普通虚拟机成功启动且进入独立 Debian 系统才算通过，下载镜像或桌面出现图标不算。
3. 独立测试 KVM：设备可访问后，依次检查 API 版本 12、创建空 VM、首选目标、创建并初始化 ARM64 vCPU；测试后释放。只有实际运行客户机后才宣称硬件加速已验证。
4. 若仍缺证据，维持“已编译，当前 KVM 不可用；普通 AVF 未验证”。不创建伪设备节点，不改写能力声明。研究结果不自动进入日用构建。

## 资料

- [AOSP：普通与受保护虚拟机的属性定义](https://android.googlesource.com/platform/system/libsysprop/+/refs/heads/main/srcs/android/sysprop/HypervisorProperties.sysprop)
- [AOSP：KVM、Gunyah 等后端](https://android.googlesource.com/platform/packages/modules/Virtualization/+/3f5d2afac1d6bfb39e4b8bd3041f22533d6d5916/libs/hyp/src/hypervisor.rs)
- [Android Authority：骁龙平台与 Linux 终端的兼容性报道](https://www.androidauthority.com/snapdragon-chips-android-linux-terminal-3608648/)
