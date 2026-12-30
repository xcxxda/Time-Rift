import {random,shuffle} from '../../engine/core.mjs'
import {costs,pair} from './arena.mjs'
import {priceCard,linear} from './budget.mjs'
import {Worker,isMainThread,parentPort,workerData} from 'node:worker_threads'
import {availableParallelism} from 'node:os'
import {writeFileSync,mkdirSync} from 'node:fs'

export const curves={flat:[99,99],even:[4,4],early:[3,5],middle:[4,6],late:[5,7],guide:[4,6],stress:[4,6],control:[99,99]}
export const metrics=['firstDeath','nextAttack','threeRounds','meanTurns']
export const stages=['opening','middle','late']
const columns=['combats','doubleDeaths','lossRounds','mutualRounds','laterDamage','damage','crystalDamage','hitsCrystal',
  ...[...stages,'low','mid','high'].flatMap(s=>['units',...metrics].map(k=>s+'_'+k))]
function watch(g,side){
  const units=new Map(),losses=new Map()
  let contacts=0,doubles=0,deaths=0,total=0,later=0,face=0,hit=0
  function touch(id,r){
    const u=units.get(id)
    u.start??=r
    u.turns.add(r)
    return u
  }
  g.observe=e=>{
    const r=e.round
    if(e.type==='summon')units.set(e.id,{owner:e.owner,cost:g.defs[e.card].cost,turns:new Set()})
    if(e.type==='attack'){
      deaths=0
      const u=units.get(e.id)
      if(!e.target.startsWith('x')){
        contacts++
        touch(e.id,r);touch(e.target,r)
      }
      if(u.start<r){u.turns.add(r);u.later=true}
      if(u.start===r-1)u.next=true
    }
    if(e.type==='damage'){
      const u=units.get(e.source)
      total+=e.amount
      if(u.start<r)later+=e.amount
      if(e.id.startsWith('x')&&u.owner===side){face+=e.amount;hit++}
    }
    if(e.type==='death'){
      units.get(e.id).end=r
      losses.set(r,(losses.get(r)??0)|(1<<e.owner))
      if(++deaths===2)doubles++
    }
  }
  return ()=>{
    const stats=Array.from({length:6},()=>[0,0,0,0,0])
    for(const u of units.values())if(u.start){
      for(const index of [u.start<=5?0:u.start<=10?1:2,u.cost<=2?3:u.cost<=4?4:5]){
        const bucket=stats[index]
        bucket[0]++;bucket[1]+=Number(u.end===u.start);bucket[2]+=Number(!!u.next)
        bucket[3]+=Number(u.turns.size>=3);bucket[4]+=u.turns.size
      }
    }
    return [contacts,doubles,losses.size,[...losses.values()].filter(v=>v===3).length,later,total,face,hit,...stats.flat()]
  }
}
const memo=new Map()
function body(left,curve,role){
  const key=[left,curve,role].join('-')
  if(memo.has(key))return memo.get(key)
  const [maxA,maxH]=curves[curve]
  let best=Infinity,out
  for(let a=1;a<=1+left/2;a++)for(let h=1;h<=1+left/2;h++){
    const cost=2*(a+h-2+Math.max(0,a-maxA)+Math.max(0,h-maxH))
    if(cost>left||left-cost>2)continue
    const shift=['guide','stress'].includes(curve)&&role===.5&&left>=16?.65:0
    const dist=Math.abs((a-1)-(a+h-2)*role+shift)+.35*(left-cost)
    if(dist<best){out=[a,h];best=dist}
  }
  memo.set(key,out)
  return out
}

export function decksFor(seed,curve,style){
  const g={rng:{state:(seed^0x0136deaa)>>>0}},pairs=[]
  for(const cost of costs)for(let j=0;j<3;j++){
    const roll=random(g),v=random(g),tilt=random(g)
    const range=cost>=4&&roll<.17?3:cost>=3&&roll<.46?2:1
    const raw=4*cost-[0,6,10][range-1]
    const [move,speed]=raw>=6&&v<.54?(v<.15?[3,1]:v<.3?[1,3]:[2,2]):[1,1]
    const left=raw-(move-1)-(speed-1)
    const common=tilt<.2?.32:tilt<.8?.5:.68
    const card=role=>{
      const x=[...body(left,curve,role),move,range,speed]
      const [ka,kh]=curves[curve]
      const value=priceCard(x,{...linear,kneeA:ka,kneeH:kh}).value
      if(Math.ceil(value/4)!==cost)throw Error('费用不一致')
      return {cost,x}
    }
    const stress=curve==='stress'||curve==='control'
    const role=stress?({attack:.75,health:.25,balanced:.5})[style]:j===0?({attack:.75,health:.25,balanced:.5})[style]:common
    const ref=j===0?.5:common
    pairs.push([card(role),card(ref)])
  }
  const rows=shuffle(g,pairs)
  return [rows.map(r=>r[0]),rows.map(r=>r[1])]
}

function run({start,end,which}){
  const lines=[]
  for(let seed=start;seed<end;seed++)for(const curve of which)
    for(const style of ['balanced','attack','health']){
      const [a,b]=decksFor(seed,curve,style)
      for(const position of [false,true]){
        const games=pair(a,b,seed,{position,track:watch},seed%500===0)
        for(const [seat,t] of games.entries())lines.push([seed,curve,style,Number(position),seat,t.score,t.reason,t.round,...t.stats].join(','))
      }
    }
  return lines.join('\n')
}
if(!isMainThread&&workerData?.pace)parentPort.postMessage(run(workerData))
else if(isMainThread&&process.argv[1]?.replaceAll('\\','/').endsWith('/vanilla/pace.mjs')){
  const count=Number(process.argv[2]||1000),which=process.argv[3]?[process.argv[3]]:Object.keys(curves).slice(0,5)
  const base=which.length===1?51000000:50000000
  const size=Math.min(count,10,availableParallelism())
  const parts=await Promise.all(Array.from({length:size},(_,i)=>new Promise((resolve,reject)=>{
    const at=j=>base+Math.floor(j*count/size)
    const w=new Worker(new URL(import.meta.url),{workerData:{pace:true,start:at(i),end:at(i+1),which}})
    w.once('message',resolve);w.once('error',reject)
  })))
  const out=new URL('../../reports/vanilla/',import.meta.url)
  mkdirSync(out,{recursive:true})
  const file=which.length===1?'pace-'+which[0]+'.csv':'pace.csv'
  writeFileSync(new URL(file,out),['seed','curve','style','position','seat','score','reason','round',...columns].join(',')+'\n'+parts.join('\n')+'\n')
  console.log(file,count*which.length*12,'games')
}
