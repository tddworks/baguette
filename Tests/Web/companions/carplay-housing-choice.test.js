import test from 'node:test';
import assert from 'node:assert/strict';
import { carPlayHousingChoice } from '../../../Sources/Baguette/Resources/Web/companions/internal/carplay.js';

class Element {
  constructor(tag) {
    this.tagName=tag; this.children=[]; this.style={}; this.listeners={}; this.hidden=false; this.dataset={};
    const names=new Set(); this.classList={ add:(...c)=>c.forEach(x=>names.add(x)), toggle:(c,on)=>{ if(on) names.add(c); else names.delete(c); }, contains:c=>names.has(c) };
  }
  appendChild(child) { this.children.push(child); }
  addEventListener(type, callback) { this.listeners[type]=callback; }
  setAttribute(name, value) { this[name]=value; }
}

function stage({ housings, stored = {} }) {
  const previous={document:globalThis.document,fetch:globalThis.fetch,localStorage:globalThis.localStorage};
  globalThis.document={createElement:tag=>new Element(tag)};
  globalThis.localStorage={getItem:k=>stored[k]??null,setItem:(k,v)=>{stored[k]=v;},removeItem:k=>{delete stored[k];}};
  globalThis.fetch=async()=>({ok:true,json:async()=>({receiver:'native',receivers:['native'],housings})});
  return () => Object.assign(globalThis, previous);
}

const active = (choice) => choice.children.filter(b=>b.classList.contains('active')).map(b=>b.textContent);

test('should offer the head unit and every housing the car takes as segments on the CarPlay pane', async () => {
  const stored={};
  const restore=stage({ housings:[{id:'homeview',displayName:'HomeView'}], stored });
  const shown=[];
  try {
    const choice=carPlayHousingChoice({udid:'phone',onHousing:h=>shown.push(h)});
    await choice.ready;
    assert.equal(choice.hidden,false);
    assert.deepEqual(choice.children.map(x=>x.textContent),['Head unit','HomeView']);
    assert.deepEqual(active(choice),['Head unit']);
    choice.children[1].listeners.click();
    assert.deepEqual(active(choice),['HomeView']);
    assert.equal(stored['baguette.carplay.housing.phone'],'homeview');
    assert.deepEqual(shown,['homeview']);
  } finally { restore(); }
});

test('should do nothing when the segment already showing is picked again', async () => {
  const restore=stage({ housings:[{id:'homeview',displayName:'HomeView'}] });
  const shown=[];
  try {
    const choice=carPlayHousingChoice({udid:'phone',onHousing:h=>shown.push(h)});
    await choice.ready;
    choice.children[0].listeners.click();
    assert.deepEqual(shown,[]);
  } finally { restore(); }
});

test('should show the housing picked before when the car still takes it', async () => {
  const restore=stage({ housings:[{id:'homeview',displayName:'HomeView'}], stored:{'baguette.carplay.housing.phone':'homeview'} });
  try {
    const choice=carPlayHousingChoice({udid:'phone',onHousing:()=>{}});
    await choice.ready;
    assert.deepEqual(active(choice),['HomeView']);
  } finally { restore(); }
});

test('should hide the choice and forget the housing picked when the car takes none', async () => {
  const stored={'baguette.carplay.housing.phone':'homeview'};
  const restore=stage({ housings:[], stored });
  try {
    const choice=carPlayHousingChoice({udid:'phone',onHousing:()=>{}});
    await choice.ready;
    assert.equal(choice.hidden,true);
    assert.equal(stored['baguette.carplay.housing.phone'],undefined);
  } finally { restore(); }
});
