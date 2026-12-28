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

  // fastCmd may return only the final line. Frame read-only replies on one line.
  function readState(action) {
    if (!['status', 'snapshot', 'metrics', 'usage', 'bridge', 'who'].includes(action) && !/^pid [1-9][0-9]{0,6}$/.test(action)) throw new Error('未知查询');
    var frame = run(CONTROL + ' ' + action + " | base64 | tr -d '\\r\\n'").trim();
    if (!frame) throw new Error('未收到数据');
    var bytes = Uint8Array.from(atob(frame), function (c) { return c.charCodeAt(0); });
    var text = new TextDecoder().decode(bytes);
    var end = {status:'NTSYNC_SETTING=', metrics:'SAMPLE_END=yes', snapshot:'SNAPSHOT_END=yes', bridge:'BRIDGE_END=1'}[action] || 'REPORT_END=yes';
    if (!text.trimEnd().split('\n').pop().startsWith(end)) throw new Error('响应不完整');
    return text;
  }

  var timer, previous, remaining, historyLines = [];
  function log(message) {
    historyLines.push(new Date().toLocaleTimeString() + '  ' + message);
    historyLines = historyLines.slice(-60);
    var node = $('history');
    node.textContent = historyLines.join('\n');
    node.scrollTop = node.scrollHeight;
  }

  function stop() {
    clearInterval(timer);
    if (timer) log('监测结束');
    timer = previous = null;
  }

  function sample() {
    if (!timer || document.hidden) return stop();
    try {
      var m = parseStatus(readState('metrics'));
      var delta = previous && m.CPU_TICKS - previous.CPU_TICKS;
      var usage = delta > 0 ? 100 * (1 - (m.IDLE_TICKS - previous.IDLE_TICKS) / delta) : NaN;
      log('CPU ' + (usage >= 0 && usage <= 100 ? usage.toFixed(1) + '%' : '—') +
          ' · 可用 ' + (m.MEMAVAILABLE || '?') + ' MiB · OOM ' + (m.OOM_KILLS || '?'));
      previous = m;
      if (timer && --remaining <= 0) stop();
    } catch (err) { log(err.message); stop(); }
  }

  function evidence(action) {
    var key = action === 'bridge' ? 'bridgeReport' : 'useReport';
    var text;
    try {
      text = readState(action);
      if (action === 'bridge') {
        var b = parseStatus(text);
        if (b.BRIDGE_ABI !== '1' || !['RUNNABLE','SWITCHES','SWAP_IN','SWAP_OUT','MAJOR_FAULTS','OOM_EVENTS','RECLAIMED'].every(function(k){return /^\d+$/.test(b[k]);})) throw new Error('协议不匹配');
        text = 'Bridge v1 · 已响应\n可运行任务 ' + b.RUNNABLE + ' · 上下文切换 ' + b.SWITCHES + '\n换入 / 换出页 ' + b.SWAP_IN + ' / ' + b.SWAP_OUT + '\n主缺页 ' + b.MAJOR_FAULTS + ' · OOM ' + b.OOM_EVENTS + '\n直接回收 + kswapd 页数 ' + b.RECLAIMED;
      } else text = text.trimEnd().split('\n').slice(0,-1).join('\n');
    } catch (err) {
      text = action === 'bridge' ? 'Bridge 未确认 · 旧内核、配对不符或权限不足' : '采样不可用 · 检查进程及读取权限';
    }
    setText(key, action + ' · ' + new Date().toLocaleTimeString() + '\n' + text);
    return text;
  }

  function loadCapabilities() {
    try { snapshot(readState('snapshot')); }
    catch (err) { snapshot(''); log(err.message); }
    if (!$('bbrToggle').checked && (config.TCP_CONG_BBR === 'n' || config.NET_SCH_FQ === 'n')) $('bbrToggle').disabled = true;
  }

  function onOpen(id, read) {
    var panel = $(id);
    panel.addEventListener('toggle', function () {
      if (panel.open && !document.hidden) read();
    });
  }

  function dispatch(input) {
    var cmd = input.trim().toLowerCase();
    try {
      if (cmd === 'help') return log('usage 使用情况 · who 设备持有者 · pid 1234 进程句柄 · bridge 内核计数\nstatus 状态 · mem 内存 · config BPF_LSM 查配置\nwatch 每 3 秒采样，最多 20 次 · stop 停止 · clear 清屏\nbbr on/off · ntsync on/off 需确认');
      if (['usage','who','bridge'].includes(cmd) || /^pid [1-9][0-9]{0,6}$/.test(cmd)) return log(cmd + '\n' + evidence(cmd));
      if (cmd === 'clear') { historyLines = []; $('history').textContent = ''; return; }
      if (cmd === 'stop') return stop();
      if (cmd === 'watch') {
        if (document.hidden) return;
        stop(); remaining = 20; timer = setInterval(sample, 3000); sample(); return;
      }
      if (cmd === 'mem') { var m = parseStatus(readState('metrics')); return log('可用 ' + (m.MEMAVAILABLE || '?') + ' MiB · Swap 剩余 ' + (m.SWAPFREE || '?') + ' MiB\n压力 ' + (m.PRESSURE || '未知') + ' · OOM ' + (m.OOM_KILLS || '?')); }
      if (cmd === 'status') {
        var s = parseStatus(readState('status')); applyStatus(s);
        return log((s.KERNEL_RELEASE || '未知内核') + '\nTCP ' + (s.TCP_CONGESTION || '?') + ' / ' + (s.DEFAULT_QDISC || '?') + ' · NTSYNC 节点 ' + (s.NTSYNC_NODE || '?'));
      }
      var key = input.trim().match(/^config\s+(?:CONFIG_)?([a-z0-9_]+)$/i);
      if (key) {
        if (!Object.keys(config).length) loadCapabilities();
        var k = config[key[1]] ? key[1] : key[1].toUpperCase();
        return log('CONFIG_' + k + ' = ' + (config[k] || '未知，请刷新配置'));
      }
      var change = cmd.match(/^(bbr|ntsync) (on|off)$/);
      if (change) return toggle(change[1], change[2] === 'on');
      log('不支持此指令，请输入 help');
    } catch (err) { log(err.message); }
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

  var savedBBR = false, savedNtsync = false;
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
    $('bbrToggle').checked = savedBBR = state.BBR_SETTING === 'on';
    $('ntsyncToggle').checked = savedNtsync = state.NTSYNC_SETTING === 'on';
  }

  function refresh(known) {
    if (unavailable) {
      setText('kernelRelease', '请在 FinaSU 管理器打开');
      setText('kernelLine', 'WebUI 需要 FinaSU 的 ksu.exec 桥接');
      $('bbrToggle').disabled = true;
      $('ntsyncToggle').disabled = true;
      return;
    }
    try {
      var state = known || parseStatus(readState('status'));
      applyStatus(state);
      $('ntsyncToggle').disabled = state.NTSYNC_SETTING !== 'on' && state.NTSYNC_DRIVER !== 'yes';
      $('bbrToggle').disabled = state.BBR_SETTING !== 'on' && (config.TCP_CONG_BBR === 'n' || config.NET_SCH_FQ === 'n' || !state.TCP_CONGESTION || !state.DEFAULT_QDISC);
    } catch (error) {
      applyStatus({});
      $('bbrToggle').disabled = $('ntsyncToggle').disabled = true;
      setText('actionMessage', '读取失败：' + error.message);
    }
  }

  function toggle(kind, enabled) {
    if (busy || unavailable || $(kind + 'Toggle').disabled) return log('当前不可操作');
    var prior = kind === 'bbr' ? savedBBR : savedNtsync;
    var label = kind + (enabled ? ' on' : ' off');
    var effect = kind === 'bbr' ? (enabled ? '切换为 bbr / fq' : '设为 cubic / pfifo_fast') : (enabled ? '创建或调整 /dev/ntsync，权限 0666' : '移除模块创建的节点');
    if (!window.confirm(effect + '，并保存开机设置？')) {
      $(kind + 'Toggle').checked = prior;
      log(label + ' 已取消'); return;
    }
    busy = true;
    $('bbrToggle').disabled = true;
    $('ntsyncToggle').disabled = true;
    try {
      var command = CONTROL + ' ' + kind + ' ' + (enabled ? 'on' : 'off');
      var output = run(command).trim();
      var expected = enabled ? 'on' : 'off';
      if (output !== kind.toUpperCase() + '=' + expected) throw new Error(output || '未收到确认');
      var actual = parseStatus(readState('status'));
      var ok = kind === 'bbr' ? actual.TCP_CONGESTION === (enabled ? 'bbr' : 'cubic') && actual.DEFAULT_QDISC === (enabled ? 'fq' : 'pfifo_fast') : actual.NTSYNC_NODE === (enabled ? 'yes' : 'no');
      if (!ok || actual[kind.toUpperCase() + '_SETTING'] !== expected) throw new Error('回读不一致，请核对当前状态');
      log(label + ' 已回读确认');
      setText('actionMessage', label + ' 已确认');
      toast(kind === 'bbr' ? (enabled ? 'BBR/FQ 已开启' : 'BBR/FQ 已关闭') :
                           (enabled ? 'NTSYNC 节点已创建' : 'NTSYNC 节点已关闭'));
    } catch (error) {
      log(label + ' 未确认：' + error.message);
      setText('actionMessage', '操作失败：' + error.message);
      toast('操作失败，请查看页面提示');
    } finally {
      $('bbrToggle').disabled = false;
      $('ntsyncToggle').disabled = false;
      busy = false;
      refresh(actual);
    }
  }

  function boot() {
    onOpen('bridgePanel', function () { evidence('bridge'); });
    onOpen('usagePanel', function () { evidence('usage'); });
    onOpen('configPanel', loadCapabilities);
    $('consoleForm').addEventListener('submit', function (e) {
      e.preventDefault(); dispatch($('command').value); $('command').value = '';
    });
    $('shortcuts').addEventListener('click', function (e) {
      if (e.target.tagName === 'BUTTON') dispatch(e.target.textContent);
    });
    document.addEventListener('visibilitychange', function () { if (document.hidden) stop(); });
    window.addEventListener('pagehide', stop);
    dispatch('help');
    ['search', 'filter'].forEach(function (id) {
      $(id).addEventListener('input', function () { limit = 80; searchConfig(); });
    });
    $('more').addEventListener('click', function () { limit += 80; searchConfig(); });
    if (!document.hidden) refresh();
    else $('bbrToggle').disabled = $('ntsyncToggle').disabled = true;
    $('refreshButton').addEventListener('click', function () { refresh(); });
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
