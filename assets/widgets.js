// OncoAsia shared widget code: companies directory, live quotes, watchlist,
// profile support and the Catalyst Call poll. Extracted from index.html.
// One shared scope (subsystems reference each other's functions and data);
// optional DOM hooks are null-guarded so a page hosting only some widgets stays clean.
let toastTimer;
function showToast(msg){
  const t=document.getElementById('toast');
  t.textContent=msg; t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer=setTimeout(()=>t.classList.remove('show'),2600);
}
try {
/* ---------- public companies directory ---------- */
const COMPANIES=[
  {flag:"🇭🇰",mkt:"HKEX Mainboard",zh:"港交所主板",note:"HKEX",companies:[
    {tkr:"2269.HK",en:"WuXi Biologics",loc:"薬明生物",focus:"Biologics CDMO",site:"https://www.wuxibiologics.com/"},
    {tkr:"1093.HK",en:"CSPC Pharmaceutical Group",loc:"石药集团",focus:"Broad R&D pharma (Rx/OTC)"},
    {tkr:"1177.HK",en:"Sino Biopharmaceutical",loc:"中国生物制药",focus:"Broad biopharma"},
    {tkr:"1801.HK",en:"Innovent Biologics",loc:"信达生物",focus:"Oncology & immunology",site:"https://en.innoventbio.com/"},
    {tkr:"3692.HK",en:"Hansoh Pharmaceutical",loc:"翰森制药",focus:"Pharma (oncology, CNS)"},
    {tkr:"1548.HK",en:"GenScript Biotech",loc:"金斯瑞生物科技",focus:"Biotech tools + CDMO",site:"https://www.genscript.com/"},
    {tkr:"6855.HK",en:"Ascentage Pharma",focus:"Oncology biopharma"},
    {tkr:"9926.HK",en:"Akeso",loc:"康方生物",focus:"Bispecific antibodies (ivonescimab)",site:"https://www.akesobio.com/"},
    {tkr:"1877.HK",en:"Junshi Biosciences",loc:"君实生物",focus:"Oncology/immunology (toripalimab)"},
    {tkr:"9995.HK",en:"RemeGen",loc:"荣昌生物",focus:"ADC + autoimmune",site:"https://www.remeogen.com/"},
    {tkr:"6185.HK",en:"CanSino Biologics",loc:"康希诺",focus:"Vaccines (Ad5-vector)"},
    {tkr:"6160.HK",en:"BeOne Medicines (ex-BeiGene)",loc:"百济神州",focus:"Oncology (BRUKINSA)",site:"https://beonemedicines.com/"},
    {tkr:"9688.HK",en:"Zai Lab",loc:"再鼎医药",focus:"Oncology · ADC",site:"https://www.zailaboratory.com/"},
    {tkr:"2171.HK",en:"CARsgen Therapeutics",loc:"科济药业",focus:"Cell therapy · CAR-T",site:"https://www.carsgen.com/"}
  ]},
  {flag:"🇨🇳",mkt:"SSE STAR Market",zh:"科创板",note:"Shanghai",companies:[
    {tkr:"688235.SH",en:"BeOne Medicines (ex-BeiGene)",loc:"百济神州",focus:"Oncology (BRUKINSA)",site:"https://www.beigene.com.cn/"},
    {tkr:"688180.SH",en:"Junshi Biosciences",loc:"君实生物",focus:"Oncology/immunology",site:"https://www.junshipharma.com/"},
    {tkr:"688331.SH",en:"RemeGen",loc:"荣昌生物",focus:"ADC + autoimmune",site:"https://www.remeogen.com/"},
    {tkr:"688185.SH",en:"CanSino Biologics",loc:"康希诺",focus:"Vaccines"},
    {tkr:"688278.SH",en:"Amoytop Biotech",loc:"特宝生物",focus:"Pegylated interferon/biologics"},
    {tkr:"688266.SH",en:"Zelgen Biopharma",loc:"泽璟制药",focus:"Oncology biopharma"},
    {tkr:"688177.SH",en:"Bio-Thera Solutions",loc:"百奥泰",focus:"Biosimilars"},
    {tkr:"688506.SH",en:"Baili-Tianhong",loc:"百利天恒",focus:"ADC · bispecific"}
  ]},
  {flag:"🇨🇳",mkt:"SSE Main Board",zh:"上交所主板",note:"Shanghai",companies:[
    {tkr:"600276.SH",en:"Hengrui Medicine",loc:"恒瑞医药",focus:"Oncology · broad pipeline",site:"https://www.hengrui.com/"}
  ]},
  {flag:"🇯🇵",mkt:"TSE Prime — Major Pharma",zh:"东证Prime",note:"Tokyo",gnote:"Large-cap pharma, Prime-segment confirmed. Mid/small-cap segment placement is best-effort.",companies:[
    {tkr:"4502.T",en:"Takeda Pharmaceutical",loc:"武田药品工业",focus:"Global pharma",site:"https://www.takeda.com/"},
    {tkr:"4503.T",en:"Astellas Pharma",loc:"アステラス製薬",focus:"Global pharma (urology/oncology/cell therapy)",site:"https://astellas.com/"},
    {tkr:"4519.T",en:"Chugai Pharmaceutical",loc:"中外製薬",focus:"Pharma (Roche group)"},
    {tkr:"4523.T",en:"Eisai",focus:"Global pharma (oncology/CNS)",site:"https://www.eisai.com/"},
    {tkr:"4568.T",en:"Daiichi Sankyo",loc:"第一三共",focus:"Pharma (oncology/ADC)"},
    {tkr:"4578.T",en:"Otsuka Holdings",loc:"大塚ホールディングス",focus:"Pharma (CNS/oncology)"},
    {tkr:"4507.T",en:"Shionogi",loc:"塩野義製薬",focus:"Pharma (infectious disease/vaccines)",site:"https://www.shionogi.co.jp/"},
    {tkr:"4506.T",en:"Sumitomo Pharma",loc:"住友ファーマ",focus:"Pharma (oncology/CNS)",site:"https://www.sumitomopharma.com/"},
    {tkr:"4151.T",en:"Kyowa Kirin",loc:"協和キリン",focus:"Pharma (nephrology/oncology)"},
    {tkr:"4530.T",en:"Hisamitsu Pharmaceutical",loc:"久光製薬",focus:"Transdermal delivery + pharma",site:"https://www.hisamitsu.co.jp/"},
    {tkr:"4536.T",en:"Santen Pharmaceutical",loc:"参天製薬",focus:"Ophthalmology",site:"https://www.santen.com/"},
    {tkr:"4540.T",en:"Tsumura",loc:"ツムラ",focus:"Kampo (traditional Japanese medicine)",site:"https://www.tsumura.co.jp/"},
    {tkr:"4587.T",en:"PeptiDream",loc:"ペプチドリーム",focus:"Peptide discovery platform",site:"https://peptidream.co.jp/"}
  ]},
  {flag:"🇯🇵",mkt:"TSE Growth — Clinical-stage Biotech",zh:"东证Growth",note:"Tokyo",gnote:"Clinical-stage names; Prime/Standard/Growth segment placement best-effort.",companies:[
    {tkr:"4588.T",en:"Oncolys BioPharma",loc:"オンコリスバイオファーマ",focus:"Oncolytic virus, Ph II"},
    {tkr:"4563.T",en:"AnGes",loc:"アンジェス",focus:"Gene therapy (clinical-stage)"},
    {tkr:"4593.T",en:"Healios",loc:"ヘリオス",focus:"Regenerative medicine (clinical-stage)"},
    {tkr:"4596.T",en:"Kubota Pharmaceutical Holdings",focus:"Ophthalmology: Emixustat Ph III (Stargardt)"}
  ]},
  {flag:"🇰🇷",mkt:"KOSPI",zh:"코스피",note:"Seoul",companies:[
    {tkr:"207940.KS",en:"Samsung Biologics",loc:"삼성바이오로직스",focus:"Biologics CDMO",site:"https://www.samsungbiologics.com/"},
    {tkr:"068270.KS",en:"Celltrion",loc:"셀트리온",focus:"Biosimilars + immuno-oncology",site:"https://www.celltrion.com/"},
    {tkr:"128940.KS",en:"Hanmi Pharmaceutical",loc:"한미약품",focus:"R&D biopharma",site:"https://www.hanmi.co.kr/"},
    {tkr:"000100.KS",en:"Yuhan Corporation",loc:"유한양행",focus:"Pharma + oncology",site:"https://www.yuhan.com/"},
    {tkr:"302440.KS",en:"SK Bioscience",loc:"SK바이오사이언스",focus:"Vaccines",site:"https://www.skbioscience.com/"},
    {tkr:"009420.KS",en:"HanAll Biopharma",loc:"한올바이오파마",focus:"Immunology/inflammation",site:"https://www.hanall.com/"},
    {tkr:"001060.KS",en:"JW Pharmaceutical",loc:"JW중외제약",focus:"CNS/cardiovascular pharma",site:"https://www.jwpharm.com/"},
    {tkr:"009290.KS",en:"Kwangdong Pharmaceutical",loc:"광동제약",focus:"Consumer health + pharma"},
    {tkr:"185750.KS",en:"Chong Kun Dang",loc:"종근당",focus:"Pharma (respiratory etc.)"},
    {tkr:"170900.KS",en:"Dong-A ST",loc:"동아에스티",focus:"Pharma (gastro etc.)",site:"https://www.dong-a.co.kr/"}
  ]},
  {flag:"🇰🇷",mkt:"KOSDAQ",zh:"코스닥",note:"Seoul",companies:[
    {tkr:"249420.KQ",en:"Ildong Pharmaceutical",loc:"일동제약",focus:"Pharma"},
    {tkr:"086040.KQ",en:"Biotoxtech",loc:"바이오트록스",focus:"Biotoxins/bio"},
    {tkr:"145020.KQ",en:"Hugel",focus:"Dermatology/aesthetics — details to confirm"},
    {tkr:"196170.KQ",en:"Alteogen",loc:"알테오젠",focus:"Bio platform (Hybrozyme) + biosimilars",site:"https://www.alteogen.com/"},
    {tkr:"086820.KQ",en:"Bio Solution",loc:"바이오솔루션",focus:"Biosimilars/bio"}
  ]},
  {flag:"🇨",mkt:"US listings · Nasdaq / NYSE",zh:"美股上市",note:"China-based biopharma listed in the US",gnote:"Same underlying companies as the HKEX/STAR groups above, shown under their US line — a dual listing is one company; star either line and both stay in your watchlist. Junshi's Nasdaq line is omitted: the quote feed no longer serves it and it could not be verified as live; its HKEX/STAR rows above remain.",companies:[
    {tkr:"ONC",en:"BeOne Medicines (ex-BeiGene)",loc:"百济神州",focus:"Oncology (BRUKINSA) — US line of 6160.HK / 688235.SH",site:"https://beonemedicines.com/"},
    {tkr:"ZLAB",en:"Zai Lab",loc:"再鼎医药",focus:"Oncology · ADC — US line of 9688.HK",adr:"ADS",site:"https://www.zailaboratory.com/"},
    {tkr:"LEGN",en:"Legend Biotech",loc:"传奇生物",focus:"CAR-T (Carvykti partner J&J) — US-listed, China-origin",adr:"ADS",site:"https://www.legendbiotech.com/"}
  ]},
  {flag:"🇯🇵",mkt:"US listings · NYSE",zh:"美股上場",note:"Japan-based pharma listed in the US",gnote:"Takeda's NYSE ADR is the only major Japanese pharma line on a US exchange; other TSE names (Daiichi Sankyo, Eisai, Shionogi…) appear only as unsponsored OTC tickers, which this directory omits.",companies:[
    {tkr:"TAK",en:"Takeda Pharmaceutical",loc:"武田药品工业",focus:"Global pharma (oncology/vaccines) — NYSE ADR of 4502.T",adr:"ADR",site:"https://www.takeda.com/"}
  ]},
  {flag:"🇰🇷",mkt:"US listings · NYSE / Nasdaq",zh:"미국 상장",note:"Korea-based companies listed in the US",gnote:"Verified Aug 2026: no Korean biopharma trades on a US exchange. These are the only Korean names listed on NYSE/Nasdaq — semiconductors, financials, telecom, utility and gaming — shown for completeness; none is an oncology name.",companies:[
    {tkr:"SKHY",en:"SK Hynix",loc:"SK하이닉스",focus:"Memory semiconductors (HBM) — Nasdaq ADR, 10 ADR = 1 common",adr:"ADR",site:"https://www.skhynix.com/"},
    {tkr:"PKX",en:"POSCO Holdings",loc:"포스코홀딩스",focus:"Steel · materials — NYSE ADR",adr:"ADR"},
    {tkr:"KB",en:"KB Financial Group",loc:"KB금융지주",focus:"Financials — NYSE ADR",adr:"ADR"},
    {tkr:"SHG",en:"Shinhan Financial Group",loc:"신한지주",focus:"Financials — NYSE ADR",adr:"ADR"},
    {tkr:"WF",en:"Woori Financial Group",loc:"우리금융지주",focus:"Financials — NYSE ADR",adr:"ADR"},
    {tkr:"SKM",en:"SK Telecom",loc:"SK텔레콤",focus:"Telecom — NYSE ADR",adr:"ADR"},
    {tkr:"LPL",en:"LG Display",loc:"LG디스플레이",focus:"Displays — NYSE ADR",adr:"ADR"},
    {tkr:"KEP",en:"Korea Electric Power",loc:"한국전력공사",focus:"Utility — NYSE ADR",adr:"ADR"},
    {tkr:"GRVY",en:"Gravity Co.",loc:"그래비티",focus:"Gaming — Nasdaq listing"}
  ]},
  {flag:"🇸🇬",mkt:"SGX",zh:"新交所",note:"Singapore",gnote:"Honest finding: no pure biopharma / drug-development listings were identified on SGX. Closest healthcare-adjacent names shown for reference — neither is biopharma.",companies:[
    {tkr:"BSL.SI",en:"Raffles Medical Group",focus:"Medical care facilities — services, not biopharma"},
    {tkr:"C2PU.SI",en:"Parkway Life REIT",focus:"Healthcare REIT — not biopharma"}
  ]}
];
function renderCompanies(){
  const host=document.getElementById('coGroups');
  if(!host) return;
  let total=0;
  host.innerHTML=COMPANIES.map((g,gi)=>{
    total+=g.companies.length;
    const rows=g.companies.map(c=>{
      const dom=c.site?c.site.replace(/^https?:\/\/(www\.)?/,'').replace(/\/$/,''):'';
      const link=c.site?` <a class="out" href="${c.site}" target="_blank" rel="noopener">${dom}</a>`:'';
      return `<div class="co-row" data-tkr="${c.tkr}" data-search="${(c.tkr+' '+c.en+' '+(c.loc||'')+' '+(c.focus||'')+' '+(c.adr||'')).toLowerCase()}">`+
        `<span class="co-tkr">${c.tkr}</span>`+(c.adr?`<span class="co-adr">${c.adr}</span>`:'')+
        `<span class="co-name"><b>${c.en}</b><span class="loc">${c.loc||''}</span></span>`+
        `<span class="co-focus">${c.focus||''}</span>${link}`+
        `<span class="co-px">—</span>`+
        `<button class="co-star" data-tkr="${c.tkr}" aria-pressed="false" title="Add to watchlist">☆</button></div>`;
    }).join('');
    return `<details class="co-group"${gi===0?' open':''}>`+
      `<summary><span class="co-flag">${g.flag}</span>`+
      `<span class="co-mkt">${g.mkt}<small>${g.zh}${g.note?' · '+g.note:''}</small></span>`+
      `<span class="co-count">${g.companies.length} compan${g.companies.length===1?'y':'ies'}</span><span class="co-chev">▶</span></summary>`+
      `${g.gnote?`<div class="co-gnote">${g.gnote}</div>`:''}<div class="co-list">${rows}</div></details>`;
  }).join('');
  const t=document.getElementById('coTotal');
  if(t) t.textContent=total+' companies · '+COMPANIES.length+' markets';
}
function filterCompanies(q){
  q=(q||'').trim().toLowerCase();
  const groups=[...document.querySelectorAll('.co-group')];
  let anyVis=0;
  groups.forEach((g,gi)=>{
    let vis=0;
    g.querySelectorAll('.co-row').forEach(r=>{
      const hit=!q||r.dataset.search.includes(q);
      r.hidden=!hit; if(hit) vis++;
    });
    g.hidden=vis===0; if(vis>0) anyVis++;
    g.open=q?vis>0:(gi===0);
  });
  const nm=document.getElementById('coNoMatch');
  if(nm) nm.hidden=!(q&&anyVis===0);
}
renderCompanies();
const coFilterEl=document.getElementById('coFilter');
if(coFilterEl) coFilterEl.addEventListener('input',e=>filterCompanies(e.target.value));

/* ---------- directory live quotes: CNBC delayed feed (HKEX/SSE/TSE/SGX; KRX not browser-accessible) ---------- */
const MKT={HK:{cur:'HK$',dec:2},SH:{cur:'¥',dec:2},SZ:{cur:'¥',dec:2},KS:{cur:'₩',dec:0},KQ:{cur:'₩',dec:0},T:{cur:'¥',dec:0},SI:{cur:'S$',dec:2}};
const DIRQ={};
const CNBC_Q='https://quote.cnbc.com/quote-html-webservice/restQuote/symbolType/symbol?symbols=';
function cnbcNum(s){ const n=parseFloat(String(s).replace(/,/g,'')); return isFinite(n)?n:null; }
function cnbcPct(s){ if(s==null||s==='UNCH') return 0; const n=parseFloat(String(s).replace(/[^0-9.\-]/g,'')); return isFinite(n)?n:0; }
COMPANIES.forEach(g=>g.companies.forEach(c=>{
  const p=c.tkr.split('.'), m=p[1], code=p[0];
  if(m==='HK') c._sl=code.replace(/^0+/,'')+'-HK';
  else if(m==='SH') c._sl=code+'.SS';
  else if(m==='SZ') c._sl=code+'.SZ';
  else if(m==='T') c._sl=c.tkr;
  else if(m==='SI') c._sl=code+'-SGX';
  else if(!m) c._sl=code; /* plain US tickers (BGNE, TAK, SKHY…) */
}));
function fmtDirQ(tkr,q){
  const suf=tkr.split('.')[1];
  const m=MKT[suf]||(suf?{cur:'',dec:2}:{cur:'US$',dec:2});
  const px=m.cur+q.px.toLocaleString('en-US',{minimumFractionDigits:m.dec,maximumFractionDigits:m.dec});
  const cls=q.pct>0?'up':q.pct<0?'down':'flat';
  const arrow=q.pct>0?'▲ +':q.pct<0?'▼ −':'— ';
  return '<b>'+px+'</b> <span class="'+cls+'">'+arrow+Math.abs(q.pct).toFixed(2)+'%</span>';
}
function renderDirQuotes(){
  document.querySelectorAll('.co-row[data-tkr]').forEach(r=>{
    const el=r.querySelector('.co-px'); if(!el) return;
    const q=DIRQ[r.dataset.tkr];
    el.innerHTML=q?fmtDirQ(r.dataset.tkr,q):'<span class="flat">—</span>';
  });
  document.querySelectorAll('.wl-row[data-tkr]').forEach(r=>{
    const el=r.querySelector('.wl-px'); if(!el) return;
    const q=DIRQ[r.dataset.tkr];
    el.innerHTML=q?fmtDirQ(r.dataset.tkr,q):'<span class="flat">—</span>';
  });
}
async function loadDir(){
  const all=[]; COMPANIES.forEach(g=>g.companies.forEach(c=>all.push(c)));
  const sls=all.filter(c=>c._sl).map(c=>c._sl);
  if(!sls.length) return;
  try{
    const r=await fetch(CNBC_Q+encodeURIComponent(sls.join('|'))+'&output=json');
    if(!r.ok) throw new Error('quote feed HTTP '+r.status);
    const j=await r.json();
    const rev={}; all.forEach(c=>{ if(c._sl) rev[c._sl]=c.tkr; });
    ((j.FormattedQuoteResult&&j.FormattedQuoteResult.FormattedQuote)||[]).forEach(q=>{
      const t=rev[q.symbol]; if(!t||+q.code!==0) return;
      const px=cnbcNum(q.last);
      if(px!=null) DIRQ[t]={px:px,pct:cnbcPct(q.change_pct)};
    });
  }catch(e){}
  renderDirQuotes();
}

/* ---------- watchlist / profile (localStorage, per-browser) ---------- */
const WL_KEY='oncoasia_watchlist';
function getWL(){ try{ const a=JSON.parse(localStorage.getItem(WL_KEY)); return Array.isArray(a)?a:[]; }catch(e){ return []; } }
function setWL(a){ try{ localStorage.setItem(WL_KEY,JSON.stringify(a)); }catch(e){} }
function coFind(tkr){ for(const g of COMPANIES){ const c=g.companies.find(x=>x.tkr===tkr); if(c) return {c:c,g:g}; } return null; }
function toggleWL(tkr){
  const f=coFind(tkr); if(!f) return;
  const a=getWL(), i=a.indexOf(tkr);
  if(i>=0){ a.splice(i,1); setWL(a); showToast('Removed '+f.c.en+' from your watchlist'); }
  else{ a.push(tkr); setWL(a); showToast('Added '+f.c.en+' — your watchlist picks lead the newsletter brief'); }
  renderStars(); renderProfile(); renderProfPanel(); renderNlBox();
}
function renderStars(){
  const wl=getWL();
  document.querySelectorAll('.co-star').forEach(b=>{
    const on=wl.indexOf(b.dataset.tkr)>=0;
    b.textContent=on?'★':'☆';
    b.classList.toggle('on',on);
    b.title=on?'Remove from watchlist':'Add to watchlist';
    b.setAttribute('aria-pressed',on?'true':'false');
  });
  const badge=document.getElementById('wlCount');
  if(badge){ badge.hidden=wl.length===0; badge.textContent=wl.length; }
}
function renderProfile(){
  const wl=getWL(), host=document.getElementById('wlList'), empty=document.getElementById('wlEmpty'), meta=document.getElementById('wlMeta');
  if(meta) meta.textContent=wl.length?(wl.length+' pick'+(wl.length>1?'s':'')+' · stored in this browser only'):'No picks yet';
  if(host) host.innerHTML=wl.map(t=>{
    const f=coFind(t); if(!f) return '';
    return `<div class="wl-row" data-tkr="${t}">`+
      `<span class="co-tkr">${t}</span>`+
      `<span class="wl-name"><b>${f.c.en}</b><small>${f.g.flag} ${f.g.mkt} · ${f.c.focus||''}</small></span>`+
      `<span class="wl-px">—</span>`+
      `<button class="wl-rm" data-tkr="${t}" title="Remove from watchlist">✕ Remove</button></div>`;
  }).join('');
  if(empty) empty.hidden=wl.length>0;
  renderDirQuotes();
}
function subscribeNews(){
  const em=document.getElementById('nlEmail');
  const email=((em&&em.value)||"").trim();
  if(!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)){ showToast("Enter a valid email to subscribe."); if(em)em.focus(); return; }
  const fr=document.querySelector('input[name="nlFreq"]:checked');
  const freq=fr?fr.value:"daily";
  const p=profGet();
  p.email=email; p.nl=p.nl||{}; p.nl.freq=freq;
  if(!Array.isArray(p.nl.companies))p.nl.companies=[];
  if(p.nl.watchlist===undefined)p.nl.watchlist=true;
  if(!p.joined)p.joined=new Date().toISOString();
  profSave(p);
  renderNlBox(); renderProfPanel();
  showToast("Subscribed — "+(freq==="weekly"?"weekly digest":"daily brief")+" to "+email+". Demo — no email is actually sent.");
}

/* ---------- profile: signup, newsletter prefs, Catalyst Call performance ---------- */
const PKEY='oncoasia_profile';
const CO_ALERTS=['9926.HK','1801.HK','9688.HK','6160.HK','9995.HK','600276.SH','1877.HK'];
function profGet(){
  if(window.OncoProf) return window.OncoProf.get();
  try{ const p=JSON.parse(localStorage.getItem(PKEY)); if(p&&typeof p==="object")return p; }catch(e){}
  return {name:"Guest",stars:0,misses:0,calls:[],created:false};
}
function profSave(p){ try{ localStorage.setItem(PKEY,JSON.stringify(p)); }catch(e){} }
function openProfileModal(){
  const m=document.getElementById('profModal'); if(!m)return;
  if(!document.getElementById('pmForm'))return;
  const p=profGet();
  document.getElementById('pmName').value=p.created?(p.name||""):"";
  document.getElementById('pmName').placeholder=p.created?"":"e.g. H. Zhang · Shanghai";
  document.getElementById('pmEmail').value=p.email||"";
  const freq=(p.nl&&p.nl.freq)?p.nl.freq:"daily";
  document.querySelectorAll('input[name="pmFreq"]').forEach(r=>{ r.checked=(r.value===freq); });
  const host=document.getElementById('pmCos'); host.innerHTML="";
  const saved=(p.nl&&Array.isArray(p.nl.companies))?p.nl.companies:[];
  CO_ALERTS.forEach(t=>{
    const f=coFind(t), nm=f?f.c.en:t;
    const l=document.createElement('label'); l.className='opt';
    const cb=document.createElement('input'); cb.type='checkbox'; cb.value=t;
    if(saved.indexOf(t)>=0)cb.checked=true;
    l.appendChild(cb); l.appendChild(document.createTextNode(' '+nm+' · '+t));
    host.appendChild(l);
  });
  document.getElementById('pmWL').checked=!!(p.nl&&p.nl.watchlist);
  document.getElementById('pmTitle').textContent=p.created?"Edit your profile":"Create your profile";
  document.getElementById('pmSave').textContent=p.created?"Save changes":"Create profile";
  document.getElementById('pmErr').hidden=true;
  m.hidden=false;
  setTimeout(()=>{ const n=document.getElementById('pmName'); if(n)n.focus(); },50);
}
function closeProfileModal(){ const m=document.getElementById('profModal'); if(m)m.hidden=true; }
const pmFormEl=document.getElementById('pmForm');
if(pmFormEl) pmFormEl.addEventListener('submit',function(e){
  e.preventDefault();
  const name=document.getElementById('pmName').value.trim();
  const email=document.getElementById('pmEmail').value.trim();
  const err=document.getElementById('pmErr');
  if(!name){ err.textContent="Please enter a display name."; err.hidden=false; return; }
  if(!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)){ err.textContent="Please enter a valid email address."; err.hidden=false; return; }
  const p=profGet();
  const wasCreated=!!p.created;
  p.name=name.slice(0,24); p.email=email;
  p.nl=p.nl||{};
  const fr=document.querySelector('input[name="pmFreq"]:checked');
  p.nl.freq=fr?fr.value:"daily";
  p.nl.companies=Array.from(document.querySelectorAll('#pmCos input:checked')).map(c=>c.value);
  p.nl.watchlist=document.getElementById('pmWL').checked;
  if(typeof p.stars!=="number")p.stars=0;
  if(typeof p.misses!=="number")p.misses=0;
  if(!Array.isArray(p.calls))p.calls=[];
  if(!p.joined)p.joined=new Date().toISOString();
  p.created=true;
  profSave(p);
  closeProfileModal();
  renderProfPanel(); renderNlBox();
  if(window.OncoProf&&window.OncoProf.refresh)window.OncoProf.refresh();
  const freqTxt=p.nl.freq==="weekly"?"weekly digest":(p.nl.freq==="daily"?"daily brief":"no newsletter");
  const nc=p.nl.companies.length;
  showToast((wasCreated?"Profile updated":"Profile created — welcome, "+p.name)+" · "+freqTxt+(nc?" + "+nc+" company alert"+(nc>1?"s":""):"")+(p.nl.watchlist?" + watchlist picks":"")+". Demo — no email is actually sent.");
});
function renderProfPanel(){
  const host=document.getElementById('profPanel'); if(!host)return;
  const p=profGet();
  if(!p.created){
    host.innerHTML='<div class="pf-top"><div><span class="pf-name">'+(p.name||"Guest")+'</span> <span class="pf-mail">· guest profile — your Catalyst Call record is tracked, but nothing is subscribed yet</span></div>'+
      '<button type="button" class="btn primary pf-edit" id="pfCreate">Create profile →</button></div>'+
      '<p class="pf-blurb">Create a profile to subscribe to the OncoAsia Brief — <b>daily</b>, <b>weekly</b>, or <b>company-specific</b> alerts — and keep a running record of your Catalyst Calls: every Yes/No call, its outcome, and your ★ record. Stored in this browser, no account needed.</p>';
    const b=document.getElementById('pfCreate'); if(b)b.onclick=openProfileModal;
    return;
  }
  const calls=Array.isArray(p.calls)?p.calls:[];
  let res=0,ok=0;
  calls.forEach(c=>{ if(c.st==="hit"||c.st==="miss"){ res++; if((c.call==="yes")===(c.st==="hit"))ok++; } });
  const pend=calls.length-res;
  const acc=res?Math.round(ok/res*100)+"%":"—";
  const nl=p.nl||{};
  const cos=(Array.isArray(nl.companies)?nl.companies:[]).map(t=>{ const f=coFind(t); return f?f.c.en:t; });
  const freqTxt=nl.freq==="weekly"?"Weekly digest · Mondays":(nl.freq==="daily"?"Daily brief · 07:00 Beijing":"Not subscribed");
  const wlN=getWL().length;
  const since=p.joined?new Date(p.joined).toLocaleDateString("en-GB",{year:"numeric",month:"short",day:"numeric"}):"";
  let hist="";
  if(calls.length){
    hist='<div class="pf-hist"><h4>Catalyst Call record</h4>'+calls.map(c=>{
      const yes=c.call==="yes";
      const out=c.st==="pending"
        ?'<span class="pf-out pend">Pending'+(c.win?" · "+c.win:"")+'</span>'
        :(c.st==="hit"
          ?'<span class="pf-out '+(yes?"ok":"bad")+'">★ HIT — your '+(yes?"YES":"NO")+' call was '+(yes?"correct":"wrong")+'</span>'
          :'<span class="pf-out '+(yes?"bad":"ok")+'">MISS — your '+(yes?"YES":"NO")+' call was '+(yes?"wrong":"correct")+'</span>');
      return '<div class="pf-row"><span class="co">'+c.co+'</span><span class="pf-callchip '+(yes?"cy":"cn")+'">'+(yes?"YES":"NO")+'</span>'+out+'</div>';
    }).join('')+'</div>';
  }
  host.innerHTML=
    '<div class="pf-top"><div><span class="pf-name">'+p.name+'</span>'+(p.email?' <span class="pf-mail">'+p.email+'</span>':'')+(since?'<div class="pf-since">Profile created '+since+' · stored in this browser</div>':'')+'</div>'+
    '<button type="button" class="btn ghost pf-edit" id="pfEdit">Edit profile</button></div>'+
    '<div class="pf-nl"><b>Newsletter:</b> '+freqTxt+(cos.length?" · company alerts: "+cos.join(", "):"")+((nl.watchlist&&wlN)?" · watchlist companies ("+wlN+")":"")+'</div>'+
    '<div class="pf-stats">'+
      '<div class="pf-stat star"><b>★ '+p.stars+'</b><span>Stars earned</span></div>'+
      '<div class="pf-stat"><b>'+p.misses+'</b><span>Wrong calls</span></div>'+
      '<div class="pf-stat"><b>'+acc+'</b><span>Accuracy</span></div>'+
      '<div class="pf-stat"><b>'+calls.length+'</b><span>Calls made'+(pend?" · "+pend+" pending":"")+'</span></div>'+
    '</div>'+hist;
  const eb=document.getElementById('pfEdit'); if(eb)eb.onclick=openProfileModal;
}
function renderNlBox(){
  const p=profGet();
  const em=document.getElementById('nlEmail');
  if(em&&p.email&&!em.value)em.value=p.email;
  if(p.nl&&p.nl.freq&&p.nl.freq!=="none"){
    const r=document.querySelector('input[name="nlFreq"][value="'+p.nl.freq+'"]');
    if(r)r.checked=true;
  }
  const ok=document.getElementById('nlOk');
  if(!ok)return;
  const sub=!!(p.email&&p.nl&&p.nl.freq&&p.nl.freq!=="none");
  ok.hidden=!sub;
  if(sub){
    const nc=(p.nl.companies&&p.nl.companies.length)||0, wlN=getWL().length;
    ok.textContent="✓ Subscribed — "+(p.nl.freq==="weekly"?"weekly digest":"daily brief")+" to "+p.email+(nc?" + "+nc+" company alert"+(nc>1?"s":""):"")+((p.nl.watchlist&&wlN)?" + watchlist":"")+". Manage in your profile.";
  }
}
const pmCancelEl=document.getElementById('pmCancel');
if(pmCancelEl) pmCancelEl.addEventListener('click',closeProfileModal);
const pmModalEl=document.getElementById('profModal');
if(pmModalEl) pmModalEl.addEventListener('click',function(e){ if(e.target===this)closeProfileModal(); });
document.addEventListener('keydown',function(e){ if(e.key==="Escape")closeProfileModal(); });
window.oncoCallsChanged=function(){ renderProfPanel(); renderNlBox(); };
const cgHostEl=document.getElementById('coGroups');
if(cgHostEl) cgHostEl.addEventListener('click',e=>{
  const b=e.target.closest('.co-star'); if(b) toggleWL(b.dataset.tkr);
});
const wlHostEl=document.getElementById('wlList');
if(wlHostEl) wlHostEl.addEventListener('click',e=>{
  const b=e.target.closest('.wl-rm'); if(b) toggleWL(b.dataset.tkr);
});
renderStars(); renderProfile(); renderProfPanel(); renderNlBox();
loadDir(); setInterval(loadDir,60000);
} catch (err) { console.warn('widget subsystem skipped:', err && err.message); }

(function(){
  /* Catalyst pool: 5 active calls — window coverage of next month / next quarter / within
     6 months, spanning HKEX names and US-listed Zai Lab (ZLAB) and BeOne (BGNE, ex-BeiGene)
     — plus 2 reserve catalysts. When an active call resolves (hit, or void at its deadline)
     it is replaced by the next reserve catalyst. */
  var POOL=[
    {co:"Akeso Biologics 康方生物",tick:"HKEX: 9926.HK",win:"next month",wo:1,cat:"CN approval: NMPA priority-review decision on ivonescimab + chemo in first-line biliary tract cancer, after the Phase III HARMONi-GI1 overall-survival win — decision by 11 Jan 2027 or the call is void.",v:186,vy:131,vn:55,st:"pending",res:"NMPA decision expected by 11 Jan 2027",lnk:"story/akeso-harmoni-gi1.html",out:"hit"},
    {co:"Innovent Biologics 信达生物",tick:"HKEX: 1801.HK",win:"next quarter",wo:2,cat:"Named-asset out-licensing: Innovent's IBI363 (PD-1/VEGF) lands at an MNC — first signed deal by 31 Mar 2027 or the call is void.",v:121,vy:74,vn:47,st:"pending",res:"first signed IBI363 deal expected by 31 Mar 2027",lnk:"story/fierce-pd1vegf.html",out:"hit"},
    {co:"Zai Lab 再鼎医药",tick:"Nasdaq: ZLAB · HKEX: 9688.HK",win:"next quarter",wo:3,cat:"Clinical outcome: Zoci (zocilurtatug pelitecan, DLL3 ADC) Phase 1/2 neuroendocrine-carcinoma expansion — ORR confirmed in updated analysis by 28 Feb 2027, following the FDA orphan-drug designation.",v:104,vy:69,vn:35,st:"pending",res:"updated analysis expected by 28 Feb 2027",lnk:"story/zailab-zoci.html",out:"hit"},
    {co:"BeOne Medicines 百济神州 (ex-BeiGene)",tick:"Nasdaq: BGNE · HKEX: 6160.HK",win:"within 6 months",wo:4,cat:"US approval: FDA decision on a new BRUKINSA (zanubrutinib) indication — US decision by 30 Jun 2027 or the call is void.",v:96,vy:41,vn:55,st:"pending",res:"FDA decision expected by 30 Jun 2027",lnk:"story/fda-foreign-clinical-data.html",out:"miss"},
    {co:"RemeGen 荣昌生物",tick:"HKEX: 9995.HK",win:"within 6 months",wo:5,cat:"CN approval or named-asset out-licensing: Aidixi (disitamab vedotin) HER2 urothelial-cancer expansion — approval or signed deal by 30 Jun 2027 or the call is void.",v:143,vy:66,vn:77,st:"pending",res:"decision or signed deal expected by 30 Jun 2027",lnk:"story/wuxi-fresenius-adc.html",out:"miss"},
    {co:"Akeso Biologics 康方生物",tick:"HKEX: 9926.HK",win:"next quarter",wo:6,cat:"Clinical outcome: HARMONi-6 updated Phase III analysis confirms the PFS win for ivonescimab + chemo in 1L squamous NSCLC — readout by 28 Feb 2027.",v:97,vy:60,vn:37,st:"pending",res:"readout expected by 28 Feb 2027",lnk:"story/akeso-harmoni-gi1.html",out:"hit"},
    {co:"RemeGen 荣昌生物",tick:"HKEX: 9995.HK",win:"within 6 months",wo:7,cat:"US approval: FDA decision on Aidixi (disitamab vedotin) in HER2 urothelial cancer — US decision by 30 Jun 2027 or the call is void.",v:88,vy:39,vn:49,st:"pending",res:"FDA decision expected by 30 Jun 2027",lnk:"story/wuxi-fresenius-adc.html",out:"miss"}
  ];
  var SAMPLE=[
    {n:"H. Zhang · Shanghai",s:14,m:3},
    {n:"M. Tanaka · Tokyo",s:11,m:5},
    {n:"P. Silva · Hong Kong",s:9,m:2},
    {n:"A. Iyer · Mumbai",s:7,m:4},
    {n:"K. Park · Seoul",s:5,m:6}
  ];
  var card=document.getElementById("pollCard");
  var profBar=document.getElementById("profBar");
  var leadList=document.getElementById("leadList");
  if(!card||!profBar||!leadList)return;
  var VKEY="oncoasia_poll_vote",PKEY="oncoasia_profile",RKEY="oncoasia_poll_pool";
  var active=[0,1,2,3,4],resolved={};
  try{
    var rs=JSON.parse(localStorage.getItem(RKEY));
    if(rs&&rs.active&&rs.active.length===5&&rs.active.every(function(i){return typeof i==="number"&&POOL[i];})){
      active=rs.active;resolved=rs.res||{};
      active.forEach(function(i){if(i>=0&&resolved[i])POOL[i].st=resolved[i];});
    }
  }catch(e){}
  var prof=null;
  try{prof=JSON.parse(localStorage.getItem(PKEY));}catch(e){}
  if(!prof||typeof prof.stars!=="number"||typeof prof.name!=="string"){
    prof={name:"Guest-"+(1000+Math.floor(Math.random()*9000)),stars:0,misses:0,calls:[]};
    try{localStorage.setItem(PKEY,JSON.stringify(prof));}catch(e){}
  }
  var votes={};
  try{var raw=localStorage.getItem(VKEY);if(raw){var o=JSON.parse(raw);if(o&&o.calls&&typeof o.calls==="object")votes=o.calls;}}catch(e){}
  function saveVotes(){try{localStorage.setItem(VKEY,JSON.stringify({calls:votes}));}catch(e){}}
  function saveProf(){try{localStorage.setItem(PKEY,JSON.stringify(prof));}catch(e){}}
  function savePool(){try{localStorage.setItem(RKEY,JSON.stringify({active:active,res:resolved}));}catch(e){}}
  window.OncoProf={get:function(){return prof;},save:saveProf,refresh:function(){renderProf();renderLead();}};
  function renderProf(){
    profBar.innerHTML='<span class="prof-chip">Your profile</span> <button type="button" class="prof-name" id="profName" title="'+(prof.created?"Edit your profile":"Create your profile")+'">'+prof.name+'</button>'+
      '<span class="prof-star" title="Stars earned from correct Yes/No calls">★ '+prof.stars+'</span>'+
      '<span class="prof-meta">'+prof.calls.length+' call'+(prof.calls.length===1?"":"s")+' · '+prof.misses+' miss'+(prof.misses===1?"":"es")+'</span>'+
      (prof.created?'':'<button type="button" class="prof-cta" id="profCreate" title="Subscribe to the brief and track your Catalyst Call record">Create profile →</button>');
    document.getElementById("profName").onclick=function(){ openProfileModal(); };
    var pc=document.getElementById("profCreate");
    if(pc)pc.onclick=function(){ openProfileModal(); };
  }
  function renderLead(){
    var rows=SAMPLE.slice(0,4);
    rows.push({n:prof.name+" · you",s:prof.stars,m:prof.misses,you:true});
    rows.sort(function(a,b){return b.s-a.s||a.m-b.m;});
    leadList.innerHTML="";
    rows.forEach(function(r,idx){
      var li=document.createElement("li");
      if(r.you)li.className="you";
      li.innerHTML='<span class="lead-rank">'+(idx+1)+'</span><span class="lead-nm">'+r.n+'</span><span class="lead-sc">★ '+r.s+'<small>'+r.s+' hit · '+r.m+' miss</small></span>';
      leadList.appendChild(li);
    });
  }
  function resolveNearest(){
    var pend=[];active.forEach(function(i){if(i>=0&&POOL[i].st==="pending")pend.push(i);});
    if(!pend.length)return;
    pend.sort(function(a,b){return POOL[a].wo-POOL[b].wo;});
    var i=pend[0],p=POOL[i],slot=active.indexOf(i);
    p.st=p.out;resolved[i]=p.st;
    var k=5;while(k<POOL.length&&active.indexOf(k)!==-1)k++;
    var msg=p.co.split(" ")[0]+" resolved "+(p.st==="hit"?"as a hit ★":"as missed")+" — ";
    if(k<POOL.length){active[slot]=k;msg+="replaced by "+POOL[k].co.split(" ")[0]+" · "+POOL[k].win+".";}
    else{active[slot]=-1;msg+="no reserve left — slot closed.";}
    for(var c=0;c<prof.calls.length;c++){
      if(prof.calls[c].i===i){
        var yn=prof.calls[c].call;
        prof.calls[c].st=p.st;
        if(yn!=="yes"&&yn!=="no")continue;
        if((yn==="yes")===(p.st==="hit")){prof.stars++;msg+=" Your "+yn.toUpperCase()+" call was correct — ★.";}
        else{prof.misses++;msg+=" Your "+yn.toUpperCase()+" call was wrong.";}
      }
    }
    saveProf();savePool();showToast(msg);render();renderProf();renderLead();
    if(window.oncoCallsChanged)window.oncoCallsChanged();
  }
  function answerCall(pi,yn){
    var p=POOL[pi];
    if(!p||p.st!=="pending")return;
    if(yn!=="yes"&&yn!=="no")return;
    var cur=votes[pi];
    if(cur===yn)return;
    if(cur==="yes")p.vy--;else if(cur==="no")p.vn--;
    if(yn==="yes")p.vy++;else p.vn++;
    votes[pi]=yn;
    var found=false;
    for(var c=0;c<prof.calls.length;c++){
      if(prof.calls[c].i===pi){prof.calls[c].call=yn;prof.calls[c].st=p.st;found=true;break;}
    }
    if(!found)prof.calls.push({i:pi,co:p.co,call:yn,st:p.st,win:p.win});
    saveProf();saveVotes();
    showToast(cur?("Call changed — "+(yn==="yes"?"YES, catalyst hits":"NO, it does not hit")+"."):(yn==="yes"?"Vote locked — YES, catalyst hits. The ★ lands when it resolves.":"Vote locked — NO, it does not hit. A correct NO earns a ★ if it misses."));
    render();renderProf();renderLead();
    if(window.oncoCallsChanged)window.oncoCallsChanged();
  }
  function callText(pi,p){
    var yn=votes[pi];
    if(!yn)return p.st==="hit"?"resolved: ★ HIT":"resolved: MISS";
    var ok=(yn==="yes")===(p.st==="hit");
    return "your call: "+yn.toUpperCase()+" — "+(ok?"correct ★":"wrong");
  }
  function render(){
    card.innerHTML="";
    active.forEach(function(pi){
      if(pi<0)return;
      var p=POOL[pi];
      var tv=p.vy+p.vn,yp=tv?Math.round(p.vy/tv*100):0,np=tv?100-yp:0;
      var answered=votes[pi]==="yes"||votes[pi]==="no";
      var done=p.st!=="pending";
      var chip=done?(p.st==="hit"?'<span class="st-chip hit">★ HIT</span>':'<span class="st-chip miss">MISS</span>'):"";
      var b=document.createElement("div");
      b.className="poll-opt";
      b.innerHTML='<span class="poll-top"><span class="poll-co">'+p.co+'</span><span class="poll-tick">'+p.tick+' · '+p.win+'</span><a class="poll-link" href="'+p.lnk+'" onclick="event.stopPropagation()">catalyst brief →</a>'+chip+'</span>'+
        '<span class="poll-cat">'+p.cat+'</span>'+
        (done?'<span class="poll-res">'+p.res+'</span>':'')+
        (!done
          ?'<span class="poll-vote">'+
             '<button type="button" class="poll-yn yes'+(votes[pi]==="yes"?" on":"")+'" data-pi="'+pi+'" data-yn="yes">Yes, catalyst hits</button>'+
             '<button type="button" class="poll-yn no'+(votes[pi]==="no"?" on":"")+'" data-pi="'+pi+'" data-yn="no">No, it does not hit</button>'+
             (answered?'<span class="poll-yourcall">your call: '+votes[pi].toUpperCase()+' — tap the other side to change</span>':'')+
           '</span>'
          :'')+
        ((answered||done)
          ?'<span class="poll-bar show"><i class="py" data-w="'+yp+'"></i><i class="pn" data-w="'+np+'"></i></span>'+
           '<span class="poll-row2 show"><span>Yes '+p.vy+' ('+yp+'%) · No '+p.vn+' ('+np+'%)</span><span>'+(done?callText(pi,p):"")+'</span></span>'
          :'');
      if(!done){
        var btns=b.querySelectorAll(".poll-yn");
        for(var q=0;q<btns.length;q++){
          (function(btn){btn.onclick=function(){answerCall(parseInt(btn.getAttribute("data-pi"),10),btn.getAttribute("data-yn"));};})(btns[q]);
        }
      }
      card.appendChild(b);
    });
    var f=document.createElement("div");
    f.className="poll-foot";
    f.innerHTML="Answer <b>Yes</b> or <b>No</b> on each catalyst — you can vote on every one, and change a call until it resolves. A correct call (Yes + hit, or No + miss) earns a ★; a wrong call counts as a miss. Resolved catalysts are replaced by the next in the pool. Sample poll — not investment advice. "
      +'<button type="button" class="poll-demo" id="pollDemo">Sample: resolve nearest catalyst →</button>';
    card.appendChild(f);
    var db=document.getElementById("pollDemo");
    if(db)db.onclick=resolveNearest;
    requestAnimationFrame(function(){
      var bars=card.querySelectorAll(".poll-bar i");
      for(var i=0;i<bars.length;i++)bars[i].style.width=bars[i].getAttribute("data-w")+"%";
    });
  }
  render();renderProf();renderLead();
  if(window.oncoCallsChanged)window.oncoCallsChanged();
})();
