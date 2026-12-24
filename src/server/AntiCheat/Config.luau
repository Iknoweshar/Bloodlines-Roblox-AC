local function detection(layer: string, weight: number, confidence: number, label: string)
	return { layer = layer, weight = weight, confidence = confidence, label = label }
end

return {
	mode = "log",

	levels = { warn = 5, restrict = 9, kick = 14 },
	decay = 0.15,
	correlation = 0.2,
	activeLayer = 2,
	strongLayer = 4,
	strongLayersToBan = 2,
	restrictTime = 30,

	longDecay = 0.005,
	longLimit = 45,

	kickMemoryDays = 7,
	kicksBeforeBan = 2,
	banDays = { 1, 7, 30, -1 },
	banAlts = true,
	appeal = "Think this is a mistake? Contact the game owner with your ref.",
	storeName = "AntiCheatHistory",

	stormPlayers = 4,
	stormShare = 0.35,
	stormWindow = 10,
	stormPause = 15,

	tick = 0.2,
	hitch = 0.6,
	spawnGrace = 2,
	setbackHold = 0.4,
	highPing = 0.35,
	highPingScale = 0.6,

	speedMult = 1.25,
	speedPad = 2,
	burst = 0.8,
	window = 8,
	windowMult = 1.12,
	teleport = 45,
	fallSpeed = 20,
	wallTime = 8,
	airJumps = 0,
	seatSpeed = 250,
	seatReach = 25,
	spin = 50,
	fling = 400,
	disturbRadius = 15,
	disturbTime = 2,

	equipLimit = 15,
	equipWindow = 2,

	remoteRate = 60,
	remoteBurst = 180,

	patternSize = 40,
	patternSpread = 0.05,
	clickLimit = 25,
	grindMinutes = 45,
	grindBreak = 20,

	pingEvery = 5,
	pingTimeout = 60,
	joinGrace = 90,

	traps = { "GiveCurrency", "AdminCommand", "SetStat" },

	caps = {
		movement = 16,
		physics = 14,
		character = 12,
		remote = 14,
		state = 12,
		session = 14,
		automation = 6,
		client = 3,
	},

	detections = {
		speed = detection("movement", 2, 0.8, "Speed hacking"),
		teleport = detection("movement", 4, 0.7, "Teleporting"),
		fly = detection("movement", 3, 0.8, "Flying"),
		airjump = detection("movement", 3, 0.8, "Infinite jump"),
		noclip = detection("movement", 3, 0.7, "Walking through walls"),
		wallhang = detection("movement", 1, 0.4, "Flying"),
		seat = detection("movement", 4, 0.6, "Seat exploit"),

		spin = detection("physics", 4, 0.8, "Flinging players"),
		fling = detection("physics", 4, 0.8, "Flinging players"),
		badpos = detection("physics", 8, 1, "Invalid movement"),

		body = detection("character", 4, 0.8, "Character tampering"),
		tools = detection("character", 4, 0.9, "Tool exploit"),
		toolspam = detection("character", 3, 0.6, "Tool exploit"),
		humanoid = detection("character", 2, 0.5, "Character tampering"),

		remote = detection("remote", 1, 0.8, "Remote abuse"),
		badargs = detection("remote", 2, 0.9, "Remote abuse"),
		trap = detection("remote", 14, 1, "Remote abuse"),
		reach = detection("remote", 1, 0.7, "Reach"),
		rapid = detection("remote", 1, 0.5, "Rapid fire"),

		undead = detection("state", 3, 0.7, "Acting while dead"),
		transition = detection("state", 3, 0.7, "Invalid game state"),
		stat = detection("state", 6, 0.6, "Impossible stat gain"),

		robotic = detection("automation", 3, 0.6, "Automation"),
		grind = detection("automation", 2, 0.4, "Automation"),

		tamper = detection("session", 5, 0.8, "Client tampering"),
		timeout = detection("session", 14, 1, "Anti-cheat not responding"),

		c_speed = detection("client", 2, 0.5, "Client tampering"),
		c_jump = detection("client", 2, 0.5, "Client tampering"),
		c_gravity = detection("client", 2, 0.5, "Client tampering"),
		c_mover = detection("client", 2, 0.5, "Client tampering"),
		c_airjump = detection("client", 1, 0.5, "Client tampering"),
		c_anchor = detection("client", 2, 0.5, "Client tampering"),
		c_hitbox = detection("client", 3, 0.5, "Client tampering"),
		c_esp = detection("client", 2, 0.5, "Client tampering"),
		c_hook = detection("client", 3, 0.5, "Client tampering"),
	},
}
