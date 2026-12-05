import test from 'node:test';
import assert from 'node:assert/strict';
import { carPlayScreenChoice } from '../../../Sources/Baguette/Resources/Web/companions/internal/carplay.js';

class Element {
  constructor(tag) {
    this.tagName=tag; this.children=[]; this.style={}; this.listeners={}; this.hidden=false; this.dataset={};
    const names=new Set(); this.classList={ add:(...c)=>c.forEach(x=>names.add(x)), toggle:(c,on)=>{ if(on) names.add(c); else names.delete(c); }, contains:c=>names.has(c) };
  }
  appendChild(child) { this.children.push(child); }
  addEventListener(type, callback) { this.listeners[type]=callback; }
  setAttribute(name, value) { this[name]=value; }
}

function stage(state) {
  const previous={document:globalThis.document,fetch:globalThis.fetch};
  const posted=[];
  globalThis.document={createElement:tag=>new Element(tag)};
  globalThis.fetch=async(url,options={})=>{
    if (options.method==='POST') { const body=JSON.parse(options.body); posted.push(body); state={...state, screen:body.screen}; }
    return {ok:true,json:async()=>state};
  };
  return { posted, restore: () => Object.assign(globalThis, previous) };
}

const active = (choice) => choice.children.filter(b=>b.classList.contains('active')).map(b=>b.textContent);
const offered = { receiver:'native', receivers:['native'], screen:null, screens:[{id:'homeview',displayName:'HomeView'}] };

test('should offer the standard screen and every model screen the car takes on the CarPlay pane', async () => {
  const { restore } = stage(offered);
  try {
    const choice=carPlayScreenChoice({udid:'phone',onScreen:()=>{}});
    await choice.ready;
    assert.equal(choice.hidden,false);
    assert.deepEqual(choice.children.map(x=>x.textContent),['Standard','HomeView']);
    assert.deepEqual(active(choice),['Standard']);
    assert.equal(choice.current,null);
  } finally { restore(); }
});

test('should show the screen the car has', async () => {
  const { restore } = stage({ ...offered, screen:'homeview' });
  try {
    const choice=carPlayScreenChoice({udid:'phone',onScreen:()=>{}});
    await choice.ready;
    assert.deepEqual(active(choice),['HomeView']);
    assert.equal(choice.current,'homeview');
  } finally { restore(); }
});

test('should tell the car the screen chosen and reopen the pane on it', async () => {
  const { posted, restore } = stage(offered);
  const shown=[];
  try {
    const choice=carPlayScreenChoice({udid:'phone',onScreen:s=>shown.push(s)});
    await choice.ready;
    await choice.children[1].listeners.click();
    assert.deepEqual(posted,[{screen:'homeview'}]);
    assert.deepEqual(active(choice),['HomeView']);
    assert.deepEqual(shown,['homeview']);
    await choice.children[0].listeners.click();
    assert.deepEqual(posted.at(-1),{screen:null});
    assert.deepEqual(shown,['homeview',null]);
  } finally { restore(); }
});

test('should do nothing when the screen the car has is picked again', async () => {
  const { posted, restore } = stage(offered);
  try {
    const choice=carPlayScreenChoice({udid:'phone',onScreen:()=>{}});
    await choice.ready;
    await choice.children[0].listeners.click();
    assert.deepEqual(posted,[]);
  } finally { restore(); }
});

test('should hide the choice when the car takes no other screen', async () => {
  const { restore } = stage({ ...offered, screens:[] });
  try {
    const choice=carPlayScreenChoice({udid:'phone',onScreen:()=>{}});
    await choice.ready;
    assert.equal(choice.hidden,true);
  } finally { restore(); }
});

test('should take no other pick while the car is still taking the last one', async () => {
  const previous={document:globalThis.document,fetch:globalThis.fetch};
  globalThis.document={createElement:tag=>new Element(tag)};
  const posted=[]; let answer;
  globalThis.fetch=(url,options={})=>{
    if (options.method!=='POST') return Promise.resolve({ok:true,json:async()=>offered});
    posted.push(JSON.parse(options.body));
    return new Promise((resolve)=>{ answer=()=>resolve({ok:true,json:async()=>({...offered, screen:'homeview'})}); });
  };
  try {
    const choice=carPlayScreenChoice({udid:'phone',onScreen:()=>{}});
    await choice.ready;
    const pending=choice.children[1].listeners.click();
    assert.equal(choice.children.every(b=>b.disabled),true);
    await choice.children[0].listeners.click();
    assert.equal(posted.length,1);
    answer(); await pending;
    assert.equal(choice.children.every(b=>!b.disabled),true);
    assert.deepEqual(active(choice),['HomeView']);
  } finally { Object.assign(globalThis, previous); }
});
