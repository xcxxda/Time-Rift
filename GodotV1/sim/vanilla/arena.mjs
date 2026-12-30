// In-memory experiment. Only the five numerical attributes cross the catalog boundary.
import {cards, shuffle, unit, config, owned, at} from '../../engine/core.mjs'
import {canHit} from '../../engine/combat.mjs'
import {points,routes} from '../../engine/movement.mjs'
import {distance,key} from '../../engine/hex.mjs'
import {newGame, engine} from '../../engine/game.mjs'
import {decide} from '../../ai/policy.mjs'

export const keys = ['attack','health','move','range','attack_speed']
export const names = ['攻击力','血量','移动距离','攻击范围','出手速度']
export const minions = Object.values(cards).filter(d=>d.type==='minion')
export const maxima = keys.map(k=>['move','range'].includes(k)?3:Math.max(...minions.map(d=>d.stats[k])))
export const costs = [...new Set(minions.map(d=>d.cost))].sort((a,b)=>a-b)
const byCost = costs.map(n=>minions.filter(d=>d.cost===n).map(d=>keys.map((k,i)=>Math.min(d.stats[k],maxima[i]))))
export const zero = keys.map(()=>0)
export const bonus = (i,n=1)=>keys.map((_,j)=>i===j?n:0)
const stream = seed=>({rng:{state:seed>>>0}})
const legacyCfg={...config,combat:{...config.combat,version:1,counterConsumes:false,counterOncePerRound:true}}

// No knowledge of future target choices. Save the counter only for a visible
// higher-value threat that could still attack this defender in the same round.
export function selective(g,t,u){
  if(u.attack>=t.health||t.attack>=u.health)return true
  // attack() has already removed the current attacker from the queue.
  for(const id of g.order){
    const other=unit(g,id)
    if(!other||other.owner===t.owner||!canHit(g,other,t)||!canHit(g,t,other))continue
    if(other.health<=t.attack&&other.attack>=u.attack)return false
  }
  return true
}

// Alternative movement only. Evaluate reachable hexes on a public snapshot:
// pressure the crystal, prefer a clean shot, and limit exposure to return fire.
function positional(g,p){
  const foes=owned(g,1-p), goal=unit(g,'x'+(1-p)), home=unit(g,'x'+p)
  const reserved=new Set(),orders=[]
  for(const u of owned(g,p)){
    if(!points(g,u))continue
    let best=-Infinity,dest
    for(const path of routes(g,u).values()){
      const pos=path.at(-1)??u.pos
      if(path.length&&(at(g,pos)||reserved.has(key(pos))))continue
      const candidate={...u,pos}
      let shot=0,risk=0
      for(const t of foes){
        const exposed=canHit(g,t,candidate)
        if(exposed) risk+=Math.min(t.attack,u.health)/u.health
        if(!canHit(g,candidate,t))continue
        const value=t===goal?(u.attack>=t.health?100:10):
          4+(u.attack>=t.health?5:0)+(distance(home.pos,t.pos)<=t.range+1?4:0)+(exposed?0:3)
        shot=Math.max(shot,value)
      }
      const score=shot-3*Math.min(1.5,risk)-distance(pos,goal.pos)-.05*path.length
      if(score>best){best=score;dest=pos}
    }
    if(dest!==u.pos){orders.push({id:u.id,pos:dest});reserved.add(key(dest))}
  }
  return orders
}

export function blank(id,cost,x){
  if(x.length!==keys.length||!x.every((v,i)=>Number.isInteger(v)&&v>=1&&v<=maxima[i]))
    throw Error('属性越界 '+x)
  const [attack,health,move,range,attack_speed] = x
  return {id,name:id,cost,type:'minion',stats:{attack,health,move,range,attack_speed,defense:0},
    attack_pattern:range===1?'melee':'line',keywords:[],effects:[]}
}

// One experimental slot and two unchanged controls per cost. Reserve identical
// headroom for all arms so no treatment is lost to a stat cap.
export function sample(seed,headroom){
  const rng=stream(seed^0x512ad80f), rows=[]
  for(const [i,pool] of byCost.entries()){
    const picks=shuffle(rng,pool)
    for(let j=0;j<3;j++){
      const raw=picks[j%picks.length]
      rows.push({cost:costs[i],focus:j===0,
        x:j===0?raw.map((v,k)=>Math.min(v,maxima[k]-headroom[k])):raw})
    }
  }
  return shuffle(rng,rows)
}

export function roster(rows,delta=zero){
  return rows.map(({cost,focus,x})=>({cost,x:focus?x.map((v,k)=>v+delta[k]):x}))
}

// Invert just the two initial shuffles. Both seats draw the same sequence of
// slots without replacing the engine RNG, its tie breaks or its round logic.
export function prepare(a,b,seed,verify=false,record=false,chooseCounter=selective,legacy=false){
  const cfg=legacy?legacyCfg:config
  const rng=stream(seed),defs=Object.create(null)
  const piles=[a,b].map((rows,p)=>{
    const order=shuffle(rng,rows.map((_,i)=>i)), pile=[]
    for(const [j,{cost,x}] of rows.entries()){
      const id='v'+p+'_'+j
      defs[id]=blank(id,cost,x)
      pile[order[j]]=id
    }
    return pile
  })
  const g=newGame(piles,{seed,defs,verify,record,cfg})
  g.hooks={...g.hooks,chooseCounter}
  return g
}

export function game(a,b,seed,reverse=false,policy={},verify=false){
  const g=prepare(a,b,seed,verify,false,policy.first?()=>true:selective)
  const track=policy.track?.(g,Number(reverse))
  const pressure=1
  const limit=config.simulation.roundLimit
  while(!g.result&&g.round<=limit){
    if(g.phase==='COMBAT_RESOLUTION'){
      const p=unit(g,g.order[0]).owner
      engine.attack(g,p,decide(g,p,pressure))
    }else{
      const choose=policy.position&&g.phase==='MOVE_ORDER_COMMIT'?positional:decide
      const actions=[choose(g,0,pressure),choose(g,1,pressure)]
      for(const p of reverse?[1,0]:[0,1])engine.submit(g,p,actions[p])
    }
  }
  const reason=g.result?.reason??'limit', winner=g.result?.winner
  const result={score:winner==null?0.5:Number(winner===Number(reverse)),reason,round:Math.min(limit,g.round)}
  if(track)result.stats=track(result.round)
  return result
}

export function pair(a,b,seed,policy={},verify=false){
  return [game(a,b,seed,false,policy,verify),game(b,a,seed,true,policy,verify)]
}
