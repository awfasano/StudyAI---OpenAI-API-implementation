/* Original vector marketing layouts; no native app screenshots are altered. */
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
let sharp;
try { sharp = require('sharp'); } catch {
  const base = process.env.AICADEMY_NODE_MODULES || path.join(require('node:os').homedir(), '.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules');
  sharp = createRequire(path.join(base, '__loader.cjs'))('sharp');
}
const root = path.resolve(__dirname, '..');
const data = JSON.parse(fs.readFileSync(path.join(root, 'source/campaign.json'), 'utf8'));
const p = data.palette;
const esc = x => String(x).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const text = (x,y,s,size=30,color=p.ink,weight=500,extra='') => `<text x="${x}" y="${y}" font-family="Arial, sans-serif" font-size="${size}" font-weight="${weight}" fill="${color}" ${extra}>${esc(s)}</text>`;
const lines = (x,y,arr,size=32,color=p.ink,weight=500,leading=1.2) => arr.map((s,i)=>text(x,y+i*size*leading,s,size,color,weight)).join('');
const box = (x,y,w,h,c,r=28,extra='')=>`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${c}" ${extra}/>`;
const spark = (x,y,s=1,c=p.purple)=>`<path d="M0 -25 Q4 -4 25 0 Q4 4 0 25 Q-4 4 -25 0 Q-4 -4 0 -25" transform="translate(${x} ${y}) scale(${s})" fill="${c}"/>`;
const arrow = (x,y,w=100,c=p.purple)=>`<path d="M${x} ${y}h${w}m-18 -18l18 18 -18 18" fill="none" stroke="${c}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`;
const pill = (x,y,w,label,c=p.yellow,fg=p.ink,size=24) => box(x,y,w,54,c,27)+text(x+w/2,y+36,label,size,fg,700,'text-anchor="middle"');
function art(kind){
  if(kind==='notes') return `<g transform="translate(90 40) rotate(-6 210 175)">${box(12,17,435,335,p.lavender)}${box(0,0,420,330,'#FFFFFF',26)}${pill(28,24,208,'MY CLASS NOTES',p.yellow,p.ink,19)}${[110,157,204,251].map((y,i)=>`<path d="M38 ${y}H${i%2?340:370}" stroke="${i===1?p.purple:'#DED9E7'}" stroke-width="15" stroke-linecap="round"/>`).join('')}</g>${arrow(560,230,105)}${box(690,38,230,370,p.ink)}${['GUIDE','CARDS','QUIZ'].map((s,i)=>box(710,63+i*113,190,86,[p.mint,p.peach,p.yellow][i],16)+text(805,115+i*113,s,28,p.ink,700,'text-anchor="middle"')).join('')}${spark(590,73,1.3)}`;
  if(kind==='quiz') return `${box(70,28,860,400,'#FFFFFF',38)}${text(115,94,'HOW MUCH DO YOU WANT TO PRACTICE?',27,p.purple,700)}${[5,10,15,20].map((v,i)=>box(115+i*198,132,160,160,i===3?p.purple:p.lavender,32)+text(195+i*198,239,v,70,i===3?'#FFFFFF':p.ink,700,'text-anchor="middle"')).join('')}${text(115,360,'You choose the length. Bring the notes.',30,p.ink,600)}`;
  if(kind==='chat') return `${box(62,30,700,125,'#FFFFFF',34)}${text(107,110,'“Why does that answer work?”',35,p.ink,700)}${box(196,183,750,125,p.lavender,34)}${text(235,263,'“Can you explain it another way?”',34,p.ink,700)}${spark(94,247,1.4)}${pill(435,357,460,'ASK ABOUT YOUR STUDY SET',p.ink,'#FFFFFF',23)}`;
  if(kind==='review') return `${[{x:55,n:'01',a:'REVISIT',b:'the question',c:p.lavender},{x:372,n:'02',a:'READ',b:'the explanation',c:p.mint},{x:689,n:'03',a:'RETRY',b:'with a new idea',c:p.yellow}].map(q=>box(q.x,30,265,336,'#FFFFFF',30)+pill(q.x+24,58,75,q.n,q.c)+text(q.x+25,213,q.a,36,p.ink,700)+text(q.x+25,260,q.b,23)).join('')}${arrow(330,173,30)}${arrow(647,173,30)}`;
  if(kind==='courses') return `${[{a:'AP BIOLOGY',b:'Cells. Evidence. Connections.',c:p.mint},{a:'AP CALCULUS AB',b:'Change. Graphs. Reasoning.',c:p.peach},{a:'AP U.S. HISTORY',b:'Sources. Context. Arguments.',c:p.yellow}].map((q,i)=>box(70,12+i*146,860,130,q.c,28)+text(106,61+i*146,q.a,34,p.ink,700)+text(106,106+i*146,q.b,28)+spark(869,76+i*146,1)).join('')}`;
  if(kind==='start') return `${box(65,25,870,392,p.paper,38)}${pill(110,62,235,'FREE SAMPLE',p.mint)}${text(110,206,'One Biology recall round.',46,p.ink,700)}${text(110,275,'Try a card. Reveal. Rate your recall.',31)}${arrow(780,346,85)}${text(110,359,'Your first step is ready.',32,p.purple,700)}`;
  if(kind==='plan') return `${box(70,12,860,430,'#FFFFFF',34)}${text(110,82,'A PLAN FOR THE TIME YOU HAVE',28,p.purple,700)}${['Choose your material','Make your study set','Follow your review blocks'].map((s,i)=>box(110,119+i*96,46,46,[p.lavender,p.mint,p.yellow][i],13)+text(183,154+i*96,s,34,p.ink,600)).join('')}`;
  throw Error('Unknown illustration '+kind);
}
function frame(w,h,bg,body,alt){return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" role="img"><title>${esc(alt)}</title>${box(0,0,w,h,bg,0)}${body}</svg>`;}
function brand(y=89,dark=false){return text(66,y,'AIcademy',35,dark?'#FFFFFF':p.ink,700)+spark(281,y-13,.52,dark?p.yellow:p.purple);}
function carousel(c,i){
 const dark=c.background==='purple',ink=dark?'#FFFFFF':p.ink;
 const titleSize=c.title[0].length>16?87:96;
 return frame(1080,1350,p[c.background],brand(90,dark)+pill(864,51,147,`${i+1} / 6`,dark?p.lavender:'#FFFFFF')+text(68,186,c.eyebrow,24,dark?p.yellow:p.purple,700)+lines(63,304,c.title,titleSize,ink,700,1.05)+lines(68,c.title.length===3?580:484,c.body,32,ink,400,1.4)+`<g transform="translate(40 660)">${art(c.art)}</g>`+text(68,1209,c.footer,29,ink,600)+text(68,1281,i===5?'AI tools: sign-in + daily allowance. Optional Premium.':'AIcademy 3.0 · Save this for your next study session.',23,ink,400),c.alt);
}
function story(c){
 return frame(1080,1920,p[c.background],brand(211)+text(68,305,'ONE TOPIC. ONE NEXT STEP.',26,p.purple,700)+lines(63,446,c.title,100,p.ink,700,1.06)+lines(68,814,c.body,34,p.ink,400,1.4)+`<g transform="translate(40 955)">${art(c.art)}</g>`+box(66,1495,946,148,p.ink,33)+text(110,1556,'AIcademy for iPhone + iPad',35,'#FFFFFF',700)+text(110,1607,'Find your next study session.',29,p.mint)+text(68,1716,'Free daily AI allowance · Optional Premium',26),c.alt);
}
function teaser(){
 return frame(1080,1350,p.ink,brand(91,true)+pill(66,162,371,'VERSION 3 · COMING SOON',p.yellow,p.ink,23)+lines(63,352,['Your next','study chapter.'],103,'#FFFFFF',700,1.05)+lines(68,594,['I’m rebuilding AIcademy around','your notes, your questions,','and the ideas you want to understand.'],34,p.lavender,400,1.4)+`<g transform="translate(40 782) scale(.90)">${art('notes')}</g>`+text(68,1273,'Submitted for App Review. Release timing depends on Apple.',24,'#FFFFFF'), 'AIcademy version 3 coming soon: rebuilding around your notes, questions and understanding. Submitted for App Review; release timing depends on Apple.');
}
function poster(){
 const qr=fs.readFileSync(path.join(root,'source/app-store-qr.svg')).toString('base64');
 return frame(1275,1650,p.paper,brand(90)+pill(876,45,329,'SAVE FOR STUDY TIME',p.yellow,p.ink,22)+lines(63,260,['Make ten minutes','count.'],109,p.ink,700,1.03)+text(68,474,'A small review routine for your next class test.',35)+[{t:'01  PICK ONE TOPIC',d:'Write down what you want to understand.'},{t:'02  TRY RECALL FIRST',d:'Close your notes. Explain the idea in your own words.'},{t:'03  CHECK THE GAP',d:'Compare with your notes. Circle what you missed.'},{t:'04  PRACTICE THAT PART',d:'Try a question. Explain why the answer works.'},{t:'05  CHOOSE YOUR NEXT STEP',d:'Keep one question to revisit in your next session.'}].map((q,i)=>box(66,533+i*149,1143,133,i%2?p.lavender:p.mint,24)+text(97,581+i*149,q.t,27,p.purple,700)+text(97,631+i*149,q.d,30)).join('')+`<image x="962" y="1326" width="230" height="230" href="data:image/svg+xml;base64,${qr}"/>`+text(68,1380,'Try the free sample in AIcademy.',42,p.ink,700)+lines(68,1437,['AP Biology · Calculus AB · U.S. History','Original starter practice for iPhone and iPad.'],27)+text(68,1542,'apps.apple.com/app/id6447424277',25,p.purple,600)+text(68,1611,'AIcademy is not affiliated with or endorsed by College Board.',22), 'AIcademy study handout: a five-step ten-minute review routine. Pick one topic, recall, check notes, practice a missed idea, and choose the next step. QR code opens AIcademy on the App Store.');
}
async function save(name,svg){
 const source=path.join(root,'assets/svg',name+'.svg'), output=path.join(root,'assets/png',name+'.png');
 fs.writeFileSync(source,svg);
 await sharp(Buffer.from(svg)).png().toFile(output);
 const meta=await sharp(output).metadata();
 return {name,file:path.relative(root,output),width:meta.width,height:meta.height};
}
(async()=>{
 const all=[];
 for(let i=0;i<data.cards.length;i++)all.push(await save(data.cards[i].id,carousel(data.cards[i],i)));
 for(const s of data.stories)all.push(await save(s.id,story(s)));
 all.push(await save('prelaunch-coming-soon',teaser()));
 all.push(await save('class-study-handout',poster()));
 const thumbs=[];
 for(let i=0;i<all.length;i++)thumbs.push({input:await sharp(path.join(root,all[i].file)).resize(270,480,{fit:'contain',background:'#EBE7E1'}).png().toBuffer(),left:(i%4)*286,top:Math.floor(i/4)*496});
 await sharp({create:{width:1128,height:1472,channels:3,background:'#EBE7E1'}}).composite(thumbs).png().toFile(path.join(root,'assets/contact-sheet.png'));
 fs.writeFileSync(path.join(root,'assets/manifest.json'),JSON.stringify({generatedAt:new Date().toISOString(),releaseUse:'Only prelaunch-coming-soon may be posted before version 3 is publicly released. All other assets are version 3 launch materials.',graphics:'Original vector layouts, not native interface screenshots or generated study results.',files:all},null,2)+'\n');
 console.log(JSON.stringify(all,null,2));
})();
