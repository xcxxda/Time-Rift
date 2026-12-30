import {def,has,effect,unit,at,emit,transfer,shuffle,requireRule,check} from './core.mjs'
import {distance,line,aligned} from './hex.mjs'
import {blocks} from './movement.mjs'
import {spawn} from './tokens.mjs'

export const isUnit=u=>u.type==='minion'||u.type==='hero'
export const nearby=(g,u,friend=true)=>g.board.filter(t=>isUnit(t)&&(t.owner===u.owner)===friend&&distance(t.pos,u.pos)===1)
export const power=u=>Math.max(0,u.attack+(u.buff||0))
export function heal(g,u,amount,source){
  if(!u||u.health<=0) return
  const n=Math.min(amount,u.maxHealth-u.health)
  if(n>0){
    u.health+=n
    if(source?.progress)source.progress.healed+=n
    emit(g,'heal',{id:u.id,amount:n,owner:source?.owner,card:source?.defId})
  }
}
export function healAllies(g,u,e){
  const peers=g.board.filter(t=>t.owner===u.owner&&t.id!==u.id&&isUnit(t)&&t.health<t.maxHealth&&distance(t.pos,u.pos)<=(e.radius??1))
  peers.sort((a,b)=>a.health-b.health)
  for(const t of peers.slice(0,e.max_targets??1))heal(g,t,u.evolved?e.amount_if_evolved??e.amount:e.amount,u)
}
export function delayed(g,t,e,source){
  if(!isUnit(t))return
  if(e.stat==='move') t.nextSlow=(t.nextSlow||0)-e.amount
  if(e.stat==='attack')t.nextBuff=(t.nextBuff||0)+e.amount
  emit(g,'control',{id:t.id,stat:e.stat,amount:e.amount,owner:source.owner,card:source.defId})
}
export function buff(g,u,n){
  u.buff+=n;emit(g,'buff',{id:u.id,amount:n})
}
export function mark(g,t,owner,amount,temporary=false){
  if(!g.cfg.combat.markStacks) t.marks=t.marks.filter(m=>m.owner!==owner)
  t.marks.push({amount,owner,temporary})
  emit(g,'mark',{id:t.id,amount})
}
export function crystalAllowed(g,kind,card){
  if(kind==='piercing') return false
  if(kind==='spell') return g.cfg.crystal.spells.includes(card)
  return g.cfg.crystal[kind]===true
}
export function canHit(g,u,t){
  if(!u||!t||t.owner===u.owner||u.pattern==='none'||u.type==='crystal'||distance(u.pos,t.pos)>u.range) return false
  if(t.type==='crystal'&&!crystalAllowed(g,effect(u,'areaAttack').length?'area':u.pattern)) return false
  if(u.pattern==='line'&&distance(u.pos,t.pos)>1){
    if(!aligned(u.pos,t.pos))return false
    for(const x of line(u.pos,t.pos).slice(1,-1)){
      const b=at(g,x)
      if(!g.map.has(x)) return false
      if(!b) continue
      if(g.cfg.movement.ignoreFriendly&&b.owner===u.owner&&b.type!=='building') continue
      if(blocks(g,b,'projectiles')) return false
    }
  }
  return true
}
export function targets(g,u){
  if(!u||u.health<=0||u.used>=g.cfg.combat.attacks||u.pattern==='none'||!power(u)) return []
  const options=g.board.filter(t=>t.health>0&&t.owner!==u.owner&&distance(u.pos,t.pos)<=u.range&&
    (u.pattern!=='line'||aligned(u.pos,t.pos)))
  const taunts=options.filter(t=>has(t,'嘲讽'))
  return (taunts.length?taunts:options).filter(t=>canHit(g,u,t))
}
export function order(g){
  const list=g.board.filter(u=>u.pattern!=='none'&&u.health>0&&power(u))
  return shuffle(g,list).sort((a,b)=>b.attack_speed-a.attack_speed)
    .flatMap(u=>Array(g.cfg.combat.attacks).fill(u.id))
}
export function skip(g){
  while(g.order.length&&!targets(g,unit(g,g.order[0])).length){
    const id=g.order.shift(),u=unit(g,id)
    if(g.cfg.combat.version===2&&u&&remaining(g,u))emit(g,'actorSkipped',{id})
  }
}
export function damage(g,t,amount,source,kind='melee'){
  if(!t||t.health<=0||t.type==='crystal'&&!crystalAllowed(g,kind,source?.defId)) return 0
  if(g.cfg.combat.defense==='flat') amount-=t.defense||0
  if(kind==='line') for(const e of effect(t,'rangedResist')) amount-=e.amount
  if(amount<=0) return 0
  if(t.divine){
    t.divine=false;t.shieldItem=null
    emit(g,'shield',{id:t.id})
    for(const e of effect(t,'divine_shield_removed')) buff(g,t,e.amount)
    return 0
  }
  const actual=Math.min(t.health,amount)
  t.health-=actual
  emit(g,'damage',{id:t.id,source:source?.id,card:source?.defId,owner:source?.owner,kind,amount:actual})
  if(t.type==='crystal') return actual
  if(!t.health) t.killer=source
  if(effect(t,'damageCount').length)t.progress.taken+=actual
  if(source&&isUnit(source)&&source.owner!==t.owner) t.progress.unitDamage+=actual
  for(const e of effect(t,'hurt')) if(!e.first||!t.flags.hurt) buff(g,t,e.amount)
  if(t.type==='building'&&['melee','line','area'].includes(kind)&&source?.progress){
    for(const ally of g.board){
      if(ally.owner!==t.owner||ally.health<=0||distance(ally.pos,t.pos)>2)continue
      for(const e of effect(ally,'protect'))if(!t.flags.protected){
        t.flags.protected=true;damage(g,source,e.amount,ally,'reflect')
      }
    }
  }
  t.flags.hurt=true
  return actual
}
export function simultaneous(g,list){
  switch(g.cfg.combat.simultaneousOrder){
    case 'random':return shuffle(g,list)
    case 'reverse':return list.slice().reverse()
    default:return list
  }
}
function deathrattle(g,u){
  for(const e of effect(u,'death')){
    emit(g,'deathrattle',{id:u.id})
    if(e.type==='summon') spawn(g,u.owner,u.pos,e.token)
    if(e.type==='blast') for(const t of simultaneous(g,nearby(g,u,false))) damage(g,t,e.amount,u,'area')
    if(e.type==='weaken'&&unit(g,u.killer?.id)) buff(g,u.killer,e.amount)
  }
}
export function settle(g){
  const deaths=[]
  while(true){
    const wave=simultaneous(g,g.board.filter(u=>u.type!=='crystal'&&u.health<=0))
    if(!wave.length) break
    for(const u of wave){
      deaths.push(u)
      g.board.splice(g.board.indexOf(u),1)
      const c=g.instances[u.id]
      if(u.deathPos) u.pos=u.deathPos
      transfer(g,c,'graveyard')
      for(const id of u.equipment) transfer(g,g.instances[id],'graveyard')
      emit(g,'death',{id:u.id,owner:u.owner,card:u.defId,pos:u.pos})
      if(g.cfg.combat.version===2&&u.type==='hero'&&u.used)(g.spentHeroes??={})[u.id]={round:g.round,used:u.used,action:u.flags.action}
      if(u.type==='hero'){
        c.deathPos=u.pos;c.lossesAtDeath=g.players[u.owner].losses
        g.hooks?.fallen?.(g,u,c)
      }
    }
    for(const u of wave){
      deathrattle(g,u)
      if(u.type!=='minion') continue
      if(!u.token||g.cfg.evolution.countTokens) g.players[u.owner].losses++
      g.players[u.owner].deathRound=g.round
      for(const friend of g.board.filter(x=>x.owner===u.owner&&x.health>0)){
        for(const e of effect(friend,'allyDeath')){
          if((friend.flags.growth||0)<e.limit){
            buff(g,friend,e.amount);friend.flags.growth=(friend.flags.growth||0)+1
          }
        }
      }
      g.hooks?.minionDeath?.(g,u)
    }
  }
  for(const t of deaths){
    const u=t.killer
    if(!u||u.owner===t.owner) continue
    if(u.progress&&isUnit(t)){
      if(effect(u,'killCount').length)u.progress.kills++
      if(u.evolved) u.progress.advancedKills++
    }
    emit(g,'kill',{id:u.id,target:t.id,card:u.defId,owner:u.owner})
  }
  g.hooks?.evolve?.(g)
  check(g)
  g.hooks?.victory?.(g)
}
function attackDamage(g,u,t,counter){
  let n=power(u)
  const area=effect(u,'areaAttack')[0]
  if(area&&g.cfg.combat.artillery==='text') n=area.primary_damage
  if(counter){
    for(const e of effect(u,'counter')) n+=e.amount
  }else{
    n+=u.nextAttack||0;u.nextAttack=0
    for(const m of t.marks) if(m.owner===u.owner) n+=m.amount
    t.marks=t.marks.filter(m=>m.owner!==u.owner)
    for(const e of effect(u,'bonus')){
      if(e.distance!=null&&distance(u.pos,t.pos)!==e.distance) continue
      if(!e.condition||e.targets?.includes(t.type)||e.when==='taunt'&&has(t,'嘲讽')||e.when==='moved'&&t.moved||e.when==='stationary'&&!u.moved) n+=e.amount
    }
    if(isUnit(t)&&t.health<t.maxHealth) for(const e of effect(u,'attack_wounded_unit')) n+=e.amount
  }
  return n
}
function strike(g,u,t,counter){
  const n=attackDamage(g,u,t,counter)
  const area=effect(u,'areaAttack')[0]
  const actual=damage(g,t,n,u,area?'area':u.pattern)
  if(area||u.pattern==='area'){
    for(const b of simultaneous(g,g.board.filter(x=>distance(t.pos,x.pos)===1&&(x.owner!==u.owner||g.cfg.combat.areaFriendlyFire))))
      damage(g,b,area?.adjacent_damage??n,u,'area')
  }
  if(u.pattern==='piercing') for(const pos of line(u.pos,t.pos).slice(1,-1)){
    const b=at(g,pos)
    if(b&&b.owner!==u.owner) damage(g,b,n,u,'piercing')
  }
  if(counter){
    if(actual) for(const e of effect(u,'counterHit')) buff(g,u,e.amount)
    return
  }
  const max=distance(u.pos,t.pos)===u.range
  if(actual&&isUnit(t)&&max&&effect(u,'hitCount').length) u.progress.hits++
  for(const e of effect(u,'mark')) if(actual&&(!e.distance||distance(u.pos,t.pos)===e.distance)&&(!e.first||!u.flags.attacked)) mark(g,t,u.owner,e.amount)
  if(actual){
    for(const e of effect(u,'hitStat'))delayed(g,t,e,u)
    for(const e of effect(u,'hitHeal')) if(isUnit(t)&&(!e.distance||distance(u.pos,t.pos)===e.distance)&&(!e.first||!u.flags.heal)){
      u.flags.heal=true;healAllies(g,u,e)
    }
  }
  u.flags.attacked=true
  if(actual) for(const e of effect(u,'splash')) for(const b of nearby(g,t).slice(0,e.max_targets??Infinity)) damage(g,b,e.amount,u,'area')
  for(const e of effect(t,'attacked')){
    if(e.first&&t.flags.reflected||e.ranged&&(!actual||u.pattern!=='line')||e.melee&&(!actual||u.pattern!=='melee')) continue
    t.flags.reflected=true
    if(e.type==='reflect') damage(g,u,e.amount,t,'reflect')
    if(e.type==='weaken'&&actual) buff(g,u,e.amount)
  }
  t.flags.defended=true
}
export const remaining=(g,u)=>u&&u.pattern!=='none'?Math.max(0,g.cfg.combat.attacks-u.used):0
export function counterReason(g,t,u){
  if(!u||!t||t.health<=0||u.health<=0||t.owner===u.owner)return '无效目标'
  if(t.type==='crystal'||t.pattern==='none'||!power(t))return '没有攻击能力'
  if(g.cfg.combat.counterConsumes&&!remaining(g,t))return '攻击机会已消耗'
  if(g.cfg.combat.counterOncePerRound&&t.flags.countered)return '本轮已经反击'
  if(distance(t.pos,u.pos)>t.range)return '超出反击范围'
  if(!canHit(g,t,u))return '射线被阻挡或方向不符'
  return ''
}

// Preview only the public exchange before death hooks. Never sample the live RNG.
export function forecast(g,target){
  const actor=unit(g,g.order[0]),victim=unit(g,target)
  requireRule(victim&&targets(g,actor).includes(victim),'非法预览目标')
  const reason=counterReason(g,victim,actor)
  function branch(counter){
    const sim={cfg:g.cfg,map:g.map,board:structuredClone(g.board),events:[],seq:0,record:true,
      round:g.round,phase:g.phase,rng:{state:0}}
    const a=unit(sim,actor.id),b=unit(sim,target)
    strike(sim,a,b,false)
    if(counter)strike(sim,b,a,true)
    for(const e of effect(a,'afterAttackHeal'))healAllies(sim,a,e)
    const notes=new Set()
    for(const e of sim.events){
      if(e.type==='shield')notes.add('破盾')
      if(e.type==='heal')notes.add('治疗 +'+e.amount)
      if(e.kind==='reflect')notes.add('反伤 '+e.amount)
      if(e.type==='damage'&&e.id!==a.id&&e.id!==b.id)notes.add('波及其他单位')
    }
    for(const t of sim.board)if(t.health<=0){
      notes.add('致死')
      if(effect(t,'death').length)notes.add('可能触发亡语')
    }
    if(sim.events.some(e=>e.type==='random'))return {unknown:true,notes:['随机效果，结果不确定']}
    const hp=t=>({hp:t.health,loss:sim.events.filter(e=>e.type==='damage'&&e.id===t.id).reduce((n,e)=>n+e.amount,0)})
    return {a:hp(a),b:hp(b),notes:[...notes]}
  }
  return {reason,pass:branch(false),fight:reason?null:branch(true)}
}

export function attack(g,target,answer){
  const u=unit(g,g.order[0])
  requireRule(u&&target!==undefined,'玩家必须选择目标或明确跳过')
  const t=unit(g,target)
  if(target!==null) requireRule(targets(g,u).includes(t),'攻击目标不合法')
  requireRule(!g.pendingAttack,'反击尚未决定')
  requireRule(remaining(g,u)>0&&u.health>0,'没有攻击机会')
  const ready=t&&!counterReason(g,t,u)
  g.order.shift();u.used++
  if(g.cfg.combat.version===2)u.flags.action=t?'attack':'pass' 
  if(!t){emit(g,'pass',{id:u.id});return}

  // Decide on the public pre-hit state. Declining never spends the counter.
  const counter=ready&&(answer??(g.cfg.combat.version===2||g.cfg.combat.counterOncePerRound?g.hooks?.chooseCounter?.(g,t,u):true)??true)
  emit(g,'attack',{id:u.id,target:t.id})
  if(ready&&!counter) emit(g,'declineCounter',{id:t.id,target:u.id})
  if(counter&&g.cfg.combat.version===2)t.flags.action='counter'
  strike(g,u,t,false)
  if(counter){
    if(g.cfg.combat.counterOncePerRound) t.flags.countered=true
    emit(g,'counter',{id:t.id,target:u.id})
    if(g.cfg.combat.counterConsumes) t.used++
    strike(g,t,u,true)
  }
  for(const e of effect(u,'afterAttackHeal')) healAllies(g,u,e)
  settle(g)
}
