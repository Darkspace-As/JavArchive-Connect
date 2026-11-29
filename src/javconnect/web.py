"""Local responsive, read-only workspace; all record values use textContent."""
HTML = """<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light dark"><title>JavConnect · 本地资料工作台</title><link rel="manifest" href="/manifest.webmanifest"><meta name="theme-color" content="#245c52"><link rel="stylesheet" href="/app.css"><script defer src="/app.js"></script></head>
<body><a class="skip" href="#main">跳至主要内容</a><div class="shell">
<aside class="sidebar"><div class="brand"><span class="mark" aria-hidden="true">J</span><div><strong>JavConnect</strong><small>本地资料工作台</small></div></div>
<nav class="navigation" aria-label="主导航"><a href="#home" data-view="home">首页</a><a href="#search" data-view="search">资料搜索</a><a href="#about" data-view="about">关于与使用说明</a></nav>
<div class="sidebar-note"><span class="dot"></span> 本机游客模式<br><small>无需账号 · 只读</small></div></aside>
<main id="main" tabindex="-1"><header class="top"><span>独立 Web 工作台</span><span class="tag">本机开发版</span></header>
<section id="home" class="view"><div class="hero"><p class="eyebrow">LOCAL WORKSPACE</p><h1>让资料井然有序。</h1><p>浏览和查询已明确允许公开的普通本地资料。无需登录，不自动保存。</p><a class="primary" href="#search">开始搜索</a></div>
<div class="tiles"><article><h2>本地资料</h2><p id="home-count" role="status">尚未查询</p><a href="#search">浏览资料</a></article><article><h2>私人管理</h2><p>收藏、清单、笔记及同步暂由独立桌面工具管理。</p><a href="#about">查看使用方式</a></article></div></section>
<section id="search-view" class="view" hidden><h1>资料搜索</h1><p class="muted">仅查询已允许公开的本地普通资料。</p><form id="search"><label for="q">搜索资料名称或编号</label><div class="bar"><input id="q" maxlength="200" type="search" autocomplete="off" placeholder="输入关键词"><button class="primary">搜索</button><button id="clear-query" type="button">清空</button></div><div class="filters"><label for="scope">来源</label><select id="scope"><option value="local">本地资料</option><option value="all">全部已启用来源</option></select><label for="page-size">每页</label><select id="page-size"><option value="12">12</option><option value="24" selected>24</option><option value="48">48</option></select></div><div class="recent"><div class="recent-head"><span>本次会话搜索记录（最多 5 条）</span><button id="clear-history" type="button">清除记录</button></div><div id="recent" aria-label="本次搜索记录"></div></div></form>
<div class="status-row"><p id="status" role="status" aria-live="polite"></p><button id="retry" type="button" hidden>重试</button></div><section id="results" aria-label="搜索结果"></section><nav class="pagination" aria-label="分页"><button id="prev" disabled>上一页</button><span id="page-label"></span><button id="next" disabled>下一页</button></nav></section>
<section id="about" class="view" hidden><h1>关于与使用说明</h1><div class="tiles"><article><h2>游客与隐私</h2><p>Web 界面只读，不提供私人资料、账号或写入接口。请不要将本机服务暴露到公网。</p></article><article><h2>私人桌面工作台</h2><p>在已安装的本机终端运行 <code>javconnect desktop</code>，使用私人资料管理和文件导出功能。</p></article><article><h2>知识库</h2><p>Obsidian 使用本地文件导出；Notion 使用官方账号授权同步。当前由桌面或命令行处理。</p></article><article><h2>版本与状态</h2><p id="version" role="status">正在读取版本…</p></article></div></section>
<dialog id="detail" aria-labelledby="title"><h2 id="title"></h2><p id="identity"></p><p id="origin"></p><button id="close">关闭</button></dialog>
<footer>本地只读 · 无外部请求 · 不自动保存</footer></main></div></body></html>"""
CSS = """*{box-sizing:border-box}[hidden]{display:none!important}:root{color-scheme:light dark;--bg:#f6f7f8;--surface:#fff;--text:#202124;--muted:#656970;--line:#dfe2e6;--accent:#245c52;--accent-text:#fff;--soft:#e9f2ee}body{margin:0;background:var(--bg);color:var(--text);font:16px/1.6 system-ui,-apple-system,sans-serif}a{color:var(--accent);text-underline-offset:3px}button,input,select{font:inherit;color:inherit;background:var(--surface);border:1px solid var(--line);border-radius:10px;min-height:44px;padding:8px 14px}button,a{touch-action:manipulation}button{cursor:pointer}button:disabled{opacity:.5;cursor:default}.skip{position:absolute;left:12px;top:-70px;background:var(--surface);padding:8px;z-index:3}.skip:focus{top:8px}.shell{display:grid;grid-template-columns:238px minmax(0,1fr);min-height:100vh}.sidebar{background:var(--surface);border-right:1px solid var(--line);padding:24px 16px;display:flex;flex-direction:column;gap:30px}.brand{display:flex;align-items:center;gap:10px}.mark{width:40px;height:40px;display:grid;place-items:center;background:var(--accent);color:var(--accent-text);border-radius:12px;font-weight:700}.brand small,.sidebar-note small{display:block;color:var(--muted);font-size:12px}.navigation{display:grid;gap:6px}.navigation a{display:block;text-decoration:none;color:var(--text);padding:10px 12px;border-radius:10px;min-height:44px}.navigation a[aria-current=page]{background:var(--soft);color:var(--accent);font-weight:650}.sidebar-note{margin-top:auto;font-size:13px;color:var(--muted)}.dot{display:inline-block;width:8px;height:8px;background:var(--accent);border-radius:50%}main{width:100%;max-width:1160px;margin:0 auto;padding:24px clamp(16px,4vw,48px)}.top{display:flex;justify-content:space-between;align-items:center;gap:10px;color:var(--muted);font-size:13px;padding-bottom:18px;border-bottom:1px solid var(--line)}.tag{border:1px solid var(--line);border-radius:20px;padding:3px 10px;white-space:nowrap}.view{padding-top:28px;min-height:65vh}h1{font-size:clamp(26px,4vw,40px);line-height:1.2;letter-spacing:-.025em;margin:0 0 12px}h2{font-size:18px;margin:0 0 10px}p{overflow-wrap:anywhere;margin:0 0 14px}.hero{padding:clamp(22px,5vw,52px);background:var(--soft);border:1px solid var(--line);border-radius:22px;margin-bottom:20px}.hero p{max-width:520px}.eyebrow{font-size:12px;letter-spacing:.14em;font-weight:700;color:var(--accent)}.primary{display:inline-flex;align-items:center;justify-content:center;background:var(--accent);color:var(--accent-text);border:1px solid var(--accent);padding:10px 18px;border-radius:10px;text-decoration:none;min-height:44px}.tiles,#results{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,245px),1fr));gap:14px}.tiles article,form,dialog,.result{background:var(--surface);border:1px solid var(--line);border-radius:16px;padding:20px}.tiles p,.muted,.result small{color:var(--muted)}.tiles a{display:inline-block;min-height:44px;padding:8px 0}.bar{display:flex;gap:8px}.bar input{flex:1;min-width:0}.filters{display:flex;flex-wrap:wrap;align-items:center;gap:12px;margin-top:12px}.recent{margin-top:16px;border-top:1px solid var(--line);padding-top:10px}.recent-head,.status-row{display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap}.recent-head span{font-size:13px;color:var(--muted)}#recent{display:flex;flex-wrap:wrap;gap:8px}#recent button{font-size:13px;max-width:100%;overflow-wrap:anywhere}.status-row p{flex:1;min-width:0}form label{font-size:14px;font-weight:600;display:block;margin-bottom:8px}.filters label{margin:0}#status{margin:16px 0;color:var(--muted)}.result{text-align:left;overflow-wrap:anywhere;min-height:115px;display:flex;flex-direction:column;gap:8px}.result strong{font-size:17px}.result small{font-size:13px}.pagination{display:flex;align-items:center;justify-content:space-between;gap:8px;margin:20px 0}#page-label{font-size:13px;color:var(--muted)}dialog{max-width:min(90vw,520px);width:100%;color:var(--text)}dialog::backdrop{background:#0008}footer{margin-top:28px;padding:16px 0;border-top:1px solid var(--line);font-size:12px;color:var(--muted)}:focus-visible{outline:3px solid var(--accent);outline-offset:3px}@media(max-width:740px){.shell{display:block}.sidebar{padding:12px 16px;gap:12px;border-right:0;border-bottom:1px solid var(--line)}.navigation{display:flex;flex-wrap:wrap;gap:4px}.navigation a{font-size:14px;padding:9px 12px}.sidebar-note{display:none}.brand .mark{width:34px;height:34px}main{padding:16px}.view{padding-top:20px}.hero{border-radius:16px}.bar{flex-wrap:wrap}.bar input{flex-basis:100%}.pagination{flex-wrap:wrap}}@media(prefers-color-scheme:dark){:root{--bg:#151718;--surface:#202324;--text:#f2f4f3;--muted:#b0b8b5;--line:#3b4441;--accent:#9bdac8;--accent-text:#15352d;--soft:#233832}}"""
JS = """'use strict';
const $=id=>document.getElementById(id);
let offset=0, sequence=0, active=null, query='', scope='local', detailSeq=0, view='home';
let limit=24;
let recent=[];
function renderHistory(){
  $('recent').replaceChildren();
  $('clear-history').disabled=recent.length===0;
  for(const text of recent){
    const button=document.createElement('button');button.type='button';button.textContent=text;
    button.addEventListener('click',()=>{$('q').value=text;submitSearch();});$('recent').append(button);
  }
}
function submitSearch(){
  query=$('q').value.trim();scope=$('scope').value;offset=0;
  if(query){recent=[query,...recent.filter(value=>value!==query)].slice(0,5);renderHistory();}
  load();
}
async function request(path,params,signal){
  const suffix=params?'?'+new URLSearchParams(params):'';
  const r=await fetch(path+suffix,{cache:'no-store',signal});
  if(!r.ok)throw Error('request failed');
  return r.json();
}
async function openRecord(row){
  const serial=++detailSeq;
  try{
    const item=await request('/record',{source:row.source,external_id:row.external_id,origin:row.origin});
    if(serial!==detailSeq||view!=='search')return;
    $('title').textContent=item.title;
    $('identity').textContent=item.source+' / '+item.external_id;
    $('origin').textContent=item.origin==='local'?'本地资料 · 已允许查看':'合成示例 · 只读预览';
    if(!$('detail').open)$('detail').showModal();
  }catch{if(serial===detailSeq&&view==='search')$('status').textContent='无法读取该资料。';}
}
async function load(){
  const serial=++sequence;
  ++detailSeq;
  if($('detail').open)$('detail').close();
  if(active)active.abort();
  active=new AbortController();
  $('results').replaceChildren();
  $('status').textContent='正在查询…';
  $('retry').hidden=true;$('results').setAttribute('aria-busy','true');
  $('page-label').textContent='';
  $('prev').disabled=$('next').disabled=true;
  try{
    const data=await request('/search',{q:query,scope,limit,offset},active.signal);
    if(serial!==sequence||view!=='search')return;
    if(offset>0&&data.records.length===0){offset=0;load();return;}
    $('status').textContent=data.total?'共 '+data.total+' 条资料'+(data.demo_enabled?' · 合成示例来源已启用':''):'未找到符合条件的资料。';
    for(const row of data.records){
      const b=document.createElement('button');b.type='button';b.className='result';
      const title=document.createElement('strong');title.textContent=row.title;
      const id=document.createElement('small');id.textContent=row.source+' / '+row.external_id;
      const note=document.createElement('small');note.textContent=row.origin==='local'?'本地 · 已收录':'合成示例 · 只读';
      b.append(title,id,note);b.addEventListener('click',()=>openRecord(row));$('results').append(b);
    }
    $('page-label').textContent=data.total?'第 '+(Math.floor(offset/limit)+1)+' 页 · '+(offset+1)+'–'+(offset+data.records.length)+' / '+data.total:'无结果';
    $('prev').disabled=offset===0;$('next').disabled=!data.has_more||offset+limit>100000;
  }catch(e){if(serial===sequence&&e.name!=='AbortError'){$('status').textContent='查询失败，请确认本机数据库可用。';$('retry').hidden=false;}}
  finally{if(serial===sequence)$('results').setAttribute('aria-busy','false');}
}
async function homeCount(){
  try{const data=await request('/search',{q:'',scope:'local',limit:1,offset:0});$('home-count').textContent='已公开 '+data.total+' 条本地资料';}
  catch{$('home-count').textContent='本地资料库暂不可用';}
}
function navigate(){
  const hash=location.hash.slice(1);
  view=['home','search','about'].includes(hash)?hash:'home';
  ++sequence;++detailSeq;if(active)active.abort();
  if($('detail').open)$('detail').close();
  for(const [name,id] of [['home','home'],['search','search-view'],['about','about']])$(id).hidden=name!==view;
  for(const link of document.querySelectorAll('[data-view]')){
    if(link.dataset.view===view)link.setAttribute('aria-current','page');else link.removeAttribute('aria-current');
  }
  if(view==='search')load();
  if(view==='home')homeCount();
  if(view==='about')request('/health').then(data=>{$('version').textContent='版本 '+data.version+' · 本机服务正常';}).catch(()=>{$('version').textContent='本机服务暂不可用';});
}
$('search').addEventListener('submit',e=>{e.preventDefault();submitSearch();});
$('clear-query').addEventListener('click',()=>{$('q').value='';submitSearch();$('q').focus();});
$('clear-history').addEventListener('click',()=>{recent=[];renderHistory();});
$('page-size').addEventListener('change',()=>{limit=Number($('page-size').value);offset=0;load();});
$('scope').addEventListener('change',()=>{scope=$('scope').value;offset=0;load();});
$('retry').addEventListener('click',load);
$('prev').addEventListener('click',()=>{offset=Math.max(0,offset-limit);load();});
$('next').addEventListener('click',()=>{offset+=limit;load();});
$('close').addEventListener('click',()=>$('detail').close());
$('detail').addEventListener('close',()=>{++detailSeq;});
document.querySelector('.skip').addEventListener('click',e=>{e.preventDefault();$('main').focus();});
window.addEventListener('hashchange',navigate);
renderHistory();navigate();
if("serviceWorker" in navigator)navigator.serviceWorker.register("/sw.js").catch(()=>{});
"""
ASSETS = {"/": ("text/html; charset=utf-8", HTML.encode()),
          "/app.css": ("text/css; charset=utf-8", CSS.encode()),
          "/app.js": ("text/javascript; charset=utf-8", JS.encode())}

# Guest-only offline shell; never cache API data, queries, or private workspace.
import json as _json
from javconnect import __version__ as _version

_ICON = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 192 192"><rect width="192" height="192" rx="38" fill="#245c52"/><path d="M109 45h25v64c0 29-15 43-41 43-18 0-31-8-39-23l20-12c5 10 11 13 19 13 11 0 16-6 16-21z" fill="#fff"/></svg>"""
_OFFLINE = """<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>JavConnect 离线</title><h1>本机服务暂不可用</h1><p>请重新启动本机服务后刷新。离线状态不会展示缓存的资料或私人数据。</p></html>"""
_MANIFEST = {"id": "/", "name": "JavConnect 本地资料工作台", "short_name": "JavConnect",
             "start_url": "/", "scope": "/", "display": "standalone", "lang": "zh-CN",
             "background_color": "#f6f7f8", "theme_color": "#245c52",
             "icons": [{"src": "/icon.svg", "sizes": "any", "type": "image/svg+xml", "purpose": "any"}]}
_SW = """'use strict';
const CACHE='javconnect-guest-shell-""" + _version + """';
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(cache=>cache.add('/offline.html'))));
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('javconnect-guest-shell-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',event=>{
  const url=new URL(event.request.url);
  if(event.request.method!=='GET'||url.origin!==self.location.origin||url.pathname!=='/'||url.search||event.request.mode!=='navigate')return;
  event.respondWith(fetch(event.request).catch(()=>caches.match('/offline.html')));
});
"""
ASSETS.update({"/manifest.webmanifest": ("application/manifest+json", _json.dumps(_MANIFEST, ensure_ascii=False).encode()),
               "/icon.svg": ("image/svg+xml", _ICON.encode()),
               "/offline.html": ("text/html; charset=utf-8", _OFFLINE.encode()),
               "/sw.js": ("text/javascript; charset=utf-8", _SW.encode())})
