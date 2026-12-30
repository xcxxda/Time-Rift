import {createHash} from 'node:crypto'
import {readFileSync} from 'node:fs'
// Private local pipe. No HTTP server or browser is used by the Godot build.
import {createInterface} from 'node:readline'
import {spawnSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {session,customDeck} from './session.mjs'
import {cards,config} from '../engine/core.mjs'
import {decks} from '../ai/policy.mjs'
const python=process.env.RIFT_PYTHON || 'python'
const validator=fileURLToPath(new URL('../validate_catalog.py',import.meta.url))
// This exact catalog passed validate_catalog.py at packaging time.
// Any changed catalog must pass the full Python validator again.
const packagedCatalog='d17172775fd02e5962fd5642035805fb40eaebb4fe4003ca9c7a022f91348639'
const digest=createHash('sha256').update(readFileSync(new URL('../CARD_CATALOG.json',import.meta.url))).digest('hex')
const validation=digest===packagedCatalog?{status:0}:spawnSync(python,[validator],{windowsHide:true,encoding:'utf8',env:{...process.env,PYTHONUTF8:'1'}})
let current
function command(input){
  if(validation.status!==0)throw Error(validation.stdout||validation.stderr||'卡库校验失败，请检查 Python 3 路径')
  if(input.meta)return {decks,copies:config.copies,deckRules:config.deck,definitions:Object.values(cards).map(d=>({id:d.id,mode:d.target_mode||'',keywords:d.keywords??[]}))}
  if(input.validateDeck)return {deck:customDeck(input.validateDeck)}
  if(input.start){
    current=session(input.start)
    return current.info()
  }
  if(!current)throw Error('请先开局')
  // Keep numbers and property order intact across the Godot JSON boundary.
  if(input.export) return {replay:JSON.stringify(current.action(input))}
  return current.action(input)
}
for await(const line of createInterface({input:process.stdin,crlfDelay:Infinity})){
  try{
    const input=JSON.parse(line)
    if(input.quit)break
    process.stdout.write(JSON.stringify(command(input))+'\n')
  }catch(e){process.stdout.write(JSON.stringify({error:e.message})+'\n')}
}
