# 04 · 实机验收、故障取证与下一轮记录

[返回索引](README.md) · [无线问题的离线证据](02-wifi.md) · [只读采样工具](../../baseline/device_check.py)

这是一张空白验收单，不是刷机指令。以下各项按版本独立记录，标记为「通过 / 失败 / 未测 / 不适用」。未测不能写成通过。

## 进入测试前

- [ ] 机型 PLQ110、固件、内核版本与包的目标一致。Beta3 不自动校验机型。确认活动槽、OTA / 快照合并状态；不要假定永远是 B 槽。
- [ ] 已有当前固件和活动槽的可恢复 boot 备份，核验其大小、摘要与恢复环境可用性。恢复方案不能依赖故障时仍有 Wi-Fi、Root 或可启动的 Android。没有恢复路径先停。
- [ ] 核对 ZIP 和 Image 的摘要，记录刷前基线及额外模块。`kernelsu`、`nomount` 可来自 FinaSU 的 LKM 注入，`droidspaces_core` 是单独容器模块。不要误记为三套 Root，也不要让内建版与旧 LKM 重复注入。
- [ ] 分开记录每次变更。不要同时换 OTA、内核、管理器、第三方模块和网络配置，否则无法判断哪项影响了结果。

## 若 Wi-Fi 再次打不开

先标记复现时间，记录开关是灰色、立刻弹回，还是一直转圈。**在故障这一轮开机内取证**；如果设备不稳定或有数据风险，优先恢复。上次还原后持久日志为空，原厂 `wlan0` 正常不能说明故障时也正常。

以下为已授权 Android shell 中的只读检查，不会切换网络、写分区或装卸模块。先采一次基线，再在复现后对照；没有读取权限就注明，别把空输出当成正常。不同固件的节点和服务名可能不同。

```sh
date; uname -r; getprop ro.boot.slot_suffix; getprop ro.build.fingerprint
getprop init.svc.vendor.wifi_hal_legacy
getprop init.svc.cnss-daemon
grep -Ei '^(rfkill|cfg80211|cnss2|qca_cld3_kiwi_v2|wlan_firmware_service|kernelsu|nomount|droidspaces_core) ' /proc/modules
ls -ld /sys/kernel/cnss/fs_ready /sys/class/net/wlan0 /sys/class/ieee80211/*
readlink /sys/class/net/wlan0/device/driver
for d in /sys/class/rfkill/rfkill*; do
  [ -r "$d/type" ] || continue
  printf '%s: type / soft / hard\n' "$d"
  cat "$d/type" "$d/soft" "$d/hard"
done
dmesg | grep -Ei 'rfkill|cfg80211|cnss|kiwi|wlan|firmware|unknown symbol|protected symbol|module verification|disagrees about version|avc: denied'
logcat -b all -d -t 3000 | grep -Ei 'WifiNative|WifiVendorHal|HalDeviceManager|wificond|android.hardware.wifi|cnss|supplicant|netd|bpfloader'
```

`fs_ready` 只查存在性，不手动写值。原厂启动配置在 SKU 为 `sun` 时等待该节点并通知 CNSS；本次原厂 WLAN 为 `rfkill1`，但编号会变化，应按 `type=wlan` 找。命令输出可能含 SSID、MAC、IP、应用、账号或设备标识，只保留必要的脱敏片段和时间顺序。

| 现场信号 | 下一步 |
|---|---|
| `rfkill` 缺失，出现 `exports protected symbol`、密钥或验签错误 | 先对齐固件、证书、提供者和保护表；不要关闭签名保护。 |
| `rfkill` 在，`cfg80211` 缺失或 `Unknown symbol` | 记录完整符号和错误码，复核提供者是否先加载、模块间 CRC 与访问权限。 |
| 前两者在，CNSS 或 Kiwi 不在 | 查 PCIe、MHI、QMI、固件加载、冷启动校准与首次超时；区分未请求加载和加载失败。 |
| 驱动在，`phy` 或 `wlan0` 未出现 | 把开关操作与驱动探测、HAL 创建接口的时间对齐；Wi-Fi 关闭时没有接口本身不能定因。 |
| 接口存在但开关异常 | 按 WLAN 的 soft/hard 值、HAL 服务状态、SELinux 拒绝及框架日志继续查。不要写 sysfs 强行解锁。 |
| 能连热点却无网 | 分开测网关、DNS、路由、VPN 和联网验证。蜂窝数据另测，不能从 Wi-Fi 结果推断。 |

## 验收顺序

1. 开机、解锁、显示触控、存储读写、异常重启和温度。核对内核版本与安装记录。
2. Wi-Fi 冷启动开启、关闭再开启、连接可信热点、实际传输、休眠唤醒和重启后重连。分开记录蜂窝数据、蓝牙、热点共享，不用状态栏图标代替联网测试。
3. 原厂 REC 和另一套 REC 分开验收：进入、触控、存储/原有解密、Fastbootd 枚举、只读分区查询、返回系统。不要为验证入口而写分区。
4. FinaSU 管理器识别 Built-In、33463 / UAPI 7，授权及模块状态正常。记录 SUSFS、容器、NTSYNC 和外接存储实际使用结果；文件系统先用可丢弃样本只读验证。
5. 稳定后再测续航。统一固件、网络、亮度、温度和负载，不充电；静置至少 2 小时、固定游戏场景至少 30 分钟，每项三轮取中位数。同一次启动内做首尾采样，不能跨重启相减。

若出现反复重启、关键硬件不可用或持续异常发热，停止叠加修改，用事先确认的路径恢复对应备份，复核槽位与网络。不要盲目切槽或改写其他分区。

## 每版复制一份

```text
日期 / 时区：
设备 / 固件 / 活动槽 / OTA 状态：
内核提交 / 构建号与尝试 / 配置档 / 发布标签：
Image SHA-256 / ZIP SHA-256 / 备份校验：
基线版本、管理器模式、额外模块：
本轮唯一变化 / 预期现象：
开机 / 存储 / 温度：
Wi-Fi 开关 / 连接 / 传输 / 唤醒 / 重启：
蜂窝 / 蓝牙 / 热点：
原厂 REC / 第三方 REC / Fastbootd / 回系统：
Root / SUSFS / 容器 / 其他：
复现步骤 / 首条相关错误 / 时间 / 脱敏证据：
恢复动作与复测结果：
已证实 / 仍是假设 / 下一步最小验证：
是否允许扩大测试范围、依据和未测项：
```
