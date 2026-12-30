// Sample an optional deck list in memory, leaving the game data and reports intact.
import {Worker,workerData,parentPort,isMainThread} from 'node:worker_threads'
import {json,validateDeck} from '../engine/core.mjs'
import {decks} from '../ai/policy.mjs'
import {play} from './play.mjs'
if(isMainThread){
  const file=process.argv[2]||'data/decks.json'
  const candidates=json(file)
  candidates.forEach(d=>validateDeck(d.cards))
  const samples=Number(process.argv[3]||32)
  const rows=await Promise.all(candidates.map((d,i)=>new Promise((resolve,reject)=>{
    const worker=new Worker(new URL(import.meta.url),{workerData:{candidates,i,samples}})
    worker.once('message',resolve);worker.once('error',reject)
  })))
  const total=2*(candidates.length-1)*samples
  for(const [i,d] of candidates.entries()){
    const wins=rows.reduce((n,row)=>n+row[i],0)
    console.log(d.name,(100*wins/total).toFixed(1),wins,total)
  }
}else{
  const {candidates,i,samples}=workerData
  decks.splice(0,decks.length,...candidates)
  const wins=Array(decks.length).fill(0)
  for(let j=0;j<decks.length;j++)if(j!==i)for(let k=0;k<samples;k++){
    const seed=12450000+(Math.min(i,j)*decks.length+Math.max(i,j))*samples+k
    const {result}=play(i,j,seed,{record:false,reverse:j<i})
    if(result?.winner!=null)wins[result.winner?j:i]++
  }
  // Outgoing wins for seat 0 are held at index i. Other indices are wins for seat 1.
  parentPort.postMessage(wins)
}
