extends Node

# Variants of the original procedural landing sound. No game RNG or file imports.
# length, resonance, sweep, noise, decay, level, cooldown in ms
const CUES={
	"kill":[.27,195,-241,.64,14,.26,145],
	"guard":[.15,685,-1240,.32,24,.15,95],
	"mana":[.09,580,-1050,.04,36,.11,65],
	"fort":[.2,97,-194,.81,22,.34,95],
	"gear":[.17,1170,-480,.35,25,.16,90],
	"relic":[.28,490,630,.1,12,.16,105],
	"combo":[.26,782,490,.03,11,.14,115],
	"hover":[.05,730,-2120,.32,78,.065,92],
	"pickup":[.105,295,830,.48,34,.16,70],
	"draw":[.14,480,-680,.86,23,.13,75],
	"play":[.19,360,-820,.46,19,.21,75],
	"land":[.15,148,-370,.52,34,.38,85],
	"button":[.065,840,-1900,.22,74,.12,55],
	"melee":[.17,112,390,.77,16,.21,100],
	"ranged":[.22,960,-1830,.40,17,.14,100],
	"hit":[.19,114,-258,.87,25,.37,78],
	"death":[.42,128,-134,.80,10,.29,140],
	"shield":[.36,1880,-710,.32,14,.14,120],
	"evolve":[.7,440,350,.04,5,.16,260],
	"heal":[.34,620,388,.04,10,.11,120],
	"spell":[.25,320,670,.23,14,.14,110]
}
var feel
var players={}
var last={}
var voices=[]
var enabled=true

func _ready():
	for key in CUES:
		var player=AudioStreamPlayer.new()
		player.stream=make_clip(key,CUES[key])
		add_child(player)
		players[key]=player

func play(key,power=1.0,chain=0):
	if not enabled or feel.v.volume<=0:return
	var now=Time.get_ticks_msec()
	if now-last.get(key,-1000)<CUES[key][6]:return
	last[key]=now
	if DisplayServer.get_name()=="headless":return
	voices=voices.filter(func(p):return p.playing and p!=players[key])
	if voices.size()>=5:voices.pop_front().stop()
	var p=players[key]
	p.pitch_scale=clampf(1.0+.044*mini(5,chain)*feel.v.combo+.065*(1-power),.86,1.35)
	p.volume_db=linear_to_db(feel.v.volume*clampf(.57+.43*power,.5,1.18)/sqrt(1+.16*voices.size()))
	voices.append(p)
	p.play()

func make_clip(key,params):
	var rng=RandomNumberGenerator.new()
	rng.seed=481+CUES.keys().find(key)
	var clip=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=24000
	var count=int(params[0]*clip.mix_rate)
	var samples=PackedByteArray()
	samples.resize(count*2)
	var low=0.0
	for i in count:
		var t=i/24000.0
		var noise=rng.randf_range(-1,1)
		low=lerpf(low,noise,.23)
		var phase=TAU*(params[1]+params[2]*t)*t
		var tone=sin(phase)
		var grain=noise*exp(-135*t)
		match key:
			"melee","ranged","play","draw":
				var pulse=sin(PI*t/params[0])
				grain=(low*2.4+noise*.28)*pulse
				tone*=.32*pulse
			"shield","evolve","heal","spell":
				tone=(tone+.49*sin(phase*1.51)+.37*sin(phase*2.32))*.65
				grain=noise*pow(maxf(0,sin(113*t)),8)
			"death":grain=low*2.6
		var wave=(tone+grain*params[3])*exp(-params[4]*t)
		var fade=minf(1,t*1300)*minf(1,(count-i)/280.0)
		samples.encode_s16(i*2,int(clampf(wave*fade*params[5],-.8,.8)*32767))
	clip.data=samples
	return clip
