class_name CombatPresentationQueue
extends RefCounted

# The display board owns copies. The engine's board may already be a round ahead.
const SPEED=[1.0,1.8,3.5]
const LABEL=["正常","快速","极速"]
# Visual roles use stable card IDs because all ranged units share the same targeting rule.
const ORBS=[
	"hero_mor_gravesong","hero_tide_mender_lan","minion_mist_priest","minion_flame_grenadier",
	"minion_frost_witch","minion_ember_ritualist","minion_void_binder","minion_rune_breaker",
	"minion_expedition_medic","minion_star_pattern_medic","minion_sandglass_thrower",
	"minion_dawn_drake","building_artillery_position","minion_comet_heavy_cannon"
]
const BEAMS=[
	"hero_li_starweaver","minion_astral_observer","minion_rune_sniper","building_temporal_observatory",
	"building_prism_cannon","minion_astral_rangefinder","minion_ember_ballista","minion_frostline_spotter",
	"minion_starfall_gunner","minion_crystalwright","minion_riftline_surveyor","minion_starwatch_sentinel"
]
var feel
var speed=0
var shake=true
var reduced=false
var board={}
var timeline=[]
var active=[]
var watermark=0
var clock=0.0
var end=0.0
var index=0
var final_board={}
var applied=0

func reset():
	board={}
	final_board={}
	active.clear()
	timeline.clear()
	index=0
	clock=0
	end=0
	watermark=0
	applied=0

func busy():
	return clock<end or index<timeline.size()

func strength(e):
	if e.type=="shield":return 1.16
	if not e.get("after"):return 1.0
	var ratio=float(e.get("amount",0))/maxf(1,e.after.maxHealth)
	return clampf(.56+.69*sqrt(ratio)+.045*e.get("amount",0)+(.22 if e.after.health<=0 else 0.0),.55,1.65)

func enqueue(events,units):
	final_board=units.duplicate(true)
	if not board:
		board=final_board.duplicate(true)
	if not busy():
		clock=0
		end=0
		index=0
		timeline.clear()
		active.clear()
	var at=end
	var free={}
	var numbers={}
	var attack={}
	var wave_end=at
	var last=""
	for event_index in events.size():
		var e=events[event_index]
		if e.seq<=watermark:continue
		watermark=e.seq
		var id=e.get("id","")
		var kind=e.type
		var u=e.get("after")
		if not u:u=e.get("before")
		var duration=0.0
		var label=""
		var lane=0
		var hit=0.0
		var force=strength(e)
		var hold=0.0
		var style=""
		var source=null
		match kind:
			"attack","counter":
				if not u or not e.get("victim"):continue
				at=maxf(at,maxf(free.get(id,0),free.get(e.target,0)))
				if kind=="counter":at+=feel.v.gap_ms*.001
				elif attack:at=maxf(at,end)
				if e.get("forewarn",false) and feel.v.telegraph:
					at=maxf(at,end)
					e.lead=(feel.v.focus_ms+feel.v.intent_ms)*.001
					at+=e.lead
				style=u.pattern
				if style=="line":
					if u.defId in ORBS:style="orb"
					elif u.defId in BEAMS:style="beam"
				hit=.17 if style=="melee" else .23
				for j in range(event_index+1,events.size()):
					var next=events[j]
					if next.type in ["attack","counter","death","phase"]:break
					if next.type in ["damage","shield"] and next.id==e.target:
						force=strength(next)
						break
				hold=0 if reduced else minf(.105,.001*feel.v.stop*force)
				duration=hit+hold+.17
				free[id]=at+duration
				free[e.target]=at+hit+.10
				attack=e
			"step","move","teleport":
				if not u or not e.before:continue
				if u.pos==e.before.pos:continue
				at=maxf(at,free.get(id,0))
				duration=.094 if kind=="step" else .145
				free[id]=at+duration
				wave_end=maxf(wave_end,at+duration)
			"cast":
				attack={}
				if not e.get("pos"):continue
				duration=.31
				hit=.09
			"damage","heal","shield","fatigue":
				if not u:continue
				if not attack:at=maxf(at,free.get(id,0))
				var damage_kind=e.get("kind","")
				if attack:source=attack.after.pos
				if e.get("origin"):source=e.origin
				if kind=="heal":label="治疗"
				elif kind=="shield":label="破盾"
				elif kind=="fatigue":label="疲劳"
				elif damage_kind=="reflect":label="反伤"
				elif damage_kind=="spell":label="法术"
				elif last=="deathrattle" or (not attack and damage_kind=="area"):label="亡语"
				elif attack.get("type")=="counter":label="反击"
				elif damage_kind=="area":label="溅射"
				elif damage_kind=="piercing":label="穿透"
				if e.get("critical",false):label="暴击"
				var slot=str(u.pos)
				var n=numbers.get(slot,[0,-1.0])
				if at-n[1]<.55:lane=n[0]+1
				numbers[slot]=[lane,at]
				duration=.27 if attack else .46
				free[id]=maxf(free.get(id,0),at+.12)
				if u.type=="crystal" and u.health<=0:duration=.74
			"death":
				at=maxf(at,maxf(free.get(id,0),free.get(attack.get("id",""),0)))
				duration=.47 if u and u.type=="hero" else .30
				free[id]=at+duration
				wave_end=maxf(wave_end,at+duration)
			"kill":
				if not e.get("pos"):continue
				duration=.23
			"deathrattle":
				attack={}
				at=maxf(at,free.get(id,0))
				duration=.34
				hit=.1
			"evolve":
				at=maxf(at,maxf(wave_end,free.get(id,0)))
				duration=.72
				free[id]=at+duration
			"summon","revive","gainShield","equip":
				at=maxf(at,free.get(id,0))
				duration=.18
				wave_end=maxf(wave_end,at+.14)
			"phase":
				at=maxf(at,wave_end)
				attack={}
				continue
			"mark","buff":pass
			_:continue
		var pos=e.get("pos") if not u else u.pos
		timeline.append({"event":e,"id":id,"kind":kind,"pos":pos,"start":at,"length":duration,
			"hold":hold,"force":force,"hit":hit,"style":style,"label":label,"lane":lane,"source":source,"age":0.0})
		end=maxf(end,at+duration)
		at+=hit
		last=kind
	if not busy():board=final_board.duplicate(true)

func advance(delta,sound):
	if not busy():return
	clock+=delta*SPEED[speed]
	while index<timeline.size() and timeline[index].start<=clock:
		var fx=timeline[index]
		index+=1
		applied+=1
		var e=fx.event
		if e.get("after"):board[fx.id]=e.after.duplicate(true)
		if fx.kind=="death":
			board.erase(fx.id)
		if fx.length>0:active.append(fx)
		match fx.kind:
			"attack","counter":sound.play("melee" if fx.style=="melee" else "ranged",fx.force)
			"damage","fatigue":sound.play("hit",fx.force)
			"heal":sound.play("heal")
			"shield":sound.play("shield")
			"gainShield":sound.play("guard")
			"kill":sound.play("kill",1.15)
			"death":sound.play("death",1.28 if e.before.type=="hero" else .85)
			"evolve":sound.play("evolve")
			"cast","deathrattle":sound.play("spell")
			"summon","revive":sound.play("land")
	for i in range(active.size()-1,-1,-1):
		var fx=active[i]
		fx.age=clock-fx.start
		if fx.age>=fx.length:active.remove_at(i)
	if not busy():
		board=final_board.duplicate(true)
		active.clear()

func offset(ui,id):
	var shift=Vector2.ZERO
	if not reduced and shake:
		for strike in active:
			if strike.kind in ["damage","fatigue","shield"] and strike.age<.12:
				var decay=1-smoothstep(0,.12,strike.age)
				shift=Vector2(sin(strike.age*152),cos(strike.age*106))*decay*feel.v.shake*strike.force*1.8
				break
	for f in active:
		if f.id!=id:continue
		var t=f.age
		match f.kind:
			"move","teleport","step":
				var v=ui.cell_center(f.event.before.pos)-ui.cell_center(f.pos)
				if not reduced:shift+=v*(1-smoothstep(0,f.length,t))
			"attack","counter":
				var v=ui.cell_center(f.event.victim.pos)-ui.cell_center(f.pos)
				var dir=v.normalized()
				var peak=maxf(12,v.length()-63) if f.style=="melee" else 3.0
				var amount=peak
				if t<.07:amount=-10*smoothstep(0,.07,t)
				elif t<f.hit:amount=lerpf(-10,peak,pow((t-.07)/(f.hit-.07),2))
				elif t>f.hit+f.hold:
					var z=(t-f.hit-f.hold)/.17-1
					amount=peak*(-2.52*z*z*z-1.52*z*z)
				if not reduced:shift+=dir*amount
			"damage","shield","fatigue":
				if reduced or not shake:continue
				var dir=Vector2.DOWN if not f.source else ui.cell_center(f.source).direction_to(ui.cell_center(f.pos))
				var pulse=1-smoothstep(.035,.16,t)-.19*sin(PI*clampf((t-.11)/.11,0,1))
				var jitter=dir.orthogonal()*sin(t*117)*2.6*(1-smoothstep(0,.105,t))
				shift+=(dir*8*pulse+jitter)*feel.v.shake*f.force
	return shift
