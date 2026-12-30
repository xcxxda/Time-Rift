import {unit,def,at,emit,transfer,requireRule,has} from './core.mjs'
import {distance,same,add,directions,line} from './hex.mjs'
import {isUnit,heal,nearby,damage,settle,mark,buff,simultaneous,delayed} from './combat.mjs'
import {spawn} from './tokens.mjs'
import {blocks} from './movement.mjs'
export const cost=(g,d)=>d.type==='relic'?g.cfg.mana.relicCost:d.cost
export function spellTarget(g,p,d,t){
  const mode=d.target_mode
  if(mode==='dead_hero')return t?.zone==='graveyard'&&t.owner===p&&def(g,t).type==='hero'&&
    g.players[p].losses-t.lossesAtDeath>=g.cfg.spells.requiredLosses&&!g.revivals.some(x=>x.id===t.id)
  if(!t||t.owner!==p)return false
  if(mode==='repair')return ['building','crystal'].includes(t.type)
  if(!isUnit(t)&&!(t.type==='building'&&g.cfg.spells.targetBuildings))return false
  if(mode==='friendly_unit_adjacent_to_building')return g.board.some(b=>b.type==='building'&&b.owner===p&&distance(b.pos,t.pos)===1)
  return mode.startsWith('friendly_unit')
}
export function lock(g,p,a){
  const c=g.instances[a.id]
  requireRule(c?.owner===p&&c.zone==='hand','手牌无效')
  const d=def(g,c),mode=d.target_mode,e=d.effects[0],cfg=g.cfg.spells
  requireRule(['spell','relic'].includes(d.type)&&e,'请选择法术或奇物')
  const t=mode==='dead_hero'?g.instances[a.target]:unit(g,a.target)
  const targeted=mode.startsWith('friendly_unit')||['repair','dead_hero'].includes(mode)
  if(targeted)requireRule(spellTarget(g,p,d,t),'目标或触发条件不符')
  const teleport=e.type==='move_unit',pos=targeted&&!teleport?t.pos:a.pos
  let area=[],direction=null
  if(!['none','dead_hero'].includes(mode)){
    requireRule(g.map.has(pos),'请选择合法格子')
    area=[pos]
    if(mode==='friendly_deployment_hex') requireRule(g.map.spawn[p].some(x=>same(x,pos))&&!at(g,pos),'请选择出生区空格')
    if(teleport) requireRule(!at(g,pos)&&distance(t.pos,pos)<=e.max_distance_from_current_position&&
      line(t.pos,pos).slice(1,-1).every(x=>g.map.has(x)&&!blocks(g,at(g,x),'movement')),'传送目标超距或被阻挡')
    if(mode==='fixed_area')area=g.map.area(pos,e.radius??cfg.radius)
    if(mode==='two_adjacent_fixed_hexes'||mode==='three_fixed_hex_line'){
      requireRule(g.map.has(a.second)&&distance(pos,a.second)===1,'请选择相邻格')
      area.push(a.second)
      direction=directions.findIndex(x=>same(add(pos,x),a.second))
      if(mode==='three_fixed_hex_line'){
        const end=add(a.second,directions[direction])
        requireRule(g.map.has(end),'三格直线越界');area.push(end)
      }
    }
  }
  const range=d.cast_range??cfg.range,anchor=teleport?'caster':cfg.anchor
  const origins=teleport?[t]:g.board.filter(u=>u.owner===p&&(anchor==='any'||u.type===anchor))
  if(range!=null&&d.type!=='relic') requireRule(origins.some(x=>distance(x.pos,pos)<=range),'超出施法距离')
  const timing=d.timing
  const window=e.trigger==='on_enemy_enter_hex'?'enter':teleport?cfg.teleportWindow:
    ['during_move','after_movement'].includes(timing)?'after':timing==='on_hero_death'?'pre_move':timing
  return {id:a.id,owner:p,card:d.id,mode,target:targeted?t.id:null,pos,area,direction,range,anchor,timing,window}
}
export function validateSpells(g,p,actions){
  let mana=g.players[p].mana
  const used={},reviving=new Set(),locks=[]
  for(const a of actions){
    const s=lock(g,p,a),c=g.instances[s.id]
    used[c.id]=(used[c.id]||0)+1
    requireRule(used[c.id]<=(c.uses??1)&&(!c.uses||g.cfg.spells.relicRepeat||used[c.id]===1),'可用次数不足')
    if(s.mode==='dead_hero'){
      requireRule(!reviving.has(s.target),'复活目标重复')
      reviving.add(s.target)
    }
    mana-=cost(g,def(g,c));requireRule(mana>=0,'法力不足')
    locks.push(s)
  }
  return locks
}
export function prepare(g,locked){
  g.pending=simultaneous(g,locked??g.commits.flatMap((list,p)=>list.map(a=>lock(g,p,a))))
  for(const s of g.pending){
    const c=g.instances[s.id],d=def(g,c)
    g.players[c.owner].mana-=cost(g,d)
    if(d.type==='spell')transfer(g,c,'pending',true)
    emit(g,'lock',{spell:{...s}},s.owner)
  }
}
function consume(g,s,triggered=true){
  s.done=true
  const c=g.instances[s.id],d=def(g,c)
  if(d.type==='relic'&&!triggered)return
  emit(g,'cast',{id:s.id,owner:s.owner,card:s.card,pos:s.pos,target:s.target,area:s.area,window:s.window})
  if(d.type==='spell'||--c.uses===0)transfer(g,c,'graveyard')
}
export function enter(g,u,pos){
  let stopped=false
  for(const s of g.pending){
    if(s.done||s.window!=='enter'||s.owner===u.owner||!s.area.some(x=>same(x,pos)))continue
    consume(g,s)
    for(const e of g.defs[s.card].effects){
      if(e.type==='deal_damage')damage(g,u,e.amount,g.instances[s.id],'spell')
      if(e.type==='control_movement'&&e.control==='stop')stopped=true
    }
    if(!u.health)u.deathPos=pos
    settle(g)
    if(!u.health||g.result)break
  }
  return stopped
}
function apply(g,s,e){
  const {owner:p,pos,area}=s,source=g.instances[s.id]
  const t=unit(g,s.target)
  if(e.type==='revive'){g.hooks.schedule(g,g.instances[s.target],{ratio:e.health_fraction,delay:e.delay_full_rounds});return}
  if(s.target&&!t)return
  let affected=g.board.filter(b=>area.some(x=>same(x,b.pos))&&(g.cfg.spells.friendlyFire||b.owner!==p))
  switch(e.type){
    case 'modify_stat':
      if(!t){for(const x of affected)delayed(g,x,e,source);break}
      if(e.requires_not_attacked_this_round&&t.used)break
      if(e.stat==='next_attack_damage'){t.nextAttack=(t.nextAttack||0)+e.amount;break}
      if(e.stat==='move'){t.moveBonus=(t.moveBonus||0)+e.amount;break}
      if(e.target_rule!=='adjacent_allies')buff(g,t,e.amount)
      if(e.target_rule) for(const b of nearby(g,t).slice(0,e.max_targets??e.primary_target_and_adjacent_allies??Infinity))buff(g,b,e.amount)
      break
    case 'restore':heal(g,t,t.type==='crystal'?e.crystal_heal:e.building_heal??e.amount,source);break
    case 'grant_keyword':
      if(e.keyword==='divine_shield'){t.divine=true;emit(g,'gainShield',{id:t.id})}
      if(e.keyword==='taunt'&&!has(t,'嘲讽')){t.tempTaunt=true;t.keywords.push('嘲讽')}
      break
    case 'summon':for(let i=0;i<e.count;i++)spawn(g,p,pos,e.token,'exact');break
    case 'move_unit':
      if(!at(g,pos)&&distance(t.pos,pos)<=e.max_distance_from_current_position){
        const from=t.pos
        t.pos=pos;t.flags.teleported=true;t.moved=true
        emit(g,'teleport',{id:t.id,from,pos});enter(g,t,pos)
      }
      break
    case 'mark':for(const b of affected.filter(isUnit))mark(g,b,p,e.next_ally_attack_bonus_damage,true);break
    case 'deal_damage':
      if(e.requires_building_at_target){
        if(at(g,pos)?.type!=='building')break
        affected=[at(g,pos),...g.board.filter(x=>isUnit(x)&&x.owner!==p&&distance(x.pos,pos)===1)]
      }
      for(const b of simultaneous(g,affected)){
        const n=b.type==='crystal'?e.crystal_damage:b.type==='building'?e.building_damage:e.unit_damage??e.enemy_unit_damage??e.adjacent_enemy_damage??e.amount
        if(n)damage(g,b,n,source,e.piercing?'piercing':'spell')
      }
      break
    default:throw Error('未支持的施法效果 '+e.type)
  }
}
export function window(g,name){
  for(const s of g.pending){
    if(s.done||s.window!==name)continue
    consume(g,s)
    for(const e of g.defs[s.card].effects)apply(g,s,e)
    settle(g)
    if(g.result)return
  }
  if(name==='after')for(const s of g.pending)if(!s.done&&s.window==='enter')consume(g,s,false)
}
export function lantern(g,u){
  for(const s of g.pending){
    if(s.done||s.window!=='on_friendly_minion_death'||s.owner!==u.owner)continue
    const e=g.defs[s.card].effects[0]
    if(spawn(g,u.owner,u.pos,e.token))consume(g,s)
  }
}
