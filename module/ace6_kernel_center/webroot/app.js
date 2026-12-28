(function () {
  'use strict';

  var MODULE_DIR = '/data/adb/modules/ace6_kernel_center';
  var CONTROL = 'sh ' + MODULE_DIR + '/scripts/control.sh';
  var unavailable = !window.ksu || typeof window.ksu.exec !== 'function';
  var busy = false;

  var FEATURES = [
    ['FinaSU Root', '已内建', 'FinaSU 2.2.1 / 33463 / UAPI 7；Root、模块、内置 FolkZygisk、Sui、NoMount、SUSFS 控件在 FinaSU 管理器里。'],
    ['SUSFS', '已内建', '2.4.0 全子功能，SUSFS Inline 后端。由 FinaSU 管理器按应用配置，不需要另装 SUSFS 模块。'],
    ['Droidspaces 基础容器', '已编入', 'PID/IPC/SysV/消息队列、devtmpfs、veth/bridge/NAT、overlayfs、binfmt_misc、loop、USER_NS；用 Droidspaces App + Linux rootfs。'],
    ['NTSYNC', '可切换', '事件、信号量、互斥量和多对象等待；需支持 NTSYNC 的 Wine/Proton 以及可访问的 /dev/ntsync。'],
    ['NTFS3', '已编入', '读写 NTFS，支持 LZX/XPRESS；Root shell 或支持 Root 挂载的文件管理器用 mount -t ntfs3。'],
    ['SquashFS', '已编入', '只读压缩镜像，zlib/XZ/LZ4/LZO/Zstd 与 xattr；Root 下 mount -t squashfs -o loop,ro。'],
    ['USER_NS + tmpfs ACL/xattr', '已编入', '用户命名空间和 tmpfs 权限元数据；容器/沙箱和 Linux 工具使用，普通 Android 应用不会自动调用。'],
    ['Netfilter recent / LOG', '已编入', 'xt_recent、xt_LOG、IPv6/syslog 日志；用 Root 下 iptables/ip6tables 规则，或基于 iptables 的防火墙。'],
    ['BBR / FQ', '可切换', '已编译支持；默认可能是 cubic/pfifo_fast。可在本页开启或关闭，不等于提升所有网络性能。'],
    ['ZRAM / MGLRU', '系统自动', 'ZRAM 多压缩、回写和 MGLRU 已保留；当前值可读，模块不提供危险的一键切换。'],
    ['KVM / binfmt_misc / USB gadget', '已保留', '需要 QEMU、容器/QEMU 用户态或 USB gadget 工具；设备权限和 SELinux 另算。'],
    ['HMBIRD 调度', '内核自动', '风驰调度支持，没有用户态开关，不等于游戏一定加速。'],
    ['SMB/CIFS', '未编入', '当前 daily-root 没有 CIFS；需要另建 full-root，再用 mount -t cifs。']
  ];

  function $(id) {
    return document.getElementById(id);
  }

  function setText(id, text) {
    var node = $(id);
    if (node) node.textContent = text || '—';
  }

  function toast(message) {
    if (window.ksu && typeof window.ksu.toast === 'function') {
      window.ksu.toast(message);
    } else {
      window.alert(message);
    }
  }

  function run(command) {
    if (unavailable) throw new Error('请从 FinaSU 管理器打开本模块的 WebUI');
    var result = window.ksu.exec(command);
    return result === null || result === undefined ? '' : String(result);
  }

  function parseStatus(text) {
    var result = {};
    String(text || '').split(/\r?\n/).forEach(function (line) {
      var match = line.match(/^([A-Z0-9_]+)=(.*)$/);
      if (match) result[match[1]] = match[2].trim();
    });
    return result;
  }

  function display(value, yesText, noText) {
    if (value === 'yes') return yesText;
    if (value === 'no') return noText;
    return value || '未检测到';
  }

  function renderFeatures() {
    var container = $('featureList');
    if (!container) return;
    container.textContent = '';
    FEATURES.forEach(function (item) {
      var row = document.createElement('div');
      row.className = 'feature-item';
      var title = document.createElement('div');
      title.className = 'feature-title';
      title.textContent = item[0];
      var badge = document.createElement('span');
      badge.className = 'badge';
      if (item[1] === '可切换') badge.className += ' runtime';
      if (item[1] === '已内建' || item[1] === '已保留') badge.className += ' manager';
      if (item[1] === '未编入') badge.className += ' absent';
      badge.textContent = item[1];
      title.appendChild(badge);
      var description = document.createElement('p');
      description.textContent = item[2];
      row.appendChild(title);
      row.appendChild(description);
      container.appendChild(row);
    });
  }

  function applyStatus(state) {
    setText('kernelRelease', state.KERNEL_RELEASE || '未读取到');
    setText('kernelLine', state.KERNEL_LINE || '未读取到');
    setText('tcpNow', state.TCP_CONGESTION || '未读取到');
    setText('qdiscNow', state.DEFAULT_QDISC || '未读取到');
    setText('wifiNow', display(state.WIFI_DRIVER, '已加载', '未加载'));
    setText('droidspacesNow', display(state.DROIDSPACES_MODULE, '已安装', '未安装'));
    setText('ntsyncDriverNow', display(state.NTSYNC_DRIVER, '已注册', '未注册'));
    setText('ntsyncNodeNow', display(state.NTSYNC_NODE, '存在', '不存在'));
    setText('zramNow', state.ZRAM_COMP || '未读取到');
    setText('mglruNow', state.MGLRU || '未读取到');
    $('bbrToggle').checked = state.BBR_SETTING === 'on';
    $('ntsyncToggle').checked = state.NTSYNC_SETTING === 'on';
  }

  function refresh() {
    if (unavailable) {
      setText('kernelRelease', '请在 FinaSU 管理器打开');
      setText('kernelLine', 'WebUI 需要 FinaSU 的 ksu.exec 桥接');
      $('bbrToggle').disabled = true;
      $('ntsyncToggle').disabled = true;
      return;
    }
    try {
      applyStatus(parseStatus(run(CONTROL + ' status')));
    } catch (error) {
      setText('actionMessage', '读取失败：' + error.message);
    }
  }

  function toggle(kind, enabled) {
    if (busy || unavailable) return;
    busy = true;
    $('bbrToggle').disabled = true;
    $('ntsyncToggle').disabled = true;
    try {
      var command = CONTROL + ' ' + kind + ' ' + (enabled ? 'on' : 'off');
      var output = run(command).trim();
      setText('actionMessage', output || (kind + (enabled ? ' 已开启' : ' 已关闭')));
      if (output.indexOf('FAILED') !== -1 || output.indexOf('MISSING') !== -1 || output.indexOf('INVALID') !== -1) {
        throw new Error(output);
      }
      toast(kind === 'bbr' ? (enabled ? 'BBR/FQ 已开启' : 'BBR/FQ 已关闭') :
                           (enabled ? 'NTSYNC 节点已创建' : 'NTSYNC 节点已关闭'));
    } catch (error) {
      setText('actionMessage', '操作失败：' + error.message);
      toast('操作失败，请查看页面提示');
    } finally {
      $('bbrToggle').disabled = false;
      $('ntsyncToggle').disabled = false;
      busy = false;
      refresh();
    }
  }

  function boot() {
    renderFeatures();
    refresh();
    $('refreshButton').addEventListener('click', refresh);
    $('bbrToggle').addEventListener('change', function (event) {
      toggle('bbr', event.target.checked);
    });
    $('ntsyncToggle').addEventListener('change', function (event) {
      toggle('ntsync', event.target.checked);
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
