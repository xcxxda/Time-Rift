extends RefCounted

const PATH="user://game_feel_v1.cfg"
# label, minimum, maximum, step, light, balanced, heavy
const PARAMS={
	"focus_ms":["行动聚焦 ms",0,900,10,220,350,470],
	"intent_ms":["攻击预告 ms",150,1800,10,500,800,1100],
	"panel_ms":["反击面板 ms",0,500,10,80,150,210],
	"gap_ms":["反击间隔 ms",0,600,10,50,110,180],
	"slide_ms":["顺序切换 ms",0,700,10,180,300,410],
	"spent":["已行动透明度",.2,1,.05,.5,.55,.65],
	"preview_ms":["预览延迟 ms",0,500,10,60,110,160],
	"height":["悬停高度",12,65,1,28,37,44],
	"zoom":["放大倍数",1.04,1.38,.01,1.12,1.17,1.22],
	"tilt":["拖拽倾角 °",0,21,.5,6,9,13],
	"spring":["弹簧刚度",120,1450,10,1100,810,570],
	"damping":["阻尼系数",12,85,1,55,43,33],
	"bounce":["回弹力度",0,1.6,.05,.4,.75,1.05],
	"play":["出牌速度",.55,2,.05,1.35,1,.84],
	"tempo":["动画总速",.5,2,.05,1.15,1,.9],
	"stop":["命中顿帧 ms",0,95,1,23,40,58],
	"shake":["震动强度",0,1.6,.05,.45,.82,1.2],
	"particles":["粒子数量",0,26,1,7,12,17],
	"digits":["伤害字号",18,42,1,25,29,34],
	"combo":["连击强度",0,1.6,.05,.65,1,1.25],
	"volume":["音效音量",0,1,.01,.68,.8,.9]
}
var v={}
var springs={}
var focus=""
var layout={}
var flights={}
var streak=[]
var last_play=-10.0
var change=0
var change_at=-10.0
var discarded=[]
var debug_open=false
var slider=""
var demo=""
var status=""
func _init(path=PATH):
	preset(1)
	var cfg=ConfigFile.new()
	if cfg.load(path)==OK:
		for k in v:
			var n=cfg.get_value("feel",k,v[k])
			if (n is float or n is int) and is_finite(n):set_value(k,n)
	status=""

func set_value(k,n):
	var spec=PARAMS[k]
	v[k]=clampf(snappedf(n,spec[3]),spec[1],spec[2])

func preset(i):
	for k in PARAMS:v[k]=float(PARAMS[k][4+i])
	status=["轻快","均衡","厚重"][i]

func save(path=PATH):
	var cfg=ConfigFile.new()
	for k in v:cfg.set_value("feel",k,v[k])
	status="已保存" if cfg.save(path)==OK else "保存失败"

func clear_motion():
	springs.clear()
	focus=""
	flights.clear()
	streak.clear()
	layout.clear()
	discarded.clear()
	change_at=-10.0
	last_play=-10.0

# Semi-implicit integration in bounded substeps avoids instability at low refresh rates.
func spring(key,target,dt,initial=0.0):
	var s=springs.get(key,Vector2(initial,0))
	var steps=maxi(1,ceili(minf(.12,dt)*240))
	var h=minf(.12,dt)/steps
	for i in steps:
		s.y+=((target-s.x)*v.spring-s.y*v.damping)*h
		s.x+=s.y*h
	if absf(target-s.x)<.0005 and absf(s.y)<.01:s=Vector2(target,0)
	springs[key]=s
	return s.x

func value(key):
	return springs.get(key,Vector2.ZERO).x
