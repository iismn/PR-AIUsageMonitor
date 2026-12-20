import AppKit
import WebKit

struct CheckFailed: Error { let message:String }

@MainActor enum UITests {
    static func run(_ island:Island){
        let args=CommandLine.arguments
        let dest=URL(fileURLWithPath:args.count>2 ? args[2]:"build/previews",isDirectory:true)
        Task { @MainActor in
            do {
                try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
                @MainActor func wait(_ ms:Int) async throws {try await Task.sleep(for:.milliseconds(ms))}
                @MainActor @discardableResult func js(_ code:String) async throws -> Any? {try await island.web.evaluateJavaScript(code)}
                @MainActor func check(_ statement:String,_ label:String) async throws {
                    let result = try await js("Boolean("+statement+")")
                    guard result as? Bool == true else {throw CheckFailed(message:label)}
                    print("PASS",label)
                }
                @MainActor func snap(_ name:String, height:CGFloat? = nil) async throws {
                    let config=WKSnapshotConfiguration()
                    if let height {config.rect=CGRect(x:0,y:0,width:island.web.bounds.width,height:height)}
                    let image=try await island.web.takeSnapshot(configuration:config)
                    let data=NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.png,properties:[:])!
                    try data.write(to:dest.appendingPathComponent(name+".png"))
                }
                for _ in 0..<100 {
                    if island.ready {break}
                    try await wait(80)
                }
                guard island.ready else {throw CheckFailed(message:"WebKit timed out")}
                try await wait(120)
                try await check("mode==='dot' && v.width===185 && innerWidth===400 && document.body.classList.contains('preview')","collapsed")
                if args.contains("--movie") {
                    try await Preview.record(web:island.web,folder:dest)
                    exit(0)
                }
                try await snap("01-Dot")
                try await js("openRail()")
                try await wait(83)
                try await check("v.width>185 && v.height>7 && v.icon<1","morphing")
                try await wait(730)
                try await check("mode==='rail' && [0,1,2].map(i=>$('cap'+i).textContent).join(' / ')==='21% / 73% / 52%'","rings")
                try await js("TokenDot.language(true)")
                try await snap("02-Rings")
                try await js("showDetail(0)")
                try await wait(560)
                try await check("$('detail').textContent.includes('$0.58') && $('detail').textContent.includes('$2.19')","first budget")
                try await snap("03-Spending")
                try await js("showDetail(1)")
                try await wait(550)
                try await check("$('detail').textContent.includes('$2.44') && $('detail').textContent.includes('$0.89')","second budget")
                try await snap("04-Claude")
                try await js("$('r2').click()")
                try await wait(520)
                try await check("pinned && row===2 && $('detail').querySelector('.pin').classList.contains('on') && $('detail').textContent.includes('$2.39')","pin third")
                try await snap("05-Pin")
                try await js("$('detail').querySelector('.pin').click();$('detail').querySelector('.pin').click();$('gear').click()")
                try await wait(650)
                try await check("mode==='settings' && $('page').querySelectorAll('.segment button').length===9 && $('scroller').scrollHeight<=$('scroller').clientHeight+1","widget settings")
                try await snap("06-Sidebar")
                try await js("$('costTab').click()")
                try await wait(320)
                try await check("['51%','$5.62','$5.47'].every(t=>document.querySelector('.total').textContent.includes(t))","cost totals")
                try await snap("07-Costs")
                try await js("$('usage').open=true")
                try await wait(600)
                try await check("document.querySelectorAll('.ledger').length===3 && $('scroller').scrollTop>10","expanded ledger")
                try await snap("08-Usage")
                try await js("$('edit').open=true")
                try await wait(530)
                try await check("!$('usage').open && $('edit').open","rate editor")
                try await snap("09-Rates")
                try await js("$('fx').value='1400';$('fx').dispatchEvent(new Event('input',{bubbles:true}))")
                try await check("money(1,draft)==='₩1,400' && $('table').textContent.includes('₩7,868') && $('table').textContent.includes('$5.62')","KRW, dollar and manual exchange")
                try await js("$('automatic').click()")
                try await check("!draft.fx","automatic currency")

                try await js("$('sideTab').click();document.querySelector('[data-key=period][data-choice=\"1\"]').click();document.querySelector('[data-key=format][data-choice=\"2\"]').click();$('save').click()")
                try await wait(510)
                try await check("mode==='rail' && prefs.period===1 && $('cap0').textContent.endsWith('K') && row===2 && pinned","saved period, token units, pin retained")
                try await js("settings(); document.querySelector('[data-key=source][data-choice=\"1\"]').click(); $('enter').click();")
                try await wait(600)
                try await js("$('which').value='0';$('which').dispatchEvent(new Event('change',{bubbles:true}));let inputTest=document.querySelector('[data-field=tokens]');inputTest.value='42000';inputTest.dispatchEvent(new Event('input',{bubbles:true}));")
                try await check("draft.profiles[1][0].tokens===42000 && prefs.source===0","manual editing")
                try await js("$('save').click();settings();document.querySelector('[data-key=source][data-choice=\"2\"]').click();receive({rows:[{source:0,age:0,model:'GPT',input:40,cached:20,output:10},{source:0,age:1,model:'Small',input:20,cached:0,output:10}],time:'12:01',failed:0});$('costTab').click()")
                try await check("summarize(draft,feed).models[0].n===100 && prefs.profiles[1][0].tokens===42000","live feed & manual persistence")
                try await js("draft.profiles[2][0].filter='Small'")
                try await check("summarize(draft,feed).models[0].n===30","model filter")
                try await js("$('close').click();TokenDot.language(true);settings()")
                try await wait(650)
                try await check("prefs.source===1 && draft.source===1 && $('sideTab').innerText==='위젯'","cancel and Korean")
                try await snap("10-Korean")
                try await js("""
                draft.source=2;draft.format=0;tab=2;
                const qt=Date.now()/1000;
                feed.quotas=[{group:0,hours:168,left:72,reset:qt+172800}];
                agy([{group:2,hours:168,left:44,reset:qt+86400},{group:2,hours:5,left:86,reset:qt+7200},{group:3,hours:168,left:60,reset:qt+604800},{group:3,hours:5,left:0,reset:qt+3600}]);
                renderPage()
                """)
                try await wait(280)
                try await check("document.querySelectorAll('.quota').length===4 && $('limitGrid').innerText.includes('86%') && $('limitGrid').innerText.includes('0%') && $('limitGrid').innerText.includes('기록 없음')","quota groups, unavailable data vs zero")
                try await snap("11-Quotas")
                try await js("$('save').click()")
                try await wait(950)
                try await check("$('cap0').textContent.includes('72%') && $('cap1').textContent==='—' && $('cap2').textContent.includes('44%')","live remaining indicators")
                try await snap("12-Remaining")
                // Capture the widget alone with fabricated quotas for the README.
                try await js("feed.quotas.push({group:1,hours:168,left:58,reset:qt+259200});dataChanged()")
                try await wait(300)
                try await check("$('cap1').textContent.includes('58%') && $('detail').textContent.includes('86%')","demo quotas")
                try await snap("notch", height:272)
                let liveRings=island.rings
                guard liveRings.count==3 else{throw CheckFailed(message:"missing ring geometry")}
                print("Live ring centres",liveRings.map { [$0.midX,$0.midY] })
                try await check("""
                  [...document.querySelectorAll('.gauge')].every((g,i)=>{
                    const b=g.getBoundingClientRect(),r=JSON.parse(lastRings)[i];
                    return Math.abs(b.x+b.width/2-200-r[0])<1 && Math.abs(b.y+b.height/2-32-r[1])<1;
                  })
                  ""","measured hover targets match the rendered rings")
                try await js("$('detail').querySelector('.pin').click()")
                try await check("!pinned","unpin quota card")
                try await js("$('detail').querySelector('.pin').click()")
                try await js("openLimits();document.querySelector('[data-option=group][data-id=\"1\"]').click();document.querySelector('[data-option=range][data-id=\"1\"]').click();$('save').click()")
                try await wait(600)
                try await check("$('cap2').textContent.startsWith('0%') && prefs.group===3 && prefs.range===1","switch provider and window")
                try await js("fold()")
                try await wait(600)
                try await check("mode==='dot' && v.extend===0 && v.width===185 && +$('liquid').style.opacity===0 && $('dot').inert && !pinned","return to dot")
                let timing = try await island.web.callAsyncJavaScript("""
                    inPreview=false;
                    const sleep=ms=>new Promise(done=>setTimeout(done,ms));
                    for(const duration of [17,42,90]){
                      pointer(true);
                      await sleep(duration);
                      pointer(false);
                      await sleep(190);
                      if(mode!=='dot'||v.width!==185)throw Error('quick pass opened rail');
                    }
                    const startTime=performance.now();
                    pointer(true);
                    function until(f){return new Promise((resolve,reject)=>{
                      function check(){
                        if(f())resolve(performance.now()-startTime);
                        else if(performance.now()-startTime>1800)reject(new Error('Motion timeout'));
                        else requestAnimationFrame(check);
                      }
                      requestAnimationFrame(check);
                    })}
                    const first=await until(()=>v.width>186), visible=await until(()=>v.icon>.9);
                    await sleep(180);
                    if(row!==-1||v.extend!==0||first<150)throw Error('dot must open only the rail after dwelling');
                    TokenDot.pointer(true,1);
                    await sleep(30);
                    TokenDot.pointer(true,-1);
                    await sleep(90);
                    if(row!==-1||v.extend!==0)throw Error('passing the icon opened the card');
                    const before=performance.now();
                    TokenDot.pointer(true,0);
                    const card=await until(()=>Number($('detail').style.opacity)>.9);
                    const go=performance.now();
                    TokenDot.pointer(true,1);
                    const next=await until(()=>row===1&&v.marker>195);
                    inPreview=true;
                    return [first,visible,card+startTime-before,next+startTime-go].map(Math.round);
                    """,arguments:[:],in:nil,contentWorld:.page)
                print("Motion ms: first frame, rings, card, next",timing as Any)
                try await check("row===1 && mode==='rail'","hover with real animation clock")
                _ = try await island.web.callAsyncJavaScript("""
                    inPreview=false;
                    const pause=ms=>new Promise(done=>setTimeout(done,ms));
                    const expect=(ok,label)=>{if(!ok)throw new Error(label)};
                    for(let i=0;i<4;i++){
                      TokenDot.pointer(true,2);
                      TokenDot.pointer(true,1);
                      await pause(60);
                      expect(row===1,'brief boundary crossing switched rows');
                    }
                    TokenDot.pointer(true,0);
                    await pause(90);
                    expect(row===0,'deliberate hover failed');
                    TokenDot.pointer(true,-1);
                    await pause(450);
                    expect(row===0 && mode==='rail','card interaction collapsed rail');
                    TokenDot.pointer(false);
                    await pause(220);
                    TokenDot.pointer(true,2);
                    await pause(260);
                    expect(row===2 && mode==='rail','stale exit timer');
                    TokenDot.press(2);TokenDot.pointer(false);
                    await pause(480);
                    expect(row===2 && pinned && mode==='rail','pin lost');
                    TokenDot.pointer(true,0);
                    await pause(100);
                    expect(row===2,'hover replaced pinned card');
                    TokenDot.press(0);
                    expect(row===0 && pinned,'click delayed by hover');
                    TokenDot.press(0);
                    TokenDot.pointer(false);
                    await pause(500);
                    expect(mode==='dot' && !pinned,'did not collapse after leaving');
                    inPreview=true;
                    """,arguments:[:],in:nil,contentWorld:.page)
                print("PASS hover cancellation, reentry, pin, deliberate exit")
                try await js("fold()")
                try await wait(380)
                try await js("TokenDot.press(-1)")
                try await check("mode==='rail' && (curves.height || v.height===railHeight)","rail starts on mouse down")
                try await wait(380)
                let clicks = try await island.web.callAsyncJavaScript("""
                    const tick=()=>new Promise(done=>requestAnimationFrame(done));
                    const detail=$('detail');
                    const expect=(ok,label)=>{if(!ok)throw Error(label)};
                    function inside(){
                      const box=detail.getBoundingClientRect();
                      const {a,d}=cardFrame();
                      expect(box.left>=200-v.width/2-.5 && box.right<=200+v.width/2+.5 &&
                          box.top>=32+a-.5 && box.bottom<=32+a+d+.5,'card outside its background');
                      for(const el of detail.querySelectorAll('.summary span, .pin, .values b, .values small, .values em, .estimate, .empty')){
                        const r=el.getBoundingClientRect();
                        expect(r.left>=box.left-.5 && r.right<=box.right+.5 && r.top>=box.top-.5 && r.bottom<=box.bottom+.5 &&
                          el.scrollWidth<=el.clientWidth+1,'overflow: '+el.textContent);
                      }
                      expect(detail.querySelector('.summary span').offsetHeight<=28,'title overflow');
                      for(const el of document.querySelectorAll('.ring')){
                        const r=el.querySelector('.caption').getBoundingClientRect();
                        const b=el.getBoundingClientRect();
                        expect(r.left>=b.left && r.right<=b.right && r.bottom<=b.bottom,'ring overflow');
                      }
                    }
                    const start=performance.now();
                    TokenDot.press(2);
                    expect(detail.firstElementChild===cards[2] && pinned && v.extend===0 && curves.extend,'press skipped opening');
                    expect(detail.textContent.includes('Antigravity · Claude / GPT'),'full provider name');
                    let first,visible,frames=0;
                    const opening=curves.extend;
                    while(curves.extend){
                      await tick();
                      if(v.extend>0 && v.extend<cardHeight){
                        first??=performance.now()-start;
                        if(+detail.style.opacity>.9)visible??=performance.now()-start;
                        if(++frames===2){
                          TokenDot.press(2);
                          expect(!pinned && curves.extend===opening,'unpin interrupted motion');
                          TokenDot.press(2);
                          expect(pinned && curves.extend===opening,'pin interrupted motion');
                        }
                        inside();
                      }
                    }
                    expect(frames>2 && +detail.style.opacity===1,'missing opening frames');
                    const total=performance.now()-start;
                    const from=v.marker;
                    TokenDot.press(0);
                    expect(v.marker===from && curves.marker && v.extend===cardHeight,'row change jumped');
                    expect(detail.firstElementChild===cards[0] && cards[2].inert && +cards[0].style.opacity===0,'wrong provider at start of travel');
                    let moving=0;
                    while(curves.marker){
                      await tick();
                      if(v.marker>200-slot && v.marker<from)moving++;
                      inside();
                    }
                    expect(moving>2 && v.marker===200-slot && detail.childElementCount===1 &&
                      +cards[0].style.opacity===1 && !cards[0].inert,'missing horizontal motion');
                    const dom=[];
                    for(const i of [2,1,0,1,2,0,2,1,2,0,1,2]){
                      const ready=cards[i], pressTime=performance.now();
                      TokenDot.press(i);
                      expect(row===i && pinned && detail.firstElementChild===ready && v.extend===cardHeight,'cached data delayed');
                      dom.push(performance.now()-pressTime);
                      await tick();
                      inside();
                    }
                    while(curves.marker)await tick();
                    expect(v.marker===200+slot && row===2 && pinned,'wrong final target');
                    fold();await new Promise(done=>setTimeout(done,340));
                    TokenDot.press(-1);TokenDot.press(2);
                    expect(curves.height && curves.extend && pinned && detail.firstElementChild===cards[2],'fast second press lost');
                    while(curves.extend || curves.height){
                      await tick();
                      if(+detail.style.opacity>.01)inside();
                    }
                    expect(v.marker===200+slot && +detail.style.opacity===1,'fast second press failed');
                    TokenDot.motion(true);
                    fold();TokenDot.press(-1);TokenDot.press(0);
                    expect(v.extend===cardHeight && !curves.extend && v.marker===200-slot,'reduce motion');
                    prefs=initial();prefs.source=1;prefs.format=1;
                    Object.assign(prefs.profiles[1][0],{name:'가'.repeat(30),tokens:1234567890,budget:9000000000});
                    dataChanged();draw();inside();
                    expect(detail.textContent.includes('₩')&&detail.textContent.includes('$'),'currencies');
                    TokenDot.motion(false);
                    return JSON.stringify({first,visible,total,frames,moving,maxDOM:Math.max(...dom)});
                    """,arguments:[:],in:nil,contentWorld:.page)
                print("PASS animated clicks, bounds and 12 rapid presses, ms:",clicks as? String ?? "?")
                try await js("""
                    prefs=initial();prefs.source=0;dataChanged();TokenDot.press(0);
                    TokenDot.beginPress(2,76)
                    """)
                try await wait(450)
                try await check("held.active && $('r2').classList.contains('lifted') && row===2 && !pinned","hold lifts without pinning")
                try await js("TokenDot.movePress(-15)")
                try await wait(220)
                try await check("held.target===1 && v.shift2===-91 && v.shift1===slot && v.marker+v.shift2===200+slot-91","drag preview and selection marker follow")
                try await snap("13-Dragging")
                try await js("dataChanged();TokenDot.movePress(-76);TokenDot.endPress(-76)")
                try await wait(270)
                try await check("""
                    !held && !pinned && prefs.order.join()==='2,0,1' && row===2 && v.marker===200-slot &&
                    $('rail').firstElementChild.id==='r2' && $('cap2').textContent==='52%' &&
                    $('detail').textContent.includes('Antigravity') && [0,1,2].every(i=>v['shift'+i]===0)
                    ""","drag through refresh keeps the right service, usage and position")
                try await snap("14-Reordered")
                try await js("""
                    TokenDot.beginPress(0,-76);TokenDot.endPress(-76);
                    TokenDot.beginPress(2,76);lift();TokenDot.movePress(-76);TokenDot.endPress(-76);
                    """)
                try await wait(260)
                try await check("prefs.order.join()==='1,2,0' && row===2 && v.marker===200 && pinned && $('detail').textContent.includes('Antigravity')","pin follows provider while other icons move")
                try await js("TokenDot.beginPress(0,-76);lift();TokenDot.movePress(76);TokenDot.endPress(76,true)")
                try await wait(250)
                try await check("prefs.order.join()==='1,2,0' && pinned && !held && v.marker===200 && !document.querySelector('.lifted')","cancel drag")
                try await check("""
                    loadPrefs(JSON.parse(JSON.stringify(prefs))).order.join()==='1,2,0' &&
                    [[1,1,2],[0,1,4],[2,1],null,undefined].every(order=>loadPrefs({...prefs,order}).order.join()==='0,1,2')
                    ""","restore order and migrate old preferences")
                try await js("TokenDot.press(1);inPreview=false;TokenDot.pointer(true,0)")
                try await wait(310)
                try await check("row===1 && v.marker===200-slot && !pinned && $('detail').textContent.includes('Claude Code')","reordered hover")
                try await js("inPreview=true;TokenDot.beginPress(2,76);TokenDot.endPress(76)")
                try await wait(310)
                try await check("pinned && row===0 && v.marker===200+slot && $('detail').textContent.includes('Codex')","reordered click")
                try await js("settings();$('costTab').click();$('edit').open=true")
                try await wait(350)
                try await check("editor===0 && $('which').value==='0' && $('which').selectedIndex===2 && $('which').options[0].textContent.includes('Claude Code')","editor targets provider, not slot")
                try await js("$('save').click()")
                try await wait(370)
                try await check("prefs.order.join()==='1,2,0' && pinned && row===0 && v.marker===200+slot","saving settings preserves order")
                try await js("fold()")
                @MainActor func button(_ x:CGFloat,_ y:CGFloat,_ mode:String)->Int? {
                    Island.button(x:x,y:y,mode:mode,notchWidth:185)
                }
                @MainActor func hit(_ x:CGFloat,_ y:CGFloat,_ mode:String,_ row:Int)->Bool {
                    Island.hits(x:x,y:y,mode:mode,row:row,notchWidth:185)
                }
                @MainActor func hover(_ x:CGFloat,_ y:CGFloat)->Int {
                    Island.hover(x:x,y:y,mode:"rail",rings:liveRings)
                }
                @MainActor func keep(_ x:CGFloat,_ y:CGFloat,_ mode:String,_ row:Int)->Bool {
                    Island.keepsOpen(x:x,y:y,mode:mode,row:row,notchWidth:185)
                }
                guard button(10,4,"dot") == -1, button(-76,26,"rail")==0,button(0,26,"rail")==1,
                      button(76,26,"rail")==2,button(113,65,"rail")==2,button(114,50,"rail")==nil,
                      button(112,-16,"rail")==nil,button(0,85,"rail")==nil else {
                    throw CheckFailed(message:"native click routes")
                }
                let control=Island.headerControl
                guard control(-112,-16,32,185,true),control(112,-16,32,185,true),
                      !control(90,-16,32,185,true),!control(135,-16,32,185,true),
                      control(115,-14,28,110,false),!control(70,-14,28,110,false),
                      !control(-112,1,32,185,true) else {throw CheckFailed(message:"native header controls")}
                let header=Island.headerHit
                guard hit(92,2,"dot",-1),!hit(-93,5,"dot",-1),!hit(0,8,"dot",-1),
                      hit(-131,32,"rail",-1),header(139,-32,32,"rail",185),!header(139,-26,32,"rail",185),
                      header(-112,-16,32,"rail",185),header(112,-16,32,"rail",185),
                      !header(112,-16,32,"dot",185),!header(112,-33,32,"rail",185),
                      !hit(0,85,"rail",-1),hit(0,195,"rail",0),!hit(0,197,"rail",1),
                      !hit(131,195,"rail",2),hit(-166,400,"settings",-1),!hit(172,189,"settings",-1),
                      keep(-138,110,"rail",1),!keep(-145,110,"rail",1),!keep(0,209,"rail",2),
                      !keep(0,-1,"rail",1) else {throw CheckFailed(message:"panel contour and hover margins")}
                for x:CGFloat in [-76,0,76] {
                    guard hover(x,0) == -1,hover(x,7) == -1,hover(x,64) == -1,hover(x,155) == -1,
                          hover(x+38,26) == -1,button(x,64,"rail") != nil else{
                        throw CheckFailed(message:"camera, gaps, captions and card must not trigger hover")
                    }
                }
                for origin in [CGPoint.zero,CGPoint(x:-1512,y:400),CGPoint(x:1920,y:-820)] {
                    let display=CGRect(origin:origin,size:CGSize(width:1512,height:982))
                    let left=CGRect(x:display.minX,y:display.maxY-32,width:663.5,height:32)
                    let right=left.offsetBy(dx:848.5,dy:0)
                    let camera=Island.camera(on:display,left:left,right:right,inset:32)
                    let inCamera=Island.overCamera
                    guard camera.width==185,camera.midX==display.midX,camera.height==32,
                          Island.camera(on:display,left:nil,right:nil,inset:0).isEmpty,
                          !inCamera(CGPoint(x:camera.midX,y:camera.minY-1),camera),
                          !inCamera(CGPoint(x:camera.midX,y:camera.maxY+0.5),camera) else {
                        throw CheckFailed(message:"camera geometry or display boundary")
                    }
                    for y in [display.maxY,display.maxY-0.5,camera.midY,camera.minY] {
                        for x in [camera.minX, camera.midX, camera.maxX-0.5] {
                            guard inCamera(CGPoint(x:x,y:y),camera) else {throw CheckFailed(message:"notch pixel")}
                        }
                        for x in [camera.minX-0.5, camera.maxX, display.maxX-0.5] {
                            guard !inCamera(CGPoint(x:x,y:y),camera) else {throw CheckFailed(message:"menu bar")}
                        }
                    }
                }
                try await js("TokenDot.notch({width:110,height:0})")
                try await check("v.width===110 && $('dot').offsetWidth===110 && !$('dot').inert && +$('liquid').style.opacity===1","screen without a notch")
                try await js("TokenDot.notch({width:185,height:32})")
                print("PASS camera and screen edges, adjacent displays, click-through, external handle")
                for (i,ring) in liveRings.enumerated(){
                    guard hover(ring.midX,ring.midY)==i,hover(ring.maxX-1,ring.midY)==i,
                          hover(ring.maxX+1,ring.midY) == -1,hover(ring.maxX-1,ring.maxY-1) == -1 else{
                        throw CheckFailed(message:"circular hover target")
                    }
                }
                try await wait(360)
                try await js("prefs=initial();mountOrder();dataChanged();openRail()")
                try await wait(430)
                try await check("""
                  (()=>{
                    const rings=[...document.querySelectorAll('.gauge')].map(g=>g.getBoundingClientRect());
                    const labels=[...document.querySelectorAll('.caption')].map(g=>g.getBoundingClientRect());
                    const top=rings[0].top-32, bottom=32+v.height-labels[2].bottom;
                    return Math.abs(top-bottom)<1 && top>=8 && rings.every((r,i)=>
                      r.width===36 && r.top===rings[0].top && r.left+18===124+i*76 && labels[i].top-r.bottom===5);
                  })()
                  ""","balanced margins, horizontal spacing and aligned icon centres")
                try await check("""
                  (()=>{
                    const a=$('collapse').getBoundingClientRect(),b=$('gear').getBoundingClientRect();
                    const tl=$('topLeft').getBoundingClientRect(), tr=$('topRight').getBoundingClientRect();
                    const bottom=$('base').getBoundingClientRect();
                    return a.right===107.5 && b.left===292.5 && a.top===0 && b.bottom===32 &&
                        tl.top===0 && tr.top===0 && tl.left===60 && tr.right===340 && bottom.bottom===116;
                  })()
                  ""","one silhouette from screen top, controls clear of camera")
                try await snap("15-LiveRings")
                try await js("$('collapse').click()")
                try await wait(380)
                try await check("mode==='dot' && +$('liquid').style.opacity===0 && $('gear').inert && $('dot').inert","collapse leaves only the physical camera")
                try await js("compositorEnabled=true;openRail()")
                try await wait(40)
                try await check("$('surface').getAnimations().length===1 && $('r0').getAnimations().length===1","outline and icons use compositor keyframes")
                try await js("fold()")
                try await wait(55)
                try await js("openRail();showDetail(2)")
                try await wait(450)
                try await check("""
                    mode==='rail' && row===2 && v.extend===112 && layerAnimations.size===0 &&
                    $('surface').getAnimations().length===0 && $('detail').style.opacity==='1' &&
                    $('base').getBoundingClientRect().bottom===228
                    ""","compositor releases its layers and settles after several reversals")
                try await js("TokenDot.motion(true);fold()")
                try await wait(45)
                try await check("layerAnimations.size===0 && mode==='dot' && $('liquid').style.opacity==='0'","reduced motion settles without compositor animation")
                guard island.jsErrors.isEmpty else {throw CheckFailed(message:island.jsErrors.joined(separator:" "))}
                print("PASS hit zones and WebKit, no script errors")
                exit(0)
            }catch{
                print("FAIL",error,island.jsErrors)
                exit(1)
            }
        }
    }
}
