'use strict';
let agyLimits=[],agyPending=true;
const percentLeft=n=>n>0&&n<1?'<1%':n>99&&n<100?'>99%':Math.round(n)+'%';
const quotaMode=p=>p.source===2 && p.format===0;
function bucket(group,hours){
  const now=Date.now()/1000;
  return (group>=2?agyLimits:feed.quotas||[]).find(x=>x.group===group&&x.hours===hours&&x.reset>now);
}
function highlight(p,i){
  const group=i<2?i:p.group;
  const window=p.range===0?168:5;
  return bucket(group,window)||bucket(group,window===168?5:168);
}
function resetTime(q){
  if(!q)return '—';
  let minutes=Math.max(1,Math.ceil((q.reset-Date.now()/1000)/60));
  const d=Math.floor(minutes/1440),h=Math.floor(minutes%1440/60),m=minutes%60;
  return d?d+tr('d ','일 ')+h+tr('h','시간'):(h?h+tr('h ','시간 '):'')+m+tr('m','분');
}
function limitName(g){
  return ['Codex','Claude Code','Gemini','Claude / GPT'][g];
}
function quotaDetail(p,index,card,model){
  const group=index<2?index:p.group;
  const grid=card.querySelector('.values');
  card.querySelector('.summary span').textContent=index===2?(group===2?'Antigravity · Gemini':'Antigravity · Claude / GPT'):limitName(group);

  grid.innerHTML='';
  for(const hours of [168,5]){
    const q=bucket(group,hours);
    const label=hours===168?tr('Weekly','주간'):tr('5 hours','5시간');
    grid.innerHTML+='<div><b>'+escapeHTML(q?percentLeft(q.left):'—')+'</b><small>'+label+' '+tr('left','잔여')+'</small></div>';
  }
  if(!bucket(group,168)&&!bucket(group,5)&&!model.missing){
    grid.innerHTML='<div>'+dual(model.spent,p)+'<small>'+tr('Spent','사용액')+'</small></div><div>'+dual(model.left,p)+'<small>'+tr('Left','잔액')+'</small></div>';
  }else if(!bucket(group,168)&&!bucket(group,5)){
    grid.innerHTML='<button class="empty">'+(index===2&&agyPending?tr('Refreshing…','확인 중…'):tr('No data · Details ↗','기록 없음 · 자세히 ↗'))+'</button>';
    grid.querySelector('.empty').onclick=openLimits;
  }else{
    grid.onclick=openLimits;
    grid.classList.add('inspect');
    if(!model.missing){
      const foot=document.createElement('div');
      foot.className='estimate';
      foot.textContent=tr('Est. ','추정 ')+money(model.spent,p)+' · '+dollars(model.spent);
      grid.append(foot);
    }
  }
}
function openLimits(){if(mode!=='settings')settings();tab=2;renderPage(true)}
function quotaGrid(){
  const title=['Codex','Claude Code','Antigravity · Gemini','Antigravity · Claude / GPT'];
  return draft.order.flatMap(i=>i===2?[2,3]:[i]).map(g=>{
    const name=title[g];
    const q=[bucket(g,168),bucket(g,5)];
    let panel='<div class="quota"><div class="qname"><i style="background:'+tones[Math.min(2,g)]+'"></i>'+name+'</div>';
    if(q.some(Boolean)){
      panel+='<div class="qdata">'+q.map((e,j)=>'<div><div class="qnum"><span>'+(j===0?tr('Weekly','주간'):tr('5 hours','5시간'))+'</span><b '+(e&&e.left<10?'class="low"':'')+'>'+escapeHTML(e?percentLeft(e.left):'—')+'</b></div><div class="bar"><i style="width:'+(e?e.left:0)+'%;background:'+(e&&e.left<10?'#ff6477':tones[Math.min(2,g)])+'"></i></div><small>'+(e?resetTime(e)+tr(' to reset',' 후 초기화'):tr('No data','기록 없음'))+'</small></div>').join('')+'</div>';
    }else{
      const messages=[tr('Waiting for a Codex limit update.','Codex 한도 기록을 기다리는 중입니다.'),tr('No data. Check that the Claude Code CLI is installed and signed in.','Claude Code CLI 설치와 로그인을 확인하세요.'),agyPending?tr('Refreshing…','확인 중…'):tr('Open Antigravity and check agy usage.','Antigravity 로그인과 agy usage를 확인하세요.')];
      panel+='<p class="notes">'+messages[Math.min(g,2)]+'</p>';
    }
    return panel+'</div>';
  }).join('');
}
function quotaPage(){
  const pair=(key,choices)=>'<div class="pair">'+choices.map((t,i)=>'<button data-option="'+key+'" data-id="'+i+'" aria-pressed="'+(draft[key]===(key==='group'?i+2:i))+'">'+t+'</button>').join('')+'</div>';
  return '<div class="choices">'+pair('range',[tr('Weekly','주간'),tr('5 hours','5시간')])+pair('group',['Gemini','Claude/GPT'])+'</div><div id="limitGrid">'+quotaGrid()+'</div>';
}
function agy(items){
  agyPending=false;agyLimits=items;
  if(prefs.source===2)dataChanged();
  if(draft?.source===2)updateNumbers();
}
