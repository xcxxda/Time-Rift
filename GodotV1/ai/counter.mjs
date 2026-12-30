import {power,targets} from '../engine/combat.mjs'
// Only public positions, stats and remaining opportunities enter this score.
export function chooseCounter(g,t,u){
  const damage=x=>x.divine?0:Math.min(power(t),x.health)
  const value=x=>damage(x)+(damage(x)>=x.health?5+power(x):0)+
    (x.type==='crystal'?8:0)+(x.type==='hero'?2:0)+power(x)*.25
  if(!t.divine&&power(u)>=t.health)return true
  if(damage(u)>=u.health)return true
  const alternatives=g.order.includes(t.id)?targets(g,t):[]
  return !alternatives.some(x=>value(x)>value(u)+1)
}
