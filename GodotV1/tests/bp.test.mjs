import test from 'node:test'
import assert from 'node:assert/strict'
import {audit} from '../sim/audit.mjs'
import {catalog} from '../engine/core.mjs'
test('104 张费用卡静态 BP 容差和新版射程 6 曲线',()=>{
  const rows=catalog.cards.map(audit).filter(r=>r.budget)
  assert.equal(rows.length,104)
  assert.ok(rows.some(r=>r.range===40));assert.deepEqual(rows.filter(r=>r.review),[])
})
