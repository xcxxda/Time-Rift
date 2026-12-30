import {Worker,isMainThread,parentPort,workerData} from 'node:worker_threads'
import {availableParallelism} from 'node:os'
import {mkdirSync,writeFileSync} from 'node:fs'
import {pair,sample,roster,bonus,keys} from './arena.mjs'
import {trades} from './trades.mjs'
import {quote,checks} from './pricing.mjs'
import {probeCases,swapCases} from './compact.mjs'
import {budgetCases,discountCases,tempoCases,releaseCases} from './budget.mjs'

const out=new URL('../../reports/vanilla/',import.meta.url)
const stages={step:31000000,first:31000000,position:31000000,levels:32000000,fit:33000000,holdout:34000000,equal:35000000,
  probe:41000000,small:42000000,check:43000000,budget:44000000,discount:45000000,final:46000000,tempo:47000000,
  release:48000000,immediate:48000000}
function cases(stage,seed){
  if(stage==='probe')return probeCases(seed)
  if(stage==='budget')return budgetCases(seed)
  if(stage==='discount')return discountCases(seed)
  if(stage==='final')return budgetCases(seed,[4])
  if(stage==='tempo')return tempoCases(seed)
  if(stage==='release'||stage==='immediate')return releaseCases(seed,stage==='immediate')
  if(stage==='small'||stage==='check')return swapCases(seed)
  if(['step','first','position'].includes(stage)){
    const rows=sample(seed,[1,1,1,1,1])
    return keys.map((name,i)=>[name,roster(rows,bonus(i)),roster(rows),{first:stage==='first',position:stage==='position'}])
  }
  if(stage==='levels'){
    const base=sample(seed,[1,1,1,1,1])
    const out=[]
    for(const i of [2,3])for(const from of [1,2]){
      const rows=base.map(r=>r.focus?{...r,x:r.x.with(i,from)}:r)
      for(const position of [false,true]){
        out.push([keys[i]+from+(position?'P':'D'),roster(rows,bonus(i)),roster(rows),{position}])
      }
    }
    return out
  }
  if(stage==='fit'||stage==='holdout'){
    const out=[]
    for(const {id,left,right} of trades(seed)){
      const rows=sample(seed,left.map((n,i)=>Math.max(n,right[i])))
      const a=roster(rows,left),b=roster(rows,right)
      for(const position of [false,true])out.push([id+(position?'P':'D'),a,b,{position}])
    }
    return out
  }
  if(stage==='equal'){
    const out=[]
    for(const [id,,,left,right] of checks){
      const rows=sample(seed,left.map((n,i)=>Math.max(n,right[i])))
      const priced=delta=>roster(rows,delta).map(({x})=>({x,...quote(x)}))
      const a=priced(left),b=priced(right)
      if(a.some((v,i)=>v.value!==b[i].value||v.cost!==b[i].cost||v.cost>10))throw Error('非同价对照 '+id)
      for(const position of [false,true])out.push([id+(position?'P':'D'),a,b,{position}])
    }
    return out
  }
  throw Error(stage)
}

function simulate({stage,start,end}){
  const lines=[]
  for(let seed=start;seed<end;seed++){
    for(const [name,a,b,policy] of cases(stage,seed)){
      const games=pair(a,b,seed,policy,seed%200===0)
      lines.push([seed,name,...games.flatMap(g=>[g.score,g.reason,g.round])].join(','))
    }
  }
  return lines.join('\n')
}

if(!isMainThread)parentPort.postMessage(simulate(workerData))
else{
  const stage=process.argv[2]||'step', count=Number(process.argv[3]||2000)
  if(!stages[stage]||!Number.isInteger(count)||count<1||count>100000)throw Error('stage / count')
  const n=Math.min(10,availableParallelism(),count)
  const jobs=Array.from({length:n},(_,i)=>new Promise((resolve,reject)=>{
    const from=j=>stages[stage]+Math.floor(count*j/n)
    const w=new Worker(new URL(import.meta.url),{workerData:{stage,start:from(i),end:from(i+1)}})
    w.once('message',resolve);w.once('error',reject)
  }))
  const lines=(await Promise.all(jobs)).join('\n')
  mkdirSync(out,{recursive:true})
  writeFileSync(new URL(stage+'.csv',out),'seed,group,scoreAB,reasonAB,roundsAB,scoreBA,reasonBA,roundsBA\n'+lines+'\n')
  const scores={}
  for(const line of lines.split('\n')){
    const [,key,s1,,,s2]=line.split(',')
    scores[key]=(scores[key]||0)+(+s1 + +s2)/2
  }
  for(const [key,n] of Object.entries(scores))console.log(key,(100*n/count).toFixed(2)+'%')
  console.log(stage,2*lines.split('\n').length,'games',process.uptime().toFixed(1)+'s')
}
