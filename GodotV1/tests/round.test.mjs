import test from 'node:test'
import assert from 'node:assert/strict'
import {machine,view,phases} from '../engine/round.mjs'
import {game} from './fixture.mjs'
const m=machine({validateMoves(){},validateSpells(){}})
test('双方抽牌、恢复和十二阶段顺序',()=>{
  const g=m.begin(game(['rift_scout'],['ash_servant']))
  assert.deepEqual(g.players.map(p=>[p.hand.length,p.mana]),[[1,1],[1,1]])
  for(let i=0;i<3;i++){m.submit(g,1,[]);m.submit(g,0,[])}
  assert.equal(g.round,2)
  assert.deepEqual(g.events.filter(e=>e.type==='phase').slice(0,12).map(e=>e.stage),phases)
})
test('隐藏提交、锁定输入、副本隔离与揭示时机',()=>{
  const g=m.begin(game(['hero_li_starweaver']))
  const id=g.players[0].deck[0],a=[{id,pos:[-3,0]}]
  m.submit(g,0,a);a[0].pos[0]=1
  assert.equal(JSON.stringify(view(g,1)).includes(id),false)
  assert.throws(()=>m.submit(g,0,[]))
  m.submit(g,1,[])
  assert.deepEqual(g.board.at(-1).pos,[-3,0])
  assert.equal(g.players[0].mana,1)
  m.submit(g,0,[]);m.submit(g,1,[])
  m.submit(g,0,[{id,pos:[0,0],path:[[1,1]]}])
  assert.equal(JSON.stringify(view(g,1)).includes('path'),false)
  m.submit(g,1,[])
  assert.ok(JSON.stringify(view(g,1)).includes('path'))
})
test('起手、曲线、自动英雄和换牌均可配置',()=>{
  const g=m.begin(game(['hero_li_starweaver','ash_servant','rift_scout'],[],{deck:{opening:1,draw:0,mulligan:1},deploy:{heroes:'auto'},mana:{curve:[6]}}))
  const id=g.players[0].hand[0]
  assert.equal(g.board.length,3)
  assert.equal(g.players[0].mana,6)
  m.submit(g,0,[{id,kind:'mulligan'}]);m.submit(g,1,[])
  assert.notEqual(id,g.players[0].hand[0])
})
test('拒绝越权、重复和超费，失败不改变提交',()=>{
  const g=m.begin(game(['stoneback_giant'],['ash_servant']))
  for(const p of [0,1]) assert.throws(()=>m.submit(g,0,[{id:g.players[p].hand[0],pos:[-3,0]}]))
  assert.equal(g.commits[0],null)
})
