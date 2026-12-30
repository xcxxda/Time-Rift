import test from 'node:test'
import assert from 'node:assert/strict'
import {targets,attack,damage,settle} from '../engine/combat.mjs'
import {game,put} from './fixture.mjs'
import {afterMove,endPermanents} from '../engine/permanents.mjs'
import {evolve} from '../engine/heroes.mjs'
for(const [range,id] of [[4,'horizon_crossbowman'],[5,'nightcrow_sniper'],[6,'starfall_gunner']]){
  test('长射程 '+range+'，对齐、超距与阻挡',()=>{
    const g=game([id,'building_no_pass_bulwark'],['ash_servant'])
    const a=put(g,0,id,[-3,0]),b=put(g,1,'servant',[range-3,0])
    assert.ok(targets(g,a).includes(b))
    b.pos=[range-2,0];assert.ok(!targets(g,a).includes(b))
    b.pos=[-2,1];assert.ok(!targets(g,a).includes(b))
    b.pos=[range-3,0];put(g,0,'bulwark',[-1,0]);assert.ok(!targets(g,a).includes(b))
  })
}
test('溅射不产生额外攻击且限制目标数',()=>{
  const g=game(['ember_ballista'],['ash_servant','ash_servant','ash_servant'])
  const a=put(g,0,'ballista',[-3,0]),b=put(g,1,'servant',[0,0])
  put(g,1,'servant',[0,1]);put(g,1,'servant',[1,0]);g.order=[a.id];attack(g,b.id)
  assert.equal(g.events.filter(x=>x.type==='damage').length,2)
  assert.equal(g.events.filter(x=>x.type==='attack').length,1)
})
test('射程四治疗与霍恩双建筑进阶，保护每轮每建筑一次',()=>{
  const g=game(['hero_tide_mender_lan','hero_bastion_commander_horn','building_gate_bastion','building_spring_of_grace'],['ash_servant'])
  const a=put(g,0,'mender_lan',[-3,0]),b=put(g,0,'horn',[-2,0]),enemy=put(g,1,'servant',[1,0])
  const gate=put(g,0,'bastion',[-1,1]);put(g,0,'grace',[-1,-1])
  b.health-=8;a.progress.healed=10
  g.hooks={evolve};g.order=[a.id];attack(g,enemy.id);assert.ok(a.evolved)
  assert.ok(!b.evolved);endPermanents(g);assert.ok(b.evolved)
  const prev=enemy.health;damage(g,gate,1,enemy);damage(g,gate,1,enemy);assert.equal(prev-enemy.health,2)
})
test('反击、死亡、亡语、击杀、进阶顺序',()=>{
  const g=game(['hero_saga_dragonlance'],['corrupt_larva'])
  const a=put(g,0,'dragonlance',[-1,0]),b=put(g,1,'larva',[0,0])
  a.progress.kills=1;g.hooks={evolve};g.order=[a.id];attack(g,b.id)
  const events=['counter','death','deathrattle','kill','evolve']
  assert.deepEqual(g.events.filter(x=>events.includes(x.type)).map(x=>x.type),events)
})
test('圣盾仅抵挡一次正伤害',()=>{
  const g=game(['stoneback_giant']),u=put(g,0,'giant',[-1,0])
  assert.equal(damage(g,u,5),0);assert.equal(damage(g,u,3),3)
})
