'use strict';
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const PORT = Number(process.env.PORT || 10000);
const ADMIN_USERNAME = process.env.ADMIN_USERNAME || '';
const ADMIN_PASSWORD = process.env.ADMIN_PASSWORD || '';
const BRIDGE_TOKEN = process.env.FIVEM_BRIDGE_TOKEN || '';
const PUBLIC_DIR = path.join(__dirname, 'public');
const sessions = new Map(), attempts = new Map();
const SESSION_MS = 8 * 60 * 60 * 1000;
let latestSnapshot = null, lastSeen = 0, pendingAction = null, monitoringTarget = null;
const monitorFrames = new Map();
function hash(v) { return crypto.createHash('sha256').update(String(v)).digest(); }
function equal(a,b) { return crypto.timingSafeEqual(hash(a),hash(b)); }
function send(res,status,data,headers={}) { const body=(typeof data==='string'||Buffer.isBuffer(data))?data:JSON.stringify(data); res.writeHead(status,{'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer',...headers});res.end(body); }
function cookie(req,name){const raw=req.headers.cookie||'';const f=raw.split(';').map(x=>x.trim()).find(x=>x.startsWith(name+'='));return f?decodeURIComponent(f.slice(name.length+1)):'';}
function sessionFor(req){const id=cookie(req,'glrp_session'),s=sessions.get(id);if(!s||s.expires<Date.now()){if(id)sessions.delete(id);return null;}s.expires=Date.now()+SESSION_MS;return s;}
function jsonBody(req,max=65536){return new Promise((resolve,reject)=>{let raw='';req.on('data',c=>{raw+=c;if(raw.length>max){reject(new Error('Aanvraag te groot'));req.destroy();}});req.on('end',()=>{try{resolve(raw?JSON.parse(raw):{});}catch{reject(new Error('Ongeldige JSON'));}});req.on('error',reject);});}
function sameOrigin(req){const o=req.headers.origin;if(!o)return true;try{return new URL(o).host===req.headers.host;}catch{return false;}}
function bridgeAuth(req){const h=req.headers.authorization||'';return !!BRIDGE_TOKEN&&BRIDGE_TOKEN.length>=32&&equal(h,`Bearer ${BRIDGE_TOKEN}`);}
function online(){return !!latestSnapshot && Date.now()-lastSeen<30000;}
function cleanSnapshot(s){if(!s||typeof s!=='object'||!Array.isArray(s.spelers)||!Array.isArray(s.bans)||!Array.isArray(s.detecties))return null;return s;}
const server=http.createServer(async(req,res)=>{
 const pathname=new URL(req.url,`http://${req.headers.host||'localhost'}`).pathname;
 try{
  if(req.method==='GET'&&pathname==='/health')return send(res,200,{ok:true,service:'GLRP Shield',bridgeConfigured:!!BRIDGE_TOKEN,serverOnline:online()});
  if(pathname.startsWith('/bridge/')){
   if(!bridgeAuth(req))return send(res,401,{ok:false,error:'Bridge niet geautoriseerd.'});
   if(req.method==='POST'&&pathname==='/bridge/poll'){
    const body=await jsonBody(req,1024*1024);const snap=cleanSnapshot(body.snapshot);
    if(snap){
      latestSnapshot=snap;lastSeen=Date.now();
      if(monitoringTarget!==null && !snap.spelers.some(p=>Number(p.id)===monitoringTarget)){monitorFrames.delete(monitoringTarget);monitoringTarget=null;}
    }
    return send(res,200,{ok:true,action:pendingAction?{id:pendingAction.id,body:pendingAction.body}:null});
   }
   if(req.method==='POST'&&pathname==='/bridge/frame'){
    const body=await jsonBody(req,2*1024*1024);
    const id=Number(body.playerId), image=body.image;
    if(!Number.isInteger(id)||id!==monitoringTarget||typeof image!=='string'||!/^data:image\/jpeg;base64,/.test(image)||image.length>1400000)
      return send(res,403,{ok:false,error:'Screenshot niet toegestaan voor deze monitoringsessie.'});
    monitorFrames.set(id,{image,at:Date.now()});
    return send(res,200,{ok:true},{'Content-Type':'application/json; charset=utf-8'});
   }
   if(req.method==='POST'&&pathname==='/bridge/result'){
    const body=await jsonBody(req,8192);
    if(pendingAction&&body.id===pendingAction.id){pendingAction.result={ok:!!body.ok,message:String(body.message||'')};pendingAction.done=true;}
    return send(res,200,{ok:true});
   }
   return send(res,404,{ok:false,error:'Bridge-route niet gevonden.'});
  }
  if(req.method==='POST'&&pathname==='/bot/action'){
   const token=req.headers['x-glrp-bot-token']||'';
   if(!process.env.BOT_API_TOKEN||process.env.BOT_API_TOKEN.length<32||!equal(token,process.env.BOT_API_TOKEN))
     return send(res,401,{ok:false,error:'Bot niet geautoriseerd.'});
   const body=await jsonBody(req,8192);
   const allowed=['kick','ban','unban'];
   if(!allowed.includes(body.action))return send(res,400,{ok:false,error:'Actie niet toegestaan.'});
   if(!online())return send(res,503,{ok:false,error:'FiveM Bridge is offline.'});
   if(pendingAction)return send(res,409,{ok:false,error:'Er wordt al een actie verwerkt.'});
   const task={id:crypto.randomBytes(12).toString('hex'),body,created:Date.now(),done:false,result:null};pendingAction=task;
   const until=Date.now()+20000;while(!task.done&&Date.now()<until)await new Promise(r=>setTimeout(r,200));
   if(!task.done){if(pendingAction===task)pendingAction=null;return send(res,504,{ok:false,error:'FiveM reageerde niet op tijd.'});}
   if(pendingAction===task)pendingAction=null;
   return send(res,task.result.ok?200:400,{ok:task.result.ok,message:task.result.message});
  }
  if(req.method==='POST'&&pathname==='/api/login'){
   if(!sameOrigin(req))return send(res,403,{ok:false,error:'Ongeldige herkomst.'});
   const ip=req.headers['x-forwarded-for']?.split(',')[0]?.trim()||req.socket.remoteAddress||'unknown';const a=attempts.get(ip)||{count:0,until:0};
   if(a.until>Date.now()&&a.count>=8)return send(res,429,{ok:false,error:'Te veel inlogpogingen. Probeer later opnieuw.'});
   const input=await jsonBody(req,2048);
   if(!ADMIN_USERNAME||!ADMIN_PASSWORD)return send(res,503,{ok:false,error:'Adminlogin is nog niet ingesteld in Render.'});
   if(typeof input.username!=='string'||typeof input.password!=='string'||!equal(input.username,ADMIN_USERNAME)||!equal(input.password,ADMIN_PASSWORD)){a.count++;a.until=Date.now()+600000;attempts.set(ip,a);return send(res,401,{ok:false,error:'Gebruikersnaam of wachtwoord is onjuist.'});}
   attempts.delete(ip);const id=crypto.randomBytes(32).toString('hex');sessions.set(id,{expires:Date.now()+SESSION_MS});return send(res,200,{ok:true},{'Set-Cookie':`glrp_session=${id}; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=${SESSION_MS/1000}`});
  }
  if(req.method==='POST'&&pathname==='/api/logout'){if(!sameOrigin(req))return send(res,403,{ok:false,error:'Ongeldige herkomst.'});sessions.delete(cookie(req,'glrp_session'));return send(res,200,{ok:true},{'Set-Cookie':'glrp_session=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0'});}
  if(pathname.startsWith('/api/')){
   if(!sessionFor(req))return send(res,401,{ok:false,error:'Je sessie is verlopen. Log opnieuw in.'});if(!sameOrigin(req))return send(res,403,{ok:false,error:'Ongeldige herkomst.'});
   if(req.method==='GET'&&pathname.startsWith('/api/monitor/')){
    const id=Number(pathname.split('/').pop()), frame=monitorFrames.get(id);
    if(!frame||Date.now()-frame.at>7000)return send(res,404,{ok:false,error:'Wachten op screenshot van speler.'});
    return send(res,200,{ok:true,image:frame.image,at:frame.at});
   }
   if(req.method==='GET'&&pathname==='/api/data'){
    if(!online())return send(res,503,{ok:false,error:'FiveM Bridge is offline. Controleer of de resource draait en de tokens overeenkomen.'});
    return send(res,200,{ok:true,data:latestSnapshot,serverOnline:true,lastSeen});
   }
   if(req.method==='POST'&&pathname==='/api/action'){
    const body=await jsonBody(req,8192);const allowed=['kick','ban','unban','setDetection','monitorStart','monitorStop'];if(!allowed.includes(body.action))return send(res,400,{ok:false,error:'Deze actie is niet toegestaan.'});
    if(!online())return send(res,503,{ok:false,error:'FiveM Bridge is offline; actie niet verstuurd.'});
    if(pendingAction)return send(res,409,{ok:false,error:'Er wordt nog een andere actie verwerkt. Probeer opnieuw.'});
    const task={id:crypto.randomBytes(12).toString('hex'),body,created:Date.now(),done:false,result:null};pendingAction=task;
    const until=Date.now()+20000;while(!task.done&&Date.now()<until)await new Promise(r=>setTimeout(r,200));
    if(!task.done){if(pendingAction===task)pendingAction=null;return send(res,504,{ok:false,error:'FiveM reageerde niet op tijd. Controleer de Bridge-verbinding.'});}
    if(pendingAction===task)pendingAction=null;
    if(task.result.ok && body.action==='monitorStart') monitoringTarget=Number(body.playerId);
    if(task.result.ok && body.action==='monitorStop') { if(monitoringTarget!==null) monitorFrames.delete(monitoringTarget); monitoringTarget=null; }
    return send(res,task.result.ok?200:400,{ok:task.result.ok,message:task.result.message});
   }
   return send(res,404,{ok:false,error:'API-route niet gevonden.'});
  }
  if(req.method!=='GET'&&req.method!=='HEAD')return send(res,405,'Methode niet toegestaan');
  const relative=(pathname==='/'?'index.html':decodeURIComponent(pathname.slice(1))).replace(/\\/g,'/');
  const full=path.resolve(PUBLIC_DIR,relative);
  if(full!==PUBLIC_DIR && !full.startsWith(PUBLIC_DIR+path.sep))return send(res,403,'Verboden');
  if(!fs.existsSync(full)||!fs.statSync(full).isFile())return send(res,404,'Niet gevonden');
  const ext=path.extname(full).toLowerCase();
  const types={'.html':'text/html; charset=utf-8','.css':'text/css; charset=utf-8','.js':'application/javascript; charset=utf-8','.webp':'image/webp','.png':'image/png','.jpg':'image/jpeg','.svg':'image/svg+xml'};
  const type=types[ext]||'application/octet-stream';
  const content=fs.readFileSync(full);
  return send(res,200,req.method==='HEAD'?'':content,{'Content-Type':type,'Content-Security-Policy':"default-src 'self'; connect-src 'self'; style-src 'self' 'unsafe-inline'; script-src 'self'; img-src 'self' data:; base-uri 'none'; frame-ancestors 'none'"});
 }catch(err){return send(res,500,{ok:false,error:err.message||'Interne fout.'});}
});
server.listen(PORT,'0.0.0.0',()=>{
 console.log(`GLRP Shield webpanel luistert op ${PORT}; Bridge ${BRIDGE_TOKEN?'ingesteld':'NIET ingesteld'}`);
});
