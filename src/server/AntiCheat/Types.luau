export type Detection = {
	layer: string,
	weight: number,
	confidence: number,
	label: string,
}

export type Incident = {
	at: number,
	reason: string,
	layer: string,
	severity: string,
	state: any,
	info: string?,
	points: number,
	total: number,
}

export type Entry = {
	layers: { [string]: number },
	long: number,
	t: number,
	level: number,
	restricted: number,
	done: boolean,
	incidents: { Incident },
	said: { [string]: { t: number, n: number } },
}

export type Sample = { t: number, pos: Vector3 }

export type Spot = { y: number, lift: number, part: BasePart?, on: Body? }

export type Ride = { part: BasePart, cf: CFrame, t: number, moved: Vector3, v: Vector3 }

export type Body = {
	plr: Player,
	char: Model,
	root: BasePart,
	hum: Humanoid,
	ray: RaycastParams,
	overlap: OverlapParams,
	conns: { RBXScriptConnection },
	legs: number,
	born: number,
	moved: number,
	mutedAt: number,

	speed: number,
	speedAt: number,
	jump: number,
	jumpAt: number,
	boostSpeed: number,
	boostUp: number,
	boostUntil: number,
	extra: number,
	movers: { [Instance]: boolean },
	pushSpeed: number,
	pushUntil: number,
	float: number,
	floatAt: number,

	trail: { Sample },
	trailAt: number,
	movedAt: number,
	signalAt: number,
	stall: number,
	stallAt: number,
	lag: number,

	t: number,
	ping: number,
	exempt: number,
	hold: number,
	trustAt: number,
	goal: CFrame?,
	goalAt: number,
	tries: number,
	frozen: number,
	frozenAt: number,
	freezes: number,
	marks: { number },
	flagged: number,

	last: Vector3,
	passedAt: number,
	budget: number,
	clear: Vector3,
	clearAt: number,
	safe: CFrame,
	safeOn: BasePart?,
	safeAt: CFrame,
	footY: number,
	footAt: number,
	footUp: number,
	on: Body?,
	hops: number,
	falls: number,
	paused: number,
	stuck: number,
	stuckY: number?,

	seat: Instance?,
	satAt: number,
	ride: Ride?,
	carry: number,
	carryAt: number,
	nearby: { [BasePart]: CFrame },
	surveyAt: number,
	moving: { [BasePart]: number },
	doubt: string?,

	spins: number,
	flings: number,
	wild: number,
	wildSince: number,
	bumped: number,

	equipped: { [Instance]: number },
	tools: number,
	stacked: number,
	equips: number,
	equipAt: number,
	gone: number?,
}

export type GuardOptions = {
	rate: number?,
	burst: number?,
	args: { (any) -> boolean }?,
	alive: boolean?,
	cooldown: number?,
	allow: ((Player) -> boolean)?,
	when: ((Player) -> boolean)?,
	near: ((Player, ...any) -> any)?,
	range: number?,
	sight: boolean?,
	pattern: boolean?,
	always: boolean?,
	strict: boolean?,
}

return {}
