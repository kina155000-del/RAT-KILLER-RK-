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
	return RKRustCore.goals(difficulty,mode)

static func medal(difficulty:int,mode:int,delivered:int)->int:
	return RKRustCore.medal(difficulty,mode,delivered)

static func stars(records:Array)->int:
	return RKRustCore.stars(records)

static func title(count:int)->String:
	return RKRustCore.title(count)

static func required_personal(difficulty:int,mode:int)->int:
	return RKRustCore.required_personal(difficulty,mode)

static func seal_bit(difficulty:int,mode:int)->int:
	return RKRustCore.seal_bit(difficulty,mode)

static func seals(mask:int)->int:
	return RKRustCore.seals(mask)

static func field_rank(mask:int)->int:
	return RKRustCore.field_rank(mask)

static func field_text(mask:int)->String:
	return RKRustCore.field_text(mask)

static func apply_field(stats:Dictionary,mask:int)->Dictionary:
	return RKRustCore.apply_field(stats,mask)

