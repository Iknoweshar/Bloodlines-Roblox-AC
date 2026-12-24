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
}

export type Sample = { t: number, pos: Vector3 }

export type Body = {
	plr: Player,
	char: Model,
	root: BasePart,
	hum: Humanoid,
	ray: RaycastParams,
	overlap: OverlapParams,
	conns: { RBXScriptConnection },
	shown: { [string]: any },
	trail: { Sample },
	trailAt: number,
	t: number,
	speed: number,
	exempt: number,
	hold: number,
	spin: number,
	fling: number,
	wild: number,
	bumped: number,
	last: Vector3,
	safe: CFrame,
	floor: number,
	budget: number,
	stale: number,
	drop: number,
	air: number,
	wall: number,
	fell: boolean,
	jumps: number,
	time: number,
	path: number,
	room: number,
	seat: Instance?,
	tools: number,
	stacked: number,
	equips: number,
	equipAt: number,
	odd: number,
	gone: number?,
	died: number?,
	diedAt: Vector3?,
}

export type GuardOptions = {
	rate: number?,
	burst: number?,
	args: { (any) -> boolean }?,
	alive: boolean?,
	pattern: boolean?,
	always: boolean?,
}

return {}
