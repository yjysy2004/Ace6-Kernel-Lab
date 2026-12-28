# 02 · Wi-Fi 开关打不开：为什么 ABI 全绿还要查三份分区

[返回索引](README.md) · [下一次故障怎么取证](04-device.md)

## 先区分症状

本次确定的是 **Beta2 开关无法打开**，不是“连接后无网”，也没有证实移动数据同时失效。开关打不开，优先查驱动、固件、无线开关控制和 HAL；能连接却无法上网，再查地址、路由、DNS、netd、eBPF 和过滤规则。补回 `recent` 与日志配置不能证明无线驱动已恢复。

原厂现场：`wlan0` 绑定 `cnss_pci`，归属 `cnss2`；使用 `qca_cld3_kiwi_v2`，非同目录的 Peach。原厂 WLAN 的 `soft`、`hard` 均为 0。下面是**依赖关系**，不是声称所有模块都按这一顺序初始化。

```text
rfkill → cfg80211 ───────────────────────────┐
固件服务、PCIe、MHI、QMI 等 → cnss2 ───────┼→ qca_cld3_kiwi_v2 → wlan0
调度、IOMMU 等 ─────────────────────────────┘
```

## 三张表不要混用

| 集合 | 原厂数量 | 作用 |
|---|---:|---|
| 内核导出与 CRC | 9116 | 核对 vmlinux 导出，驱动裁剪名单。不能替代下面两张表。 |
| 模块访问名单 | 9312 | 哪些内核或受信模块导出的符号允许厂商模块引用。相对上表增加 217、移除 21。 |
| 受保护导出名单 | 509 | 阻止未经认可的模块冒充受保护符号提供者。比当时源码默认表多 `l2tp_session_put`、`l2tp_tunnel_put`。 |

**同一符号可以同时属于后两张表。** 例如 `rfkill_register`：允许厂商驱动调用，不等于允许任意模块提供它。原厂 15 个 `rfkill_*` 导出均在两张表中，只有 7 个是本机 `cfg80211` 直接需要的。不能用镜像里字符串出现的次数替代完整表校验。

## 证据与推断

1. 首轮聚焦 25 个相关模块，原厂、旧 AK3、第 6 轮的 1094 个基础依赖相符。抽查 38 个结构体的大小、字段名和偏移相同。但当时漏了独立的 `system_dlkm` 提供方 `rfkill`。
2. 从设备取得 `rfkill.ko`，原厂公开证书验签成功。对同一文件只提供第 6 轮内置证书，OpenSSL 返回 `signer certificate not found`。这是**证书不对应**，不是模块文件损坏。`cfg80211.ko` 未签名，确实引用 `rfkill` 的 7 个接口。
3. 第 6 轮用 9116 项导出表兼做访问名单，缺这 7 项。按内核 `kernel/module/signing.c`、`main.c`、`gki_module.c` 的规则：没有对应信任密钥可能使提供者无法以受信模块身份导出受保护符号；即使提供者已受信，消费者也可能因访问名单缺项被拒。单独补证书或只看 CRC 都不够。
4. 第 9 轮通过 `SYSTEM_TRUSTED_KEYS` 加入[原厂公开证书](../../baseline/plq110-stock.pem)，单独传入 `ALL_KMI_SYMBOLS`、`ABI_PROTECTED_EXPORTS_FILE`。保留签名保护、MODVERSIONS 和 9116 项裁剪表。用[策略检查](../../baseline/gki_policy.py)比对成品中的证书和排序、定宽、零填充的完整表。原厂通过，第 6 轮反例不通过，第 9 轮通过。

**结论边界：** 这是能解释故障的高优先级假设。没有 Beta2 故障时的内核拒载日志，也没有 Beta3 实测；不能断言出现过 `-EACCES` 或 Wi-Fi 已修好。模块带 CRC 时，`same_magic()` 对版本首段有特殊处理；不能只凭 `vermagic` 字符串不同就定因。

## 如何复核

只读取得同固件、同活动槽原始镜像，不要因本次是 B 槽就默认下一次也是 B。以下样本摘要用于防混用，换固件必须更新。

| 本次样本 | 格式与用途 | SHA-256 |
|---|---|---|
| `system_dlkm_b.img` | EROFS，提供 `rfkill.ko` | `38d5271591172dd2c3bd04d3f806da1cf80df2fa8c566d8197f0c117450b6401` |
| `vendor_dlkm_b.img` | ext 系列，提供 `cfg80211`、CNSS2、Kiwi V2 等 | `2c669e094484e102cea69b4ad66c14c9bb2268ad010572f359fe099baff8bde7` |
| `vendor_boot_b.img` | v4，LZ4 legacy + CPIO，补齐启动期依赖 | `b1649d0715f78d47ea9a7c2e2afae6d557c54ff1fa04076af21c8d8a1c0598ef` |

在 Linux 的仓库根目录操作。把 `IMAGES` 指向样本目录，把 `OUT` 设为**尚不存在**的私有输出目录。需要支持 `--cat` 的 erofs-utils、debugfs、OpenSSL、Python 的 numpy、lz4、pyelftools。下列命令不挂载、不加载模块，只生成两份本地副本。

```bash
set -eu
: "${IMAGES:?请设置原始镜像目录}" "${OUT:?请设置新的私有目录}"
mkdir -m 700 -- "$OUT"
dump.erofs --cat --path=/lib/modules/rfkill.ko "$IMAGES/system_dlkm_b.img" > "$OUT/rfkill.ko"
debugfs -R 'cat /lib/modules/cfg80211.ko' "$IMAGES/vendor_dlkm_b.img" > "$OUT/cfg80211.ko"
python3 -B baseline/check_wifi_modules.py "$OUT/rfkill.ko" "$OUT/cfg80211.ko"
```

[脚本](../../baseline/check_wifi_modules.py)要求未压缩 ELF。核验模块尾部 CMS 签名时只使用固定的原厂证书；同时检查 `rfkill` 基础 CRC 和 `cfg80211` 的导入名与权限。**该脚本不等于以下完整递归核查**，后者来自当次离线分析，不是每轮 CI 自动执行。

### 复做递归核查的方法

1. 用 [module_audit.py](../../baseline/module_audit.py) 的 `ramdisk()` 和 `versions()` 读取启动期模块、加载清单、内部模块名、Build ID、`__versions`。若格式或压缩算法变了，先适配读取器，不能把解包失败当作模块缺失。
2. 从下表 5 个入口开始，沿 `.modinfo` 的 `depends=` 递归。统一 `-` 和 `_`，每个模块只走一次。同名副本应对比当前 `modules.load` 和 `/sys/module/<名>/notes/.note.gnu.build-id`；不能按文件名随便选。
3. 对每条导入先查内核导出和 CRC；否则找声明的提供模块，同时确认 `__ksymtab_<名>` 与 `__crc_<名>`。本批 ELF 用 `__crc_` 对应节内偏移读取小端 32 位值，不把偏移本身当 CRC。缺提供方、重复提供方、无版本数据和 CRC 不等分别记录。
4. 对受保护导出核验提供者签名；对未签名消费者核对受信提供者的访问名单。最后与设备上的实际加载、固件事件和 HAL 日志交叉验证。

| 入口模块 | 基础内核引用 | 总引用匹配 |
|---|---:|---:|
| `rfkill` | 58 | 58/58 |
| `cfg80211` | 188 | 195/195 |
| `cnss2` | 239 | 391/391 |
| `qca_cld3_kiwi_v2` | 426 | 577/577 |
| `wlan_firmware_service` | 3 | 4/4 |

第三份分区补齐 CNSS2 的 19 项、Kiwi V2 的 2 项，来自 11 个启动期模块。递归合计 **85 个模块**（启动 43、厂商 41、系统 1），原厂运行 Build ID 全部一致，6414 **次引用**匹配。该数含不同消费者对同一个符号的引用，不能与 CI 的 3272 个去重符号直接比较，也不意味着已扫描整个系统分区。
