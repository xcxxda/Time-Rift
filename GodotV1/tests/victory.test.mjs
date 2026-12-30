import test from 'node:test'
import assert from 'node:assert/strict'
import {victory} from '../engine/victory.mjs'
import {damage,settle,order,attack} from '../engine/combat.mjs'
import {spawn} from '../engine/tokens.mjs'
import {unit,transfer} from '../engine/core.mjs'
import {game,put,take} from './fixture.mjs'
test('水晶无普通攻击和反击，贯穿绝对免疫，普通近战可胜利',()=>{
  const g=game(['ash_servant'],['ash_servant'])
  const a=put(g,0,'servant',[3,0]),x=unit(g,'x1')
  g.cfg.crystal.piercing=true
  assert.equal(damage(g,x,500,a,'piercing'),0)
  g.order=order(g);assert.deepEqual(g.order,[a.id])
  x.health=3;attack(g,x.id)
  assert.equal(a.health,6);assert.equal(victory(g).winner,0)
})
test('在牌库、手中、场上不算耗尽，衍生物不延缓失败',()=>{
  const g=game(['ash_servant','building_spring_of_grace','hero_li_starweaver','spell_hunt_mark'],['ash_servant'])
  const a=put(g,0,'servant',[0,0])
  damage(g,a,20);settle(g)
  assert.equal(victory(g),null)
  const id=take(g,0,'grace'),b=put(g,0,'starweaver',[-2,0])
  damage(g,b,50);settle(g);assert.equal(victory(g),null)
  transfer(g,g.instances[id],'graveyard')
  spawn(g,0,[1,1],['衍生',1,1])
  assert.deepEqual(victory(g),{winner:1,reason:'exhaustion',lost:['exhaustion',null]})
})
test('同时失败默认平局，可配置水晶优先',()=>{
  for(const tie of ['draw','crystalFirst']){
    const g=game(['ash_servant'],['ash_servant'])
    g.cfg.tie=tie
    damage(g,unit(g,'x0'),30)
    damage(g,put(g,1,'servant',[0,1]),30)
    settle(g);assert.equal(victory(g).winner,tie==='draw'?null:1)
  }
})
