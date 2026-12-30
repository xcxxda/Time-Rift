import {def,at,has,unit,zone,count,owned,json,effect} from '../engine/core.mjs'
import {key,distance,same,aligned} from '../engine/hex.mjs'
import {heroLimit,projectPlan} from '../engine/round.mjs'
import {points,routes} from '../engine/movement.mjs'
import {power,targets,isUnit,nearby} from '../engine/combat.mjs'
import {spellTarget,cost,lock} from '../engine/spells.mjs'
import {canEquip} from '../engine/permanents.mjs'
export const decks=json('data/decks.json')
function best(xs,score){
  let pick,value=-Infinity
  for(const x of xs){
    const n=score(x)
    if(n>value){pick=x;value=n}
  }
  return pick
}
function deploy(g,p,pressure){
  const home=unit(g,'x'+p).pos,goal=unit(g,'x'+(1-p)).pos
  const actions=[],reserved=new Set(),left={},gear={}
  for(const [t,n] of Object.entries(g.cfg.capacity)) left[t]=n-count(g,p,t)
  left.hero=Math.min(left.hero,heroLimit(g))
  let mana=g.players[p].mana
  const hand=zone(g,p,'hand')
  const save=hand.filter(c=>def(g,c).type==='spell'&&def(g,c).cost<=mana)
    .some(c=>def(g,c).effects[0].type==='deal_damage'&&!def(g,c).effects[0].requires_building_at_target&&g.board.some(t=>t.owner!==p&&isUnit(t)&&t.health<=5))
  const list=zone(g,p,'deck').filter(c=>def(g,c).type==='hero')
    .concat(hand.sort((a,b)=>def(g,b).cost-def(g,a).cost))
  for(const c of list){
    const d=def(g,c)
    if(d.type!=='hero'&&(d.cost>mana||save)) continue
    if(d.type==='equipment'){
      const t=best(owned(g,p).filter(u=>canEquip(g,p,d,u,1+(gear[u.id]||0))),u=>u.health+power(u))
      if(!t) continue
      actions.push({id:c.id,target:t.id});gear[t.id]=(gear[t.id]||0)+1
    }else{
      if(!left[d.type]) continue
      const pool=d.type==='hero'?g.map.heroSpawn[p]:g.map.spawn[p]
      const pos=best(pool.filter(x=>!at(g,x)&&!reserved.has(key(x))),x=>{
        const shield=d.keywords.includes('嘲讽')||d.type==='building'&&!d.stats.attack
        const cover=shield&&distance(x,home)===1?2:0
        return cover-distance(x,goal)*pressure-Math.abs(x[1])*.35+(shield&&x[1]===0?1:0)
      })
      if(!pos) continue
      actions.push({id:c.id,pos});reserved.add(key(pos));left[d.type]--
    }
    mana-=d.cost
  }
  return actions
}
function predict(g,u,home){
  if(!points(g,u)||targets(g,u).length) return u.pos
  return best([u.pos,...g.map.near(u.pos).filter(x=>!at(g,x))],x=>-distance(x,home))
}
function spells(g,p){
  let mana=g.players[p].mana
  const actions=[],friends=owned(g,p),enemies=owned(g,1-p).filter(isUnit)
  const home=unit(g,'x'+p).pos,goal=unit(g,'x'+(1-p)).pos
  for(const c of zone(g,p,'hand').sort((a,b)=>def(g,b).cost-def(g,a).cost)){
    const d=def(g,c),m=d.target_mode
    if(!m||cost(g,d)>mana) continue
    const e=d.effects[0],a={id:c.id}
    if(m==='dead_hero'||m==='repair'||m.startsWith('friendly_unit')||m==='enemy_unit'){
      const pool=m==='dead_hero'?zone(g,p,'graveyard'):m==='enemy_unit'?enemies:friends
      const t=best(pool.filter(x=>spellTarget(g,p,d,x)),u=>{
        if(m==='dead_hero') return 1
        if(e.type==='restore') return u.maxHealth-u.health
        if(e.target_rule==='adjacent_allies') return nearby(g,u).length
        return power(u)+u.range-distance(u.pos,goal)*.5
      })
      if(!t||e.type==='restore'&&t.health===t.maxHealth||e.target_rule==='adjacent_allies'&&!nearby(g,t).length) continue
      a.target=t.id
      if(e.type==='move_unit'){
        a.pos=best(g.map.area(t.pos,e.max_distance_from_current_position).filter(x=>!at(g,x)),x=>-distance(x,goal))
        if(!a.pos||distance(a.pos,goal)>=distance(t.pos,goal)) continue
      }
    }else if(m==='friendly_deployment_hex') a.pos=best(g.map.spawn[p].filter(x=>!at(g,x)),x=>-distance(x,goal))
    else if(m!=='none'){
      const pool=e.requires_building_at_target?owned(g,1-p).filter(u=>u.type==='building'):enemies
      const t=best(pool,u=>power(u)-distance(u.pos,home)+(u.health<=(e.amount??e.unit_damage)?8:0))
      if(!t) continue
      a.pos=predict(g,t,home)
      if(['two_adjacent_fixed_hexes','three_fixed_hex_line'].includes(m)) a.second=best(g.map.near(a.pos),x=>-distance(x,home))
    }else if(!friends.some(x=>x.type==='minion')) continue
    try{lock(g,p,a)}catch{continue}
    actions.push(a);mana-=cost(g,d)
  }
  return actions
}
function moves(g,p,pressure){
  const actions=[],taken=new Set(),goal=unit(g,'x'+(1-p)),home=unit(g,'x'+p)
  const enemies=owned(g,1-p)
  for(const u of owned(g,p)){
    const n=points(g,u)
    if(!n) continue
    const threat=best(enemies,t=>{
      const d=distance(u.pos,t.pos),base=distance(home.pos,t.pos)
      if(t===goal) return 5*pressure-d+(d<=n+u.range?5:0)
      const danger=base<=t.range+1?9/pressure:0
      return danger-d+power(t)*.25+(t.health<=power(u)?4:0)+(has(t,'嘲讽')?1:0)
    })
    if(isUnit(threat)&&distance(u.pos,threat.pos)>u.range&&
      (effect(u,'follow').length||def(g,u).evolution?.condition.follow_move_count_gte||distance(threat.pos,home.pos)<=2)){
      actions.push({id:u.id,follow:threat.id});continue
    }
    const path=best([...routes(g,u,n).values()],route=>{
      const x=route.at(-1)||u.pos
      if(route.length&&(at(g,x)||taken.has(key(x)))) return -Infinity
      const d=distance(x,threat.pos),close=distance(x,goal.pos)
      return -d*1.4-close*pressure+(d<=u.range&&aligned(x,threat.pos)?5:0)+(close<=u.range&&aligned(x,goal.pos)?7:0)+
        (has(u,'嘲讽')&&distance(x,home.pos)===1&&distance(threat.pos,home.pos)<3?3:0)-route.length*.05
    })
    if(path.length){actions.push({id:u.id,pos:path.at(-1)});taken.add(key(path.at(-1)))}
  }
  return actions
}
// Decisions use public board state and this player's own zones only.
export function decide(g,p,pressure=1){
  switch(g.phase){
    case 'CARD_ACTION_COMMIT':{
      const cards=deploy(g,p,pressure)
      if(!g.cfg.deploy.sharedPlan)return cards
      const {projected}=projectPlan(g,p,cards)
      return cards.concat(spells(projected,p))
    }
    case 'SPELL_COMMIT':return spells(g,p)
    case 'MOVE_ORDER_COMMIT':return moves(g,p,pressure)
    case 'COMBAT_RESOLUTION':{
      const u=unit(g,g.order[0]),home=unit(g,'x'+p)
      return best(targets(g,u),t=>{
        if(t.type==='crystal') return t.health<=power(u)?1000:15*pressure
        const lethal=!t.divine&&power(u)>=t.health
        return (lethal?9+(u.type==='hero'&&!u.evolved?3:0):0)+power(t)*.45+
          (distance(home.pos,t.pos)<=t.range?7:0)+(t.type==='hero'?2:0)-t.health*.08
      })?.id??null
    }
    default:throw Error('非决策阶段')
  }
}
