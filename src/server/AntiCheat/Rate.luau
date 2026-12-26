local SLACK = 0.15

local Rate = {}

function Rate.open(ready: number, now: number): boolean
	return now >= ready - SLACK
end

function Rate.after(ready: number, now: number, every: number): number
	return math.max(now, ready) + every
end

return Rate
