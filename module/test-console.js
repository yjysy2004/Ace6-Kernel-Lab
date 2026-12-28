// No device writes: only the three literal read actions can run on the host.
const fs = require('fs'), cp = require('child_process'), assert = require('assert');
const base = __dirname + '/ace6_kernel_center/', dom = {};
function elem() { return {value:'', appendChild(){}, addEventListener(k,f){this[k]=f;}}; }
for (const [,id] of fs.readFileSync(base+'webroot/index.html','utf8').matchAll(/id="([^"]+)"/g)) dom[id]=elem();
global.document={getElementById:id=>dom[id], createElement:elem, addEventListener(){}};
let calls=0, tick, allow=false, success=false;
global.setInterval=f=>{tick=f;return 1;}; global.clearInterval=()=>tick=null;
global.window={addEventListener(){},confirm:()=>allow,alert(){},ksu:{exec(cmd){
  calls++;
  if (allow && cmd.endsWith(' bbr on')) return 'BBR=on';
  const match=cmd.match(/^sh \/data\/adb\/modules\/ace6_kernel_center\/scripts\/control.sh (snapshot|metrics|status) \| base64 \| tr -d '\\r\\n'$/);
  assert(match);
  const action=match[1];
  let data={snapshot:'CONFIG_BPF_LSM=y\nIKCFG_DONE=yes\nSNAPSHOT_END=yes\n',metrics:'MEMAVAILABLE=40\nSAMPLE_END=yes\n',status:'TCP_CONGESTION=cubic\nDEFAULT_QDISC=fq\nNTSYNC_SETTING=\n'}[action];
  if (process.env.LIVE_READ && !allow) data=cp.execFileSync('sh',[base+'scripts/control.sh',action]);
  if (success && action==='status') data='TCP_CONGESTION=bbr\nDEFAULT_QDISC=fq\nBBR_SETTING=on\nNTSYNC_SETTING=\n';
  return Buffer.from(data).toString('base64');
}}};
require(base+'webroot/app.js');
function send(x){dom.command.value=x; dom.consoleForm.submit({preventDefault(){}});}
console.log(dom.configCount.textContent);
send('config BPF_LSM'); assert(dom.history.textContent.includes('CONFIG_BPF_LSM = y'));
send('mem'); send('status'); const before=calls;
send('bbr on; id'); send('config x$(id)'); assert.equal(calls,before);
send('watch'); for(let i=1;i<20;i++) tick(); assert(!tick);
dom.bbrToggle.disabled=false; send('bbr on'); assert(dom.history.textContent.includes('已取消'));
allow=true; dom.bbrToggle.disabled=false; send('bbr on'); assert(dom.history.textContent.includes('回读不一致'));
success=true; send('bbr on'); assert(dom.history.textContent.includes('已回读确认'));
console.log('console tests passed');
