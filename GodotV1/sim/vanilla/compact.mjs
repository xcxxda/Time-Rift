import {random,shuffle} from '../../engine/core.mjs'
import {keys,bonus,roster,costs} from './arena.mjs'

const stream=seed=>({rng:{state:(seed^0x0b32b9e1)>>>0}})
const roll=(g,n)=>Math.floor(random(g)*n)

// A shared small-stat environment for relative-value trials. The controls are
// neutral cost/cost bodies with a 0..2-point variation in attack vs health.
export function small(seed){
  const rng=stream(seed),rows=[]
  for(const cost of costs)for(let j=0;j<3;j++){
    const tilt=roll(rng,3)-1
    const band=()=>1+roll(rng,Math.min(3,cost+1))
    rows.push({cost,focus:j===0,x:[cost+1+tilt,cost+1-tilt,band(),band(),band()]})
  }
  return shuffle(rng,rows)
}

export function probes(seed){
  const g=stream(seed^0x112233)
  const band=()=>1+2*roll(g,2),from=()=>1+roll(g,2)
  // Shared bands across all seven experimental slots let us estimate conditional
  // effects without attributing changes in the background units to the upgrade.
  const move=band(),range=band(),speed=band(),attack=roll(g,2),health=roll(g,2)
  const fromM=from(),fromR=from(),fromS=from()
  return {move,range,speed,attack,health,fromM,fromR,fromS}
}

export function probeCases(seed){
  const base=small(seed),out=[]
  const {move,range,speed,attack,health,fromM,fromR,fromS}=probes(seed)
  for(const [i,name] of keys.entries()){
    const rows=base.map(row=>row.focus?{...row,x:[
      row.cost+2*attack,row.cost+2*health,i===2?fromM:move,i===3?fromR:range,i===4?fromS:speed
    ]}:row)
    const a=roster(rows,bonus(i)),b=roster(rows)
    for(const position of [false,true])out.push([name+(position?'P':'D'),a,b,{position}])
  }
  return out
}

// Only the units in the seven paired slots change. Delay pricing here to
// avoid letting any one candidate dictate the outcome used to select it.
export function swaps(seed){
  const g=stream(seed^0x157289),rows=small(seed),out=[]
  const max=[2,3,2,2,2]
  const draw=i=>bonus(i,1+roll(g,max[i]))
  for(let i=0;i<5;i++)for(let j=i+1;j<5;j++){
    const l=draw(i),r=draw(j),head=l.map((n,k)=>Math.max(n,r[k]))
    const base=rows.map(t=>t.focus?{...t,x:t.x.map((v,k)=>k<2?v:Math.min(v,3-head[k]))}:t)
    out.push({id:''+i+j,a:roster(base,l),b:roster(base,r),base})
  }
  return out
}

export function swapCases(seed){
  const out=[]
  for(const {id,a,b} of swaps(seed))for(const position of [false,true])
    out.push([id+(position?'P':'D'),a,b,{position}])
  return out
}
