import {createGame} from './core.mjs'
import {machine} from './round.mjs'
import {move,validateMoves} from './movement.mjs'
import {chooseCounter} from '../ai/counter.mjs'
import {order,attack,skip,targets,counterReason} from './combat.mjs'
import {victory} from './victory.mjs'
import {evolve,fallen,revive,schedule,souls} from './heroes.mjs'
import {canEquip,equip,afterMove,endPermanents,roundStart} from './permanents.mjs'
import {enter,lantern,prepare,validateSpells,window} from './spells.mjs'
const hooks={
  victory,order,attack,skip,targets,counterReason,chooseCounter,canEquip,equip,validateMoves,validateSpells,prepare,window,
  evolve,fallen,schedule,
  start(g){g.lanterns=[];revive(g);roundStart(g)},
  move(g,a){move(g,a,{enter,afterMove})},
  minionDeath(g,u){lantern(g,u);souls(g,u)},
  end:endPermanents
}
export const engine=machine(hooks)
export function newGame(decks,options){
  const g=createGame(decks,options)
  g.hooks=hooks
  return engine.begin(g)
}
