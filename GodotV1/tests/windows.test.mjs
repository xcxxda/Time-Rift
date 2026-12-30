import test from 'node:test'
import assert from 'node:assert/strict'
import {game,put,take} from './fixture.mjs'
import {validateSpells,prepare,enter,window,lantern} from '../engine/spells.mjs'
import {move} from '../engine/movement.mjs'
import {damage,attack,settle,targets} from '../engine/combat.mjs'
import {unit,check,config,cards} from '../engine/core.mjs'
import {session} from '../ui/session.mjs'
import {play} from '../sim/play.mjs'
import {replay,archive} from '../engine/replay.mjs'
import {canEquip,equip} from '../engine/permanents.mjs'
import {fallen,revive,evolve} from '../engine/heroes.mjs'
function cast(g,list){
  g.players[0].mana=10;validateSpells(g,0,list);g.commits=[list,[]];prepare(g)
}
test('三窗口、三格陷阱实时截停、友军绑定、落空消耗',()=>{
  const g=game(['rift_scout','spell_frozen_corridor','spell_thunder_judgment','spell_vanguard_blessing'],['rift_scout'])
  const a=put(g,0,'scout',[-2,1]),b=put(g,1,'scout',[2,0])
  const id=take(g,0,'judgment')
  cast(g,[{id:take(g,0,'corridor'),pos:[1,-1],second:[1,0]},{id:take(g,0,'blessing'),target:a.id},{id,pos:b.pos}])
  window(g,'pre_move');assert.equal(a.buff,3)
  move(g,[{id:b.id,pos:[-1,0]},{id:a.id,pos:[-1,1]}],{enter})
  assert.deepEqual(b.pos,[1,0]);assert.equal(a.buff,3)
  const hp=b.health;window(g,'attack_phase');assert.equal(b.health,hp);assert.equal(g.instances[id].zone,'graveyard')
  assert.equal(g.players[0].mana,2)
})
test('无英雄可用奇物，陷阱未触发不扣次，耗尽不可重用',()=>{
  const g=game(['relic_frost_mirror'],['rift_scout'])
  const id=take(g,0,'mirror'),b=put(g,1,'scout',[2,0])
  const action=[{id,pos:[1,0]}]
  cast(g,action);window(g,'after');assert.equal(g.instances[id].uses,2)
  for(let i=0;i<2;i++){cast(g,action);enter(g,b,[1,0])}
  assert.equal(g.instances[id].uses,0);assert.throws(()=>cast(g,action))
})
test('墓铃和亡语受同一容量限制，未触发不扣次数',()=>{
  const g=game(['corrupt_larva','relic_grave_bell'],[],{capacity:{minion:1}})
  const b=put(g,0,'larva',[0,0]),id=take(g,0,'bell')
  g.hooks={minionDeath:lantern};cast(g,[{id}])
  damage(g,b,8);settle(g);assert.equal(g.instances[id].uses,1);check(g)
})
test('法术绕过嘲讽，手动攻击受嘲讽限制',()=>{
  const g=game(['ash_servant','spell_thunder_judgment'],['ash_servant','shieldwall_recruit'])
  const a=put(g,0,'servant',[0,0]),b=put(g,1,'servant',[1,0]);put(g,1,'recruit',[0,1])
  g.order=[a.id];assert.throws(()=>attack(g,b.id));assert.throws(()=>attack(g))
  cast(g,[{id:take(g,0,'judgment'),pos:b.pos}]);window(g,'attack_phase')
  assert.equal(b.health,1)
})
test('装备条件、圣盾消耗与特殊复活',()=>{
  const g=game(['hero_vik_bloodoath','equipment_reverse_scale_charm'])
  const u=put(g,0,'vik_bloodoath',[0,0])
  g.hooks={fallen,evolve};equip(g,g.instances[take(g,0,'charm')],u)
  damage(g,u,2);assert.equal(u.buff,2)
  u.progress.kills=1;damage(g,u,10);settle(g);assert.ok(u.evolved)
  u.progress.advancedKills=2;damage(g,u,99);settle(g);g.round++;revive(g)
  assert.equal(unit(g,u.id).health,1)
})
test('热座交接只返回玩家编号，全局对战记录逐条一致',()=>{
  const hot=session({mode:'local'})
  const s=hot.info()
  assert.deepEqual(hot.action({actions:[{id:s.heroes[0].id,pos:s.heroSpawn[0]}]}),{player:1,passing:true})
  const g=play(1,3,49)
  assert.equal(replay(JSON.parse(JSON.stringify(archive(g)))).seq,g.seq)
})
