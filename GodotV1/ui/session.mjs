import {randomUUID} from "node:crypto"
import {json,unit,def,cards,config,mapConfig,validateDeck,zone} from '../engine/core.mjs'
import {newGame,engine} from '../engine/game.mjs'
import {view,openingChoice,heroLimit} from '../engine/round.mjs'
import {routes,points} from '../engine/movement.mjs'
import {chooseCounter} from '../ai/counter.mjs'
import {targets,remaining,forecast,power} from '../engine/combat.mjs'
import {spellTarget} from '../engine/spells.mjs'
import {canEquip} from '../engine/permanents.mjs'
import {decide,decks} from '../ai/policy.mjs'
import {archive} from '../engine/replay.mjs'
import {reach} from './reach.mjs'
import {watchBattle} from './presentation.mjs'
export function visibleOrder(g){
  return g.order.flatMap(id=>{
    const u=unit(g,id)
    if(!u||!targets(g,u).length)return []
    return [{id,owner:u.owner,name:u.name,defId:u.defId,speed:u.attack_speed,left:remaining(g,u),
      health:u.health,power:power(u),legal:true,cells:reach(g,id,u.pos).cells}]
  })
}
export const defaults=json('data/ui.json')
// A custom list is validated like a built-in deck. Never trust client stats,
// AI parameters or card descriptions, and never echo private lists back in view().
export function customDeck(data){
  const name=typeof data?.name==='string'?data.name.trim():''
  if(!name||[...name].length>10)throw Error('牌组名称需为 1 至 10 个字')
  const ids=data.cards
  validateDeck(ids)
  const heroes=ids.filter(id=>cards[id].type==='hero')
  if(heroes.length!==config.deck.maxHeroes)throw Error('请选择 '+config.deck.maxHeroes+' 名候选英雄')
  return {name,pressure:1,cards:heroes.concat(ids.filter(id=>cards[id].type!=='hero'))}
}
export function session(options={},prefix=randomUUID()+"/"){
  const {clientDecks=[],...publicOptions}=options
  const settings={...defaults,...publicOptions}
  const {mode,left,right,seed}=settings
  const sides=[left,right].map((i,p)=>clientDecks[p]?customDeck(clientDecks[p]):decks[i])
  if(!sides.every(Boolean))throw Error('请选择有效牌组')
  const cfg=structuredClone(config),map=structuredClone(mapConfig)
  // Archive the input format with the match. Older replays keep both steps.
  cfg.deploy.sharedPlan=true
  if(!map.heroSpawn&&settings.front){
    map.heroSpawn=map.spawn.map((xs,p)=>[...xs].sort((a,b)=>{
      const rank=x=>{const i=settings.front[p].findIndex(t=>String(t)===String(x));return i<0?Infinity:i}
      return rank(a)-rank(b)
    }))
  }
  const g=newGame(sides.map(d=>d.cards),{seed,cfg,map})
  const drain=watchBattle(g,()=>announced)
  let player=0,passing=false
  const cache=new Map()
  let version=-1
  function preview(id){
    if(version!==g.seq){cache.clear();version=g.seq}
    if(!cache.has(id))cache.set(id,forecast(g,id))
    return cache.get(id)
  }
  // Capture before declare, including declarations suspended for hotseat handoff.
  let announced=[]
  function declare(p,target){
    announced=visibleOrder(g)
    engine.declare(g,p,target)
  }
  let timeline=[],round=0
  function combatView(frames){
    for(const e of frames){
      if(e.type==='order'){
        round=e.round
        timeline=e.ids.map(id=>({id}))
      }
      if(e.type==='summon')continue
      for(const slot of timeline)if(slot.id===e.id){
        if(e.type==='death')slot.dead=true
        if(e.type==='actorSkipped')slot.skipped=true
        if(['attack','pass','counter'].includes(e.type))slot.action=e.type
        const u=e.before??e.after
        if(u)Object.assign(slot,{owner:u.owner,name:u.name,defId:u.defId,token:u.token,speed:u.attack_speed})
      }
    }
    for(const slot of timeline){
      const u=unit(g,slot.id)
      if(u)Object.assign(slot,{owner:u.owner,name:u.name,defId:u.defId,token:u.token,speed:u.attack_speed,
        left:remaining(g,u),power:power(u),legal:targets(g,u).length>0})
    }
    const d=g.pendingAttack
    return {flow:d?'WAIT_COUNTER_DECISION':g.phase==='COMBAT_RESOLUTION'?'WAIT_ATTACK_TARGET':g.phase,
      pending:d?{...d,id:prefix+d.id,preview:preview(d.target)}:null,revision:g.seq,
      timeline:round===g.round?structuredClone(timeline):[],limitAttacks:g.cfg.combat.attacks}
  }
  function targeting(state){
    const legal={}
    for(const c of zone(state,player,'hand')){
      const d=def(state,c)
      if(d.type==='equipment')legal[c.id]=g.board.filter(u=>canEquip(g,player,d,u)).map(u=>u.id)
      if(d.target_mode)legal[c.id]=(d.target_mode==='dead_hero'?zone(state,player,'graveyard'):state.board)
        .filter(t=>spellTarget(state,player,d,t)).map(u=>u.id)
    }
    return legal
  }
  function info(){
    if(passing) return {passing:true,player}
    const s=view(g,player)
    const lineup=sides[player].cards
    s.heroes.sort((a,b)=>lineup.indexOf(a.defId)-lineup.indexOf(b.defId))
    const moves={},legal=targeting(g)
    for(const u of g.board){
      if(u.owner===player&&points(g,u)>0) moves[u.id]=Object.fromEntries(routes(g,u))
    }
    const actor=unit(g,g.order[0])
    const stacks=g.players.map(p=>zone(g,p.owner,'deck').filter(c=>def(g,c).type!=='hero').length)
    const frames=drain()
    return {...s,...combatView(frames),presentation:frames,stacks,moves,legal,opening:openingChoice(g,player),heroLimit:heroLimit(g),attackTargets:targets(g,actor).map(u=>u.id),
      gear:Object.fromEntries(g.board.map(u=>[u.id,u.equipment?.map(id=>g.instances[id].defId)])),
      names:sides.map(x=>x.name),settings,cells:g.map.cells,spawn:g.map.spawn[player],heroSpawn:g.map.heroSpawn[player],
      mulligan:cfg.deck.mulligan,relicCost:cfg.mana.relicCost,radius:cfg.spells.radius,spellRules:cfg.spells,limit:cfg.deck.limit}
  }
  function action(body){
    if(passing){
      if(!body.ready) throw Error('请先交接')
      passing=false
      return info()
    }
    if(body.forecast){
      if(g.pendingAttack||g.phase!=='COMBAT_RESOLUTION'||body.revision!==g.seq)throw Error('预览已过期')
      return preview(body.forecast)
    }
    if(body.reach){
      const state=body.actions?.length?engine.validate(g,player,body.actions)?.projected:g
      return reach(state??g,body.reach.id,body.reach.pos)
    }
    if(body.preview){
      const plan=engine.validate(g,player,body.actions)
      if(!plan)return {valid:true}
      return {valid:true,legal:targeting(plan.projected),
        summons:plan.projected.board.filter(u=>u.owner===player&&!unit(g,u.id))}
    }
    if(body.export){
      if(!g.result) throw Error('对局结束后才能导出回放')
      return archive(g)
    }
    if(body.resume) return info()
    if('counter' in body){
      if(body.player!==player)throw Error('请由防守方决定')
      if(body.transaction!==prefix+g.pendingAttack?.id)throw Error('反击事务已过期')
      engine.respond(g,player,g.pendingAttack?.id,body.counter)
    }else if(g.pendingAttack)throw Error('请先决定是否反击')
    else if(g.phase==='COMBAT_RESOLUTION'){
      if(body.revision!==undefined&&body.revision!==g.seq)throw Error('行动已过期')
      declare(player,body.target)
    }
    else engine.submit(g,player,body.actions)
    while(!g.result){
      const d=g.pendingAttack
      const p=d?d.defender:g.phase==='COMBAT_RESOLUTION'?unit(g,g.order[0]).owner:g.commits[0]?1:0
      if(mode==='local'||p===0){
        if(player!==p) passing=true
        player=p
        break
      }
      if(d){
        engine.respond(g,p,d.id,chooseCounter(g,unit(g,d.target),unit(g,d.actor)))
        continue
      }
      const choice=decide(g,p,sides[p].pressure)
      if(g.phase==='COMBAT_RESOLUTION') declare(p,choice)
      else engine.submit(g,p,choice)
    }
    return info()
  }
  return {info,action}
}
export const meta={cards,decks:decks.map(x=>x.name),defaults}
