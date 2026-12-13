import Foundation

/// 在网页脚本执行前注入的兼容补丁（与 Android / 鸿蒙版对齐），并桥接 PDF 兜底。
///
/// 为什么需要这些补丁：
///  - DSH 前端用 navigator.onLine 判断连接状态；
///  - 用 dsh-resource:// 自定义协议定位预览文件，部分 WebKit 解析 host 为空；
///  - PDF 预览器依赖 Promise.try / AbortSignal.any / Iterator / Uint8Array.toHex 等较新 API；
///  - PDF.js 的渲染 worker 是 blob worker，补丁必须同时进 worker。
enum BootScript {

    static let js: String = #"""
(function(){
window.__DSH_IOS_PROBE__={onLine:navigator.onLine,logs:[],errors:[]};
try{Object.defineProperty(navigator,'onLine',{get:function(){return true;},configurable:true});}catch(e){}
try{
var p=URL.prototype;
var hd=Object.getOwnPropertyDescriptor(p,'hostname');
if(hd&&hd.get){Object.defineProperty(p,'hostname',{configurable:true,get:function(){
var v=hd.get.call(this);
if(v===''){try{var h=String(this.href);if(h.indexOf('dsh-resource://')===0){var r=h.slice(15);var i=r.search(/[\/?#]/);return i<0?r:r.slice(0,i);}}catch(x){}}
return v;}});}
var hh=Object.getOwnPropertyDescriptor(p,'host');
if(hh&&hh.get){Object.defineProperty(p,'host',{configurable:true,get:function(){return this.hostname;}});}
}catch(e){}
try{if(!Map.prototype.getOrInsert){Object.defineProperty(Map.prototype,'getOrInsert',{configurable:true,writable:true,value:function(k,v){if(this.has(k))return this.get(k);this.set(k,v);return v;}});}}catch(e){}
try{if(!Map.prototype.getOrInsertComputed){Object.defineProperty(Map.prototype,'getOrInsertComputed',{configurable:true,writable:true,value:function(k,f){if(this.has(k))return this.get(k);var v=f(k);this.set(k,v);return v;}});}}catch(e){}
try{if(!WeakMap.prototype.getOrInsertComputed){Object.defineProperty(WeakMap.prototype,'getOrInsertComputed',{configurable:true,writable:true,value:function(k,f){if(this.has(k))return this.get(k);var v=f(k);this.set(k,v);return v;}});}}catch(e){}
try{if(!Promise.try){Promise.try=function(fn){return new Promise(function(res,rej){try{res(fn());}catch(e){rej(e);}});};}}catch(e){}
try{if(!Promise.withResolvers){Promise.withResolvers=function(){var d={};d.promise=new Promise(function(res,rej){d.resolve=res;d.reject=rej;});return d;};}}catch(e){}
try{if(!AbortSignal.any){AbortSignal.any=function(signals){var c=new AbortController();function onAbort(){try{c.abort(this.reason);}catch(e){try{c.abort();}catch(x){}}}for(var i=0;i<signals.length;i++){var s=signals[i];if(!s)continue;if(s.aborted){onAbort.call(s);break;}s.addEventListener('abort',onAbort,{once:true});}return c.signal;};}}catch(e){}
try{if(!AbortSignal.timeout){AbortSignal.timeout=function(ms){var c=new AbortController();setTimeout(function(){try{c.abort(new DOMException('TimeoutError','TimeoutError'));}catch(e){try{c.abort();}catch(x){}}},ms);return c.signal;};}}catch(e){}
try{if(!URL.canParse){URL.canParse=function(u,b){try{new URL(u,b);return true;}catch(e){return false;}};}}catch(e){}
try{if(!URL.parse){URL.parse=function(u,b){try{return new URL(u,b);}catch(e){return null;}};}}catch(e){}
try{if(typeof structuredClone!=='function'){structuredClone=function(v){return JSON.parse(JSON.stringify(v));};}}catch(e){}
try{if(!Array.prototype.at){Array.prototype.at=function(i){var n=this.length;i=Math.trunc(i)||0;if(i<0)i+=n;return i<0||i>=n?undefined:this[i];};}}catch(e){}
try{if(!Array.prototype.findLast){Array.prototype.findLast=function(fn,t){for(var i=this.length-1;i>=0;i--){if(fn.call(t,this[i],i,this))return this[i];}};}}catch(e){}
try{if(!Object.hasOwn){Object.hasOwn=function(o,k){return Object.prototype.hasOwnProperty.call(o,k);};}}catch(e){}
try{if(!String.prototype.replaceAll){String.prototype.replaceAll=function(s,r){return this.split(s).join(r);};}}catch(e){}
try{window.addEventListener('error',function(e){try{console.error('[DSH-IOS] error: '+e.message+' @ '+(e.filename||'')+':'+(e.lineno||0));}catch(x){}});}catch(e){}
try{window.addEventListener('unhandledrejection',function(e){try{var r=e.reason;console.error('[DSH-IOS] rejection: '+String(r&&r.message||r));}catch(x){}});}catch(e){}
try{window.addEventListener('click',function(e){try{var t=e.target;while(t&&t.tagName!=='A'){t=t.parentElement;}if(t&&t.getAttribute('target')&&t.getAttribute('target')!=='_self'){t.removeAttribute('target');}}catch(x){}},true);}catch(e){}
try{if(typeof Iterator==='undefined'){
var IP=Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));
function Iterator(){}
Iterator.prototype=IP;
IP[Symbol.iterator]=function(){return this;};
if(!IP.join){IP.join=function(sep){return Array.from(this).join(sep);};}
if(!IP.toArray){IP.toArray=function(){return Array.from(this);};}
if(!IP.map){IP.map=function(fn){var it=this;var out={next:function(){var r=it.next();return r.done?r:{done:false,value:fn(r.value)};}};out[Symbol.iterator]=function(){return out;};return out;};}
if(!IP.filter){IP.filter=function(fn){var it=this;var out={next:function(){for(;;){var r=it.next();if(r.done)return r;if(fn(r.value))return {done:false,value:r.value};}}};out[Symbol.iterator]=function(){return out;};return out;};}
if(!IP.take){IP.take=function(n){var it=this,left=n;var out={next:function(){if(left<=0)return {done:true,value:undefined};left--;return it.next();}};out[Symbol.iterator]=function(){return out;};return out;};}
if(!IP.drop){IP.drop=function(n){var it=this,left=n;var out={next:function(){while(left>0){left--;var r=it.next();if(r.done)return r;}return it.next();}};out[Symbol.iterator]=function(){return out;};return out;};}
if(!IP.flatMap){IP.flatMap=function(fn){var it=this;var inner=null;var out={next:function(){for(;;){if(inner){var r=inner.next();if(!r.done)return r;inner=null;}var r2=it.next();if(r2.done)return r2;inner=fn(r2.value)[Symbol.iterator]();}}};out[Symbol.iterator]=function(){return out;};return out;};}
if(!IP.forEach){IP.forEach=function(fn){for(var v of this){fn(v);}};}
if(!IP.some){IP.some=function(fn){for(var v of this){if(fn(v))return true;}return false;};}
if(!IP.every){IP.every=function(fn){for(var v of this){if(!fn(v))return false;}return true;};}
if(!IP.find){IP.find=function(fn){for(var v of this){if(fn(v))return v;}return undefined;};}
if(!IP.reduce){IP.reduce=function(fn,init){var acc=init,first=arguments.length<2;for(var v of this){if(first){acc=v;first=false;}else{acc=fn(acc,v);}}return acc;};}
Iterator.from=function(obj){if(obj==null)throw new TypeError('not iterable');if(typeof obj[Symbol.iterator]==='function'){return obj[Symbol.iterator]();}if(typeof obj.next==='function'){return obj;}throw new TypeError('not iterable');};
globalThis.Iterator=Iterator;
}}catch(e){}
try{if(!Uint8Array.prototype.toHex){Uint8Array.prototype.toHex=function(){var s='';for(var i=0;i<this.length;i++){s+=(this[i]<16?'0':'')+this[i].toString(16);}return s;};}}catch(e){}
try{if(!Uint8Array.fromHex){Uint8Array.fromHex=function(h){var a=new Uint8Array(h.length>>1);for(var i=0;i<a.length;i++){a[i]=parseInt(h.substr(i*2,2),16);}return a;};}}catch(e){}
try{if(!Uint8Array.prototype.toBase64){Uint8Array.prototype.toBase64=function(){var s='';for(var i=0;i<this.length;i++){s+=String.fromCharCode(this[i]);}return btoa(s);};}}catch(e){}
try{if(!Uint8Array.fromBase64){Uint8Array.fromBase64=function(b64){var s=atob(b64);var a=new Uint8Array(s.length);for(var i=0;i<s.length;i++){a[i]=s.charCodeAt(i);}return a;};}}catch(e){}
var WP='('+(function(){
if(!Promise.try){Promise.try=function(fn){return new Promise(function(res,rej){try{res(fn());}catch(e){rej(e);}});};}
if(!Promise.withResolvers){Promise.withResolvers=function(){var d={};d.promise=new Promise(function(res,rej){d.resolve=res;d.reject=rej;});return d;};}
if(!Map.prototype.getOrInsert){Object.defineProperty(Map.prototype,'getOrInsert',{configurable:true,writable:true,value:function(k,v){if(this.has(k))return this.get(k);this.set(k,v);return v;}});}
if(!Map.prototype.getOrInsertComputed){Object.defineProperty(Map.prototype,'getOrInsertComputed',{configurable:true,writable:true,value:function(k,f){if(this.has(k))return this.get(k);var v=f(k);this.set(k,v);return v;}});}
if(!WeakMap.prototype.getOrInsertComputed){Object.defineProperty(WeakMap.prototype,'getOrInsertComputed',{configurable:true,writable:true,value:function(k,f){if(this.has(k))return this.get(k);var v=f(k);this.set(k,v);return v;}});}
if(!URL.canParse){URL.canParse=function(u,b){try{new URL(u,b);return true;}catch(e){return false;}};}
if(typeof structuredClone!=='function'){structuredClone=function(v){return JSON.parse(JSON.stringify(v));};}
if(!Array.prototype.at){Array.prototype.at=function(i){var n=this.length;i=Math.trunc(i)||0;if(i<0)i+=n;return i<0||i>=n?undefined:this[i];};}
if(!Object.hasOwn){Object.hasOwn=function(o,k){return Object.prototype.hasOwnProperty.call(o,k);};}
if(!AbortSignal.any){AbortSignal.any=function(signals){var c=new AbortController();function onAbort(){try{c.abort(this.reason);}catch(e){try{c.abort();}catch(x){}}}for(var i=0;i<signals.length;i++){var s=signals[i];if(!s)continue;if(s.aborted){onAbort.call(s);break;}s.addEventListener('abort',onAbort,{once:true});}return c.signal;};}
if(!AbortSignal.timeout){AbortSignal.timeout=function(ms){var c=new AbortController();setTimeout(function(){try{c.abort(new DOMException('TimeoutError','TimeoutError'));}catch(e){try{c.abort();}catch(x){}}},ms);return c.signal;};}
if(typeof Iterator==='undefined'){var WIP=Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));function WIterator(){}WIterator.prototype=WIP;WIP[Symbol.iterator]=function(){return this;};if(!WIP.join){WIP.join=function(sep){return Array.from(this).join(sep);};}if(!WIP.toArray){WIP.toArray=function(){return Array.from(this);};}WIterator.from=function(obj){if(obj==null)throw new TypeError('not iterable');if(typeof obj[Symbol.iterator]==='function'){return obj[Symbol.iterator]();}if(typeof obj.next==='function'){return obj;}throw new TypeError('not iterable');};globalThis.Iterator=WIterator;}
if(!Uint8Array.prototype.toHex){Uint8Array.prototype.toHex=function(){var s='';for(var i=0;i<this.length;i++){s+=(this[i]<16?'0':'')+this[i].toString(16);}return s;};}
if(!Uint8Array.fromHex){Uint8Array.fromHex=function(h){var a=new Uint8Array(h.length>>1);for(var i=0;i<a.length;i++){a[i]=parseInt(h.substr(i*2,2),16);}return a;};}
}).toString()+')();';
try{var NB=Blob;function PB(parts,opts){try{if(opts&&/javascript/i.test(opts.type||'')&&parts&&parts.length){var a=[];for(var i=0;i<parts.length;i++){a.push(parts[i]);}a.unshift(WP);return new NB(a,opts);}}catch(e){}return new NB(parts,opts);}PB.prototype=NB.prototype;window.Blob=PB;}catch(e){}
try{if(typeof Worker!=='undefined'){var NW=Worker;function PW(url,opts){try{if(typeof url==='string'&&(!opts||opts.type!=='module')){var abs=new URL(url,location.href).href;var src=WP+'\nimportScripts('+JSON.stringify(abs)+');';return new NW(URL.createObjectURL(new NB([src],{type:'text/javascript'})),opts);}}catch(e){try{console.error('[DSH-IOS] worker wrap failed: '+e);}catch(x){}}return new NW(url,opts);}PW.prototype=NW.prototype;window.Worker=PW;}}catch(e){}
try{setInterval(function(){try{
var t=document.body?document.body.innerText:'';
if(t.indexOf('无法显示 PDF')>=0||t.indexOf('Cannot display PDF')>=0){
if(!window.__dshPdfPrompted){
window.__dshPdfPrompted=true;
var p=document.querySelector('[data-textpreview-path]');
var path=p?(p.getAttribute('title')||''):'';
var name=path?path.substring(path.lastIndexOf('/')+1):'';
var href=null;
var as=document.querySelectorAll('a[href]');
for(var i=0;i<as.length;i++){var h=as[i].getAttribute('href')||'';if(h.indexOf('8899')>=0){try{if(name&&decodeURIComponent(h).indexOf(name)>=0){href=h;break;}}catch(e){}}}
try{window.webkit.messageHandlers.dshBridge.postMessage({type:'pdfFailed',href:href||''});}catch(e){}
}
}else{window.__dshPdfPrompted=false;}
}catch(e){}},3000);}catch(e){}
try{
window.__dshFileBridgeInstalled=true;
document.addEventListener('click',function(e){
try{
var t=e.target;
while(t&&t.tagName!=='INPUT'){t=t.parentElement;}
if(!t||t.type!=='file')return;
e.preventDefault();e.stopPropagation();e.stopImmediatePropagation();
window.__dshPendingFileInput=t;
var accept=t.getAttribute('accept')||'';
var multiple=t.hasAttribute('multiple');
try{window.webkit.messageHandlers.dshFileBridge.postMessage({type:'pickFile',accept:accept,multiple:multiple});}catch(x){}
}catch(x){}
},true);
window.__dshFillFileInput=function(name,type,b64){
try{
var inp=window.__dshPendingFileInput;
if(!inp){return false;}
var bin=atob(b64);
var arr=new Uint8Array(bin.length);
for(var i=0;i<bin.length;i++){arr[i]=bin.charCodeAt(i);}
var file=new File([arr],name,{type:type||'application/octet-stream'});
var dt=new DataTransfer();
dt.items.add(file);
inp.files=dt.files;
inp.dispatchEvent(new Event('change',{bubbles:true}));
window.__dshPendingFileInput=null;
return true;
}catch(e){try{console.error('[DSH-IOS] fill file failed: '+e);}catch(x){}return false;}
};
}catch(e){}
try{console.log('[DSH-IOS] boot ua='+navigator.userAgent+' onLine='+navigator.onLine);}catch(e){}
})();
"""#

    /// 页面加载后执行：补发 online 事件让 DSH 自己恢复 WebSocket；
    /// 只有页面确实显示连接异常时才刷新（最多 3 次），避免切后台回来就刷新。
    static let kickJS: String = #"""
(function(){
try{Object.defineProperty(navigator,'onLine',{get:function(){return true;},configurable:true});}catch(e){}
function k(){try{window.dispatchEvent(new Event('online'));}catch(e){}}
k();setTimeout(k,800);setTimeout(k,2000);
var tries=0;
function bad(){try{var t=document.body?document.body.innerText:'';return t.indexOf('重新连接中')>=0||t.indexOf('连接异常')>=0||t.indexOf('Reconnecting')>=0||t.indexOf('Connection error')>=0||t.indexOf('Connection lost')>=0;}catch(e){return false;}}
function check(){try{if(bad()){tries++;if(tries<=3){setTimeout(function(){location.reload();},800);return;}}else{tries=0;}}catch(e){}setTimeout(check,5000);}
setTimeout(check,5000);
})();
"""#
}
