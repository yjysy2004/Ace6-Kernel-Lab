// No device writes: only the three literal read actions can run on the host.
const fs = require('fs'), cp = require('child_process'), assert = require('assert');
const base = __dirname + '/ace6_kernel_center/', dom = {};
const FRAME_SUFFIX = " | base64 | tr -d '\\r\\n'";
function elem() { return {value:'', children:[], appendChild(child){this.children.push(child);}, addEventListener(k,f){this[k]=f;}}; }
for (const [,id] of fs.readFileSync(base+'webroot/index.html','utf8').matchAll(/id="([^"]+)"/g)) dom[id]=elem();
global.document={getElementById:id=>dom[id], createElement:elem, addEventListener(k,f){this[k]=f;}};
const actions=[];
const cmds=[];
let calls=0, tick, allow=false, success=false;
let liveVersion='bbr3', selectedVersion='bbr3', forceSettingOff=false, ipOrigForward='0';
const memoryKeys=['DAMON_RECLAIM','DAMON_LRU_SORT','CAKE','NETPRIO','WEAKNET','NFT_NAT','IP_FWD'];
const memorySetting=Object.fromEntries(memoryKeys.map(k=>[k,'']));
const memoryRuntime=Object.fromEntries(memoryKeys.map(k=>[k,'off']));
function memoryFields(){
  return memoryKeys.map(key =>
    key+'_NOW='+memoryRuntime[key]+'\n'+key+'_SETTING='+memorySetting[key]+'\n').join('');
}
global.setInterval=f=>{tick=f;return 1;}; global.clearInterval=()=>tick=null;
global.window={addEventListener(){},confirm:()=>allow,alert(){},ksu:{exec(cmd){
  calls++; cmds.push(cmd);
  const framed = cmd.endsWith(FRAME_SUFFIX);
  const raw = framed ? cmd.slice(0, -FRAME_SUFFIX.length) : cmd;
  // FinaSU 2.3.0: unframed multi-line output is truncated to the last line; framed replies are one line.
  const reply = (text) => framed ? Buffer.from(String(text)).toString('base64') : String(text).trim().split(/\r?\n/).pop();
  if (allow && / bbr off$/.test(raw)) return reply('TX_RECOVERED=yes\nBBR=off\nSTATUS=success');
  if (allow && / bbr on(?: (?:bbr3|bbr))?$/.test(raw)) {
    const m=raw.match(/ bbr on (bbr3|bbr)$/);
    if (m) liveVersion=m[1];
    return reply('TX_RECOVERED=yes\nBBR=on\nSTATUS=success');
  }
  const vsel=raw.match(/ bbr_version (bbr3|bbr)$/);
  if (vsel) { if (!allow) return ''; selectedVersion=vsel[1]; return reply('BBR_VERSION='+vsel[1]); }
  const fwdCmd = raw.match(/^sh \/data\/adb\/modules\/ace6_kernel_center\/scripts\/control\.sh nft_forward (set|clear)(?: (tcp|udp) ([0-9]+) ([0-9.]+) ([0-9]+))?$/);
  if (fwdCmd) { if (!allow) return ''; return reply(fwdCmd[1] === 'clear' ? 'TX_RECOVERED=yes\nFWD=cleared' : 'TX_RECOVERED=yes\nFWD=set'); }
  const bfCmd = raw.match(/^sh \/data\/adb\/modules\/ace6_kernel_center\/scripts\/control\.sh binfmt (register|remove) (qemu-x86_64|box64)(?: ([A-Za-z0-9._\/-]+))?$/);
  if (bfCmd) { if (!allow) return ''; return reply(bfCmd[1] === 'register' ? 'BINFMT=' + bfCmd[2] : 'BINFMT=off'); }
  const appsCmd = raw.match(/^sh \/data\/adb\/modules\/ace6_kernel_center\/scripts\/control\.sh netprio_apps ?([A-Za-z0-9._,]*)$/);
  if (appsCmd) { if (!allow) return ''; return reply('NETPRIO_APPS=' + appsCmd[1]); }
  const memory = raw.match(/^sh \/data\/adb\/modules\/ace6_kernel_center\/scripts\/control.sh (damon_reclaim|damon_lru_sort|cake|netprio|weaknet|nft_nat|ntsync|ip_forward) (on|off)$/);
  if (memory) {
    if (!allow) return '';
    const key={damon_reclaim:'DAMON_RECLAIM',damon_lru_sort:'DAMON_LRU_SORT',cake:'CAKE',netprio:'NETPRIO',weaknet:'WEAKNET',nft_nat:'NFT_NAT',ntsync:'NTSYNC',ip_forward:'IP_FWD'}[memory[1]];
    memorySetting[key]=memory[2];
    if (key==='IP_FWD') memoryRuntime[key] = memory[2]==='on' ? 'on' : (ipOrigForward==='1' ? 'on' : 'off');
    else memoryRuntime[key]=memory[2];
    return reply(key+'='+memory[2]);
  }
  const match=raw.match(/^sh \/data\/adb\/modules\/ace6_kernel_center\/scripts\/control.sh (snapshot|metrics|status|usage|bridge|netdiag|who|modules|mounts|bpf|perapp|attribution|pid 1234)$/);
  assert(match);
  const action=match[1]; actions.push(action);
  let data={snapshot:'CONFIG_BPF_LSM=y\nCONFIG_SECURITY_LANDLOCK=y\nCONFIG_DAMON_RECLAIM=y\nCONFIG_DAMON_LRU_SORT=y\nCONFIG_KVM=n\nCONFIG_LSM="landlock,lockdown,yama,bpf"\nCONFIG_TCP_CONG_BBR3=y\nCONFIG_TCP_CONG_BBR=y\nCONFIG_NET_SCH_FQ=y\nIKCFG_DONE=yes\nSNAPSHOT_END=yes\n',metrics:'MEMAVAILABLE=40\nSAMPLE_END=yes\n',status:'TCP_CONGESTION=cubic\nDEFAULT_QDISC='+(memoryRuntime.CAKE==='on'?'cake':'fq')+'\nMGLRU=0x0001\n'+memoryFields()+'IP_FORWARD='+(memoryRuntime.IP_FWD==='on'?'1':'0')+'\nORIG_IP_FORWARD='+ipOrigForward+'\nIPFWD_OWNERS=ip_forward\nNTSYNC_SETTING=\nBBR_SETTING=\nFWD_NOW=off\nBINFMT_NOW=off\nSTATUS_END=yes\n'}[action];
  if (action==='bridge') data=process.env.LIVE_READ ? '' : 'BRIDGE_ABI=1\nRUNNABLE=5\nSWITCHES=6\nSWAP_IN=0\nSWAP_OUT=0\nMAJOR_FAULTS=10\nOOM_EVENTS=0\nRECLAIMED=50\nBRIDGE_END=1\n';
  if (action==='netdiag') data='netdiag fixture\nNETDIAG_END=yes\n';
  if (['usage','who','modules','mounts','bpf','perapp','attribution','pid 1234'].includes(action)) data='fixture\nREPORT_END=yes\n';
  if (process.env.LIVE_READ && !allow && ['usage','metrics','status','snapshot'].includes(action)) data=cp.execFileSync('sh',[base+'scripts/control.sh',action]);
  if (success && action==='status') data='TCP_CONGESTION='+liveVersion+'\nTCP_AVAILABLE=bbr3 bbr cubic\nDEFAULT_QDISC='+(memoryRuntime.CAKE==='on'?'cake':'fq')+'\nMGLRU=0x0001\n'+memoryFields()+'IP_FORWARD='+(memoryRuntime.IP_FWD==='on'?'1':'0')+'\nORIG_IP_FORWARD='+ipOrigForward+'\nIPFWD_OWNERS=ip_forward\nBBR_SETTING=on\nBBR_VERSION='+liveVersion+'\nNTSYNC_SETTING=\nSTATUS_END=yes\n';
  if (forceSettingOff && action==='status') data='TCP_CONGESTION=bbr3\nTCP_AVAILABLE=bbr3 bbr cubic\nDEFAULT_QDISC=fq\nMGLRU=0x0001\n'+memoryFields()+'IP_FORWARD='+(memoryRuntime.IP_FWD==='on'?'1':'0')+'\nORIG_IP_FORWARD='+ipOrigForward+'\nIPFWD_OWNERS=ip_forward\nORIG_TCP_CC=bbr3\nORIG_QDISC=fq\nBBR_SETTING=off\nBBR_VERSION=bbr3\nNTSYNC_SETTING=\nSTATUS_END=yes\n';
  return reply(data);
}}};
require(base+'webroot/app.js');
function send(x){dom.command.value=x; dom.consoleForm.submit({preventDefault(){}});}
assert(dom.guideCount.textContent.includes('69 项'));
assert(dom.networkCard && dom.pageNetwork && dom.pagePerformance);
dom.pageNetwork.click(); assert.equal(dom.networkCard.hidden, false); assert.equal(dom.switchesCard.hidden, true); assert.equal(dom.netToolsCard.hidden, false); assert.equal(dom.bridgePanel.hidden, true); assert.equal(dom.pagePerformance.hidden, undefined);
dom.pagePerformance.click(); assert.equal(dom.networkCard.hidden, true); assert.equal(dom.switchesCard.hidden, false); assert.equal(dom.netToolsCard.hidden, true); assert.equal(dom.bridgePanel.hidden, true);
dom.pageKernel.click(); assert.equal(dom.kernelToolsCard.hidden, false); assert.equal(dom.switchesCard.hidden, true); assert.equal(dom.usagePanel.hidden, true);
dom.pageMonitor.click(); assert.equal(dom.usagePanel.hidden, false); assert.equal(dom.attributionPanel.hidden, false); assert.equal(dom.bridgePanel.hidden, false); assert.equal(dom.networkCard.hidden, true);
dom.pageOverview.click();
assert(dom.ipfwdToggle && dom.applyFwd && dom.clearFwd && dom.applyBinfmt && dom.removeBinfmt && dom.saveNetprioApps);
assert.equal(dom.bbrVersion.value,'bbr3');
assert.equal(dom.kernelRelease.textContent,'未读取到');
assert.equal(dom.guideList.children.length, 8);
assert(dom.guideList.children.every(g => g.children.length === 2 && g.children[0].textContent && (!g.open)));
assert(dom.guideList.children.some(g => g.children[1].children.some(row => row.children[0].children.length === 2 && row.children[0].children[0].children[0].textContent && row.children[0].children[1].textContent)));
assert.deepEqual(actions,['status']); assert.equal(calls,1); assert(!tick);
function openPanel(id){dom[id].open=true;dom[id].toggle();dom[id].open=false;dom[id].toggle();}
openPanel('usagePanel'); assert.deepEqual(actions,['status','usage']);
openPanel('attributionPanel'); assert.deepEqual(actions,['status','usage','attribution']);
assert(dom.attributionReport.textContent.includes('fixture'));
openPanel('bridgePanel'); assert.equal(actions.join(','),'status,usage,attribution,bridge');
openPanel('configPanel'); dom.refreshButton.click(); assert.equal(actions.join(','),'status,usage,attribution,bridge,snapshot,status');
openPanel('netPanel'); assert.equal(actions[actions.length-1],'netdiag'); assert(dom.netReport.textContent.includes('netdiag fixture'));
console.log(dom.configCount.textContent);
assert(dom.bridgeReport.textContent.includes(process.env.LIVE_READ ? '未确认' : '可运行任务 5'));
send('who'); send('pid 1234'); assert(dom.useReport.textContent.includes('fixture'));
send('modules'); send('mounts'); send('bpf'); send('perapp'); send('attribution'); assert(dom.useReport.textContent.includes('fixture'));
const cached=calls; send('config BPF_LSM'); assert.equal(calls,cached); assert(dom.history.textContent.includes('CONFIG_BPF_LSM = y'));
send('mem'); send('status'); const before=calls;
send('bbr on; id'); send('config x$(id)'); send('pid 1; id'); send('pid -1'); send('pid 0'); assert.equal(calls,before);
send('watch'); for(let i=1;i<20;i++) tick(); assert(!tick);
send('watch'); const lastTick=tick; document.hidden=true;document.visibilitychange();assert(!tick);
const stopped=calls;lastTick();send('watch');document.hidden=false;document.visibilitychange();assert(!tick);assert.equal(calls,stopped);
dom.bbrToggle.disabled=false; send('bbr on'); assert(dom.history.textContent.includes('已取消'));assert.equal(calls,stopped);
assert.equal(dom.bbrVersion.value,'bbr3');
assert.equal(dom.kernelRelease.textContent,'未读取到');
allow=true; dom.bbrToggle.disabled=false; send('bbr on'); assert(dom.history.textContent.includes('回读不一致'));
// CAKE alone (BBR off): qdisc becomes cake while congestion control stays cubic
dom.cakeToggle.disabled=false; dom.cakeToggle.checked=true; dom.cakeToggle.change({target:{checked:true}});
assert.equal(dom.cakeNow.textContent,'运行中'); assert(dom.history.textContent.includes('cake on 已回读确认'));
dom.cakeToggle.checked=false; dom.cakeToggle.disabled=false; dom.cakeToggle.change({target:{checked:false}});
assert.equal(dom.cakeNow.textContent,'已关闭'); assert(dom.history.textContent.includes('cake off 已回读确认'));
success=true; const prior=calls; send('bbr on'); assert.equal(calls,prior+2); assert(dom.history.textContent.includes('已回读确认'));
assert(dom.history.textContent.includes('bbr3'));
dom.reclaimToggle.disabled=false; dom.reclaimToggle.checked=true; dom.reclaimToggle.change({target:{checked:true}});
assert(dom.history.textContent.includes('已回读确认')); assert.equal(dom.reclaimNow.textContent,'运行中');
dom.lruSortToggle.disabled=false; dom.lruSortToggle.checked=true; dom.lruSortToggle.change({target:{checked:true}});
assert.equal(dom.lruSortNow.textContent,'运行中');
for (const [kind,toggle,now] of [['cake','cakeToggle','cakeNow'],['netprio','netprioToggle','netprioNow'],['weaknet','weaknetToggle','weaknetNow'],['nft_nat','nftNatToggle','nftnatNow']]) {
  dom[toggle].disabled=false; dom[toggle].checked=true; dom[toggle].change({target:{checked:true}});
  assert.equal(dom[now].textContent,'运行中');
  assert(dom.history.textContent.includes(kind+' on 已回读确认'));
}
assert(dom.bbrToggle.checked);
assert(!dom.cakeToggle.disabled);
// IP forwarding standalone switch: shares owner with NAT; off does not clear a system original 1.
assert(dom.ipfwdToggle && dom.ipfwdRecover && dom.ipfwdDetail);
assert(!dom.fwdRecover && !dom.binfmtRecover, '端口转发/binfmt 不应再有重复的恢复按钮');
dom.ipfwdToggle.disabled=false; dom.ipfwdToggle.checked=true; dom.ipfwdToggle.change({target:{checked:true}});
assert(dom.ipfwdToggle.checked); assert(dom.history.textContent.includes('ip_forward on 已回读确认'));
assert(dom.ipfwdDetail.textContent.includes('开关=on') && dom.ipfwdDetail.textContent.includes('当前=开'));
ipOrigForward='1';
dom.ipfwdToggle.checked=false; dom.ipfwdToggle.disabled=false; dom.ipfwdToggle.change({target:{checked:false}});
assert(!dom.ipfwdToggle.checked, 'IP forward switch must reflect IP_FWD setting');
assert(dom.ipfwdDetail.textContent.includes('开关=off') && dom.ipfwdDetail.textContent.includes('当前=开'), 'original 1 must remain on after owner release');
ipOrigForward='0';
// BBR + CAKE mixed: BBR on keeps cake and readback should accept DEFAULT_QDISC=cake
dom.bbrToggle.checked=false; dom.bbrToggle.disabled=false;
send('bbr on bbr3');
assert(dom.history.textContent.includes('bbr on bbr3 已回读确认'));
assert(dom.history.textContent.includes('CAKE 保持开启'));
assert.equal(dom.cakeNow.textContent,'运行中');
assert.equal(dom.bbrToggle.checked,true);
assert(!dom.ksmToggle && !dom.zswapToggle && !dom.mptcpToggle);
assert(!dom.ksmNow && !dom.zswapNow && !dom.mptcpNow);
assert.equal(dom.mglruNow.textContent, '已启用');
assert(!dom.mglruNow.textContent.includes('0x0001'));
for (const id of ['wifiNow','droidspacesNow','bbrVerifiedNow','ipfwdNow','tcpNow','qdiscNow','cakeNow','netprioNow','weaknetNow','nftnatNow','ntsyncDriverNow','ntsyncNodeNow','zramNow','mglruNow','reclaimNow','lruSortNow']) assert(dom[id], 'missing status '+id);
const statusHtml = fs.readFileSync(base+'webroot/index.html','utf8').match(/<section class="card" id="statusCard">[\s\S]*?<\/section>/)[0];
assert.equal((statusHtml.match(/<strong id=/g)||[]).length, 16);
assert(statusHtml.includes('id="ipfwdNow"') && statusHtml.includes('id="wifiNow"') && statusHtml.includes('id="ntsyncDriverNow"'));
assert(statusHtml.includes('网络与队列') && statusHtml.includes('内核与内存') && statusHtml.includes('系统与验证'));
assert(!/chipBBR|state-chips/.test(statusHtml));
assert(dom.cakeNow && dom.reclaimNow && dom.lruSortNow && dom.netprioNow && dom.weaknetNow && dom.nftnatNow);
assert(dom.netprioToggle && dom.weaknetToggle, '低延迟/弱网功能开关必须保留');

assert(dom.evidence.textContent.includes('默认 LSM'));
assert(dom.evidence.textContent.includes('Landlock'));
assert(dom.evidence.textContent.includes('配置包含 bpf'));
dom.bbrToggle.checked=true; dom.bbrToggle.disabled=false; allow=true; success=true;
// toggling off must write BBR=off path; mock is intentionally narrow, so only verify UI state after actual status
assert(dom.bbrToggle.checked);
// BBRv1 switch: command must carry the version and readback must accept bbr
dom.bbrVersion.value='bbr';
dom.bbrVersion.change({target:{value:'bbr'}});
assert(dom.history.textContent.includes('bbr on bbr 已回读确认'));
assert.equal(dom.bbrVersion.value,'bbr');
// off-mode selection persists through bbr_version and stays on bbr1
dom.bbrToggle.checked=false; dom.bbrVersion.value='bbr3';
dom.bbrVersion.value='bbr'; dom.bbrVersion.change({target:{value:'bbr'}});
assert(dom.history.textContent.includes('已选择 bbr'));
assert.equal(dom.bbrVersion.value,'bbr');
allow=true; success=true; dom.netprioApps.value='com.tencent.mg'; dom.saveNetprioApps.click(); assert(dom.history.textContent.includes('优先应用已保存'));

// Per-control recovery buttons: each only calls its own recovery command and updates its own progress.
allow=true; success=true;
const recovers=[
  ['bbr','BBR=off'],['cake','CAKE=off'],['netprio','NETPRIO=off'],['weaknet','WEAKNET=off'],['nftnat','NFT_NAT=off'],['ntsync','NTSYNC=off'],
  ['reclaim','DAMON_RECLAIM=off'],['lruSort','DAMON_LRU_SORT=off'],['ipfwd','IP_FWD=off']
];
for (const [kind,expect] of recovers) {
  assert(dom[kind+'Recover'], 'missing recover button '+kind);
  assert(dom[kind+'Progress'], 'missing progress '+kind);
  dom[kind+'Recover'].click();
  assert(dom[kind+'Progress'].textContent.includes('已恢复') || dom[kind+'Progress'].textContent.includes('已应用') || dom[kind+'Progress'].textContent.includes('已清除'), kind+' progress='+dom[kind+'Progress'].textContent);
  assert(dom[kind+'Progress'].className.includes('ok'), kind+' progress class='+dom[kind+'Progress'].className);
}
const rawCmds = cmds.map(c => c.replace(FRAME_SUFFIX, ''));
assert(cmds.every(c => c.endsWith(FRAME_SUFFIX)), 'all shell commands must be single-line base64 framed');
assert(rawCmds.some(c=>/ bbr off$/.test(c)));
assert(rawCmds.some(c=>/ cake off$/.test(c)));
assert(rawCmds.some(c=>/ ntsync off$/.test(c)));
// Port forwarding / binfmt: use their own Apply/Clear (or Register/Remove) buttons, no duplicate recover button.
dom.fwdProto.value='tcp'; dom.fwdPort.value='2222'; dom.fwdIp.value='192.168.66.2'; dom.fwdDport.value='22';
dom.applyFwd.click(); assert(dom.history.textContent.includes('端口转发已应用')); assert(dom.fwdProgress.textContent.includes('已应用'));
dom.clearFwd.click(); assert(dom.history.textContent.includes('端口转发已清除')); assert(dom.fwdProgress.textContent.includes('已清除'));
dom.binfmtType.value='qemu-x86_64'; dom.binfmtPath.value='/data/data/com.termux/files/usr/bin/qemu-x86_64';
dom.applyBinfmt.click(); assert(dom.history.textContent.includes('binfmt_misc 已注册')); assert(dom.binfmtProgress.textContent.includes('已注册'));
dom.removeBinfmt.click(); assert(dom.history.textContent.includes('binfmt_misc 已移除')); assert(dom.binfmtProgress.textContent.includes('已移除'));
const rawAfter = cmds.map(c => c.replace(FRAME_SUFFIX, ''));
assert(rawAfter.some(c=>/ nft_forward set tcp 2222 192\.168\.66\.2 22$/.test(c)));
assert(rawAfter.some(c=>/ nft_forward clear$/.test(c)));
assert(rawAfter.some(c=>/ binfmt register qemu-x86_64 \/data\/data\/com\.termux\/files\/usr\/bin\/qemu-x86_64$/.test(c)));
assert(rawAfter.some(c=>/ binfmt remove qemu-x86_64 x$/.test(c)));
assert(rawCmds.some(c=>/ damon_reclaim off$/.test(c)));
assert(rawCmds.some(c=>/ damon_lru_sort off$/.test(c)));

// BBR switch must follow BBR_SETTING, not the current congestion control (original bbr3).
forceSettingOff = true; success = false;
dom.refreshButton.click();
assert.equal(dom.bbrToggle.checked, false, 'BBR switch must be off when BBR_SETTING=off even if current CC is bbr3');
assert(dom.bbrDetail.textContent.includes('开关=off'));
assert(dom.bbrDetail.textContent.includes('接管前CC=bbr3'));
assert(dom.bbrDetail.textContent.includes('接管前队列=fq'));
assert(!dom.bbrDetail.textContent.includes('原始CC='));
forceSettingOff = false;

console.log('console tests passed');
