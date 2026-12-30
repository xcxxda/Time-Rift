// Compile the catalog's trigger/condition/operation triples once, outside battle loops.
// Runtime hooks are internal event names. The original JSON stays the sole card database.
const operations=new Set('deal_damage modify_stat restore summon grant_keyword mark control_movement move_unit reflect_damage reduce_damage increment_counter revive'.split(' '))
const triggers=new Set('passive on_summon on_round_start on_round_end on_attack_phase_start on_attack on_attack_hit on_attack_received on_damage_received on_counterattack_hit after_attack on_follow_move_success on_death on_kill on_friendly_minion_death on_hero_death on_evolution on_enemy_enter_hex on_enemy_end_move_hex on_enemy_end_move_area on_spell_resolution on_relic_activation on_equip on_divine_shield_removed on_round_interval on_after_movement'.split(' '))
const conditions=new Set('target_is_damaged target_moved_this_round target_is_building target_is_crystal target_is_building_or_crystal target_has_taunt attack_distance_eq_4 did_not_move_this_round damage_was_dealt distance_to_hero_lte_2 friendly_minion_died_this_round evolved_and_first_friendly_minion_death_this_round evolved_and_kill_count_after_evolution_gte_2 soul_marks_gte_5 at_least_3_friendly_minions_have_died_after_hero_death'.split(' '))
export const keywords={taunt:'嘲讽',divine_shield:'圣盾',blocks_unit_movement:'阻挡移动',blocks_projectiles:'阻挡弹道',immune_forced_displacement:'免疫强制位移'}
const triggersByType={
  on_round_start:'roundStart',on_round_interval:'endSummon',on_counterattack_hit:'counterHit',
  on_after_movement:'endMovement',after_attack:'afterAttackHeal',on_divine_shield_removed:'divine_shield_removed',
  on_follow_move_success:'follow',on_kill:'killCount',on_enemy_end_move_hex:'nearControl',
  on_round_end:'endHeal',on_attack_phase_start:'areaAttack',on_evolution:'evolve',on_equip:'equip'
}
function compile(d,e){
  const {type,trigger,condition:c}=e
  const out={...e,trigger:triggersByType[trigger]??trigger,first:e.once_per_round,
    evolved:e.requires_evolved,limit:e.max_triggers_per_round??e.max_triggers??Infinity}
  if(type==='summon') Object.assign(out,{period:e.round_interval,token:e.token})
  if(type==='grant_keyword'){
    out.keyword=keywords[e.keyword]??e.keyword
    if(['passive','on_summon'].includes(trigger)&&!d.keywords.includes(out.keyword)) d.keywords.push(out.keyword)
    if(out.keyword==='圣盾')out.type=trigger==='on_equip'?'gain_divine_shield':'shield'
    else out.type='gain_keyword'
  }
  if(trigger==='on_equip'&&e.stat==='max_health')out.stat='health'
  if(trigger==='on_death') Object.assign(out,{trigger:'death',type:({summon:'summon',deal_damage:'blast',modify_stat:'weaken'})[type]})
  if(trigger==='on_attack'||trigger==='on_attack_hit'){
    out.trigger=type==='mark'?'mark':type==='restore'?'hitHeal':type==='modify_stat'?'hitStat':
      type==='increment_counter'?'hitCount':trigger==='on_attack_hit'?'splash':c==='target_is_damaged'?'attack_wounded_unit':'bonus'
    if(type==='mark')out.amount=e.next_ally_attack_bonus_damage
    out.when=({target_has_taunt:'taunt',target_moved_this_round:'moved',did_not_move_this_round:'stationary'})[c]
    out.targets=({target_is_crystal:['crystal'],target_is_building:['building'],target_is_building_or_crystal:['building','crystal']})[c]
    if(c==='attack_distance_eq_4')out.distance=4
    if(d.type==='hero'&&['mark','bonus'].includes(out.trigger))out.evolved=true
  }
  if(trigger==='on_counterattack_hit'&&type==='deal_damage')out.trigger='counter'
  if(trigger==='on_follow_move_success'){
    if(type==='increment_counter')out.trigger='followCount'
    else {out.duration=e.stat==='next_attack_damage'?'next':'round';out.evolved=d.type==='hero'}
  }
  if(trigger==='on_friendly_minion_death'){
    out.trigger=type==='increment_counter'?'soul':type==='summon'?'firstDeath':'allyDeath'
    if(c==='evolved_and_first_friendly_minion_death_this_round')out.evolved=true
  }
  if(trigger==='on_hero_death') d.revival={souls:c==='soul_marks_gte_5'?5:0,
    advancedKills:c==='evolved_and_kill_count_after_evolution_gte_2'?2:0,ratio:e.health_fraction,hp:e.health,delay:e.delay_full_rounds}
  if(trigger==='on_attack_received'||trigger==='on_damage_received'){
    if(type==='increment_counter')out.trigger='damageCount'
    if(type==='reflect_damage'){
      out.trigger=c==='distance_to_hero_lte_2'?'protect':'attacked'
      out.type='reflect';out.ranged=c==='damage_was_dealt';out.melee=!c&&trigger==='on_damage_received'
    }
    if(type==='reduce_damage')out.trigger='rangedResist'
    if(type==='modify_stat'){
      if(e.target_rule==='last_attacker'){out.trigger='attacked';out.type='weaken'}
      else{out.trigger='hurt';out.evolved=d.type==='hero'}
    }
  }
  return out
}
export function compileCard(raw){
  const d={...raw,keywords:[...(raw.keywords??[])]}
  for(const e of d.effects) if(!operations.has(e.type)||!triggers.has(e.trigger)||e.condition&&!conditions.has(e.condition))
    throw Error('未知效果、触发器或条件 '+d.id+' '+JSON.stringify(e))
  if(['spell','relic'].includes(d.type)){
    if(d.type==='spell'&&(d.tracks_enemy_unit!==false||!['pre_move','during_move','attack_phase'].includes(d.timing)))throw Error('法术追踪或时机非法 '+d.id)
    if(!d.effects.length||d.submit_phase!=='before_movement_orders')throw Error('提交方式非法 '+d.id)
    if(d.type==='relic'&&(!d.uses_per_game||d.activation_by_hero!==false||!d.activation_mode))throw Error('奇物次数或条件错误')
    if(d.effects.some(x=>x.type==='move_unit'))d.target_mode='friendly_unit_and_fixed_hex'
    if(d.target_mode==='building_or_crystal')d.target_mode='repair'
    if(d.target_mode==='death_hex_or_adjacent')d.target_mode='none'
    return d
  }
  if(d.type==='equipment'){
    if(d.effects.some(e=>e.stat==='move'))d.requires={maxMove:2}
    if(d.effects.some(e=>e.stat==='range'))d.requires={range:1}
  }
  d.effects=raw.effects.map(e=>compile(d,e))
  return d
}
