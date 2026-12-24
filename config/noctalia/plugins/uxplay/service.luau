--!nonstrict
-- Background service for local/uxplay: polls uxplay.service, status.json,
-- local LAN IP, and audio-disabled flag, then publishes normalized state to
-- noctalia.state ("uxplay") and handles commands from widget/panel/IPC.

local STATE_KEY = "uxplay"
local DEFAULT_AIRPLAY_NAME = "nixos-laptop"
local DEFAULT_TARGET_W = 1920
local DEFAULT_TARGET_H = 1080
local DEFAULT_TARGET_FPS = 60

local runtimeDir = nil
local configDir = nil
local busy = false
local lastNonce = 0
local inFlight = false

local snapshot = {
	state = "off",
	local_ip = "Offline",
	airplay_name = DEFAULT_AIRPLAY_NAME,
	client = nil,
	width = nil,
	height = nil,
	fps = nil,
	target_width = DEFAULT_TARGET_W,
	target_height = DEFAULT_TARGET_H,
	target_fps = DEFAULT_TARGET_FPS,
	audio_enabled = true,
	pin = nil,
	busy = false,
}

local function trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function publish()
	snapshot.busy = busy
	noctalia.state.set(STATE_KEY, {
		state = snapshot.state,
		local_ip = snapshot.local_ip,
		airplay_name = snapshot.airplay_name,
		client = snapshot.client,
		width = snapshot.width,
		height = snapshot.height,
		fps = snapshot.fps,
		target_width = snapshot.target_width,
		target_height = snapshot.target_height,
		target_fps = snapshot.target_fps,
		audio_enabled = snapshot.audio_enabled,
		pin = snapshot.pin,
		busy = snapshot.busy,
	})
end

local function readAudioEnabled()
	if not configDir then
		return true
	end
	local content = noctalia.readFile(configDir .. "/uxplay/audio-disabled")
	return content == nil
end

local function readStatusJson()
	if not runtimeDir then
		return nil
	end
	local raw = noctalia.readFile(runtimeDir .. "/uxplay/status.json")
	if not raw or trim(raw) == "" then
		return nil
	end
	local ok, decoded = pcall(function()
		return noctalia.json.decode(raw)
	end)
	if ok and type(decoded) == "table" then
		return decoded
	end
	return nil
end

local function parseLocalIp(output)
	local ip = tostring(output or ""):match("src%s+([%d%.]+)")
	if ip and ip ~= "" then
		return ip
	end
	return "Offline"
end

local function refresh()
	if inFlight or not runtimeDir then
		return
	end
	inFlight = true

	local startedSvc = noctalia.runAsync({ "systemctl", "--user", "is-active", "uxplay.service" }, function(svcRes)
		local isActive = svcRes and trim(svcRes.stdout) == "active"

		local startedIp = noctalia.runAsync({ "ip", "-4", "route", "get", "1.1.1.1" }, function(ipRes)
			inFlight = false

			local ip = "Offline"
			if ipRes and ipRes.exitCode == 0 then
				ip = parseLocalIp(ipRes.stdout)
			end
			snapshot.local_ip = ip
			snapshot.audio_enabled = readAudioEnabled()

			if not isActive then
				snapshot.state = "off"
				snapshot.client = nil
				snapshot.width = nil
				snapshot.height = nil
				snapshot.fps = nil
				snapshot.pin = nil
				snapshot.target_width = DEFAULT_TARGET_W
				snapshot.target_height = DEFAULT_TARGET_H
				snapshot.target_fps = DEFAULT_TARGET_FPS
				publish()
				return
			end

			local data = readStatusJson()
			if data then
				local st = data.state
				if st == "mirroring" then
					snapshot.state = "mirroring"
				else
					snapshot.state = "waiting"
				end
				snapshot.airplay_name = (type(data.airplay_name) == "string" and data.airplay_name ~= "")
					and data.airplay_name
					or DEFAULT_AIRPLAY_NAME
				snapshot.client = (type(data.client) == "string" and data.client ~= "") and data.client or nil
				snapshot.width = tonumber(data.width)
				snapshot.height = tonumber(data.height)
				snapshot.fps = tonumber(data.fps)
				snapshot.target_width = tonumber(data.target_width) or DEFAULT_TARGET_W
				snapshot.target_height = tonumber(data.target_height) or DEFAULT_TARGET_H
				snapshot.target_fps = tonumber(data.target_fps) or DEFAULT_TARGET_FPS
				if type(data.audio_enabled) == "boolean" then
					snapshot.audio_enabled = data.audio_enabled
				end
				snapshot.pin = (type(data.pin) == "string" and data.pin ~= "") and data.pin or nil
			else
				snapshot.state = "waiting"
				snapshot.client = nil
				snapshot.width = nil
				snapshot.height = nil
				snapshot.fps = nil
				snapshot.pin = nil
			end

			publish()
		end)
		if not startedIp then
			inFlight = false
		end
	end)
	if not startedSvc then
		inFlight = false
	end
end

local function runSystemctl(verb)
	busy = true
	publish()
	local started = noctalia.runAsync({ "systemctl", "--user", verb, "uxplay.service" }, function()
		busy = false
		refresh()
	end)
	if not started then
		busy = false
		publish()
	end
end

local function toggleAudio()
	if not configDir then
		return
	end
	busy = true
	publish()
	local flagDir = configDir .. "/uxplay"
	local flagPath = flagDir .. "/audio-disabled"
	local currentlyEnabled = readAudioEnabled()

	local finishToggle = function()
		if snapshot.state ~= "off" then
			local startedRestart = noctalia.runAsync({ "systemctl", "--user", "restart", "uxplay.service" }, function()
				busy = false
				refresh()
			end)
			if not startedRestart then
				busy = false
				publish()
			end
		else
			busy = false
			refresh()
		end
	end

	if currentlyEnabled then
		local startedMkdir = noctalia.runAsync({ "mkdir", "-p", flagDir }, function()
			noctalia.writeFile(flagPath, "1\n")
			finishToggle()
		end)
		if not startedMkdir then
			busy = false
			publish()
		end
	else
		local startedRm = noctalia.runAsync({ "rm", "-f", flagPath }, function()
			finishToggle()
		end)
		if not startedRm then
			busy = false
			publish()
		end
	end
end

local function handleAction(action)
	if busy then
		return
	end
	if action == "toggle" then
		if snapshot.state == "off" then
			runSystemctl("start")
		else
			runSystemctl("stop")
		end
	elseif action == "start" then
		runSystemctl("start")
	elseif action == "stop" then
		runSystemctl("stop")
	elseif action == "restart" then
		runSystemctl("restart")
	elseif action == "toggle_audio" then
		toggleAudio()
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

local function initPaths()
	local startedInit = noctalia.runAsync({
		"sh",
		"-c",
		'printf "%s\n%s\n%s\n" "${XDG_RUNTIME_DIR:-/tmp}" "${XDG_CONFIG_HOME:-$HOME/.config}" "$(hostname 2>/dev/null || echo nixos-laptop)"',
	}, function(res)
		if res and res.exitCode == 0 and type(res.stdout) == "string" then
			local lines = {}
			for line in res.stdout:gmatch("[^\r\n]+") do
				lines[#lines + 1] = line
			end
			runtimeDir = lines[1] or "/tmp"
			configDir = lines[2] or ""
			if lines[3] and lines[3] ~= "" then
				DEFAULT_AIRPLAY_NAME = lines[3]
				snapshot.airplay_name = lines[3]
			end
		else
			runtimeDir = "/tmp"
			configDir = ""
		end
		refresh()
	end)
	if not startedInit then
		runtimeDir = "/tmp"
		configDir = ""
	end
end

noctalia.setUpdateInterval(2000)

function update()
	refresh()
end

function onIpc(event)
	handleAction(event)
end

publish()
initPaths()
