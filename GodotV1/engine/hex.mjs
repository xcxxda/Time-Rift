// Axial HexCoord = [q,r]. Stable direction order also resolves equally short routes.
export const directions = [[1,0],[0,1],[-1,1],[-1,0],[0,-1],[1,-1]]
export const key = p => p[0]+','+p[1]
export const same = (a,b) => a[0]===b[0] && a[1]===b[1]
export const add = (a,b) => [a[0]+b[0],a[1]+b[1]]
export const aligned=([q,r],[x,y])=>q===x||r===y||q+r===x+y
export const neighbors = p => directions.map(d=>add(p,d))
export function distance([x,y],[q,r]){
  return Math.max(Math.abs(x-q),Math.abs(y-r),Math.abs(x+y-q-r))
}
export function line(a,b){
  const n=distance(a,b)
  if(!n) return [a]
  return Array.from({length:n+1},(_,i)=>{
    const x=(a[0]*(n-i)+b[0]*i)/n+1e-6, y=(a[1]*(n-i)+b[1]*i)/n+1e-6, z=-x-y
    let q=Math.round(x),r=Math.round(y),s=Math.round(z)
    const u=Math.abs(x-q),v=Math.abs(y-r),w=Math.abs(z-s)
    if(u>v && u>w) q=-r-s
    else if(v>w) r=-q-s
    return [q||0,r||0]
  })
}
export function makeMap(c){
  const cells=[], hex=c.shape==='hex', h=hex?c.radius:c.halfHeight
  const width=hex?c.radius:c.halfWidth
  for(let r=-h;r<=h;r++) for(let q=-width-h;q<=width+h;q++){
    const p=[q,r]
    if((hex?distance([0,0],p):Math.abs(q+r/2))<=width && !c.holes.some(x=>same(x,p))) cells.push(p)
  }
  const keys=new Set(cells.map(key))
  const has=p=>Array.isArray(p)&&p.length===2&&p.every(Number.isInteger)&&keys.has(key(p))
  if(![...c.crystals,...c.spawn.flat(),...(c.heroSpawn||[]).flat()].every(has)||same(...c.crystals))
    throw Error('水晶或出生区坐标不合法')
  const adj=new Map(cells.map(p=>[key(p),neighbors(p).filter(has)]))
  if(!cells.some(p=>directions.some(d=>Array.from({length:6},(_,i)=>[p[0]+d[0]*(i+1),p[1]+d[1]*(i+1)]).every(has))))
    console.warn('地图缺少 6 格无遮挡直线，长射程卡牌将受限')
  return {cells,has,near:p=>adj.get(key(p))||[],area:(p,n)=>cells.filter(x=>distance(p,x)<=n),
    spawn:c.spawn,heroSpawn:c.heroSpawn??c.spawn,crystals:c.crystals}
}
