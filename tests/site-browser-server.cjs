const http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'..');
const allowed=new Set(['index.html','lista.html','privacidade.html','termos.html','style.css','lista.css','script.js','lista.js','cookies.js','waitlist-config.js','img/logo.png']);
const types={'.html':'text/html; charset=utf-8','.css':'text/css','.js':'application/javascript','.png':'image/png'};
http.createServer((req,res)=>{const name=new URL(req.url,'http://127.0.0.1:4174').pathname.slice(1)||'index.html';if(req.method!=='GET'||!allowed.has(name)){res.writeHead(404).end();return}res.writeHead(200,{'Content-Type':types[path.extname(name)],'Cache-Control':'no-store'});res.end(fs.readFileSync(path.join(root,name)))}).listen(4174,'127.0.0.1');