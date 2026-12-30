import test from 'node:test'
import assert from 'node:assert/strict'
import {cards,catalog,loadCards,validateDeck} from '../engine/core.mjs'
import {aligned,distance,line} from '../engine/hex.mjs'
import {game,put} from './fixture.mjs'
import {validateMoves,move} from '../engine/movement.mjs'
import {json} from '../engine/core.mjs'
test('128 definitions, 12 operations, 26 triggers, 8 legal decks',()=>{
  assert.equal(Object.keys(cards).length,128)
  const fx=catalog.cards.flatMap(d=>d.effects)
  assert.equal(new Set(fx.map(e=>e.type)).size,12)
  assert.equal(new Set(fx.map(e=>e.trigger)).size,26)
  const decks=json('data/decks.json')
  assert.equal(decks.length,8);decks.forEach(d=>validateDeck(d.cards))
  assert.equal(new Set(decks.flatMap(d=>d.cards)).size,128)
})
test('非法操作、条件、触发器、追踪标志拒载',()=>{
  for(const field of ['condition','trigger','type']){
    const raw=structuredClone(catalog);raw.cards[0].effects[0][field]='unknown'
    assert.throws(()=>loadCards(raw))
  }
  const raw=structuredClone(catalog);raw.cards.find(c=>c.type==='spell').tracks_enemy_unit=true
  assert.throws(()=>loadCards(raw))
})
test('六轴直线，链式移动及新兵限制',()=>{
  const g=game(['ash_servant','rift_scout'])
  assert.equal(aligned([0,0],[1,1]),false)
  assert.equal(line([-3,0],[3,0]).length,7)
  const a=put(g,0,'servant',[-1,0]),b=put(g,0,'scout',[0,0])
  const actions=[{id:a.id,pos:b.pos},{id:b.id,pos:a.pos}]
  validateMoves(g,0,actions);move(g,actions)
  assert.deepEqual(a.pos,[0,0]);assert.deepEqual(b.pos,[-1,0])
  a.born=g.round;assert.throws(()=>validateMoves(g,0,[{id:a.id,pos:[1,0]}]))
})
