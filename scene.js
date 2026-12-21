'use strict';
(() => {
  const $ = id => document.getElementById(id);
  const clamp = (v,a,b) => Math.max(a,Math.min(b,v));
  const rand = (lo,hi) => lo + Math.random()*(hi-lo);
  const τ = 2*Math.PI, sin = Math.sin, cos = Math.cos;
  const image = src => { const img = new Image(); img.src = src; return img; };
  const sprite = image('./ghost.png'), board = image('./sign.png');
  const desk = $('desk'), sky = $('sky').getContext('2d'), front = $('flurry').getContext('2d');
  const flakes = [], chips = [], panels = [];
  const motionQuery = window.matchMedia('(prefers-reduced-motion:reduce)');
  let level = motionQuery.matches ? 0 : 2, W, H, ratio, t=0;
  let drift = 0, grabbing = null, lastPoint, lastFrame = 0, lastDay, lastTime;
  let ghost, tumbling, month = new Date();
  const weekdays = '日一二三四五六';
  function calendarDays() {
    const now = new Date(), y = month.getFullYear(), m = month.getMonth();
    $('year').textContent = y;
    $('month').textContent = (m+1)+'月';
    const days = $('days');
    days.replaceChildren();
    function day(label, cls) {
      const el = document.createElement('span');
      el.textContent = label; el.className = cls;
      days.append(el);
    }
    for (const d of '一二三四五六日') day(d,'day');
    const offset = (new Date(y,m,1).getDay()+6)%7;
    for (let i=0; i<42; ++i) {
      const dt = new Date(y,m,1-offset+i);
      const cls = dt.toDateString() === now.toDateString() ? 'now' : dt.getMonth() !== m ? 'outside' : '';
      day(dt.getDate(),cls);
    }
  }
  function updateClock() {
    const now = new Date();
    if (lastTime !== now.getMinutes() + now.getHours()*60) {
      lastTime = now.getMinutes() + now.getHours()*60;
      $('hour').textContent = String(now.getHours()).padStart(2,'0');
      $('minute').textContent = String(now.getMinutes()).padStart(2,'0');
    }
    if (lastDay !== now.toDateString()) {
      lastDay = now.toDateString();
      $('date').textContent = (now.getMonth()+1)+'月'+now.getDate()+'日　星期'+weekdays[now.getDay()];
      calendarDays();
    }
  }
  updateClock();
  setInterval(updateClock,1000);
  $('next').onclick = () => {month = new Date(month.getFullYear(),month.getMonth()+1,1);calendarDays()};
  $('prev').onclick = () => {month = new Date(month.getFullYear(),month.getMonth()-1,1);calendarDays()};
  $('today').onclick = () => {month = new Date();calendarDays()};

  function fit(ctx, width, height) {
    const c = ctx.canvas;
    c.width = Math.round(width*ratio); c.height = Math.round(height*ratio);
    c.style.width = width+'px'; c.style.height = height+'px';
    ctx.setTransform(ratio,0,0,ratio,0,0);
  }
  function bringForward(win) {
    panels.splice(panels.indexOf(win),1); panels.unshift(win);
    panels.forEach((p,i) => {
      p.el.style.zIndex = panels.length-i;
      p.el.classList.toggle('front',i===0);
    });
  }
  function move(p,x,y) {
    p.x = Math.round(clamp(x,-p.w+115,W-93)*ratio)/ratio;
    p.y = Math.round(clamp(y,document.body.classList.contains('clean') ? 16 : 68,Math.max(62,H-60))*ratio)/ratio;
    p.el.style.transform = 'translate3d('+p.x+'px,'+p.y+'px,0)';
  }
  function setWidth(p,w) {
    p.w = Math.round(w); p.el.style.width = p.w+'px';
    p.h = p.el.offsetHeight;
    p.s = Math.min(1, p.w/350, H/580);
    p.s = Math.max(.59,p.s);
    fit(p.ctx,p.w+136,203);
    p.ctx.translate(68,180);
    // Distribute wide rolls and smaller ridges along the title bar.
    const n = Math.round(p.w/2.6), crests = [];
    for(let x=12; x<p.w; x+=rand(32,65)) crests.push({x,h:rand(6,20),w:rand(10,31)});
    p.drift = [];
    for(let i=0;i<=n;i++) {
      const x = p.w*i/n;
      let h = 5.5 + 1.9*sin(x/15)+1.2*cos(x/8)+rand(-.67,.67);
      for(const c of crests) h += c.h*Math.pow(Math.max(0,1-Math.abs(x-c.x)/c.w),1.32);
      h *= Math.min(1,x/13,(p.w-x)/13)*Math.max(.78,p.s);
      p.drift.push({x,h,goal:h,wait:0,shine:rand(0,1)});
    }
  }
  function panel(id) {
    const el = $(id);
    const p = {el,ctx:el.querySelector('.bank').getContext('2d'),drift:[]};
    panels.push(p);
    return p;
  }
  const clock = panel('clock'), calendar = panel('calendar');
  function layout() {
    grabbing = lastPoint = null;
    W = desk.clientWidth; H = desk.clientHeight;
    ratio = clamp(devicePixelRatio,1,2);
    fit(sky,W,H); fit(front,W,H);
    panels.forEach(p => {
      p.el.hidden = false; p.el.classList.remove('fold','moving'); p.zoom = null;
    });
    const portrait = W/H < .98 || W < 590;
    let cw, kw, cx, cy, kx, ky;
    const bottom = Math.max($('hint').getBoundingClientRect().top-12,200);
    if(portrait) {
      const overhead = Math.max(66,$('get').getBoundingClientRect().bottom+14);
      kw = Math.min(430,W*.825,Math.max(218,(bottom-overhead-55)/1.93));
      cw = Math.min(420,W*.77,kw*.95);
      setWidth(clock,kw);
      setWidth(calendar,cw);
      let top = overhead+clock.s*145;
      const gap = clamp(.04*H,22,48);
      for(let k=0;k<4 && top+clock.h+calendar.h+gap>bottom && kw>209;k++) {
        kw = Math.max(209,kw-Math.ceil((top+clock.h+calendar.h+gap-bottom)*.56));
        cw = kw*.95;
        setWidth(clock,kw);setWidth(calendar,cw);
        top = overhead+clock.s*145;
      }
      if(top+clock.h+calendar.h+gap>bottom+8) {
        calendar.el.classList.add('fold');
        calendar.h=calendar.el.offsetHeight;
      }
      ky = Math.max(top,(bottom+top-clock.h-calendar.h-gap)/2);
      cy = ky+clock.h+gap;
      kx = (W-kw)*.72;
      cx = (W-cw)*.22;
    } else {
      kw = Math.max(223, Math.min(470,W*.405,H*.485));
      cw = Math.max(211, Math.min(380,W*.375,H*.44));
      setWidth(clock,kw); setWidth(calendar,cw);
      const gap = clamp(.028*W,14,44);
      cx = (W-kw-cw-gap)*.44;
      kx = cx+cw+gap;
      ky = Math.max(110, H*.264);
      cy = Math.max(77, Math.min(H*.36,bottom-calendar.h));
    }
    move(calendar,cx,cy); move(clock,kx,ky);
    bringForward(clock);
    tumbling = null; chips.length = flakes.length = 0;
    summon(clock,true); setSnow(level);
  }
  function control(p,act) {
    if(act==='close') {
      shake(p,1.4,0);
      p.el.hidden = true;
      const other = panels.find(q=>!q.el.hidden);
      if(other) bringForward(other);
      if(ghost?.host === p) {
        if(other) summon(other); else ghost = null;
      }
    } else if(act==='fold') {
      p.el.classList.toggle('fold'); p.h=p.el.offsetHeight;
      if(!p.el.classList.contains('fold')) move(p,p.x,Math.min(p.y,H-p.h-93));
    } else {
      if(p.zoom) {
        const prev = p.zoom;
        setWidth(p,prev.w);move(p,prev.x,prev.y);p.zoom = null;
      } else {
        p.zoom = {x:p.x,y:p.y,w:p.w};
        const isClock = p === clock;
        setWidth(p,Math.min(W*.94,Math.max(245,(H-230)*(isClock ? 1.42 : 1.04)),isClock ? 760 : 605));
        move(p,(W-p.w)*.5,Math.max(H*.24,(H-p.h)*.52));
      }
    }
  }
  panels.forEach(p => p.el.querySelectorAll('[data-action]').forEach(button => {
    button.addEventListener('click',()=>control(p,button.dataset.action));
  }));

  // A bank is sampled at regular intervals, so each patch can be brushed off
  // and refill independently while the window is dragged.
  function surface(p,x) {
    const d = p.drift;
    return d[clamp(Math.round((d.length-1)*x/p.w),0,d.length-1)].h;
  }
  const bulbs = ['#ff585c','#ffcf64','#79f3bc','#89bfff','#ef84d1','#ffdd82'];
  function drawBank(p,dt) {
    const g=p.ctx, d=p.drift;
    g.clearRect(-68,-180,p.w+136,203);
    if(ghost?.host===p) showGhost(g,p);
    for(const a of d) {
      if(level && t > a.wait && a.h < a.goal) a.h = Math.min(a.goal,a.h+dt*(1.6+a.goal*.11)*level*.5);
    }
    g.beginPath(); g.moveTo(0,2);
    for(let i=1;i<d.length;i++) {
      const a = d[i-1], b=d[i];
      g.quadraticCurveTo(a.x,1-a.h,(a.x+b.x)/2,1-(a.h+b.h)*.5);
    }
    g.lineTo(p.w,2); g.closePath();
    const grad = g.createLinearGradient(0,-23,0,3);
    grad.addColorStop(0,'#fffdf7');grad.addColorStop(.55,'#f3f8ff');
    grad.addColorStop(.84,'#e2efff');grad.addColorStop(1,'#aabddc');
    g.fillStyle=grad; g.fill();
    g.save();g.clip();
    g.beginPath();
    for (const a of d) g.lineTo(a.x,2-a.h*(.42+.19*sin(a.x*.048)) + 1.4*sin(.11*a.x));
    g.lineTo(p.w,3);g.lineTo(0,3); g.closePath();
    g.fillStyle='rgba(168,189,225,.22)';g.fill();
    g.fillStyle='#fff';
    for(const a of d) if(a.shine>.45) g.fillRect(a.x,2-a.h+a.shine*3,.9,.8);
    g.restore();
    const n=Math.round((p.w-23)/15);
    const wire = x=> 3.3+3.3*Math.pow(sin((x-11)*Math.PI*3/(p.w-22)),2);
    g.strokeStyle='#263343';g.lineWidth=1;g.beginPath();
    for(let x=11;x<p.w-11;x+=2) g.lineTo(x,wire(x));
    g.stroke();
    for(let i=0;i<=n;i++) {
      const x=11+(p.w-22)*i/n, y=wire(x);
      const color=bulbs[i%bulbs.length];
      g.globalAlpha=.74+.26*sin(t*1.9+i*2.1);
      g.shadowColor=color;g.shadowBlur=5*ratio;g.fillStyle=color;
      g.beginPath();g.ellipse(x,y+1.9,1.2,2.15,.1*sin(i),0,τ);g.fill();
      g.shadowBlur=0;
      g.fillStyle='#fffd'; g.fillRect(x-.65,y+1.1,.9,1.5);
    }
    g.globalAlpha=1;
  }
  function chip(x,y,vx,vy,sz=rand(.8,2.6),ttl=rand(.44,1.25)) {
    if(chips.length>1100) return;
    chips.push({x,y,vx,vy,sz,ttl,life:ttl,spin:rand(-4,4),a:rand(0,τ)});
  }
  function breakPiece(p,a,amount,vx) {
    amount=Math.min(amount,a.h);
    if(amount<.28) return;
    for(let i=0;i<amount*.42;i++) {
      chip(p.x+a.x+rand(-2,2),p.y-a.h+rand(0,amount),vx+rand(-64,64),rand(-132,15));
    }
    a.h-=amount; a.wait=t+rand(.65,1.7);
  }
  function shake(p,fraction,vx) {
    for(const a of p.drift) {
      if(Math.random() < .48 || fraction>=1) breakPiece(p,a,a.h*fraction*rand(.5,1.6),vx);
    }
  }
  function shards(dt) {
    for(let i=chips.length-1;i>=0;--i) {
      const c=chips[i]; c.life-=dt;
      if(c.life<=0 || c.y>H+20) {chips[i]=chips[chips.length-1];chips.pop();continue;}
      c.a+=c.spin*dt; c.x+=c.vx*dt; c.y+=c.vy*dt;
      c.vy+=510*dt; c.vx*=Math.exp(-1.1*dt);
      front.globalAlpha=clamp(c.life*2.3,0,1);
      front.fillStyle=c.spin>0?'#fff':'#dbe8ff';
      front.beginPath();
      front.ellipse(c.x,c.y,c.sz*.74,c.sz*(1+Math.max(0,c.vy)*.002),c.a*clamp(1-c.vy/250,0,1),0,τ);
      front.fill();
    }
    front.globalAlpha=1;
  }

  function summon(host,immediate=false) {
    ghost={host,born:immediate?t-1:t,side:rand(.57,.70)};
  }
  function drawSign(ctx,x,y,size,angle) {
    ctx.save(); ctx.translate(x,y);ctx.rotate(angle);ctx.scale(size,size);
    if(board.naturalWidth) ctx.drawImage(board,-63,-83,126,88);
    else {
      ctx.fillStyle='#ab5b23';ctx.fillRect(-4,-56,8,61);
      ctx.fillStyle='#ff9a39';ctx.beginPath();ctx.roundRect(-63,-83,126,38,4);ctx.fill();
      ctx.fillStyle='#261513';ctx.font='900 16px sans-serif';ctx.textAlign='center';
      ctx.fillText("DON'T TOUCH",0,-58,118);
    }
    ctx.restore();
  }
  function showGhost(g,p) {
    if(ghost.respawn) {
      if(ghost.respawn>t) return;
      summon(p);
    }
    const a=ghost;
    const u=clamp((t-a.born)/.48,0,1);
    const pop = u===1 ? 1 : 1+Math.pow(2,-8*u)*sin((u-.068)*23);
    a.s = p.s*pop;
    a.x=p.w*a.side-32*a.s;
    const bob = level ? 1.7*sin(t*2.35) : 0;
    a.y= -78*a.s - Math.min(6,surface(p,a.x+32*a.s)*.5) + bob;
    a.tilt= -.13+.018*sin(t*2);
    drawSign(g,a.x+69*a.s,a.y+33*a.s,a.s,a.tilt);
    if(sprite.naturalWidth) g.drawImage(sprite,a.x,a.y,76*a.s,80*a.s);
    else {
      g.save();g.translate(a.x,a.y);g.scale(a.s,a.s);
      g.beginPath();g.moveTo(5,76);g.lineTo(5,27);g.arc(32,27,27,Math.PI,τ);
      g.lineTo(59,76);g.quadraticCurveTo(49,65,37,76);g.quadraticCurveTo(22,64,5,76);
      g.fillStyle='#f9fcff';g.fill();
      g.strokeStyle='#f9fcff';g.lineWidth=11;g.lineCap='round';
      g.beginPath();g.moveTo(45,45);g.lineTo(69,33);g.stroke();
      g.fillStyle='#122340';for(const x of [21,38]) {g.beginPath();g.ellipse(x,27,3,5,0,0,τ);g.fill()}
      g.restore();
    }
  }
  function popGhost(p) {
    const a=ghost, x=a.x+p.x, y=a.y+p.y;
    tumbling={x:x+60*a.s,y:y-2*a.s,s:a.s,vx:-137,vy:-89,angle:a.tilt};
    for(let i=0;i<285;i++) {
      const angle=rand(0,τ),speed=rand(16,272);
      chip(x+rand(11,55)*a.s,y+rand(7,72)*a.s,speed*cos(angle),speed*sin(angle)-73,rand(.65,2.65),rand(.55,1.6));
    }
    a.respawn=t+4.5;
  }
  function fallingSign(dt) {
    const a=tumbling;
    if(!a)return;
    a.vy+=1230*dt; a.x+=a.vx*dt;a.y+=a.vy*dt;
    a.angle-=3.45*dt;
    front.save();front.translate(a.x,a.y);front.rotate(a.angle);
    drawSign(front,0,36*a.s,a.s,0);
    front.restore();
    if(a.y>H+100)tumbling=null;
  }

  function flake(start=false) {
    const z=Math.pow(Math.random(),1.7);
    return {x:rand(-24,W+24),y:start?rand(0,H):rand(-28,-6),r:.44+1.78*z,
      speed:21+55*z+rand(-7,22),phase:rand(0,τ),opa:.4+.47*z,
      swing:rand(.45,1.15),cross:Math.random()<.04 && z>.4};
  }
  function setSnow(n) {
    level=n;
    $('density').querySelector('span').textContent=['停雪','小雪','大雪','暴雪'][n];
    const count = Math.round(clamp(W*H/1290,355,1610)*[0,.47,1,1.92][level]);
    if(flakes.length>count)flakes.length=count;
    while(flakes.length<count)flakes.push(flake(true));
  }
  function snowfall(dt) {
    drift = 12*sin(.33*t)+6*sin(.73*t)+3;
    sky.fillStyle='#fcfeff';
    for(const f of flakes) {
      f.x+=(drift+sin(t*f.swing+f.phase)*(10+f.r*5))*dt;
      const ly=f.y; f.y+=f.speed*dt;
      if(f.y>H+5) {Object.assign(f,flake());continue;}
      if(f.x>W+9) f.x=-8; if(f.x< -9) f.x=W+8;
      for(const p of panels) {
        if(p.el.hidden||f.x<p.x||f.x>p.x+p.w||f.y<p.y-45||ly>p.y+1) continue;
        const top = p.y-surface(p,f.x-p.x);
        if(ly<=top && f.y>=top) { Object.assign(f,flake()); break; }
      }
      sky.globalAlpha=f.opa*(.84+.16*sin(t+f.phase));
      if(f.cross) {
        sky.save();sky.translate(f.x,f.y);sky.rotate(f.phase+t*.23);
        sky.fillRect(-.65,-f.r*1.75,1.3,3.5*f.r);
        sky.fillRect(-f.r*1.75,-.65,3.5*f.r,1.3);sky.restore();
      } else if(f.r<.91) {
        sky.fillRect(f.x,f.y,f.r*1.7,f.r*1.7);
      } else {
        sky.beginPath(); sky.arc(f.x,f.y,f.r,0,τ); sky.fill();
      }
    }
    sky.globalAlpha=1;
  }

  function probe(x,y,vx,finger) {
    for(const p of panels) {
      if(p.el.hidden) continue;
      const dx=x-p.x, dy=y-p.y;
      const a=ghost;
      if(a?.host===p&&!a.respawn&&a.s>.3) {
        const rx=(dx-a.x)/a.s, ry=(dy-a.y)/a.s;
        const margin=finger?9:0;
        if((rx>6-margin&&rx<63+margin&&ry>3-margin&&ry<77) ||
            (rx> -margin&&rx<126+margin&&ry> -58-margin&&ry< -5+margin)) {
          popGhost(p); return true;
        }
      }
      if(dx<0||dx>p.w)continue;
      const r = finger?26:16;
      if(dy<2&&dy> -surface(p,dx)-(finger?12:3)) {
        for(const a of p.drift){
          const dist=Math.abs(a.x-dx);
          if(dist<r)breakPiece(p,a,28*Math.pow(1-dist/r,1.35),vx);
        }
        return true;
      }
      if(dy>=0&&dy<=p.h)break;
    }
    return false;
  }
  desk.addEventListener('pointerdown',e=>{
    if(grabbing||!e.isPrimary||e.button!==0)return;
    const p = panels.find(q=>q.el.contains(e.target));
    if(e.target.closest('button')) {if(p)bringForward(p);return}
    const x=e.clientX,y=e.clientY;
    lastPoint={x,y};
    if(probe(x,y,0,e.pointerType!=='mouse'))return;
    if(p) {
      bringForward(p);p.el.classList.add('moving');
      desk.setPointerCapture(e.pointerId);
      grabbing={p,dx:x-p.x,dy:y-p.y,id:e.pointerId};
    } else if(document.body.classList.contains('clean')) cleanScreen();
  });
  desk.addEventListener('pointermove',e=>{
    if(!e.isPrimary||$('download-box').open)return;
    const x=e.clientX,y=e.clientY, q=lastPoint || {x,y};
    const len=Math.hypot(x-q.x,y-q.y);
    if(grabbing) {
      const {p,dx,dy}=grabbing;
      move(p,x-dx,y-dy);
      if(len>1.3) shake(p,Math.min(.64,len*.017),clamp((q.x-x)*4,-170,170));
    } else {
      const n = clamp(Math.ceil(len/5),1,27);
      for(let i=len>200?n:1;i<=n;i++) {
        probe(q.x+(x-q.x)*i/n,q.y+(y-q.y)*i/n,clamp((x-q.x)*3,-105,105),e.pointerType!=='mouse');
      }
    }
    lastPoint={x,y};
  });
  function release(e) {
    if(grabbing?.id===e.pointerId) {
      grabbing.p.el.classList.remove('moving');
      grabbing=null;
    }
    lastPoint=null;
  }
  for(const type of ['pointerup','pointercancel','lostpointercapture']) desk.addEventListener(type,release);
  desk.addEventListener('pointerleave',()=>{lastPoint=null});

  let hintTimer;
  function hint(text,delay=3200) {
    clearTimeout(hintTimer);
    $('hint').textContent=text;
    $('hint').classList.toggle('quiet',!text);
    hintTimer=setTimeout(()=>$('hint').classList.add('quiet'),delay);
  }
  function cleanScreen(){
    const clean = document.body.classList.toggle('clean');
    document.querySelector('header').inert = document.querySelector('nav').inert = clean;
    hint(clean?'点空白处退出净屏':'',2100);
  }
  $('density').onclick=()=>setSnow((level+1)%4);
  $('summon').onclick=()=>{
    const host=panels.find(p=>!p.el.hidden);
    if(host) summon(host);
    else layout();
  };
  $('reset').onclick=()=>{month=new Date();calendarDays();layout()};
  $('clean').onclick=cleanScreen;
  document.addEventListener('keydown',e=>{
    if(e.metaKey||e.ctrlKey||e.altKey||e.repeat||$('download-box').open)return;
    if(e.key.toLowerCase()==='h'||(e.key==='Escape'&&document.body.classList.contains('clean')))cleanScreen();
  });
  if(document.fullscreenEnabled) {
    $('full').hidden=false;
    $('full').onclick=async()=>{
      try {
        if(document.fullscreenElement)await document.exitFullscreen();
        else await document.documentElement.requestFullscreen();
      } catch {hint('当前浏览器不支持全屏')}
    };
    document.addEventListener('fullscreenchange',()=>{
      const full=!!document.fullscreenElement;
      $('full').querySelector('use').setAttribute('href',full?'#shrink':'#expand');
      $('full').querySelector('span').textContent=full?'退出':'全屏';
    });
  }
  const box=$('download-box');
  $('get').onclick=()=>box.showModal();
  $('dismiss').onclick=()=>box.close();
  box.addEventListener('click',e=>{
    const r=box.getBoundingClientRect();
    if(e.target===box&&(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom))box.close();
  });
  if(location.hostname.endsWith('.github.io')) {
    const user=location.hostname.split('.')[0], repo=location.pathname.split('/')[1];
    if(repo && /^[a-zA-Z0-9_.-]+$/.test(repo)) {
      $('source').href='https://github.com/'+user+'/'+repo;
      $('source').hidden=false;
    }
  }
  function render(ms) {
    const dt=Math.min(.05,(ms-lastFrame)/1000);
    lastFrame=ms; t+=dt;
    sky.clearRect(0,0,W,H); front.clearRect(0,0,W,H);
    if(level)snowfall(dt);
    panels.forEach(p=>{if(!p.el.hidden)drawBank(p,dt)});
    fallingSign(dt);shards(dt);
    requestAnimationFrame(render);
  }
  window.addEventListener('resize',layout);
  layout();
  hint($('hint').textContent,6500);
  requestAnimationFrame(render);
})();
