import {mkdirSync,writeFileSync} from 'node:fs'
import {json,catalog} from '../engine/core.mjs'
const b=json('data/balance.json')
const curve=(n,values,extra)=>values[n]??values.at(-1)+(n-values.length+1)*extra
const round=x=>Math.round(100*x)/100
export function audit(d){
  const s=d.stats
  const linear=s?round(Object.entries(b.weights).reduce((sum,[k,v])=>sum+s[k]*v,0)):0
  const range=s?curve(s.range,b.range,b.rangeExtra):0,move=s?curve(s.move,b.move,b.moveExtra):0,speed=s?b.speed[s.attack_speed]:0
  const effects=d.effect_bp??d.total_effect_bp??0
  const estimated=round(linear+range+move+speed+effects)
  const budget=['minion','building','spell'].includes(d.type)?round(d.cost*b.mana*(d.type==='building'?b.building:1)):null
  const delta=budget?round(estimated-budget):null
  return {id:d.id,name:d.name,type:d.type,linear,range,move,speed,effects,estimated,budget,delta,
    over_budget:budget?delta>b.tolerance:null,review:budget?estimated<budget*b.floor||delta>b.tolerance||estimated!==d.estimated_bp:true}
}
if(import.meta.main){
  mkdirSync('reports',{recursive:true})
  const rows=catalog.cards.map(audit)
  const review=rows.filter(r=>r.budget&&r.review)
  const lines=['# V1.0 BP 复算','','独立复算身材，效果估值读取卡库。建筑补偿 15%，允许 0.5 BP 舍入容差。英雄只列初始属性，装备和奇物另审。','',
    '|名称|线性|射程|移动|攻速|效果|估算|预算|差额|复核|','|---|---:|---:|---:|---:|---:|---:|---:|---:|---|',
    ...rows.map(r=>'|'+[r.name,r.linear,r.range,r.move,r.speed,r.effects,r.estimated,r.budget??'—',r.delta??'—',r.review?'是':'否'].join('|')+'|')]
  writeFileSync('reports/bp.md',lines.join('\n'))
  writeFileSync('reports/bp.json',JSON.stringify(rows,null,2))
  console.log('预算卡需复核',review.length,review.map(r=>r.name))
}
