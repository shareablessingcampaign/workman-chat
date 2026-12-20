/* GearLink offline shell. Bump VER with every release. */
const VER='gearlink-v43',SHELL=['./','index.html','config.js','idcheck.js','manifest.webmanifest','favicon.svg','icon-192.png','icon-512.png','img/hero1.webp','img/hero2.webp','img/hero3.webp'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(VER).then(c=>Promise.allSettled(SHELL.map(u=>c.add(new Request(u,{cache:'reload'}))))))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!==VER&&x.startsWith('gearlink-')).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});
self.addEventListener('message',e=>{if(e.data==='skip')self.skipWaiting()});
self.addEventListener('fetch',e=>{const r=e.request;if(r.method!=='GET')return;const u=new URL(r.url);
 // pinned database library from the CDN: cache-first (the version never changes)
 if(u.hostname==='cdn.jsdelivr.net'&&/supabase-js@2\.45\.4/.test(u.pathname)){e.respondWith(caches.open(VER).then(c=>c.match(r).then(h=>h||fetch(r).then(n=>{if(n&&n.ok)c.put(r,n.clone());return n}))));return}
 // everything else on another host (Supabase, Google, maps): never touched
 if(u.origin!==location.origin)return;
 // our own files: network first, saved copy when offline
 e.respondWith(fetch(r).then(n=>{if(n&&n.ok){const cp=n.clone();caches.open(VER).then(c=>c.put(r,cp))}return n}).catch(()=>caches.match(r,{ignoreSearch:true}).then(h=>h||(r.mode==='navigate'?caches.match('index.html'):undefined)||new Response('Offline',{status:503}))))});
self.addEventListener('notificationclick',e=>{e.notification.close();e.waitUntil(self.clients.matchAll({type:'window',includeUncontrolled:true}).then(l=>{for(const c of l){if('focus' in c)return c.focus()}return self.clients.openWindow('./')}))});
