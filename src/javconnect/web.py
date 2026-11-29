"""Local read-only guest UI; all record values use textContent."""
HTML = """<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>JavConnect</title><link rel="stylesheet" href="/app.css"><script defer src="/app.js"></script></head>
<body><main><header><div><h1>JavConnect</h1><p>游客模式 · 无需外部账号</p></div><span>本机开发版</span></header>
<form id="search"><label for="q">搜索资料名称或编号</label><div class="bar"><input id="q" maxlength="200" type="search" autocomplete="off" placeholder="搜索允许查看的资料"><button>搜索</button></div><label for="scope">来源</label><select id="scope"><option value="local">本地资料</option><option value="all">全部已启用来源</option></select></form>
<p id="status" role="status" aria-live="polite"></p><section id="results" aria-label="搜索结果"></section>
<nav aria-label="分页"><button id="prev" disabled>上一页</button><button id="next" disabled>下一页</button></nav>
<dialog id="detail"><h2 id="title"></h2><p id="identity"></p><p id="origin"></p><button id="close">关闭</button></dialog>
<footer>只读预览 · 不自动保存 · 演示来源仅含合成资料 · 账号功能独立于游客查询</footer></main></body></html>"""
CSS = """*{box-sizing:border-box}body{margin:0;background:#f7f7f8;color:#222;font:16px system-ui,sans-serif}main{max-width:960px;margin:auto;padding:24px 16px}header{display:flex;justify-content:space-between;align-items:center;gap:12px}h1{margin:0}p{overflow-wrap:anywhere}header span,footer{color:#666;font-size:13px}form,dialog{background:white;border:1px solid #ddd;border-radius:12px;padding:16px}label{display:block;margin:8px 0}.bar{display:flex;gap:8px}input,select,button{font:inherit;min-height:44px;border:1px solid #bbb;border-radius:8px;padding:8px;background:white;color:inherit}input{min-width:0;flex:1}button{cursor:pointer}button:disabled{opacity:.5;cursor:default}#results{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,220px),1fr));gap:12px}.result{text-align:left;padding:16px;overflow-wrap:anywhere;min-height:100px}.result strong,.result small{display:block;margin-bottom:8px}nav{display:flex;justify-content:space-between;margin:16px 0}dialog{max-width:min(90vw,520px);width:100%}dialog::backdrop{background:#0007}:focus-visible{outline:3px solid #64748b;outline-offset:2px}@media(prefers-color-scheme:dark){body{background:#202124;color:#eee}form,dialog,input,select,button{background:#292a2d;border-color:#555}header span,footer{color:#bbb}}"""
JS = """'use strict';
const $=id=>document.getElementById(id);
let offset=0, sequence=0, active=null, query='', scope='local';
const limit=24;
async function request(path, params, signal){
  const r=await fetch(path+'?'+new URLSearchParams(params),{cache:'no-store',signal});
  if(!r.ok)throw Error('request failed');
  return r.json();
}
async function openRecord(row){
  try{
    const item=await request('/record',{source:row.source,external_id:row.external_id,origin:row.origin});
    $('title').textContent=item.title;
    $('identity').textContent=item.source+' / '+item.external_id;
    $('origin').textContent=item.origin==='local'?'本地资料 · 已允许查看':'合成示例 · 只读预览';
    if(!$('detail').open)$('detail').showModal();
  }catch{ $('status').textContent='无法读取该资料。'; }
}
async function load(){
  const serial=++sequence;
  if(active)active.abort();
  active=new AbortController();
  $('results').replaceChildren();
  $('status').textContent='正在查询…';
  $('prev').disabled=$('next').disabled=true;
  try{
    const data=await request('/search',{q:query,scope,limit,offset},active.signal);
    if(serial!==sequence)return;
    $('status').textContent='共 '+data.total+' 条资料'+(data.demo_enabled?' · 合成示例来源已启用':'');
    for(const row of data.records){
      const b=document.createElement('button');b.type='button';b.className='result';
      const title=document.createElement('strong');title.textContent=row.title;
      const id=document.createElement('small');id.textContent=row.source+' / '+row.external_id;
      const note=document.createElement('small');note.textContent=row.origin==='local'?'本地 · 已收录':'合成示例 · '+(row.saved_visible?'已允许查看':'未确认收录');
      b.append(title,id,note);b.addEventListener('click',()=>openRecord(row));$('results').append(b);
    }
    $('prev').disabled=offset===0;$('next').disabled=!data.has_more||offset+limit>100000;
  }catch(e){if(serial===sequence&&e.name!=='AbortError')$('status').textContent='查询失败，请确认数据库已迁移。';}
}
$('search').addEventListener('submit',e=>{e.preventDefault();query=$('q').value;scope=$('scope').value;offset=0;load();});
$('prev').addEventListener('click',()=>{offset=Math.max(0,offset-limit);load();});
$('next').addEventListener('click',()=>{offset+=limit;load();});
$('close').addEventListener('click',()=>$('detail').close());
load();
"""
ASSETS = {"/": ("text/html; charset=utf-8", HTML.encode()),
          "/app.css": ("text/css; charset=utf-8", CSS.encode()),
          "/app.js": ("text/javascript; charset=utf-8", JS.encode())}
