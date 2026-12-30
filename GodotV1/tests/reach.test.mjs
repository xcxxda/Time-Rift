import assert from 'node:assert/strict'
import test from 'node:test'
import {reach} from '../ui/reach.mjs'
import {game,put} from './fixture.mjs'
import {session} from '../ui/session.mjs'
import {distance,same} from '../engine/hex.mjs'
const covered=(range,x)=>range.cells.some(c=>same(c,x))
test('近战与嘲讽优先、预览移动落点不会修改对局',()=>{
  const g=game(['ash_servant'],['ash_servant','shieldwall_recruit'])
  const u=put(g,0,'servant',[0,0]),a=put(g,1,'servant',[1,0]),b=put(g,1,'recruit',[0,1])
  const before=structuredClone(g.board),here=reach(g,u.id,u.pos)
  assert.equal(here.cells.length,6)
  assert.ok(here.cells.every(x=>distance(x,u.pos)===1))
  assert.deepEqual(here.targets,[b.id])
  const moved=reach(g,u.id,[1,-1])
  assert.deepEqual(moved.targets,[a.id])
  assert.ok(covered(moved,[0,0]))
  assert.deepEqual(before,g.board)
  assert.throws(()=>reach(g,u.id,b.pos))
})
test('六轴直线、射程上限、友军穿透、敌军阻挡和异位预览',()=>{
  const g=game(['horizon_crossbowman','rift_scout'],['ash_servant','rift_scout'])
  const u=put(g,0,'crossbowman',[-2,0])
  put(g,0,'scout',[-1,0])
  const foe=put(g,1,'servant',[1,0]),rear=put(g,1,'scout',[2,0])
  const r=reach(g,u.id,u.pos)
  assert.deepEqual(r.targets,[foe.id])
  assert.ok(covered(r,[0,0])&&!covered(r,[-1,1])&&!covered(r,rear.pos))
  assert.ok(r.cells.every(p=>distance(p,u.pos)<=4))
  assert.ok(!reach(g,u.id,[-2,1]).targets.includes(foe.id))
})
test('牌堆排除候补英雄，查询首发虚影的射程不会提前出牌',()=>{
  const m=session(),s=m.info(),a={id:s.heroes[0].id,pos:s.heroSpawn[0]}
  assert.deepEqual(s.stacks,[18,18])
  assert.ok(m.action({reach:a,actions:[a]}).cells.length)
  assert.throws(()=>m.action({reach:a,actions:[]}))
  assert.deepEqual(m.info(),s)
})
