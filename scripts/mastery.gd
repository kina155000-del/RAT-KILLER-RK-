class_name RKMastery
extends RefCounted
## Career mastery is separate from the currency economy. Each medal is
## determined by actual certified cargo, each field seal by personal kills
## with a weapon in a distinct certified challenge. No coin multiplier.

const MEDAL_NAMES=["Sin medalla","Bronce","Plata","Oro"]
const TITLES=["Aprendiz","Operador","Técnico","Especialista","Maestro","Leyenda de campo"]
const TITLE_STARS=[0,3,9,18,30,45]
const FIELD_THRESHOLDS=[0,1,3,6,10,15]
const MAX_FIELD_MASK=(1<<15)-1
const GROUPS=["Protección","Armería","Operaciones"]
const SKILL_ORDER=["armor_padding","bite_resistance","reload_training","melee_training","crouch_training","lure_training"]

static func empty()->Array:
	return [[0,0,0],[0,0,0],[0,0,0],[0,0,0],[0,0,0]]

static func goals(difficulty:int,mode:int)->Array[int]:
	var bronze:=RKRules.career_goal(difficulty)
	var gold:int=RKRules.target(difficulty,mode) if mode!=0 else RKRules.DIFFICULTIES[difficulty].population
	return [bronze,bronze+ceili(float(gold-bronze)*.60),gold]

static func medal(difficulty:int,mode:int,delivered:int)->int:
	var result:=0
	for goal in goals(difficulty,mode):
		if delivered>=goal:result+=1
	return result

static func stars(records:Array)->int:
	var total:=0
	for d in 5:
		for m in 3:
			total+=medal(d,m,int(records[d][m]))
	return total

static func title(count:int)->String:
	var index:=0
	for i in TITLE_STARS.size():
		if count>=TITLE_STARS[i]:index=i
	return TITLES[index]

static func required_personal(difficulty:int,mode:int)->int:
	# Personal contribution: at least 35% of the required kill objective.
	var objective:=RKRules.career_goal(difficulty) if mode==0 else RKRules.target(difficulty,mode)
	return ceili(float(objective)*.35)

static func seal_bit(difficulty:int,mode:int)->int:
	return 1<<(difficulty*3+mode)

static func seals(mask:int)->int:
	var total:=0
	for i in 15:
		if mask&(1<<i):total+=1
	return total

static func field_rank(mask:int)->int:
	var count:=seals(mask)
	var rank:=0
	for i in FIELD_THRESHOLDS.size():
		if count>=FIELD_THRESHOLDS[i]:rank=i
	return rank

static func field_text(mask:int)->String:
	var rank:=field_rank(mask)
	var count:=seals(mask)
	if rank==5:return "Dominio de campo V · 15/15 sellos"
	return "Dominio de campo %d/5 · %d/%d sellos" % [rank,count,FIELD_THRESHOLDS[rank+1]]

static func apply_field(stats:Dictionary,mask:int)->Dictionary:
	var rank:=field_rank(mask)
	if rank==0:return stats
	stats.damage=roundi(float(stats.damage)*(1.0+.02*rank))
	stats.cooldown*=1.0-.025*rank
	stats.reload*=1.0-.02*rank
	return stats
