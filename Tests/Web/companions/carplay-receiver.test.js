import test from 'node:test';
import assert from 'node:assert/strict';
import { carPlayReceiverControls } from '../../../Sources/Baguette/Resources/Web/companions/internal/carplay.js';

class Element {
  constructor(tag) { this.tagName=tag; this.children=[]; this.style={}; this.listeners={}; this.value=''; }
  appendChild(child) { this.children.push(child); }
  addEventListener(type, callback) { this.listeners[type]=callback; }
  setAttribute() {}
}
test('should let the user choose a receiver and close the old stream before switching', async () => {
  const previous={document:globalThis.document,fetch:globalThis.fetch};
  globalThis.document={createElement:tag=>new Element(tag)};
  const order=[];
  globalThis.fetch=async(url,options={})=> {
    if(options.method==='POST') order.push([url, options.body && JSON.parse(options.body)]);
    return {ok:true,json:async()=>url.endsWith('carplay-display')?{external:{available:true}}:
      {receiver:'native',receivers:['native','simulator'],identityDirectory:'/identity'}};
  };
  try {
    const view=carPlayReceiverControls({udid:'phone',onBeforeSwitch:()=>order.push('closed'),onAttached:()=>true});
    await view.ready;
    const select=view.children.find(x=>x.tagName==='select');
    assert.deepEqual(select.children.map(x=>x.textContent),['Baguette · USB','Apple CarPlay Simulator']);
    assert.equal(select.value,'native');
    select.value='simulator';
    const button=view.children.find(x=>x.tagName==='button');
    await button.listeners.click();
    assert.equal(order[0],'closed');
    assert.equal(order[1][1].receiver,'simulator');
    assert.ok(order[2][0].endsWith('carplay-display'));
  } finally { Object.assign(globalThis,previous); }
});

test('should connect with the bundled identity when no custom folder is supplied', async () => {
  const previous={document:globalThis.document,fetch:globalThis.fetch};
  globalThis.document={createElement:tag=>new Element(tag)};
  let choice;
  globalThis.fetch=async(url,options={})=> {
    if (options.body) choice=JSON.parse(options.body);
    return {ok:true,json:async()=>({receiver:'native',receivers:['native','simulator']})};
  };
  try {
    const view=carPlayReceiverControls({udid:'phone',onAttached:()=>true});
    await view.ready;
    const button=view.children.find(x=>x.tagName==='button');
    assert.equal(button.disabled,false);
    const folder=view.children.find(x=>x.tagName==='label' && x.children.length).children[0];
    assert.equal(folder.placeholder,'Built-in identity');
    await button.listeners.click();
    assert.deepEqual(choice,{receiver:'native',identityDirectory:''});
    folder.value='/identity'; folder.listeners.input();
    assert.equal(button.disabled,false);
  } finally { Object.assign(globalThis,previous); }
});

test('should show a switching failure without silently choosing another receiver', async () => {
  const previous={document:globalThis.document,fetch:globalThis.fetch};
  globalThis.document={createElement:tag=>new Element(tag)};
  globalThis.fetch=async(url,options={})=>options.method==='POST'
    ? {ok:false,json:async()=>({error:'Could not disconnect this car'})}
    : {ok:true,json:async()=>({receiver:'native',receivers:['native','simulator'],identityDirectory:'/identity'})};
  try {
    const view=carPlayReceiverControls({udid:'phone',onAttached:()=>true});
    await view.ready;
    await view.children.find(x=>x.tagName==='button').listeners.click();
    assert.equal(view.children.find(x=>x.tagName==='select').value,'native');
    assert.equal(view.children.at(-1).textContent,'Could not disconnect this car');
  } finally { Object.assign(globalThis,previous); }
});

test('should let the user show CarPlay in a housing the car offers', async () => {
  const previous={document:globalThis.document,fetch:globalThis.fetch,localStorage:globalThis.localStorage};
  globalThis.document={createElement:tag=>new Element(tag)};
  const stored={};
  globalThis.localStorage={getItem:k=>stored[k]??null,setItem:(k,v)=>{stored[k]=v;},removeItem:k=>{delete stored[k];}};
  globalThis.fetch=async()=>({ok:true,json:async()=>({receiver:'native',receivers:['native','simulator'],
    housings:[{id:'homeview',displayName:'HomeView'}]})});
  const shown=[];
  try {
    const view=carPlayReceiverControls({udid:'phone',onAttached:()=>true,onHousing:()=>shown.push('reopened')});
    await view.ready;
    const housing=view.children.find(x=>x.tagName==='select'&&x.name==='housing');
    assert.deepEqual(housing.children.map(x=>x.textContent),['Head unit','HomeView']);
    assert.equal(housing.value,'');
    housing.value='homeview';
    housing.listeners.change();
    assert.equal(stored['baguette.carplay.housing.phone'],'homeview');
    assert.deepEqual(shown,['reopened']);
  } finally { Object.assign(globalThis, previous); }
});

test('should offer no housing choice and forget the one picked when the car takes none', async () => {
  const previous={document:globalThis.document,fetch:globalThis.fetch,localStorage:globalThis.localStorage};
  globalThis.document={createElement:tag=>new Element(tag)};
  const stored={'baguette.carplay.housing.phone':'homeview'};
  globalThis.localStorage={getItem:k=>stored[k]??null,setItem:(k,v)=>{stored[k]=v;},removeItem:k=>{delete stored[k];}};
  globalThis.fetch=async()=>({ok:true,json:async()=>({receiver:'simulator',receivers:['native','simulator'],housings:[]})});
  try {
    const view=carPlayReceiverControls({udid:'phone',onAttached:()=>true});
    await view.ready;
    const housing=view.children.find(x=>x.tagName==='select'&&x.name==='housing');
    assert.equal(housing.hidden,true);
    assert.equal(stored['baguette.carplay.housing.phone'],undefined);
  } finally { Object.assign(globalThis, previous); }
});
