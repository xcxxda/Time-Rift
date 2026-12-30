import {at,emit,space,instance,place} from './core.mjs'
export function spawn(g,p,origin,token,mode='near'){
  const [name,attack,health]=Array.isArray(token)?token:[token.name??'衍生灵体',token.attack,token.health]
  if(!space(g,p,'minion')){emit(g,'full',{owner:p});return}
  const cells=mode==='exact'?[origin]:mode==='adjacent'?g.map.near(origin):[origin,...g.map.near(origin)]
  const pos=cells.find(x=>g.map.has(x)&&!at(g,x))
  if(!pos) return
  const id='token_'+name+'_'+attack+'_'+health+'_'+(token.attack_speed??0)
  const d=g.defs[id]??={id,name,token:true,type:'minion',keywords:[],effects:[],attack_pattern:'melee',
    stats:{attack,health,defense:0,...g.cfg.tokens,...(Array.isArray(token)?{}:token)}}
  return place(g,instance(g,p,d,true),pos)
}
