import assert from 'node:assert/strict'
import test from 'node:test'
import {schedule,runPair} from '../sim/batch.mjs'
test('模拟矩阵先列出 8 组镜像，再列 28 组交叉，每个交叉种子交换两次座位',()=>{
  const jobs=schedule(2,800)
  assert.equal(jobs.length,36)
  assert.ok(jobs.slice(0,8).every(j=>j.a===j.b))
  assert.ok(jobs.slice(8).every(j=>j.a<j.b))
  const {rows,combos}=runPair(jobs[8])
  assert.deepEqual(rows.map(r=>[r.left,r.right,r.seed,r.reverse]),[[0,1,816,false],[1,0,816,true],[0,1,817,false],[1,0,817,true]])
  assert.equal(combos[0].n,4);assert.equal(combos[1].n,4)
  for(const c of Object.values(combos))assert.ok(c.both>=c.win&&c.otherWin<=c.n-c.both)
})
