// Shared by the exact-budget games, report and offline calculator.
// Order: attack, health, move, range, attack speed.
export const model={N:60,prices:[12,5,1,30,6]}
export function quote(x,{N,prices}=model){
  if(x.length!==5||!x.every(v=>Number.isSafeInteger(v)&&v>=1)||x[2]>3||x[3]>3)
    throw Error('五项均须为正整数，移动距离和攻击范围最多 3 格')
  const value=x.reduce((v,n,i)=>v+(n-1)*prices[i],0)
  return {value,cost:Math.ceil(value/N)}
}

export const checks=[
  ['AS','1 攻击','2 出手',[1,0,0,0,0],[0,0,0,0,2]],
  ['SM','1 出手','1 血量 + 1 移动',[0,0,0,0,1],[0,1,1,0,0]],
  ['AM','1 攻击','2 血量 + 2 移动',[1,0,0,0,0],[0,2,2,0,0]],
  ['RH','1 射程','6 血量',[0,0,0,1,0],[0,6,0,0,0]],
  ['RA','1 射程','2 攻击 + 1 出手',[0,0,0,1,0],[2,0,0,0,1]],
  ['AH','2 攻击 + 1 出手','6 血量',[2,0,0,0,1],[0,6,0,0,0]]
]
