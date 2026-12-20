'use strict';
const $=id=>document.getElementById(id);
const send=(op,data={})=>window.webkit?.messageHandlers?.dot?.postMessage({op,...data});
const tr=(en,ko)=>korean?ko:en;
const clamp=v=>Math.min(1,Math.max(0,v));
const smooth=v=>clamp(v)**2*(3-2*clamp(v));
const ease=t=>1-Math.pow(1-t,3.6);
const spring=t=>1-Math.pow(1-t,3.5)*Math.cos(t*5);
let prefs=initial(),draft,feed={rows:[],time:'',failed:0};
let mode='dot', row=-1, pinned=false, tab=0, editor=0, korean=false, reduce=false, inPreview=false;
let insideWidget=false, exitTask, peekTask, enterTask, freezeUntil=0;
const pin='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M7 3H17Q19 3 18 5L16 7V12L19 15V16H5V15L8 12V7L6 5Q5 3 7 3Z"/><path d="M12 16V22"/></svg>';
// Keep these in sync with Island's native hit areas.
const railHeight=84, slot=76, cardHeight=112, middleRing=200;
let railWidth=264, notchWidth=185, headerHeight=32, hasCamera=true;
const glide=t=>1-(1-t)**2.65*Math.cos(t*2.05);
const curves={};
const v={width:notchWidth,height:7,flare:0,radius:7,icon:0,dot:1,settings:0,gear:0,extend:0,marker:middleRing,details:0,fill0:0,fill1:0,fill2:0,shift0:0,shift1:0,shift2:0};
let raf=0;
let cards=[],railValues=[],validUntil=0;
const dotDwell=160, ringDwell=65;
let lastRings='';
function updateRingTargets(){
  // Measure untransformed rings relative to the bottom centre of the camera.
  const rings=[...document.querySelectorAll('#rail .gauge')].map(g=>{
    const button=g.closest('.ring');
    const radius=g.offsetWidth/2;
    return [$('rail').offsetLeft+button.offsetLeft+g.offsetLeft+radius-200,
            button.offsetTop+g.offsetTop+radius,radius];
  });
  const key=JSON.stringify(rings);
  if(key!==lastRings){lastRings=key;send('rings',{rings})}
}
function prepare(){
  const models=summarize(prefs,feed).models;
  const quota=quotaMode(prefs);
  railValues=models.map((m,i)=>{
    const q=quota?highlight(prefs,i):null;
    const value=quota ? (q?percentLeft(q.left):'—') : m.missing?'—':[percent(m.fraction),money(m.spent,prefs,true),compact(m.n)][prefs.format];
    const sub=quota && q?(q.hours===168?tr('Weekly','주간'):tr('5 hours','5시간')):!m.missing && prefs.format===1?dollars(m.spent):'';
    const btn=$('r'+i),caption=$('cap'+i);
    btn.setAttribute('aria-label',m.name+' '+value+' '+sub);
    const html=escapeHTML(value)+(sub?'<small>'+escapeHTML(sub)+'</small>':'');
    if(caption.innerHTML!==html)caption.innerHTML=html;
    return quota?(q?.left||0)/100:clamp(m.fraction);
  });
  updateRingTargets();
  const now=Date.now();
  validUntil=Math.min(Infinity,...[...(feed.quotas||[]),...agyLimits].map(q=>q.reset*1000).filter(t=>t>now));
  cards=models.map((item,i)=>{
    const card=document.createElement('div');
    card.className='face';
    card.innerHTML='<div class="summary"><span>'+escapeHTML(item.name)+'</span><button class="pin">'+pin+'</button></div><div class="values"></div>';
    card.style.setProperty('--tone',tones[i]);
    card.querySelector('.pin').onclick=e=>{e.stopPropagation();showDetail(i,true)};
    if(quota)quotaDetail(prefs,i,card,item);
    else{
      const grid=card.querySelector('.values');
      for(const [amount,label] of [[item.spent,tr('Spent','사용액')],[item.left,tr('Left','잔액')]]){
        const str=item.missing?'—':money(amount);
        const usd=item.missing?'':dollars(amount);
        grid.innerHTML+='<div><b>'+escapeHTML(str)+'</b><em>'+escapeHTML(usd)+'</em><small>'+label+'</small></div>';
      }
    }
    const title=card.querySelector('.summary span');
    if(title.textContent.length>25 && !quota)title.classList.add('long');
    for(const value of card.querySelectorAll('.values b')){
      if(value.textContent.length>7)value.style.fontSize=Math.min(15,138/value.textContent.length)+'px';
    }
    return card;
  });
}
function dataChanged(){
  prepare();
  if(mode==='rail')renderRail();
}
let compositorEnabled=false, motionQueued=false, layerAnimations=new Map();
const paintOnlyCurve=name=>name.startsWith('fill');
function snap(key,amount){
  delete curves[key];
  v[key]=amount;
  if(!paintOnlyCurve(key))queueMotion();
}

function valueAt(animation,now){
  const t=clamp((now-animation.start)/animation.duration);
  return t===1?animation.to:animation.from+(animation.to-animation.from)*animation.curve(t);
}
function animate(name,to,duration,delay=0,curve=ease) {
  const now=performance.now(), current=curves[name];
  if(!reduce && current?.to===to)return;
  if(compositorEnabled && current)v[name]=valueAt(current,now);
  if(reduce || v[name]===to){v[name]=to;delete curves[name]}
  else curves[name]={from:v[name],to,start:now+delay,duration,curve};
  if(!paintOnlyCurve(name))queueMotion();
  schedule();
}
function schedule(){if(!raf)raf=requestAnimationFrame(step)}
function step(now){
  raf=0;
  for(const name in curves){
    const a=curves[name];
    v[name]=valueAt(a,now);
    if(now>=a.start+a.duration)delete curves[name];
  }
  draw();
  if(Object.keys(curves).length)schedule();
}
function cardFrame(values=v){
  return {a:values.height,d:Math.min(cardHeight,Math.max(0,values.extend))};
}

function rectangle(x,y,w,h){
  return {transform:'translate('+x+'px,'+y+'px) scale('+(w/100)+','+(h/100)+')'};
}
function motionStyles(values){
  const frame=cardFrame(values);
  const h=headerHeight+frame.a+frame.d;
  const left=200-values.width/2, right=400-left;
  const flare=Math.min(values.flare,left,h/2), radius=Math.min(values.radius,h-flare);
  const growth=clamp(values.height/railHeight);
  const progress=frame.d/cardHeight;
  const reveal=smooth((progress-.48)/.42)*smooth((growth-.55)/.43)*values.details;
  const corner={opacity:values.gear*smooth((growth-.52)/.46),transform:'scale('+(.8+values.gear*.2)+')'};
  // The outline is six small, static layers. Changing their transforms
  // keeps the curves sharp and avoids repainting an SVG path on each frame.
  const styles={
    liquid:{opacity:hasCamera?smooth(growth*9):1},
    surface:rectangle(left,0,right-left,h-radius+.35),
    base:rectangle(left+radius-.35,h-radius,right-left-2*radius+.7,radius),
    topLeft:rectangle(left-flare,0,flare+.35,flare),
    topRight:rectangle(right-.35,0,flare+.35,flare),
    bottomLeft:rectangle(left,h-radius,radius,radius),
    bottomRight:rectangle(right-radius,h-radius,radius,radius),
    dot:{opacity:hasCamera?0:values.dot,transform:'scale('+(.65+values.dot*.35)+')'},
    rail:{opacity:values.icon*smooth((growth-.45)/.52)},
    collapse:corner,gear:corner,
    detail:{opacity:reveal,transform:'translateY('+(frame.a-railHeight)+'px) scale('+progress+')'},
    marker:{opacity:row<0?0:reveal,transform:'translateX('+((row<0?values.marker:values.marker+values['shift'+row])-14)+'px)'},
    sheet:{opacity:values.settings,transform:'translateY('+((values.settings-1)*11)+'px) scale('+(.96+.04*values.settings)+')'}
  };
  for(const [pos,i] of prefs.order.entries()){
    const q=smooth((values.icon-(pos===1?0:.09))/.91);
    styles['r'+i]={opacity:q,transform:'translateX('+((1-q)*(1-pos)*34+values['shift'+i])+'px) scale('+(.55+.45*q)+')'};
  }
  return styles;
}

function queueMotion(){
  if(!compositorEnabled || motionQueued)return;
  motionQueued=true;
  queueMicrotask(()=>{
    motionQueued=false;
    playMotion();
  });
}
function playMotion(){
  // Rebuild only after a new target, even during a rapid reversal.
  // Use the same clock and curves as draw() for the underlying CSS values.
  layerAnimations.forEach(animation=>animation.cancel());
  layerAnimations=new Map();
  if(reduce){draw();return}
  const changed=Object.keys(curves).filter(name=>!paintOnlyCurve(name));
  const start=performance.now();
  const end=Math.max(start,...changed.map(name=>curves[name].start+curves[name].duration));
  const duration=end-start;
  if(duration<=0){draw();return}
  const count=Math.ceil(duration/(1000/120));
  const tracks={};
  for(let i=0;i<=count;i++){
    const offset=i/count, values={...v};
    for(const name of changed)values[name]=valueAt(curves[name],start+offset*duration);
    for(const [id,frame] of Object.entries(motionStyles(values))){
      (tracks[id]??=[]).push({...frame,offset});
    }
  }
  const batch=new Map();
  for(const [id,frames] of Object.entries(tracks)){
    if(held?.active && id==='r'+held.id)continue;
    // Static elements keep their underlying styles. In particular the
    // settings sheet should not gain a layer every time a ring moves.
    const first=frames[0];
    if(frames.every(frame=>frame.transform===first.transform && frame.opacity===first.opacity))continue;
    const animation=$(id).animate(frames,{duration,fill:'both'});
    animation.startTime=start;
    batch.set(id,animation);
  }
  layerAnimations=batch;
  if(batch.size)batch.values().next().value.onfinish=()=>{
    if(layerAnimations!==batch)return;
    // Commit the last frame before releasing compositor ownership.
    for(const name of changed){
      const a=curves[name];
      if(a && a.start+a.duration<=end){v[name]=a.to;delete curves[name]}
    }
    layerAnimations=new Map();
    draw();
    batch.forEach(animation=>animation.cancel());
  };
}
const lastMotionStyles={};
function draw(){
  for(const [id,style] of Object.entries(motionStyles(v))){
    if(layerAnimations.has(id))continue;
    const node=$(id);
    const last=lastMotionStyles[id];
    for(const [property,value] of Object.entries(style)){
      if(value!==last?.[property])node.style[property]=value;
    }
    lastMotionStyles[id]=style;
  }
  for(let i=0;i<3;i++){
    const arc=$('arc'+i), offset=String(126*(1-clamp(v['fill'+i])));
    if(arc.getAttribute('stroke-dashoffset')!==offset)arc.setAttribute('stroke-dashoffset',offset);
    arc.style.visibility=v['fill'+i]<.001?'hidden':'visible';
  }
  if(row>=0)$('marker').style.backgroundColor=tones[row];
  // Crossfade the previous card as the marker travels to the new service.
  const current=$('detail').firstElementChild, previous=current?.nextElementSibling;
  if(previous){
    const move=curves.marker;
    const t=move?clamp((v.marker-move.from)/(move.to-move.from)):1;
    previous.style.opacity=1-smooth(t/.46);
    current.style.opacity=smooth((t-.24)/.53);
    if(t>=.77)previous.remove();
  }
}
function bridge(){
  for(const [id,on] of Object.entries({dot:mode==='dot'&&!hasCamera,collapse:mode==='rail',rail:mode==='rail',detail:mode==='rail'&&row>=0,gear:mode==='rail',sheet:mode==='settings'})){
    $(id).style.pointerEvents=on?'auto':'none';
    $(id).inert=!on;
  }
  send('layout',{mode,row:prefs.order.indexOf(row),pinned});
}
function dimensions(){
  if(mode==='dot')return hasCamera?[notchWidth,0,5,10]:[notchWidth,7-headerHeight,0,7];
  return mode==='settings'?[342,448,8,24]:[railWidth,railHeight,8,20];
}
function transition(to){
  if(held)endPress(held.x,true);
  clearTimeout(enterTask);clearTimeout(exitTask);clearTimeout(peekTask);peekTask=null;
  const was=mode;mode=to;
  const small=to==='dot',setting=to==='settings',rings=to==='rail';
  const out=small?285:setting?300:255;
  const size=dimensions();
  ['width','height','flare','radius'].forEach((key,k)=>animate(key,size[k],out,0,small?t=>smooth(1-(1-t)**1.65):spring));
  animate('dot',+small,small?115:45,small?120:0);
  animate('settings',+setting,setting?164:78,setting?88:0);
  animate('icon',+rings,rings?180:90,rings?32:0,smooth);
  animate('gear',+rings,rings?195:70,was==='dot'?76:0);
  if(!rings){
    animate('extend',0,setting?112:105);
    animate('details',0,65);
    if(small){row=-1;pinned=false;freezeUntil=performance.now()+170}
  }else if(row!==-1&&pinned){
    unfoldCard();
  }
  if(rings){if(Date.now()>=validUntil)prepare();renderRail(true)}
  bridge();
}
function openRail(){
  if(mode!=='dot')return;
  row=-1;pinned=false;freezeUntil=performance.now()+(reduce?0:180);
  transition('rail');
}
function unfoldCard(){
  animate('extend',cardHeight,300,0,glide);
  animate('details',1,145);
}
function fold(){
  if(mode==='dot')return;
  if(mode==='settings'){draft=null;document.activeElement?.blur();send('watch',{enabled:prefs.source===2})}
  transition('dot');
}
// AppKit sends physical slots. Keep cards, rates, gauges and the pinned
// selection keyed by the provider ID, even while a drag is in progress.
let held=null;
const holdTime=350;
function mountOrder(){
  $('rail').replaceChildren(...prefs.order.map(id=>$('r'+id)));
}
function beginPress(pos,x){
  if(pos===-1){press(-1);return}
  if(mode!=='rail'||held||prefs.order[pos]===undefined)return;
  clearTimeout(peekTask);clearTimeout(exitTask);
  const id=prefs.order[pos];
  if(!pinned && row!==id)showDetail(id);
  held={id,pos,x,startX:x,start:performance.now(),active:false,target:pos,order:prefs.order};
  held.timer=setTimeout(lift,holdTime);
}
function lift(){
  if(!held||held.active||mode!=='rail')return;
  held.active=true;
  $('rail').classList.add('sorting');
  $('r'+held.id).classList.add('lifted');
  snap('shift'+held.id,v['shift'+held.id]);
  movePress(held.x);
}
function movePress(x){
  if(!held)return;
  const g=held;
  g.x=x;
  if(!g.active)return;
  const center=Math.min(2*slot,Math.max(0,g.pos*slot+x-g.startX));
  v['shift'+g.id]=center-g.pos*slot;
  const target=Math.round(center/slot);
  if(target!==g.target && Math.abs(center-g.target*slot)>=slot/2+4){
    g.target=target;
    g.order=prefs.order.slice();
    g.order.splice(g.pos,1);
    g.order.splice(target,0,g.id);
    for(const id of g.order){
      if(id!==g.id)animate('shift'+id,(g.order.indexOf(id)-prefs.order.indexOf(id))*slot,155);
    }
  }
  schedule();
}
function endPress(x,cancel=false){
  const g=held;
  if(!g)return;
  clearTimeout(g.timer);
  if(!cancel&&!g.active&&performance.now()-g.start>=holdTime)lift();
  if(!g.active){
    held=null;
    if(!cancel&&Math.abs(x-g.startX)<slot/2)press(g.pos);
    return;
  }
  if(!cancel)movePress(x);
  held=null;
  $('rail').classList.remove('sorting');
  $('r'+g.id).classList.remove('lifted');
  const before=prefs.order,after=cancel?before:g.order;
  const changed=after.some((id,i)=>id!==before[i]);
  // Rebase each translation to the new DOM position so release never jumps.
  for(const id of after){
    const key='shift'+id;
    snap(key,v[key]+(before.indexOf(id)-after.indexOf(id))*slot);
    animate(key,0,180);
  }
  if(changed){
    prefs.order=after;
    mountOrder();
    if(row>=0)snap('marker',middleRing+(after.indexOf(row)-1)*slot);
    updateRingTargets();
    send('save',{prefs});
    bridge();
  }
  draw();
}
function press(i){
  if(mode==='dot' && i===-1){openRail();return}
  if(mode==='rail'&&i>=0&&i<3)showDetail(prefs.order[i],true);
}
function showDetail(i,lock=false){
  clearTimeout(peekTask);peekTask=null;clearTimeout(exitTask);
  if(mode!=='rail'||i<0||i>2)return;
  const same=row===i;
  const opening=row<0;
  if(Date.now()>=validUntil)prepare();
  pinned=lock?(same?!pinned:true):false;
  row=i;
  const target=middleRing+(prefs.order.indexOf(i)-1)*slot;
  // Press and hover share the same motion. Pinning mid-flight must not
  // restart the animation or jump to its last frame.
  if(opening){
    snap('marker',target);
    unfoldCard();
  }else if(!same){
    animate('marker',target,Math.abs(target-v.marker)>slot?250:210,0,smooth);
  }
  fillDetail(!same && !opening && !!curves.marker);
  draw();
  bridge();
}
function fillDetail(moving=false){
  for(let i=0;i<3;i++)$('r'+i).classList.toggle('selected',row===i);
  if(row<0)return;
  const e=$('detail');
  const next=cards[row], old=e.firstElementChild;
  if(old!==next){
    const outgoing=old?.nextElementSibling && +old.style.opacity<.5 ? old.nextElementSibling : old;
    next.inert=false;
    next.style.opacity=1;
    e.replaceChildren(next);
    if(moving && outgoing && outgoing!==next){
      outgoing.inert=true;
      e.append(outgoing);
    }
  }
  const pinButton=next.querySelector('.pin');
  pinButton.classList.toggle('on',pinned);
  pinButton.setAttribute('aria-label',pinned?tr('Unpin','고정 해제'):tr('Pin','고정'));
}
function renderRail(enter=false){
  railValues.forEach((amount,i)=>{
    if(enter)snap('fill'+i,0);
    animate('fill'+i,amount,enter?210:135,enter?16+8*i:0);
  });
  fillDetail();
}
function settings(){
  if(mode==='settings'){closeSettings();return}
  $('save').disabled=false;draft=clone(prefs);editor=row<0?prefs.order[0]:row;tab=0;
  if(!pinned)row=-1;
  renderPage(true);transition('settings');
  send('watch',{enabled:draft.source===2});
}
function closeSettings(save=false){
  if(mode!=='settings')return;
  if(save){
    if($('page').querySelector('input:invalid'))return;
    prefs=loadPrefs(draft);prepare();send('save',{prefs});
  }
  draft=null;document.activeElement?.blur();
  send('watch',{enabled:prefs.source===2});
  freezeUntil=performance.now()+128;
  if(!pinned)row=-1;
  transition('rail');
  if(!pinned&&!insideWidget)exitTask=setTimeout(()=>{if(mode==='rail'&&!pinned)fold()},1600);
}
// AppKit reports changes in the fixed hit areas. The animated WebKit
// buttons can move under a stationary cursor, so they only handle presses.
function pointer(inside,index=-1){
  const entered=inside&&!insideWidget;
  insideWidget=inside;
  if(inPreview||held)return;
  const id=prefs.order[index];
  clearTimeout(exitTask);clearTimeout(enterTask);clearTimeout(peekTask);peekTask=null;
  if(!inside){
    if(mode==='rail'&&!pinned)exitTask=setTimeout(()=>{
      if(!insideWidget&&mode==='rail'&&!pinned)fold();
    },410);
  }else if(mode==='dot'&&entered){
    enterTask=setTimeout(()=>{if(insideWidget)openRail()},Math.max(dotDwell,freezeUntil-performance.now()));
  }else if(mode==='rail'&&!pinned&&id!==undefined&&id!==row){
    peekTask=setTimeout(()=>{
      peekTask=null;
      if(insideWidget&&mode==='rail'&&!pinned&&!held)showDetail(id);
    },Math.max(ringDwell,freezeUntil-performance.now()));
  }
}
function segment(key,title,choices){
  return '<div class="group"><p>'+title+'</p><div class="segment" style="--selection:'+draft[key]+'">'+choices.map((s,i)=>'<button data-key="'+key+'" data-choice="'+i+'" aria-pressed="'+(draft[key]===i)+'">'+s+'</button>').join('')+'</div></div>';
}
function side(){
  const source=draft.source;
  let body=segment('format',tr('Show on the rings','링에 표시할 정보'),[source===2?tr('Quota left','남은 한도'):tr('Percent','백분율'),tr('₩ and $','원화 · 달러'),tr('Tokens','토큰')])
    +segment('source',tr('Usage data','사용량 데이터'),[tr('Demo','데모'),tr('Manual','직접 입력'),tr('Live feed','실시간')])
    +segment('period',[tr('Demo period','데모 기간'),tr('Usage period','입력 기간'),tr('Usage period','집계 기간')][source],[tr('Today','오늘'),tr('Last 7 days','최근 7일'),tr('Last 30 days','최근 30일')]);
  if(source===0)body+='<p class="notes">'+tr("Sample token usage with 10× example rates. Each ring shows the share of its model’s token budget used.","예시 단가의 10배를 적용한 데모입니다. 링은 모델별 토큰 예산 사용률을 표시합니다.")+'</p>';
  if(source===1)body+='<p class="notes">'+tr('Enter tokens for this period in Token costs → Edit rates and token mix.','토큰 비용 → 단가 및 토큰 비율 편집에서 해당 기간의 사용량을 입력하세요.')+'</p><div class="tools"><button class="tiny" id="enter">'+tr('Enter usage','사용량 입력')+' ↗</button></div>';
  if(source===2)body+='<p class="notes" id="feedStatus"></p><div class="tools"><button class="tiny" id="sync">'+tr('Refresh','새로고침')+' ↻</button><button class="tiny" id="seeLimits">'+tr('Quota details','남은 한도 보기')+' ↗</button></div>';
  return body;
}
function liveNote(){
  if(!$('feedStatus'))return;
  const n=feed.rows.filter(x=>x.age<days[draft.period]).length;
  const status=feed.time? (n?tr('Updated ','업데이트 ')+feed.time:tr('No usage for this period.','해당 기간에 기록이 없습니다.')):tr('Reading local totals…','로컬 사용량 확인 중…');
  $('feedStatus').textContent=tr('Quotas follow account limits. Costs use editable rates. ','한도는 계정 기준이며, 비용은 설정 단가로 추정합니다. ')+status+(feed.failed?tr(' Check files.',' 파일 확인 필요.'):'');
}
function table(){
  const data=summarize(draft,feed);
  function line(m,total){
    const name=total?tr('Total','합계'):'<span style="color:'+tones[m.i]+'">'+logo(m.i)+'</span><em>'+escapeHTML(m.name)+'</em>';
    return '<div class="line '+(total?'total':'')+'"><span>'+name+'</span><span>'+(m.missing?'—':percent(m.fraction))+'</span><span>'+(m.missing?'—':dual(m.spent,draft))+'</span><span>'+(m.missing?'—':dual(m.left,draft))+'</span></div>';
  }
  return '<div class="line head">'+[tr('Service','서비스'),tr('Budget','예산 대비'),tr('Spent','사용액'),tr('Left','잔액')].map(x=>'<span>'+x+'</span>').join('')+'</div>'+draft.order.map(i=>line(data.models[i],false)).join('')+line(data.total,true);
}
function ledger(){
  const models=summarize(draft,feed).models;
  return draft.order.map(i=>models[i]).map(m=>'<div class="ledger"><div class="row"><b>'+escapeHTML(m.name)+'</b>'+(m.missing?tr('No data','기록 없음'):m.n.toLocaleString('en-US')+' '+tr('tokens','토큰'))+'</div>'+[tr('Input','입력'),tr('Cached','캐시'),tr('Output','출력')].map((label,i)=>'<div class="row"><span>'+label+'</span><span>'+[m.input,m.cached,m.output][i].toLocaleString('en-US')+' · '+escapeHTML(money(m.prices[i],draft))+' ($'+Number(m.prices[i].toFixed(5))+tr(') / 1M',') / 100만')+'</span></div>').join('')+'</div>').join('');
}
function fields(){
  const rate=draft.profiles[draft.source][editor];
  const data=summarize(draft,feed);
  function field(k,label,kind='number',min=0,max=1e12,step='any'){
    return '<label class="field">'+label+'<input data-field="'+k+'" type="'+kind+'" value="'+escapeHTML(rate[k])+'" '+(kind==='text'?'maxlength="30" placeholder="'+starters[editor]+'"':'required min="'+min+'" max="'+max+'" step="'+step+'"')+'></label>';
  }
  let html='<select id="which" aria-label="Model">'+draft.order.map((id,i)=>'<option value="'+id+'" '+(id===editor?'selected':'')+'>'+(i+1)+' · '+escapeHTML(data.models[id].name)+'</option>').join('')+'</select><fieldset>';
  if(draft.source===2){
    const available=[...new Set([...feed.rows.filter(x=>x.source===editor).map(x=>x.model),rate.filter])].filter(Boolean);
    html+='<select id="filter" aria-label="Filter"><option value="">'+starters[editor]+' · '+tr('All models','전체 모델')+'</option>'+available.map(name=>'<option '+(rate.filter===name?'selected':'')+'>'+escapeHTML(name)+'</option>').join('')+'</select>';
  }
  html+=field('name',tr('Display name','표시 이름'),'text');
  if(draft.source===1)html+=field('tokens',tr('Tokens used','사용 토큰'),'number',0,1e12,1);
  html+=field('budget',tr('Daily token budget','하루 토큰 예산'),'number',1,1e12,1);
  if(draft.source!==2)html+=field('mix',tr('Output share (%)','출력 비율 (%)'),'number',0,100);
  html+=field('input',tr('Input · $ / 1M','입력 · $ / 100만'));
  if(draft.source===2)html+=field('cached',tr('Cached · $ / 1M','캐시 · $ / 100만'));
  html+=field('output',tr('Output · $ / 1M','출력 · $ / 100만'));
  html+='<label class="field">'+tr('KRW per $1','1달러당 원화')+'<input id="fx" type="number" step="any" min="100" max="10000" placeholder="'+reference.won.toFixed(2)+'" value="'+(draft.fx||'')+'"></label><div class="row"><span>ECB · '+reference.day+'</span><button class="tiny" id="automatic">'+tr('Use daily rate','자동 환율 사용')+'</button></div>';
  return html+'</fieldset>';
}
function rateNote(){
  const sample=draft.profiles[draft.source].every(m=>m.input===.6&&m.output===2.6&&m.cached===.06);
  const tag=draft.source===0?tr('Demo · 10×','데모 · 단가 10배'):sample?tr('Example rates','예시 단가 추정액'):tr('Est.','추정액');
  const stamp=draft.fx?tr('Manual','직접 입력'):'ECB '+reference.day;
  return tag+' · $1 = ₩'+fx(draft).toLocaleString('ko-KR',{minimumFractionDigits:2,maximumFractionDigits:2})+' · '+stamp;
}
function updateRate(obs){
  reference=obs;
  dataChanged();
  if(draft)updateNumbers();
}
function costs(){
  const note=rateNote();
  return '<div class="table" id="table">'+table()+'</div><p class="notes">'+note+'</p><details id="usage"><summary>'+tr('Token usage and unit prices','토큰 사용량 및 단가')+'</summary><div id="ledger">'+ledger()+'</div></details><details id="edit"><summary>'+tr('Edit rates and token mix','단가 및 토큰 비율 편집')+'</summary><div id="fields">'+fields()+'</div></details>';
}
function updateNumbers(){
  if(!draft)return;
  liveNote();
  if($('limitGrid'))$('limitGrid').innerHTML=quotaGrid();
  if($('table')){$('table').nextElementSibling.textContent=rateNote();$('table').innerHTML=table();$('ledger').innerHTML=ledger()}
}
function renderPage(slide=false){
  $('sideTab').textContent=tr('Widget','위젯');
  $('costTab').textContent=tr('Token costs','토큰 비용');
  $('quotaTab').hidden=draft.source!==2;
  $('quotaTab').textContent=tr('Quota','남은 한도');
  $('quotaTab').classList.toggle('active',tab===2);
  $('close').setAttribute('aria-label',tr('Close','닫기'));
  $('save').textContent=tr('Save changes','변경 사항 저장');
  $('sideTab').classList.toggle('active',tab===0);$('costTab').classList.toggle('active',tab===1);
  $('page').innerHTML=tab===2?quotaPage():tab===0?side():costs();
  $('scroller').scrollTop=0;liveNote();
  $('page').classList.remove('in');if(slide){void $('page').offsetWidth;$('page').classList.add('in')}
  for(const d of $('page').querySelectorAll('details'))d.ontoggle=()=>{
    if(!d.open)return;
    const other=$(d.id==='edit'?'usage':'edit');if(other)other.open=false;
    requestAnimationFrame(()=>{$('scroller').scrollTo({top:d.offsetTop-$('scroller').offsetTop,behavior:reduce?'auto':'smooth'})});
  };
  if($('enter'))$('enter').onclick=()=>{tab=1;renderPage(true);$('edit').open=true};
  if($('sync'))$('sync').onclick=()=>{send('refresh');$('sync').textContent=tr('Reading…','읽는 중…')};
  if($('seeLimits'))$('seeLimits').onclick=openLimits;
}
function updateLanguage(){
  $('dot').setAttribute('aria-label',tr('Open TokenDot','TokenDot 열기'));
  $('collapse').setAttribute('aria-label',tr('Collapse','접기'));
  $('gear').setAttribute('aria-label',tr('Settings','설정'));
  $('sheet').setAttribute('aria-label',tr('Settings','설정'));
}
function bind(){
  updateLanguage();
  $('rail').innerHTML=tones.map((color,i)=>'<button class="ring" id="r'+i+'"><span class="gauge"><svg viewBox="0 0 44 44" fill="none"><circle stroke="#27282d" stroke-width="3.8" cx="22" cy="22" r="19.4"/><circle id="arc'+i+'" stroke="'+color+'" stroke-width="3.8" stroke-linecap="round" stroke-dasharray="126" stroke-dashoffset="126" transform="rotate(-90 22 22)" cx="22" cy="22" r="19.4" pathLength="126"/></svg>'+logo(i)+'</span><span class="caption" id="cap'+i+'"></span></button>').join('');
  $('dot').onpointerdown=event=>{if(event.button===0){event.preventDefault();press(-1)}};
  $('dot').onclick=()=>press(-1);
  $('collapse').onclick=fold;
  $('gear').onclick=settings;
  $('close').onclick=()=>closeSettings(false);$('save').onclick=()=>closeSettings(true);
  $('sideTab').onclick=()=>{if(!$('save').disabled){tab=0;renderPage(true)}};
  $('costTab').onclick=()=>{if(tab!==1){tab=1;renderPage(true)}};
  $('quotaTab').onclick=()=>{if(tab!==2&&!$('save').disabled){tab=2;renderPage(true)}};
  for(let i=0;i<3;i++){
    const btn=$('r'+i);
    btn.style.setProperty('--tone',tones[i]);
    const localX=e=>{
      const bounds=$('scene').getBoundingClientRect();
      return (e.clientX-bounds.left)*400/bounds.width-200;
    };
    btn.onpointerdown=e=>{
      if(e.button!==0)return;
      e.preventDefault();
      btn.setPointerCapture(e.pointerId);
      beginPress(prefs.order.indexOf(i),localX(e));
    };
    btn.onpointermove=e=>{if(btn.hasPointerCapture(e.pointerId))movePress(localX(e))};
    btn.onpointerup=e=>{if(btn.hasPointerCapture(e.pointerId))endPress(localX(e))};
    btn.onpointercancel=()=>endPress(0,true);
    btn.onclick=e=>{if(e.detail===0)press(prefs.order.indexOf(i))};
  }
  $('page').addEventListener('click',event=>{
    if(event.target.id==='automatic'){
      $('fx').value='';$('fx').dispatchEvent(new Event('input',{bubbles:true}));return;
    }
    const option=event.target.closest('[data-option]');
    if(option){
      const key=option.dataset.option;
      draft[key]=+option.dataset.id+(key==='group'?2:0);
      option.parentElement.querySelectorAll('button').forEach(b=>b.setAttribute('aria-pressed',b===option));
      return;
    }
    const btn=event.target.closest('[data-choice]');if(!btn||!draft)return;
    const key=btn.dataset.key,index=+btn.dataset.choice;
    if(draft[key]===index)return;
    const before=draft[key];draft[key]=index;
    if(key==='source'){
      renderPage();send('watch',{enabled:index===2});
      const seg=$('page').querySelector('[data-key=source]').parentNode;
      seg.style.setProperty('--selection',before);void seg.offsetWidth;seg.style.setProperty('--selection',index);
    }else{
      btn.parentElement.style.setProperty('--selection',index);
      [...btn.parentElement.children].forEach((e,i)=>e.setAttribute('aria-pressed',i===index));
      liveNote();
    }
  });
  $('page').addEventListener('change',e=>{
    if(e.target.id==='which'){
      editor=+e.target.value;$('fields').innerHTML=fields();$('save').disabled=false;
    }
    if(e.target.id==='filter'){draft.profiles[2][editor].filter=e.target.value;updateNumbers()}
  });
  $('page').addEventListener('input',e=>{
    const x=e.target;
    if(x.id==='fx'){
      $('save').disabled=!!$('page').querySelector('input:invalid');
      if(x.validity.valid){draft.fx=x.valueAsNumber||0;updateNumbers()}
      return;
    }
    if(!x.dataset.field)return;
    $('save').disabled=!!$('page').querySelector('input:invalid');
    if(!x.validity.valid)return;
    const rate=draft.profiles[draft.source][editor];
    rate[x.dataset.field]=x.type==='number'?x.valueAsNumber:x.value;
    updateNumbers();
    if(x.dataset.field==='name'){
      const pos=draft.order.indexOf(editor);
      $('which').options[pos].textContent=(pos+1)+' · '+summarize(draft,feed).models[editor].name;
    }
  });
  window.addEventListener('keydown',e=>{
    if(e.key==='Escape'){e.preventDefault();if(held)endPress(0,true);else fold()}
    if(e.key==='Enter'&&mode==='settings'&&e.target.tagName==='INPUT'&&!$('save').disabled)closeSettings(true);
  });
  window.oncontextmenu=e=>{e.preventDefault();send('menu')};
  window.onresize=()=>{$('scene').style.transform='scale('+Math.min(innerWidth/400,innerHeight/592)+')'};
  window.onresize();
}
function receive(f){
  feed=f;
  if(prefs.source===2)dataChanged();
  if(draft?.source===2){
    updateNumbers();
    if($('sync'))$('sync').textContent=tr('Refresh','새로고침')+' ↻';
    if($('fields')&&!$('edit').open)$('fields').innerHTML=fields();
  }
}
function notch({width,height}){
  notchWidth=width;
  const style=$('scene').style;
  hasCamera=height>0;
  headerHeight=height||28;
  railWidth=Math.max(264,width+72);
  style.setProperty('--notch',width+'px');
  style.setProperty('--header',headerHeight+'px');
  style.setProperty('--rail-width',railWidth+'px');
  style.setProperty('--wing',(hasCamera?(railWidth-width)/2:40)+'px');
  const size=dimensions();
  ['width','height','flare','radius'].forEach((key,k)=>snap(key,size[k]));
  draw();bridge();
}
function start(cfg={}){
  if(cfg.reference)reference=cfg.reference;
  prefs=loadPrefs(cfg.prefs);reduce=!!cfg.reduce;korean=!!cfg.ko;
  inPreview=!!cfg.preview;document.body.classList.toggle('preview',inPreview);
  document.documentElement.lang=korean?'ko':'en';
  if(inPreview)prefs.source=0;
  if(cfg.feed)feed=cfg.feed;
  if(cfg.agy?.length){agyLimits=cfg.agy;agyPending=false}
  const layout=$('scene').style;
  layout.setProperty('--slot',slot+'px');
  layout.setProperty('--rail-height',railHeight+'px');
  layout.setProperty('--card-height',cardHeight+'px');
  compositorEnabled=!inPreview && typeof Element.prototype.animate==='function';
  bind();mountOrder();prepare();notch(cfg.notch||{width:185,height:32});
  if(prefs.source===2)send('watch',{enabled:true});
}
window.TokenDot={start,notch,press,beginPress,movePress,endPress,receive,agy,updateRate,pointer,openRail,settings,fold,showDetail,
  language(value){korean=value;document.documentElement.lang=value?'ko':'en';updateLanguage();if(draft)renderPage();dataChanged()},
  state:()=>({mode,row,pinned,tab,prefs}),motion:value=>reduce=value};
window.onerror=(message,_,line)=>send('error',{error:String(message),line});
if(window.webkit?.messageHandlers?.dot)send('ready');else start({preview:true});
