import {random,shuffle} from '../../engine/core.mjs'
import {costs} from './arena.mjs'

export const bands=[
  ['AH','攻击 +1','血量 +1',[1,0,0,0,0],[0,1,0,0,0]],
  ['SH','出手 +1','血量 +1',[0,0,0,0,1],[0,1,0,0,0]],
  ['MH','移动 1→3','血量 +1',[0,0,2,0,0],[0,1,0,0,0]],
  ['R1','射程 1→2','攻击 +1、血量 +2',[0,0,0,1,0],[1,2,0,0,0]],
  ['R2','射程 2→3','攻击 +1、血量 +1',[0,0,0,1,0],[1,1,0,0,0]]
]

export const linear={N:4,attack:2,health:2,move:1,range:[0,6,10],speed:1}
export const recommended={...linear,kneeA:4,kneeH:6}
export function priceCard(x,rules=recommended){
  if(x.length!==5||!x.every(v=>Number.isSafeInteger(v)&&v>=1)||x[2]>3||x[3]>3)throw Error('属性越界')
  const [a,h,m,r,s]=x
  const value=rules.attack*(a-1+Math.max(0,a-(rules.kneeA??a)))+
    rules.health*(h-1+Math.max(0,h-(rules.kneeH??h)))+
    rules.move*(m-1)+rules.range[r-1]+rules.speed*(s-1)
  return {value,cost:Math.ceil(value/rules.N)}
}
function compactQuote(x,N=4,range=[0,6,10]){
  return priceCard(x,{...linear,N,range,speed:2})
}

export const releaseBands=[
  bands[0],['SH','出手 1→3','血量 +1',[0,0,0,0,2],[0,1,0,0,0]],
  ['MS','移动、出手各 +1','血量 +1',[0,0,1,0,1],[0,1,0,0,0]],
  bands[2],bands[3],bands[4]
]
export function releaseCases(seed,first=false){
  const out=[]
  for(const [id,,,l,r] of releaseBands){
    const rng={rng:{state:(seed^0x640eab0)>>>0}},pairs=[]
    for(const cost of costs)for(let j=0;j<3;j++){
      const required=id==='R1'?6:id==='R2'?10:2
      const active=j===0&&4*cost>=required
      let left=4*cost-(active?required:0)
      const rollRange=random(rng),rollTempo=random(rng),split=random(rng)
      let range=1,move=1,speed=1
      if(active&&id[0]==='R')range=id==='R2'?2:1
      else if(left>=12&&rollRange<.15){range=3;left-=10}
      else if(left>=8&&rollRange<.46){range=2;left-=6}
      if(left>=4&&(!active||!['SH','MS','MH'].includes(id))){
        if(rollTempo<.15){move=3;left-=2}
        else if(rollTempo<.3){speed=3;left-=2}
        else if(rollTempo<.55){move=2;speed=2;left-=2}
      }
      const atk=Math.round(left/2*(.32+.36*split))
      const x=[1+atk,1+left/2-atk,move,range,speed]
      const pair=[l,r].map(delta=>{
        const stats=x.map((v,i)=>v+(active?delta[i]:0)),q=priceCard(stats,linear)
        if(q.value!==cost*4||q.cost!==cost)throw Error('同费验证失败')
        return {x:stats,...q}
      })
      pairs.push(pair)
    }
    const rows=shuffle(rng,pairs)
    for(const position of [false,true])out.push([id+(position?'P':'D'),rows.map(t=>t[0]),rows.map(t=>t[1]),{position,first}])
  }
  return out
}

// Is a single point of initiative and movement together a fair substitute
// for 1 HP? Test the two candidate speed steps separately at fixed mana.
export function tempoCases(seed){
  const out=[]
  for(const [id,steps] of [['MS',1],['SS',2]]){
    const rng={rng:{state:(seed^0x4209bb9)>>>0}}
    const rows=[]
    for(const cost of costs)for(let j=0;j<3;j++){
      const rangeRoll=random(rng),split=random(rng)
      let range=1
      const budget=4*cost-(j===0?2:0)
      if(budget>=12&&rangeRoll<.15)range=3
      else if(budget>=8&&rangeRoll<.46)range=2
      const body=(budget-[0,6,10][range-1])/2
      const atk=Math.round(body*(.32+.36*split))
      const a=[1+atk,1+body-atk,1,range,1],b=a.slice()
      if(j===0){
        a[2]+=2-steps;a[4]+=steps;b[1]++
      }else if(body>=2&&random(rng)<.4){
        a[0]--;b[0]--;a[2]=b[2]=2;a[4]=b[4]=2
      }
      const price=x=>compactQuote(x).value-(x[4]-1)
      if(price(a)!==price(b)||price(a)!==cost*4)throw Error('配点错误')
      rows.push([{x:a,cost},{x:b,cost}])
    }
    const shuffled=shuffle(rng,rows)
    for(const position of [false,true])out.push([id+(position?'P':'D'),...([0,1].map(k=>shuffled.map(t=>t[k]))),{position}])
  }
  return out
}

// Build the same cost curve for all scales. Each experimental card buys
// either the left or the right upgrade from a common remaining budget.
function build(seed,N,band,discount=false){
  const g={rng:{state:(seed^0x5de6234f)>>>0}}
  const [id,,,l,r]=band
  const rangePrice=discount?(N===2?[0,2,4]:[0,4,6]):[0,6,10]
  const sPrice=discount?1:2
  const pairs=[]
  for(const cost of costs)for(let j=0;j<3;j++){
    const cap=cost*N,roll=random(g),walk=random(g),act=random(g),split=random(g)
    const required=id==='R1'?rangePrice[1]:id==='R2'?rangePrice[2]:2
    const active=j===0&&cap>=required
    let left=cap-(active?required:0)
    let range=1
    if(active&&id[0]==='R')range=id==='R2'?2:1
    else{
      if(left>=rangePrice[2]+2&&roll<.15){range=3;left-=rangePrice[2]}
      else if(left>=rangePrice[1]+2&&roll<.46){range=2;left-=rangePrice[1]}
    }
    let move=1
    if(!(active&&id==='MH')){
      if(left%2)move=2
      else if(left>=4&&walk<.35)move=3
    }
    left-=move-1
    const speed=1+Number(left>=4&&act<.42)+Number(left>=8&&act<.12&&!(active&&id==='SH'))
    left-=sPrice*(speed-1)
    const body=Math.floor(left/2)
    const atk=Math.round(body*(.32+.36*split))
    const x=[1+atk,1+body-atk,move,range,speed]
    const card=delta=>{
      const stats=x.map((v,i)=>v+(active?delta[i]:0))
      const value=compactQuote(stats,N,rangePrice).value-(2-sPrice)*(stats[4]-1)
      return {x:stats,value,cost:Math.ceil(value/N)}
    }
    const a=card(l),b=card(r)
    if(a.value!==b.value||a.cost!==cost||b.cost!==cost)throw Error('非同价 '+id+JSON.stringify({a,b,cost}))
    pairs.push([a,b])
  }
  const rows=shuffle(g,pairs)
  return [rows.map(x=>x[0]),rows.map(x=>x[1])]
}

export function discountCases(seed){
  const out=[]
  for(const n of [2,3]){
    for(const [id,aLabel,bLabel,l,r] of bands){
      const aDelta=id==='SH'?[0,0,0,0,2]:l
      const bDelta=id==='R1'&&n===3?[1,1,0,0,0]:id.startsWith('R')?[0,1,0,0,0]:r
      const [a,b]=build(seed,n,[id,aLabel,bLabel,aDelta,bDelta],true)
      for(const position of [false,true])out.push([n+id+(position?'P':'D'),a,b,{position}])
    }
  }
  return out
}
export function budgetCases(seed,scales=[2,3,4]){
  const out=[]
  for(const n of scales)for(const band of bands){
    const [a,b]=build(seed,n,band)
    for(const position of [false,true])out.push([n+band[0]+(position?'P':'D'),a,b,{position}])
  }
  return out
}
