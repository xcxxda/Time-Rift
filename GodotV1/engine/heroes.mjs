import {def,unit,at,space,place,effect,emit} from './core.mjs'
import {isUnit} from './combat.mjs'
import {rebuild} from './permanents.mjs'
import {spawn} from './tokens.mjs'
import {distance} from './hex.mjs'

export function evolve(g){
  for(const u of g.board){
    if(u.type!=='hero'||u.health<=0||u.evolved) continue
    const d=def(g,u),e=d.evolution
    if(!e) continue
    const p=u.progress,c=e.condition
    if(p.taken<(c.damage_received_total_gte??0)||p.healed<(c.healing_done_total_gte??0)||
      c.friendly_buildings_alive_at_round_end_gte&&p.fortified<(c.consecutive_rounds??1)||
      p.kills<(c.kill_count_gte??0)||p.hits<(c.max_range_hits_gte??0)||
      p.souls<(c.soul_marks_gte??0)||p.follow<(c.follow_move_count_gte??0)) continue
    if(c.must_end_in_enemy_attack_range&&!(u.flags.followed&&g.board.some(x=>
      isUnit(x)&&x.owner!==u.owner&&distance(x.pos,u.pos)<=x.range))) continue
    u.evolved=true;u.name=e.name
    rebuild(g,u,g.cfg.evolution.health)
    for(const fx of effect(u,'evolve')) if(fx.type==='shield') u.divine=true
    emit(g,'evolve',{id:u.id,name:u.name})
  }
}
export function souls(g,dead){
  if(dead.token&&!g.cfg.evolution.countTokens) return
  for(const u of g.board){
    if(u.owner!==dead.owner||u.health<=0||!effect(u,'soul').length) continue
    u.progress.souls++
    if(u.lastDeathRound!==g.round) for(const e of effect(u,'firstDeath')) spawn(g,u.owner,dead.pos,e.token)
    u.lastDeathRound=g.round
  }
}
export function schedule(g,c,e){
  const due=g.round+e.delay+(e.hp!=null&&g.cfg.revive.fixedHpNextRound?0:1)
  g.revivals.push({id:c.id,due,hp:e.hp,ratio:e.ratio})
  emit(g,'reviveScheduled',{id:c.id,due})
}
export function fallen(g,u,c){
  const r=def(g,c).revival
  if(!r||c.revived||u.progress.souls<(r.souls??0)||u.progress.advancedKills<(r.advancedKills??0)) return
  c.revived=true
  schedule(g,c,r)
}
export function revive(g){
  const cfg=g.cfg.revive
  g.revivals=g.revivals.filter(r=>{
    if(r.due>g.round) return true
    const c=g.instances[r.id],p=c.owner
    if(c.zone!=='graveyard') return false
    const cells=cfg.place==='death'?[c.deathPos,...g.map.near(c.deathPos)]:g.map.heroSpawn[p]
    const pos=cells.find(x=>!at(g,x))
    if(!pos||!space(g,p,'hero')){
      emit(g,'reviveBlocked',{id:c.id})
      return cfg.blocked==='retry'
    }
    const u=place(g,c,pos,{revival:true})
    u.health=r.hp??Math.max(1,Math[cfg.rounding](u.maxHealth*r.ratio))
    emit(g,'revive',{id:u.id,pos,hp:u.health})
    return false
  })
}
