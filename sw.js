// FRONTLESS auf dem Home-Bildschirm (iPhone): startet und läuft auch ohne Internet.
// Angemeldet wird das nur in der installierten App (index.html, navigator.standalone), nie im normalen Browser.
// Seite und Listen kommen immer frisch aus dem Netz, die Kopie gilt nur ohne Verbindung. Spielteile ändern sich nie und kommen aus dem Speicher.
const PAGE='frontless-page-1',GAME='frontless-game-1';
const BASE=['./','versions.json','patchnotes.json','manifest.json','assets/bug.js','assets/logo.webp?2','assets/b1.woff2','assets/b2.woff2','assets/b3.woff2','assets/bg.webp','assets/icon-64.png?2'];
self.addEventListener('install',e=>{self.skipWaiting();e.waitUntil(caches.open(PAGE).then(c=>Promise.all(BASE.map(u=>c.add(new Request(u,{cache:'reload'})).catch(()=>{})))))});
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(n=>n.startsWith('frontless-')&&n!==PAGE&&n!==GAME).map(n=>caches.delete(n)))).then(()=>self.clients.claim())));
const good=r=>r&&r.ok&&r.status===200&&r.type==='basic';
// Die zwei zuletzt geladenen Versionen bleiben auf dem iPhone, ältere Teile gehen wieder weg
const tidy=async c=>{const K=await c.keys(),v=q=>(/\/v([\d.]+)\.\d+\.txt$/.exec(new URL(q.url).pathname)||[])[1],L=[...new Set(K.map(v))].slice(-2);await Promise.all(K.filter(q=>!L.includes(v(q))).map(q=>c.delete(q)))};
const part=async e=>{
  const c=await caches.open(GAME),hit=await c.match(e.request);if(hit)return hit;
  const r=await fetch(e.request);if(good(r)){const k=r.clone();e.waitUntil(c.put(e.request,k).then(()=>tidy(c)).catch(()=>{}))}return r;
};
const fresh=async e=>{
  const c=await caches.open(PAGE),key=e.request.mode==='navigate'&&!/\/games\//.test(e.request.url)?'./':e.request.url.split('?')[0];let t;
  const net=fetch(e.request).then(r=>{if(good(r))e.waitUntil(c.put(key,r.clone()).catch(()=>{}));return r});net.catch(()=>{});
  const old=()=>c.match(key,{ignoreSearch:true});
  // Sehr langsames Netz: nach 6 Sekunden reicht die Kopie
  try{return await Promise.race([net,new Promise((_,no)=>t=setTimeout(no,6000))])}catch(_){return await old()||net}finally{clearTimeout(t)}
};
self.addEventListener('fetch',e=>{
  const r=e.request,u=new URL(r.url);
  if(r.method!=='GET'||u.origin!==location.origin||r.cache==='reload'||r.headers.has('range')||/\.(mp4|ipa|mobileconfig)$/.test(u.pathname)||u.pathname.includes('/ios/'))return;
  e.respondWith(/\/games\/v[\d.]+\.\d+\.txt$/.test(u.pathname)?part(e):fresh(e));
});
