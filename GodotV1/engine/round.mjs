import {check,def,emit,place,requireRule,shuffle,transfer,unit,zone,at,space} from './core.mjs'
import {same,key} from './hex.mjs'
export const phases=['ROUND_START','CARD_ACTION_COMMIT','CARD_ACTION_RESOLVE','SPELL_COMMIT',
  'PRE_MOVE_SPELLS','MOVE_ORDER_COMMIT','DURING_MOVE_SPELL_EVENTS','MOVEMENT_RESOLVE',
  'ATTACK_PHASE_SPELLS','ATTACK_ORDER','COMBAT_RESOLUTION','ROUND_END']
export const commits=phases.filter(x=>x.endsWith('_COMMIT'))
const sides=[0,1]
export function draw(g,p,n,opening=false){
  const player=g.players[p],cfg=g.cfg.deck
  for(let i=0;i<n;i++){
    const c=zone(g,p,'deck').find(c=>def(g,c).type!=='hero')
    if(!c){
      if(!opening && cfg.fatigue>0) {
        const x=unit(g,'x'+p)
        x.health=Math.max(0,x.health-cfg.fatigue)
        emit(g,'fatigue',{owner:p,amount:cfg.fatigue})
      }
      break
    }
    if(player.hand.length>=cfg.limit){
      if(cfg.overflow==='stop') break
      transfer(g,c,'graveyard')
    }else transfer(g,c,'hand',true)
  }
}
function start(g){
  g.round++
  for(const u of g.board){
    u.flags={};u.buff=u.nextBuff||0;u.nextBuff=0;u.used=0;u.moved=false
    u.moveBonus=0;u.nextAttack=0
    if(u.tempTaunt){u.keywords=u.keywords.filter(k=>k!=='嘲讽');u.tempTaunt=false}
    u.slow=u.nextSlow||0;u.nextSlow=0
    u.marks=u.marks.filter(m=>!m.temporary)
  }
  const {deck,mana,deploy}=g.cfg
  for(const p of sides){
    const player=g.players[p]
    player.maxMana=Math.min(mana.cap,mana.curve[g.round-1]??player.maxMana+mana.growth)
    player.mana=Math.min(mana.cap,(mana.carry?player.mana:0)+(mana.refill?player.maxMana:mana.growth))
    if(g.round===1){
      draw(g,p,deck.opening,true)
      if(deploy.heroes==='auto'){
        for(const c of zone(g,p,'deck').filter(c=>def(g,c).type==='hero').slice(0,deploy.heroesPerRound)){
          const pos=g.map.heroSpawn[p].find(x=>!at(g,x))
          if(pos&&space(g,p,'hero')) place(g,c,pos)
        }
      }
    }
    draw(g,p,deck.draw)
  }
  emit(g,'round',{number:g.round})
}
export const heroLimit=g=>g.round===1&&g.cfg.deploy.heroes==='choice'?1:g.cfg.deploy.heroesPerRound
export function openingChoice(g,p){
  return g.round===1&&g.phase==='CARD_ACTION_COMMIT'&&g.cfg.deploy.heroes==='choice'&&
    zone(g,p,'deck').some(c=>def(g,c).type==='hero')&&space(g,p,'hero')&&
    g.map.heroSpawn[p].some(x=>!at(g,x))
}
export function validateCards(g,p,actions,h){
  const cells=new Set(),reserved={},gear={}
  let mana=g.players[p].mana,swaps=0
  for(const a of actions){
    const c=g.instances[a.id]
    requireRule(c?.owner===p,'卡牌不属于你')
    const d=def(g,c)
    if(a.kind==='mulligan'){
      requireRule(g.round===1&&c.zone==='hand'&&++swaps<=g.cfg.deck.mulligan,'无法换牌')
      continue
    }
    requireRule(c.zone===(d.type==='hero'?'deck':'hand'),'卡牌不在可用区域')
    mana-=d.type==='hero'?0:d.cost
    requireRule(mana>=0,'法力不足')
    if(d.type==='equipment'){
      gear[a.target]=(gear[a.target]||0)+1
      requireRule(h.canEquip?.(g,p,d,unit(g,a.target),gear[a.target]),'装备条件或槽位不符')
      continue
    }
    const spawn=d.type==='hero'?g.map.heroSpawn:g.map.spawn
    requireRule(g.cfg.capacity[d.type]&&g.map.has(a.pos)&&spawn[p].some(x=>same(x,a.pos))&&!at(g,a.pos)&&!cells.has(key(a.pos)),'非法部署格')
    cells.add(key(a.pos))
    reserved[d.type]=(reserved[d.type]||0)+1
    requireRule(d.type!=='hero'||reserved.hero<=heroLimit(g),'本轮英雄部署已满')
  }
}
// Only this player's planned summons are visible to their spells. No draft
// should consume RNG, emit events or include the other side's hidden actions.
export function projectPlan(g,p,actions,h=g.hooks){
  const cards=[],spells=[],seen=new Map()
  for(const a of actions){
    const c=g.instances[a.id]
    requireRule(c?.owner===p,'卡牌不属于你')
    const d=def(g,c)
    const cast=a.kind!=='mulligan'&&['spell','relic'].includes(d.type)
    requireRule(!seen.has(c.id)||cast&&g.cfg.spells.relicRepeat&&seen.get(c.id),'指令重复')
    seen.set(c.id,cast)
    if(cast) spells.push(a)
    else cards.push(a)
  }
  validateCards(g,p,cards,h)
  const projected={...g,record:false,observe:null,commits:[null,null],
    ...structuredClone({players:g.players,board:g.board,instances:g.instances})}
  for(const a of cards){
    if(a.kind==='mulligan')continue
    const c=projected.instances[a.id],d=def(projected,c)
    if(d.type==='equipment') h.equip(projected,c,unit(projected,a.target))
    else if(space(projected,p,d.type)) place(projected,c,a.pos)
    projected.players[p].mana-=d.type==='hero'?0:d.cost
  }
  const locks=h.validateSpells(projected,p,spells)
  return {cards,spells,locks,projected}
}
function resolveCards(g,h){
  let all=g.commits.flat()
  if(g.cfg.deploy.summonTie==='random') all=shuffle(g,[0,1]).flatMap(p=>g.commits[p])
  const swaps=[[],[]]
  for(const a of all){
    const c=g.instances[a.id], d=def(g,c), p=c.owner
    if(a.kind==='mulligan'){ swaps[p].push(c);continue }
    const cost=d.type==='hero'?0:d.cost
    if(d.type==='equipment') h.equip(g,c,unit(g,a.target))
    else if(space(g,p,d.type)&&!at(g,a.pos)) place(g,c,a.pos)
    else{
      emit(g,'failed',{owner:p,id:c.id},p)
      if(g.cfg.deploy.refundFailed) continue
    }
    g.players[p].mana-=cost
  }
  for(const p of sides) if(swaps[p].length){
    for(const c of swaps[p]) transfer(g,c,'deck',true)
    draw(g,p,swaps[p].length,true)
    g.players[p].deck=shuffle(g,g.players[p].deck)
  }
  g.commits=[null,null]
}
export function reveal(g,phase,lists=g.commits){
  emit(g,'reveal',{stage:phase,actions:lists.map(list=>list.filter(a=>a.kind!=='mulligan'))})
}
function remember(g,input){if(g.record) g.inputs.push(structuredClone(input))}
// Each handler runs once on entry. Only commit phases and manual attacks suspend execution.
export function machine(h={}){
  const steps={
    ROUND_START(g){start(g);h.start?.(g)},
    CARD_ACTION_RESOLVE(g){
      if(g.cfg.visibility.cards==='resolve') reveal(g,phases[1])
      resolveCards(g,h)
    },
    PRE_MOVE_SPELLS(g){
      h.prepare?.(g,g.plannedSpells?.flatMap(x=>x.locks))
      delete g.plannedSpells
      g.commits=[null,null]
      h.window?.(g,'pre_move')
    },
    DURING_MOVE_SPELL_EVENTS(g){h.window?.(g,'before')},
    MOVEMENT_RESOLVE(g){h.move?.(g,g.commits.flat());g.commits=[null,null];if(!g.result) h.window?.(g,'after')},
    ATTACK_PHASE_SPELLS(g){h.window?.(g,'attack_phase')},
    ATTACK_ORDER(g){g.order=h.order?.(g)??[];emit(g,'order',{ids:[...g.order]})},
    COMBAT_RESOLUTION(g){h.skip?.(g)},
    ROUND_END(g){h.end?.(g);emit(g,'roundEnd')}
  }
  function advance(g,initial=false){
    let i=initial?-1:phases.indexOf(g.phase)
    while(!g.result){
      i=(i+1)%phases.length
      if(phases[i]==='SPELL_COMMIT'&&g.cfg.deploy.sharedPlan)i++
      g.phase=phases[i]
      emit(g,'phase',{stage:g.phase})
      if(commits.includes(g.phase)) break
      steps[g.phase](g)
      check(g);h.victory?.(g)
      if(g.phase==='COMBAT_RESOLUTION'&&g.order.length) break
    }
    return g
  }
  function validate(g,p,actions){
    requireRule(!g.result&&commits.includes(g.phase)&&sides.includes(p)&&!g.commits[p],'现在不能提交')
    requireRule(Array.isArray(actions)&&actions.every(a=>typeof a?.id==='string'),'指令格式错误')
    if(g.phase==='CARD_ACTION_COMMIT'&&g.cfg.deploy.sharedPlan)return projectPlan(g,p,actions,h)
    if(g.phase!=='SPELL_COMMIT'||!g.cfg.spells.relicRepeat)
      requireRule(new Set(actions.map(a=>a.id)).size===actions.length,'指令重复')
    if(g.phase===phases[1]) validateCards(g,p,actions,h)
    else if(g.phase===phases[3]) h.validateSpells(g,p,actions)
    else h.validateMoves(g,p,actions)
  }
  function submit(g,p,actions){
    const plan=validate(g,p,actions)
    // Drafts may still be incomplete. Enforce the opening pick only when committing.
    if(openingChoice(g,p))
      requireRule(actions.some(a=>def(g,g.instances[a.id]).type==='hero'),'开局须选择一名英雄出战')
    g.commits[p]=structuredClone(plan?.cards??actions)
    if(plan){
      g.plannedSpells??=[null,null]
      g.plannedSpells[p]=structuredClone({spells:plan.spells,locks:plan.locks})
    }
    remember(g,{stage:g.phase,p,actions})
    emit(g,'commit',{owner:p})
    if(!g.commits.every(Boolean)) return g
    if(g.phase===phases[5]||g.phase===phases[3]&&g.cfg.visibility.spells==='commit'||
       g.phase===phases[1]&&g.cfg.visibility.cards==='commit') reveal(g,g.phase)
    if(plan&&g.cfg.visibility.spells==='commit')reveal(g,'SPELL_COMMIT',g.plannedSpells.map(x=>x.spells))
    return advance(g)
  }
  function attack(g,p,target,answer){
    requireRule(!g.result&&g.phase==='COMBAT_RESOLUTION'&&unit(g,g.order[0])?.owner===p,'请等待你的攻击机会')
    requireRule(!g.pendingAttack,'正在等待反击')
    const actor=unit(g,g.order[0]),victim=unit(g,target)
    const choice=g.cfg.combat.version===2&&victim&&!h.counterReason(g,victim,actor)
    const counter=choice?(answer??(g.hooks?.chooseCounter??h.chooseCounter)(g,victim,actor)):undefined
    if(choice)requireRule(typeof counter==='boolean','无效的反击决定')
    h.attack(g,target,counter)
    remember(g,{stage:g.phase,p,target,...(choice?{counter,defender:victim.owner}:{})})
    h.skip(g);check(g);h.victory(g)
    if(!g.result&&!g.order.length) advance(g)
    return g
  }
  function declare(g,p,target){
    const a=unit(g,g.order[0]),b=unit(g,target)
    requireRule(!g.result&&!g.pendingAttack&&g.phase==='COMBAT_RESOLUTION'&&a?.owner===p,'当前不能声明攻击')
    if(target===null)return attack(g,p,null)
    requireRule(b&&h.targets(g,a).includes(b),'攻击目标不合法')
    if(g.cfg.combat.version!==2||h.counterReason(g,b,a))return attack(g,p,target)
    g.pendingAttack={id:g.round+'-'+g.seq+'-'+a.id,round:g.round,actor:a.id,target,p,defender:b.owner,
      from:[...a.pos],to:[...b.pos],seq:g.seq,state:'WAIT_COUNTER_DECISION'}
    return g
  }
  function respond(g,p,id,answer){
    const d=g.pendingAttack
    requireRule(d&&d.id===id&&p===d.defender&&typeof answer==='boolean','反击决定已失效或不是当前玩家')
    const a=unit(g,d.actor),b=unit(g,d.target)
    requireRule(!g.result&&g.phase==='COMBAT_RESOLUTION'&&g.round===d.round&&g.seq===d.seq&&g.order[0]===d.actor&&
      a&&b&&a.owner===d.p&&b.owner===p&&same(a.pos,d.from)&&same(b.pos,d.to)&&
      h.targets(g,a).includes(b)&&!h.counterReason(g,b,a),'战场已经变化')
    g.pendingAttack=null
    return attack(g,d.p,d.target,answer)
  }
  return {begin:g=>advance(g,true),submit,validate,attack,declare,respond}
}
export function visibleEvents(g,p){
  return g.events.filter(e=>e.privateTo===null||e.privateTo===p)
}
export function view(g,p){
  const own=g.players[p]
  return structuredClone({
    phase:g.phase,round:g.round,player:p,result:g.result,ready:g.commits.map(Boolean),
    board:g.board,order:g.order,mana:own.mana,maxMana:own.maxMana,
    hand:zone(g,p,'hand'),heroes:zone(g,p,'deck').filter(c=>def(g,c).type==='hero'),
    grave:zone(g,p,'graveyard'),deck:own.deck.length,events:visibleEvents(g,p).slice(-80)
  })
}
