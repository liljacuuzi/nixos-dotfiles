--!nonstrict
-- Attached quick-info & controls popover panel for local/uxplay.
-- Uses Material 3 semantic color roles so Noctalia's desktop-wide theming
-- applies seamlessly across wallpaper, light/dark, and OLED modes.

local STATE_KEY = "uxplay"
local PANEL_ID = "local/uxplay:panel"

local snap = noctalia.state.get(STATE_KEY) or {
	state = "off",
	local_ip = "Offline",
	airplay_name = "nixos-laptop",
	target_width = 2560,
	target_height = 1600,
	target_fps = 30,
	audio_enabled = true,
	busy = false,
}

local nonceCounter = 0

local function sendCommand(action)
	nonceCounter = nonceCounter + 1
	noctalia.state.set("command", {
		nonce = noctalia.nowMs() * 1000 + nonceCounter,
		action = action,
	})
end

local function infoRow(label, value, valueColor)
	return ui.row({ align = "center", gap = 8 }, {
		ui.label({ text = label, color = "on_surface_variant", width = 76, fontSize = 12 }),
		ui.label({
			text = tostring(value),
			color = valueColor or "on_surface",
			fontSize = 12,
			fontWeight = valueColor ~= nil and "bold" or nil,
		}),
	})
end

local function render()
	local st = snap.state or "off"
	local isOn = st ~= "off"
	local isBusy = snap.busy == true

	local statusText = "Off"
	local statusColor = "on_surface_variant"
	if st == "mirroring" then
		statusText = (type(snap.client) == "string" and snap.client ~= "")
			and ("Mirroring (" .. snap.client .. ")")
			or "Mirroring"
		statusColor = "primary"
	elseif st == "waiting" then
		statusText = "Waiting for connection"
		statusColor = "tertiary"
	end

	local tw = tonumber(snap.target_width) or 2560
	local th = tonumber(snap.target_height) or 1600
	local tf = tonumber(snap.target_fps) or 30
	local streamText = string.format("Target %dx%d @ %d fps", tw, th, tf)
	if st == "mirroring" then
		local w = tonumber(snap.width) or tw
		local h = tonumber(snap.height) or th
		local f = tonumber(snap.fps) or tf
		streamText = string.format("%dx%d @ %d fps", w, h, f)
	end

	local ipText = tostring(snap.local_ip or "Offline")
	local audioText = snap.audio_enabled == false and "Muted (Off)" or "PipeWire (On)"

	local rows = {
		ui.row({ align = "center", gap = 10 }, {
			ui.glyph({ name = "device-tablet", size = 20, color = isOn and "primary" or "on_surface_variant" }),
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = "UxPlay AirPlay", color = "on_surface", fontSize = 14, fontWeight = "bold" }),
				ui.label({ text = statusText, color = statusColor, fontSize = 11 }),
			}),
			ui.button({ glyph = "close", variant = "ghost", tooltip = "Close", onClick = "onCloseClicked" }),
		}),
	}

	if type(snap.pin) == "string" and snap.pin ~= "" then
		rows[#rows + 1] = ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "lock", size = 16, color = "primary" }),
			ui.label({
				text = "Pairing PIN: " .. snap.pin,
				color = "primary",
				fontSize = 14,
				fontWeight = "bold",
			}),
		})
	end

	rows[#rows + 1] = ui.column({ gap = 6 }, {
		infoRow("Local IP", ipText, nil),
		infoRow("Stream", streamText, st == "mirroring" and "primary" or nil),
		infoRow("AirPlay", tostring(snap.airplay_name or "nixos-laptop"), nil),
		infoRow("Audio", audioText, nil),
	})

	rows[#rows + 1] = ui.row({ gap = 8 }, {
		ui.button({
			text = isBusy and "Working..." or (isOn and "Stop Server" or "Start Server"),
			glyph = isOn and "player-stop" or "player-play",
			variant = isOn and "ghost" or "primary",
			enabled = not isBusy,
			onClick = "onToggleClicked",
		}),
		ui.button({
			text = "Restart",
			glyph = "refresh",
			variant = "ghost",
			enabled = isOn and not isBusy,
			onClick = "onRestartClicked",
		}),
	})

	rows[#rows + 1] = ui.row({ gap = 8 }, {
		ui.button({
			text = snap.audio_enabled == false and "Audio: Off" or "Audio: On",
			glyph = snap.audio_enabled == false and "volume-off" or "volume",
			variant = "ghost",
			enabled = not isBusy,
			onClick = "onAudioClicked",
		}),
		ui.button({
			text = "Copy IP",
			glyph = "copy",
			variant = "ghost",
			enabled = ipText ~= "Offline",
			onClick = "onCopyIpClicked",
		}),
	})

	panel.render(ui.column({ padding = 16, gap = 12, flexGrow = 1 }, rows))
end

noctalia.state.watch(STATE_KEY, function(value)
	if type(value) == "table" then
		snap = value
		render()
	end
end)

function onCloseClicked()
	noctalia.togglePanel(PANEL_ID)
end

function onToggleClicked()
	sendCommand("toggle")
end

function onRestartClicked()
	sendCommand("restart")
end

function onAudioClicked()
	sendCommand("toggle_audio")
end

function onCopyIpClicked()
	local ip = tostring(snap.local_ip or "")
	if ip ~= "" and ip ~= "Offline" then
		noctalia.copyToClipboard(ip, "text/plain")
	end
end

render()
