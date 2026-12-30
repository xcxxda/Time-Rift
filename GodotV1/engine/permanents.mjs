import {def,unit,transfer,emit,has,effect} from './core.mjs'
import {buff,healAllies,nearby,delayed} from './combat.mjs'
import {spawn} from './tokens.mjs'

export function canEquip(g,p,d,u,reserved=1){
  if(!u||u.owner!==p||u.type!=='hero') return false
  const {slots,replace}=g.cfg.equipment,base=def(g,u).stats
  if(!slots||replace==='reject'&&u.equipment.length+reserved>slots) return false
  if(d.requires?.maxMove!=null&&base.move>d.requires.maxMove) return false
  if(d.requires?.range!=null&&base.range!==d.requires.range) return false
  return true
}
export function rebuild(g,u,healthPolicy){
  const d=def(g,u),s=u.evolved?d.evolution.stats:d.stats
  const old=u.maxHealth,hp=u.health
  Object.assign(u,s)
  u.attack+=u.permanent||0
  u.keywords=[...d.keywords];u.effects=[...d.effects]
  for(const id of u.equipment){
    for(const e of def(g,g.instances[id]).effects){
      if(e.trigger!=='equip') u.effects.push(e)
      else if(e.type==='modify_stat') u[e.stat]+=e.amount
      else if(e.type==='gain_keyword'&&!has(u,e.keyword)) u.keywords.push(e.keyword)
    }
  }
  u.maxHealth=Math.max(1,u.health)
  u.health=healthPolicy==='full'?u.maxHealth:Math.max(1,Math.min(u.maxHealth,hp+(healthPolicy==='delta'?u.maxHealth-old:0)))
}
export function equip(g,c,u){
  if(u.equipment.length>=g.cfg.equipment.slots){
    const id=u.equipment.shift()
    if(u.shieldItem===id){u.divine=false;u.shieldItem=null}
    transfer(g,g.instances[id],'graveyard')
  }
  transfer(g,c,'equipped');u.equipment.push(c.id)
  rebuild(g,u,g.cfg.equipment.healthChange)
  for(const e of def(g,c).effects) if(e.type==='gain_divine_shield'&&!u.divine){
    u.divine=true;u.shieldItem=c.id
  }
  emit(g,'equip',{id:u.id,owner:u.owner,card:c.defId})
}
export function afterMove(g){
  g.hooks?.evolve?.(g)
  for(const u of g.board){
    for(const e of effect(u,'nearControl'))for(const t of nearby(g,u,false)) delayed(g,t,e,u)
    if(u.flags.followed) for(const e of effect(u,'follow')){
      const duration=e.duration??g.cfg.movement.followBuff
      if(duration==='next') u.nextAttack=e.amount
      else if(duration==='permanent'){u.attack+=e.amount;u.permanent=(u.permanent||0)+e.amount}
      else buff(g,u,e.amount)
    }
    for(const e of effect(u,'endMovement')){
      const first=nearby(g,u)[0]
      if(first) buff(g,first,e.amount)
    }
  }
}
export function roundStart(g){
  for(const u of g.board)for(const e of effect(u,'roundStart')){
    for(const t of nearby(g,u).slice(0,e.max_targets??Infinity))
      t.moveBonus=e.non_stacking?Math.max(t.moveBonus||0,e.amount):(t.moveBonus||0)+e.amount
  }
}
export function endPermanents(g){
  for(const u of g.board.slice()){
    const requirements=u.type==='hero'&&def(g,u).evolution?.condition.friendly_buildings_alive_at_round_end_gte
    if(requirements)u.progress.fortified=g.board.filter(b=>b.owner===u.owner&&b.type==='building').length>=requirements?u.progress.fortified+1:0
    const heals=effect(u,'endHeal').filter(e=>!e.condition||g.players[u.owner].deathRound===g.round)
    const replacement=heals.find(e=>e.replace_base_effect)
    for(const e of replacement?[replacement]:heals)healAllies(g,u,e)
    for(const e of effect(u,'endSummon')) if((g.round-u.born+1)%e.period===0) spawn(g,u.owner,u.pos,e.token,'adjacent')
  }
  g.hooks?.evolve?.(g)
}
