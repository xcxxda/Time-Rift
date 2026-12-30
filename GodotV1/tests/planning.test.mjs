import test from 'node:test'
import assert from 'node:assert/strict'
import {session} from '../ui/session.mjs'
import {archive,replay} from '../engine/replay.mjs'
import {newGame,engine} from '../engine/game.mjs'
import {config,unit,zone} from '../engine/core.mjs'

test('出牌阶段可同时选择英雄、法术和奇物，增益绑定预放置英雄，确认后进入移动',()=>{
  const m=session(),s=m.info(),hero={id:s.heroes[0].id,pos:s.heroSpawn[0]}
  const spell=s.hand.find(c=>c.defId==='spell_vanguard_blessing')
  const relic=s.hand.find(c=>c.defId==='relic_spacetime_compass')
  const cast={id:spell.id,target:hero.id}
  const warp={id:relic.id,target:hero.id,pos:s.heroSpawn[1]}
  const draft=m.action({preview:true,actions:[hero]})
  assert.ok(draft.legal[spell.id].includes(hero.id))
  assert.deepEqual(m.info(),s)
  assert.throws(()=>m.action({actions:[hero,cast,{id:s.hand[0].id,pos:s.heroSpawn[1]}]}),/法力不足/)
  assert.throws(()=>m.action({actions:[hero,cast,cast]}),/重复/)
  assert.throws(()=>m.action({actions:[hero,{...warp,pos:hero.pos}]}))
  assert.deepEqual(m.info(),s)
  const next=m.action({actions:[cast,warp,hero]})
  assert.equal(next.phase,'MOVE_ORDER_COMMIT')
  assert.equal(next.round,1)
  assert.equal(next.mana,0)
  assert.equal(next.board.find(u=>u.id===hero.id).buff,3)
  assert.equal(next.hand.find(c=>c.id===relic.id).uses,relic.uses)
  const moved=m.action({actions:[]})
  assert.equal(moved.hand.find(c=>c.id===relic.id).uses,relic.uses-1)
  assert.deepEqual(moved.board.find(u=>u.id===hero.id).pos,warp.pos)
  assert.ok(!next.events.some(e=>e.type==='phase'&&e.stage==='SPELL_COMMIT'))
})
test('双人只交接一次出牌计划，双方未公开的召唤、法术与预览相互隔离',()=>{
  const m=session({mode:'local'}),s=m.info()
  const hero={id:s.heroes[0].id,pos:s.heroSpawn[0]},cast={id:s.hand[3].id,target:hero.id}
  assert.deepEqual(m.action({actions:[hero,cast]}),{passing:true,player:1})
  const other=m.action({ready:true})
  assert.ok(!JSON.stringify(other).includes('spell_vanguard_blessing'))
  const second={id:other.heroes[0].id,pos:other.heroSpawn[0]}
  const preview=m.action({preview:true,actions:[second]})
  assert.deepEqual(preview.summons.map(u=>u.id),[second.id])
  assert.deepEqual(m.action({actions:[second]}),{passing:true,player:0})
  const next=m.action({ready:true})
  assert.equal(next.phase,'MOVE_ORDER_COMMIT')
  assert.equal(next.board.find(u=>u.id===hero.id).buff,3)
})
test('合并出牌保留攻击轮法术触发时机、隐藏锁定、预判落点和回放一致性',()=>{
  const cfg=structuredClone(config)
  cfg.deploy.sharedPlan=true
  cfg.mana.curve=[5]
  const g=newGame([['minion_ashfield_runner','spell_thunder_judgment'],['minion_ashfield_runner']],{cfg})
  const [minion,spell]=['minion','spell'].map(type=>zone(g,0,'hand').find(c=>c.defId.startsWith(type)))
  const enemy=zone(g,1,'hand')[0],pos=g.map.spawn[1][0]
  const actions=[{id:minion.id,pos:g.map.spawn[0][0]},{id:spell.id,pos:[1,0]}]
  engine.submit(g,0,actions)
  actions[1].pos[0]=2
  engine.submit(g,1,[{id:enemy.id,pos}])
  assert.equal(g.phase,'MOVE_ORDER_COMMIT')
  assert.equal(g.players[0].mana,0)
  assert.deepEqual(g.pending[0].pos,[1,0])
  assert.equal(g.instances[spell.id].zone,'pending')
  assert.ok(!g.events.some(e=>e.type==='reveal'&&JSON.stringify(e.actions).includes('"'+spell.id+'"')))
  const hp=unit(g,enemy.id).health
  engine.submit(g,0,[])
  engine.submit(g,1,[])
  assert.equal(unit(g,enemy.id).health,hp)
  assert.equal(g.instances[spell.id].zone,'graveyard')
  assert.ok(g.events.some(e=>e.type==='cast'&&e.id===spell.id&&e.window==='attack_phase'))
  assert.equal(replay(JSON.parse(JSON.stringify(archive(g)))).seq,g.seq)
})
