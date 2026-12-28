(function () {
  'use strict';

  var MODULE_DIR = '/data/adb/modules/ace6_kernel_center';
  var CONTROL = 'sh ' + MODULE_DIR + '/scripts/control.sh';
  var unavailable = !window.ksu || typeof window.ksu.exec !== 'function';
  var busy = false;

  var config = Object.create(null), limit = 80;
  var features = {
    KSU: 'KernelSU / FinaSU 驱动', KSU_SUSFS: 'SUSFS', BPF_LSM: 'BPF LSM', DEBUG_INFO_BTF: 'BTF',
    BPF_SYSCALL: 'BPF 系统调用', BPF_JIT: 'BPF JIT', SECURITY_SELINUX: 'SELinux',
    NTSYNC: 'NTSYNC', TCP_CONG_BBR: 'BBR', NET_SCH_FQ: 'FQ', WIREGUARD: 'WireGuard',
    NTFS3_FS: 'NTFS3', SQUASHFS: 'SquashFS', CIFS: 'SMB / CIFS', OVERLAY_FS: 'OverlayFS',
    USER_NS: '用户命名空间', PID_NS: '容器 PID 隔离', IPC_NS: '容器 IPC 隔离', VETH: '虚拟网卡',
    TMPFS_POSIX_ACL: 'tmpfs ACL', TMPFS_XATTR: 'tmpfs 扩展属性', NETFILTER_XT_MATCH_RECENT: 'Netfilter recent',
    NETFILTER_XT_TARGET_LOG: 'Netfilter LOG', ZRAM: 'ZRAM', LRU_GEN: 'MGLRU', KVM: 'KVM',
    BINFMT_MISC: 'binfmt_misc', USB_GADGET: 'USB Gadget', HMBIRD_SCHED: 'HMBIRD 调度'
  };

  function searchConfig() {
    var q = $('search').value.trim().toUpperCase(), filter = $('filter').value;
    var rows = Object.keys(config).filter(function (k) {
      var v = config[k], kind = /^[ymn]$/.test(v) ? v : 'param';
      return (!filter || filter === kind) && ('CONFIG_' + k + '=' + v).toUpperCase().includes(q);
    });
    setText('matches', '匹配 ' + rows.length + ' 项');
    setText('results', rows.slice(0, limit).map(function (k) { return 'CONFIG_' + k + '=' + config[k]; }).join('\n') || '没有可显示的配置');
    $('more').hidden = rows.length <= limit;
  }

  function snapshot(text) {
    config = Object.create(null);
    var data = parseStatus(text);
    if (data.SNAPSHOT_END !== 'yes') data = {};
    if (data.IKCFG_DONE === 'yes') text.split(/\r?\n/).forEach(function (line) {
      var m = line.match(/^CONFIG_([A-Za-z0-9_]+)=(.*)$/);
      if (m) config[m[1]] = m[2];
      m = line.match(/^# CONFIG_([A-Za-z0-9_]+) is not set$/);
      if (m) config[m[1]] = 'n';
    });
    var n = Object.keys(config).length;
    setText('configCount', n ? '全部配置 · ' + n + ' 项 · 搜索与筛选' : '配置不可读或不完整 · 编译状态未知');
    setText('health', '运行秒数：' + (data.UPTIME_SEC || '未知') + '\n可用内存 MiB：' + (data.MEMAVAILABLE || '未知') +
      '\n交换空间剩余 / 总量 MiB：' + (data.SWAPFREE || '?') + ' / ' + (data.SWAPTOTAL || '?') +
      '\n内存压力 some (%)：' + (data.PRESSURE || '未知') + '\nOOM 终止计数：' + (data.OOM_KILLS || '未知'));
    var lsm = data.ACTIVE_LSM;
    setText('evidence', 'BPF LSM：' + (!lsm ? '运行状态未知' : lsm.split(',').includes('bpf') ? '已激活' : '未列入活动列表') +
      '\n活动 LSM：' + (lsm || '未知') + '\nBTF：' + (Number(data.BTF_BYTES) > 0 ? data.BTF_BYTES + ' 字节可见' : '未知') +
      '\n可用 TCP 算法：' + (data.TCP_AVAILABLE || '未知'));
    setText('drivers', '已注册文件系统：' + (data.FILESYSTEMS || '未知') + '。已加载模块：' + (data.LOADED || '未读到记录'));
    limit = 80;
    searchConfig();
    renderFeatures();
  }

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
    Object.keys(features).forEach(function (key) {
      var v = config[key];
      var item = [features[key], ({y:'已内建',m:'模块化',n:'未编入'})[v] || '未知', 'CONFIG_' + key + '=' + (v || '?')];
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
      var state = parseStatus(run(CONTROL + ' status'));
      applyStatus(state);
      snapshot(run(CONTROL + ' snapshot'));
      $('ntsyncToggle').disabled = state.NTSYNC_SETTING !== 'on' && state.NTSYNC_DRIVER !== 'yes';
      $('bbrToggle').disabled = state.BBR_SETTING !== 'on' && (config.TCP_CONG_BBR === 'n' || config.NET_SCH_FQ === 'n' || !state.TCP_CONGESTION || !state.DEFAULT_QDISC);
    } catch (error) {
      snapshot('');
      applyStatus({});
      $('bbrToggle').disabled = $('ntsyncToggle').disabled = true;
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
    snapshot('');
    ['search', 'filter'].forEach(function (id) {
      $(id).addEventListener('input', function () { limit = 80; searchConfig(); });
    });
    $('more').addEventListener('click', function () { limit += 80; searchConfig(); });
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
