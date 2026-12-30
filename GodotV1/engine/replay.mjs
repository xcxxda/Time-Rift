import {newGame,engine} from './game.mjs'
import {requireRule} from './core.mjs'
export function archive(g){
  return {version:g.cfg.combat.version??1,seed:g.seed,decks:g.decks,cfg:g.cfg,map:g.mapConfig,inputs:g.inputs,events:g.events,result:g.result}
}
export function replay(record){
  const {seed,decks,cfg,map,inputs,events}=record
  const g=newGame(decks,{seed,cfg,map})
  for(const input of inputs){
    requireRule(input.stage===g.phase,'回放阶段不一致')
    if(g.phase==='COMBAT_RESOLUTION') {
      engine.declare(g,input.p,input.target)
      if(g.pendingAttack)engine.respond(g,input.defender,g.pendingAttack.id,input.counter)
      else requireRule(input.counter===undefined,'回放包含无效反击')
    }
    else engine.submit(g,input.p,input.actions)
  }
  requireRule(JSON.stringify(g.events)===JSON.stringify(events)&&JSON.stringify(g.result)===JSON.stringify(record.result),'回放事件不一致，请检查卡库与引擎版本')
  return g
}
