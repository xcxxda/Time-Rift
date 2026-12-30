import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import {json,cards} from '../engine/core.mjs'
test('128 张卡牌均有独立图集位置，主画面和全部图集有可读取的 PNG 图头',()=>{
  const index=json('data/illustrations.json')
  assert.deepEqual(Object.keys(index).sort(),Object.keys(cards).sort())
  assert.deepEqual(Object.values(index).sort((a,b)=>a-b),Array.from({length:128},(_,i)=>i))
  for(const name of ['lobby','arena','citadel','grimoire',...Array.from({length:8},(_,i)=>'atlas_'+i)]){
    const file=readFileSync(new URL('../art/'+name+'.png',import.meta.url))
    assert.equal(file.toString('ascii',1,4),'PNG')
    const w=file.readUInt32BE(16),h=file.readUInt32BE(20)
    assert.ok(w>=1024&&h>=720)
    assert.ok(name.startsWith('atlas')?w===h:w>h)
  }
})
