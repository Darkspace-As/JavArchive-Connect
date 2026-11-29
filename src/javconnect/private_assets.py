"""Private Web UI, served separately from guest assets; no persistent browser storage."""
from javconnect.web import CSS

HTML = """<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>JavConnect 私人工作台</title><link rel="stylesheet" href="/private.css"><script defer src="/private.js"></script></head><body><main><header class="top"><strong>JavConnect · 私人工作台</strong><span>本机限定</span></header><section id="unlock"><h1>解锁工作台</h1><p>请输入启动终端显示的临时令牌。30 分钟后服务退出；刷新网页需要重新输入。</p><form id="login"><label for="token">临时令牌</label><input id="token" type="password" autocomplete="off" required><button class="primary">解锁</button></form></section><section id="workspace" hidden><nav class="navigation" aria-label="私人导航"><button data-tab="library">私人资料</button><button data-tab="collections">个人清单</button><button data-tab="settings">账号与设置</button><button data-tab="knowledge">知识库</button><button id="lock">锁定</button></nav>
<section id="library" class="view"><h1>私人资料库</h1><form id="filter"><label for="query">搜索</label><input id="query" maxlength="200"><label><input id="favorites" type="checkbox">仅收藏</label><label for="state">状态</label><select id="state"><option value="">全部</option><option value="planned">计划</option><option value="in_progress">进行中</option><option value="completed">完成</option><option value="archived">归档</option></select><button>查询</button></form><div id="rows" class="tiles"></div><div class="pagination"><button id="prev">上一页</button><button id="next">下一页</button></div></section>
<section id="collections" class="view" hidden><h1>个人清单</h1><form id="create"><label for="name">新清单</label><input id="name" maxlength="200" required><button>创建</button></form><div id="lists"></div><div id="items"></div></section>
<section id="settings" class="view" hidden><h1>账号与设置</h1><p id="info"></p><p>Notion 首次授权请在本机终端运行 <code>javconnect notion-login --save</code>。本页面不收集账号密码、Cookie 或 OAuth 密钥。</p><button id="accounts-load">查看已授权账号</button><div id="accounts"></div></section>
<section id="knowledge" class="view" hidden><h1>知识库集成</h1><p>在私人资料页勾选需要交付的资料。</p><p id="selected"></p><h2>Obsidian / 本地文件</h2><select id="format" aria-label="导出格式"><option value="md">Markdown</option><option value="json">JSON</option><option value="csv">CSV</option></select><button id="export">生成并下载文件</button><h2>Notion · 直接同步</h2><label for="account">已授权账号 ID</label><input id="account" maxlength="36"><label for="page-query">页面标题</label><input id="page-query" maxlength="200"><button id="pages">搜索授权页面</button><button id="pages-next" disabled>更多页面</button><select id="parent" aria-label="目标页面"></select><button id="sync">预览并确认同步</button><button id="history">查询同步记录</button><div id="receipts"></div></section></section><p id="message" role="status" aria-live="polite"></p></main></body></html>"""
PRIVATE_CSS = CSS + """.navigation{display:flex;flex-wrap:wrap;gap:8px;margin-top:16px}.view{min-height:0}form input:not([type=checkbox]){width:100%}input[type=checkbox]{min-height:auto;width:18px;height:18px;vertical-align:middle}.tiles article{min-width:0}.tiles button,#lists button,#items button,#accounts button{margin:4px 4px 4px 0}.view>button,.view>select,.view>input{margin:4px}#parent{max-width:100%}#message{margin-top:18px;overflow-wrap:anywhere}code{overflow-wrap:anywhere}"""
JS = """'use strict';
const $=id=>document.getElementById(id);
let token='',generation=0,offset=0,selected=new Set(),cursor=null,activeCollection=null,expiryTimer=null,expiry=0,pageRequest=0,libraryRequest=0;
const say=text=>{$('message').textContent=text;};
function locked(){
  generation++;token='';selected.clear();offset=0;cursor=null;activeCollection=null;
  clearTimeout(expiryTimer);expiry=0;++pageRequest;++libraryRequest;
  $('favorites').checked=false;$('state').value='';$('pages-next').disabled=true;
  $('token').value='';$('workspace').hidden=true;$('unlock').hidden=false;
  for(const id of ['rows','lists','items','accounts','parent','receipts'])$(id).replaceChildren();
  for(const id of ['query','name','account','page-query'])$(id).value='';
  $('info').textContent='';$('selected').textContent='';say('已锁定');
}
async function call(action,params={}){
  const current=generation;
  if(expiry&&Date.now()>=expiry){locked();throw Error('会话已过期');}
  const r=await fetch('/api',{method:'POST',cache:'no-store',headers:{'Content-Type':'application/json','Authorization':'Bearer '+token},body:JSON.stringify({action,params})});
  if(current!==generation)throw Error('会话已结束');
  if(r.status===401){locked();throw Error('会话过期或令牌错误');}
  if(!r.ok)throw Error('操作失败，请检查数据、授权或同步记录。');
  const data=await r.json();
  if(current!==generation)throw Error('会话已结束');
  return data.result;
}
function task(fn){return async e=>{if(e)e.preventDefault();try{await fn();}catch(err){say(err.message||'操作失败');}};}
function button(label,fn){const b=document.createElement('button');b.type='button';b.textContent=label;b.addEventListener('click',task(fn));return b;}
function text(tag,value){const e=document.createElement(tag);e.textContent=value;return e;}
function tab(id){for(const name of ['library','collections','settings','knowledge'])$(name).hidden=name!==id;
  $('selected').textContent='已选择 '+selected.size+' 条资料';
  if(id==='library')return library();
  if(id==='collections')return collections();
  if(id==='settings')return settings();}
async function settings(){const data=await call('settings');clearTimeout(expiryTimer);expiry=Date.now()+data.remaining_seconds*1000;expiryTimer=setTimeout(locked,Math.max(0,expiry-Date.now()));$('info').textContent='版本 '+data.version+' · 凭证库 '+(data.vault_configured?'已配置':'未配置')+' · 本机临时会话';}
async function library(){
  const serial=++libraryRequest;
  const data=await call('library',{query:$('query').value,favorite_only:$('favorites').checked,status:$('state').value||null,offset});
  if(serial!==libraryRequest)return;
  $('rows').replaceChildren();
  for(const row of data.records){
    const card=document.createElement('article'), label=document.createElement('label'), checkbox=document.createElement('input');
    checkbox.type='checkbox';checkbox.checked=selected.has(row.id);checkbox.addEventListener('change',()=>{if(checkbox.checked)selected.add(row.id);else selected.delete(row.id);});
    label.append(checkbox,document.createTextNode(' 选择资料'));card.append(label,text('h2',row.title),text('p',row.source+' / '+row.external_id),text('p',row.status||'未设置状态'));
    card.append(button(row.favorite?'取消收藏':'收藏',async()=>{await call('favorite',{id:row.id,enabled:!row.favorite});await library();}),
    button('状态',async()=>{const status=prompt('planned / in_progress / completed / archived',row.status||'planned');if(status!==null){await call('status',{id:row.id,status});await library();}}),
    button('笔记',async()=>{const old=(await call('note',{id:row.id})).note;const note=prompt('编辑私人笔记',old);if(note!==null&&confirm('保存私人笔记？')){await call('note-save',{id:row.id,note,expected:old});say('笔记已保存');}}),
    button('加入清单',async()=>{const lists=await call('collections');const id=prompt('输入清单 ID：\\n'+lists.map(x=>x.name+' '+x.id).join('\\n'));if(id){await call('collection-add',{collection_id:id,id:row.id});say('已加入清单');}}));
    $('rows').append(card);
  }
  $('prev').disabled=offset===0;$('next').disabled=!data.has_more;say(data.records.length?'本页 '+data.records.length+' 条':'未找到资料');
}
async function collections(){
  $('lists').replaceChildren();$('items').replaceChildren();activeCollection=null;
  for(const row of await call('collections')){
    const item=document.createElement('article');item.append(text('h2',row.name+' ('+row.count+')'),text('p',row.id),button('查看',async()=>showItems(row.id)),button('重命名',async()=>{const name=prompt('新名称',row.name);if(name){await call('collection-rename',{collection_id:row.id,name});await collections();}}));$('lists').append(item);
  }
}
async function showItems(id){activeCollection=id;$('items').replaceChildren();for(const row of await call('items',{collection_id:id})){const p=text('p',row.title);p.append(button('移出',async()=>{if(confirm('移出清单？')){await call('collection-remove',{collection_id:id,id:row.id});await showItems(id);}}));$('items').append(p);}}
async function accounts(){const rows=await call('accounts');$('accounts').replaceChildren();for(const row of rows){const p=text('p',row.provider+' · '+row.status+' · '+row.id);p.append(button('使用此账号',async()=>{$('account').value=row.id;$('parent').replaceChildren();cursor=null;++pageRequest;$('pages-next').disabled=true;await tab('knowledge');}),button('解除本地授权',async()=>{if(confirm('仅移除本机授权，继续？')){await call('disconnect',{account_id:row.id});await accounts();}}));$('accounts').append(p);}}
async function pages(reset){const serial=++pageRequest;if(reset){cursor=null;$('parent').replaceChildren();}const result=await call('notion-pages',{account_id:$('account').value,query:$('page-query').value,cursor});if(serial!==pageRequest)return;for(const row of result.pages){const option=text('option',row.title);option.value=row.id;$('parent').append(option);}cursor=result.next_cursor;$('pages-next').disabled=!cursor;}
$('login').addEventListener('submit',task(async()=>{token=$('token').value;$('token').value='';await settings();$('unlock').hidden=true;$('workspace').hidden=false;await tab('library');}));
$('lock').addEventListener('click',locked);
for(const b of document.querySelectorAll('[data-tab]'))b.addEventListener('click',task(()=>tab(b.dataset.tab)));
$('filter').addEventListener('submit',task(async()=>{offset=0;await library();}));
$('prev').addEventListener('click',task(async()=>{offset=Math.max(0,offset-50);await library();}));
$('next').addEventListener('click',task(async()=>{offset+=50;await library();}));
$('create').addEventListener('submit',task(async()=>{await call('collection-create',{name:$('name').value});$('name').value='';await collections();}));
$('accounts-load').addEventListener('click',task(accounts));
$('export').addEventListener('click',task(async()=>{if(!selected.size||!confirm('生成已选择资料的本地文件？'))return;const result=await call('export',{ids:[...selected],format:$('format').value,template:'reference'});const url=URL.createObjectURL(new Blob([result.text],{type:'application/octet-stream'}));const a=document.createElement('a');a.href=url;a.download=result.filename;a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);say('文件已交给浏览器下载，请自行选择 Obsidian 目录。');}));
$('account').addEventListener('input',()=>{$('parent').replaceChildren();cursor=null;++pageRequest;$('pages-next').disabled=true;});
$('page-query').addEventListener('input',()=>{$('parent').replaceChildren();cursor=null;++pageRequest;$('pages-next').disabled=true;});
$('pages').addEventListener('click',task(()=>pages(true)));$('pages-next').addEventListener('click',task(()=>pages(false)));
$('sync').addEventListener('click',task(async()=>{const payload={account_id:$('account').value,ids:[...selected],parent_id:$('parent').value,confirmed:false};const preview=await call('notion-preview',payload);if(confirm('将 '+preview.count+' 条资料直接同步到所选 Notion 页面？')){const result=await call('notion-sync',{...payload,confirmed:true,ticket:preview.ticket});say('同步状态：'+result.status+' · '+result.id);}}));
$('history').addEventListener('click',task(async()=>{$('receipts').replaceChildren();for(const row of await call('notion-history'))$('receipts').append(text('p',row.status+' · '+row.id));}));
window.addEventListener('pagehide',locked);
document.addEventListener('visibilitychange',()=>{if(expiry&&Date.now()>=expiry)locked();});
"""
ASSETS = {"/": ("text/html; charset=utf-8", HTML.encode()),
          "/private.css": ("text/css; charset=utf-8", PRIVATE_CSS.encode()),
          "/private.js": ("text/javascript; charset=utf-8", JS.encode())}
