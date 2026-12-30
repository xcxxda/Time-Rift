import {readFileSync} from 'node:fs'
import {out} from './fit.mjs'
import {stages} from './pace.mjs'
export function pacing(file='pace'){
  const [head,...rows]=readFileSync(new URL(file+'.csv',out),'utf8').trim().split(/\r?\n/)
  const keys=head.split(','),data={}
  for(const row of rows){
    const parts=row.split(','),r=Object.fromEntries(keys.map((k,i)=>[k,i>=3&&i!==6?Number(parts[i]):parts[i]]))
    for(const style of ['all',r.style]){
      const g=(data[r.curve]??={})[style]??={count:0,quick:0,long:0,crystal:0,limit:0}
      g.count++;g.quick+=r.round<=12;g.long+=r.round>22;g.crystal+=r.reason==='crystal';g.limit+=r.reason==='limit'
      for(const k of keys.slice(5))if(k!=='reason')g[k]=(g[k]||0)+r[k]
    }
  }
  for(const curve of Object.values(data))for(const g of Object.values(curve)){
    g.phases=[...stages,...(g.low_units?['low','mid','high']:[])].map(k=>['firstDeath','nextAttack','threeRounds','meanTurns'].map(m=>g[k+'_'+m]/g[k+'_units']))
    g.mean=g.round/g.count;g.rate=g.score/g.count;g.trade=g.doubleDeaths/g.combats
    g.exchange=g.mutualRounds/g.lossRounds;g.future=g.laterDamage/g.damage
  }
  return data
}
