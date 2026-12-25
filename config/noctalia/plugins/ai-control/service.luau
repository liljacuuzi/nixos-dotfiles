--!nonstrict
-- Background service for local/ai-control: polls `/run/current-system/sw/bin/ai-control status`
-- every 2s, publishes normalized state to noctalia.state ("ai_control"), kicks off
-- rate-limited background `refresh-usage` when Antigravity quota cache is stale, and
-- dispatches preset/service/action commands from widget, panel, or IPC.

local STATE_KEY = "ai_control"
local AI_CTL = "/run/current-system/sw/bin/ai-control"
local USAGE_RETRY_COOLDOWN_MS = 60000

local busy = false
local inFlight = false
local usageInFlight = false
local lastUsageAttemptMs = 0
local lastNonce = 0

local snapshot = {
	summary_state = "idle",
	active_count = 0,
	services = {
		basalt = "inactive",
		open_webui = "inactive",
		ollama = "inactive",
		t3code = "inactive",
		agy_acp = "inactive",
		agy_remote = "inactive",
		tailscaled = "inactive",
	},
	basalt = {
		ready = false,
		model = nil,
	},
	gpu = {
		state = "none",
		name = nil,
		vram_used_mib = nil,
		vram_total_mib = nil,
		temp_c = nil,
		power_w = nil,
	},
	antigravity = {
		usage_stale = true,
		usage_updated_at = nil,
		gemini_5h_pct = nil,
		gemini_5h_reset = nil,
		gemini_wk_pct = nil,
		gemini_wk_reset = nil,
		third_party_5h_pct = nil,
		third_party_5h_reset = nil,
		third_party_wk_pct = nil,
		third_party_wk_reset = nil,
		active_count = 0,
		active_title = nil,
		active_model = nil,
		active_context_tokens = nil,
	},
	urls = {
		open_webui = "http://127.0.0.1:8080",
		t3code = nil,
		agy_acp = nil,
	},
	busy = false,
	refreshing_usage = false,
}

local function publish()
	snapshot.busy = busy
	snapshot.refreshing_usage = usageInFlight
	noctalia.state.set(STATE_KEY, {
		summary_state = snapshot.summary_state,
		active_count = snapshot.active_count,
		services = snapshot.services,
		basalt = snapshot.basalt,
		gpu = snapshot.gpu,
		antigravity = snapshot.antigravity,
		urls = snapshot.urls,
		busy = snapshot.busy,
		refreshing_usage = snapshot.refreshing_usage,
	})
end

local refresh

local function triggerUsageRefresh(force)
	if usageInFlight then
		return
	end
	local now = noctalia.nowMs()
	if not force and lastUsageAttemptMs > 0 and (now - lastUsageAttemptMs) < USAGE_RETRY_COOLDOWN_MS then
		return
	end
	lastUsageAttemptMs = now
	usageInFlight = true
	publish()

	local started = noctalia.runAsync({ AI_CTL, "refresh-usage" }, function()
		usageInFlight = false
		publish()
		refresh()
	end)
	if not started then
		usageInFlight = false
		publish()
	end
end

refresh = function()
	if inFlight then
		return
	end
	inFlight = true

	local started = noctalia.runAsync({ AI_CTL, "status" }, function(res)
		inFlight = false
		if res and res.exitCode == 0 and type(res.stdout) == "string" and res.stdout ~= "" then
			local ok, decoded = pcall(function()
				return noctalia.json.decode(res.stdout)
			end)
			if ok and type(decoded) == "table" then
				snapshot.summary_state = decoded.summary_state or "idle"
				snapshot.active_count = tonumber(decoded.active_count) or 0
				if type(decoded.services) == "table" then
					snapshot.services = decoded.services
				end
				if type(decoded.basalt) == "table" then
					snapshot.basalt = decoded.basalt
				end
				if type(decoded.gpu) == "table" then
					snapshot.gpu = decoded.gpu
				end
				if type(decoded.antigravity) == "table" then
					snapshot.antigravity = decoded.antigravity
				end
				if type(decoded.urls) == "table" then
					snapshot.urls = decoded.urls
				end
				publish()

				if snapshot.antigravity and snapshot.antigravity.usage_stale == true then
					triggerUsageRefresh(false)
				end
				return
			end
		end
		publish()
	end)
	if not started then
		inFlight = false
	end
end

local function runControl(args)
	busy = true
	publish()
	local argv = { AI_CTL }
	for i = 1, #args do
		argv[#argv + 1] = args[i]
	end
	local started = noctalia.runAsync(argv, function()
		busy = false
		refresh()
	end)
	if not started then
		busy = false
		publish()
	end
end

local function handleAction(action)
	if type(action) ~= "string" or action == "" then
		return
	end
	if action == "refresh_usage" then
		triggerUsageRefresh(true)
		return
	end
	if action == "open_webui" then
		noctalia.runAsync({ AI_CTL, "open-webui" }, function() end)
		return
	end
	if busy then
		return
	end

	local preset = action:match("^preset:([a-z0-9_-]+)$")
	if preset then
		runControl({ "preset", preset })
		return
	end

	local toggleSlug = action:match("^toggle:([a-z0-9_]+)$")
	if toggleSlug then
		runControl({ "service", "toggle", toggleSlug })
		return
	end

	local restartSlug = action:match("^restart:([a-z0-9_]+)$")
	if restartSlug then
		runControl({ "service", "restart", restartSlug })
		return
	end
end

noctalia.state.watch("command", function(cmd)
	if type(cmd) ~= "table" then
		return
	end
	local nonce = tonumber(cmd.nonce) or 0
	if nonce <= lastNonce then
		return
	end
	lastNonce = nonce
	handleAction(cmd.action)
end)

noctalia.setUpdateInterval(2000)

function update()
	refresh()
end

function onIpc(event)
	handleAction(event)
end

publish()
refresh()
