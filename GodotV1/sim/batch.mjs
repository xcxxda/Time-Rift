import {mkdirSync,writeFileSync} from 'node:fs'
import {Worker,isMainThread,parentPort,workerData} from 'node:worker_threads'
import {availableParallelism} from 'node:os'
import {play} from './play.mjs'
import {decks} from '../ai/policy.mjs'
import {cards,config,json} from '../engine/core.mjs'
import {archive} from '../engine/replay.mjs'

export function schedule(n,base){
  const jobs=[]
  for(const mirror of [true,false])for(let a=0;a<decks.length;a++)for(let b=a;b<decks.length;b++)if((a===b)===mirror)
    jobs.push({a,b,n,seed:base+jobs.length*n})
  return jobs
}
// Each pair of non-hero cards belongs to the indicated deck, by slot in the deck file.
const focus=[[3,11],[8,11],[3,10],[3,4],[6,13],[3,9],[3,10],[3,4]]
if(process.argv.includes('--baseline')||workerData?.baseline)
  decks.splice(0,decks.length,...json('reports/baseline/decks.json'))
export function runPair({a,b,n,seed}){
  const stats={},rows=[],combos={}
  for(let i=0;i<n;i++) for(const [side,[left,right]] of [[a,b],[b,a]].entries()){
    const gameSeed=seed+i+(a===b&&side?36*n:0)
    const played=[new Set(),new Set()],damage=[{},{}],kills=[{},{}],heals=[{},{}],controls=[{},{}],builds=new Map(),evolved=new Set(),fallen=new Set()
    let structureRounds=0,structureDamage=0,intercepts=0
    const observe=e=>{
      if(e.type==='evolve')evolved.add(e.id)
      if(e.type==='attack'&&builds.get(e.target)?.guard)intercepts++
      if(!cards[e.card]) return
      if(cards[e.card].type==='building'){
        if(e.type==='summon')builds.set(e.id,{born:e.round,guard:cards[e.card].keywords.includes('嘲讽')})
        if(e.type==='death'){structureRounds+=e.round-builds.get(e.id).born+1;builds.delete(e.id)}
        if(e.type==='damage')structureDamage+=e.amount
      }
      if(e.type==='death'&&cards[e.card].type==='hero')fallen.add(e.id)
      if(e.type==='heal')heals[e.owner][e.card]=(heals[e.owner][e.card]||0)+e.amount
      if(e.type==='control')controls[e.owner][e.card]=(controls[e.owner][e.card]||0)+1
      if(['summon','equip','cast'].includes(e.type)) played[e.owner].add(e.card)
      if(e.type==='damage') damage[e.owner][e.card]=(damage[e.owner][e.card]||0)+e.amount
      if(e.type==='kill') kills[e.owner][e.card]=(kills[e.owner][e.card]||0)+1
    }
    const g=play(left,right,gameSeed,{record:false,observe,reverse:side===1})
    const winner=g.result?.winner??null
    for(const [p,index] of [left,right].entries()){
      const c=combos[index]??={n:0,both:0,win:0,otherWin:0}
      c.n++
      const both=focus[index].every(k=>played[p].has(decks[index].cards[k]))
      if(both)c.both++
      if(winner===p)c[both?'win':'otherWin']++
    }
    for(const x of builds.values())structureRounds+=Math.min(g.round,g.cfg.simulation.roundLimit)-x.born+1
    const heroes=[0,1].map(p=>g.board.filter(u=>u.owner===p&&u.type==='hero').length)
    rows.push({left,right,reverse:side===1,seed:gameSeed,winner,round:Math.min(g.round,g.cfg.simulation.roundLimit),
      reason:g.result?.reason??'limit',heroes,heroDeaths:fallen.size,evolved:evolved.size,structureRounds,structureDamage,intercepts,buildings:g.board.filter(u=>u.type==='building').length})
    for(const p of [0,1]) for(const id of new Set(g.decks[p])){
      const t=stats[id]??={included:0,played:0,damage:0,kills:0,heals:0,controls:0,win:0,idleWin:0}
      t.included++
      if(played[p].has(id)){
        t.played++;t.heals+=heals[p][id]||0;t.controls+=controls[p][id]||0;t.damage+=damage[p][id]||0;t.kills+=kills[p][id]||0
        if(winner===p)t.win++
      }else if(winner===p)t.idleWin++
    }
  }
  return {a,b,stats,rows,combos}
}
const pct=(n,t)=>t?(100*n/t).toFixed(2)+'%':'—'
const avg=(n,t)=>t?(n/t).toFixed(2):'—'
function interval(n,t){
  const z=1.96,p=n/t,den=1+z*z/t,center=(p+z*z/(2*t))/den
  const d=z*Math.sqrt(p*(1-p)/t+z*z/(4*t*t))/den
  return pct(center-d,1)+' – '+pct(center+d,1)
}
export function summarize(rows){
  const out={n:rows.length,wins:0,crystal:0,exhaustion:0,draw:0,limit:0,rounds:0,heroes:0,stalled:0}
  for(const r of rows){
    out[r.reason]++;out.rounds+=r.round
    if(r.reason==='limit'&&r.buildings)out.stalled++
    out.heroes+=r.heroes[0]+r.heroes[1]
    if(r.winner===0) out.wins++
  }
  return out
}
function save(results,n,base){
  const rows=results.flatMap(x=>x.rows),tot=summarize(rows)
  const stats={},combos={}
  for(const r of results)for(const [id,values] of Object.entries(r.combos)){
    const c=combos[id]??={}
    for(const [k,v] of Object.entries(values))c[k]=(c[k]||0)+v
  }
  for(const r of results) for(const [id,values] of Object.entries(r.stats)){
    const s=stats[id]??={}
    for(const [k,v] of Object.entries(values))s[k]=(s[k]||0)+v
  }
  const lines=['# 时序裂隙 · 对战实测','',
    '共 '+tot.n+' 局，起始种子 '+base+'。异构对局每组 '+n+' 个种子，交换座位各一次。八组镜像各用 '+2*n+' 个不同种子。模拟上限 '+config.simulation.roundLimit+' 回合，达到上限记为截断，单独列出。','',
    '水晶摧毁 '+tot.crystal+' 局（'+pct(tot.crystal,tot.n)+'），卡牌耗尽 '+tot.exhaustion+' 局（'+pct(tot.exhaustion,tot.n)+'），规则平局 '+tot.draw+' 局（'+pct(tot.draw,tot.n)+'），截断 '+tot.limit+' 局，其中仍有建筑 '+tot.stalled+' 局。平均 '+avg(tot.rounds,tot.n)+' 回合，结束时英雄在场率 '+pct(tot.heroes,6*tot.n)+'。','',
    '全体英雄死亡率 '+pct(rows.reduce((n,r)=>n+r.heroDeaths,0),6*tot.n)+'，进阶率 '+pct(rows.reduce((n,r)=>n+r.evolved,0),6*tot.n)+'。建筑合计在场 '+rows.reduce((n,r)=>n+r.structureRounds,0)+' 回合，造成 '+rows.reduce((n,r)=>n+r.structureDamage,0)+' 点实际伤害，嘲讽建筑承接 '+rows.reduce((n,r)=>n+r.intercepts,0)+' 次普通攻击。这是保护指标的近似值。','',
    '## 卡组表现','',
    '统计全部参赛席位，镜像双方均计入。胜率分母包含平局和截断。区间为二项 Wilson 95% 描述性估计，共用种子的两局相关，不能视作完全独立试验。','',
    '|卡组|席位|胜率|95% 区间|平局率|截断率|水晶获胜|耗尽获胜|耗尽失败率|平均回合|',
    '|---|---:|---:|---|---:|---:|---:|---:|---:|---:|']
  for(const [i,d] of decks.entries()){
    const seats=rows.flatMap(r=>[r.left,r.right].flatMap((v,p)=>v===i?[{...r,winner:r.winner===null?null:r.winner===p?0:1}]:[]))
    const s=summarize(seats),won=summarize(seats.filter(r=>r.winner===0))
    lines.push('|'+[d.name,s.n,pct(s.wins,s.n),interval(s.wins,s.n),pct(s.draw,s.n),pct(s.limit,s.n),won.crystal,won.exhaustion,pct(s.exhaustion-won.exhaustion,s.n),avg(s.rounds,s.n)].join('|')+'|')
  }
  lines.push('','## 对局组合','','镜像行按左侧计算甲方表现。其余组合按卡组统计，包含两种座位。','',
    '|甲方|乙方|局数|甲胜率|95% 区间|乙胜率|平局率|截断|平均回合|水晶结束|耗尽结束|',
    '|---|---|---:|---:|---|---:|---:|---:|---:|---:|---:|')
  for(const r of results){
    const s=summarize(r.rows.map(x=>x.left===r.a||x.winner===null?x:{...x,winner:1-x.winner}))
    lines.push('|'+[decks[r.a].name,decks[r.b].name,s.n,pct(s.wins,s.n),interval(s.wins,s.n),pct(s.n-s.wins-s.draw-s.limit,s.n),pct(s.draw,s.n),s.limit,avg(s.rounds,s.n),s.crystal,s.exhaustion].join('|')+'|')
  }
  lines.push('','## 核心卡牌组合','','同一方两张牌在同一场对局中都上场或释放即计一次，无须同时在场。按该卡组参赛席位统计，出现与胜负的关联受对局时长影响。','',
    '|卡组|组合|双方卡牌均使用的席位|出现率|使用两张时胜率|其余胜率|','|---|---|---:|---:|---:|---:|')
  for(const [i,d] of decks.entries()){
    const c=combos[i]
    lines.push('|'+[d.name,focus[i].map(k=>cards[d.cards[k]].name).join(' + '),c.both,pct(c.both,c.n),pct(c.win,c.both),pct(c.otherWin,c.n-c.both)].join('|')+'|')
  }
  lines.push('','## 卡牌表现','','按携带该牌的玩家席位统计，同名多张每局只计一次上场。上场包含召唤、装备和释放。伤害取实际扣除生命值，均值分母为上场席位。击杀含建筑，额外攻击力计入攻击者，衍生物独立。胜率关联受抽牌、局长和战术选择影响，不能用来直接推断因果。','',
    '|卡牌|携带|上场|上场率|场均直接伤害|场均治疗|场均属性控制次数|总击杀|上场胜率|未上场胜率|',
    '|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|')
  for(const d of Object.values(cards)){
    const s=stats[d.id]
    if(s) lines.push('|'+[d.name,s.included,s.played,pct(s.played,s.included),avg(s.damage,s.played),avg(s.heals,s.played),avg(s.controls,s.played),s.kills,pct(s.win,s.played),pct(s.idleWin,s.included-s.played)].join('|')+'|')
  }
  const dir=process.argv.includes('--baseline')?'reports/baseline/':'reports/'
  mkdirSync(dir,{recursive:true})
  writeFileSync(dir+'simulation.md',lines.join('\n')+'\n')
  writeFileSync(dir+'matches.jsonl',rows.map(x=>JSON.stringify(x)).join('\n')+'\n')
  writeFileSync(dir+'stats.json',JSON.stringify({base,n,tot,stats,combos},null,2))
  writeFileSync(dir+'replay.json',JSON.stringify(archive(play(0,1,base+8*n))))
  console.log(lines[2],lines[4])
}
if(!isMainThread) parentPort.postMessage(runPair(workerData))
else if(import.meta.main){
  const n=Number(process.argv[2]??1000),base=Number(process.argv[3]??20261228)
  if(!Number.isInteger(n)||n<1||!Number.isSafeInteger(base)) throw Error('请输入正整数次数及整数种子')
  const jobs=schedule(n,base),results=[]
  let next=0
  async function worker(){
    while(next<jobs.length){
      const i=next++
      results[i]=await new Promise((resolve,reject)=>{
        const w=new Worker(new URL(import.meta.url),{workerData:{...jobs[i],baseline:process.argv.includes('--baseline')}})
        w.once('message',resolve);w.once('error',reject)
      })
      console.log('完成组合',i+1,'/',jobs.length)
    }
  }
  await Promise.all(Array.from({length:Math.min(6,availableParallelism())},worker))
  save(results,n,base)
}
