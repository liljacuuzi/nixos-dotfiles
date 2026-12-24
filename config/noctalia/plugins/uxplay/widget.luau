--!nonstrict
-- Bar widget for local/uxplay:
--   Idle (off):         dimmed tablet icon ("on_surface_variant"), no text
--   Waiting (on):       accent tablet icon + "iPad" ("tertiary")
--   Mirroring (active): highlighted tablet icon + bold "iPad" ("primary")
-- Uses Noctalia's native bar capsule (widget.uxplay.capsule = true) with no
-- inner pill so hover renders a single clean highlight without double borders,
-- and uses Material 3 semantic color roles exclusively for live theming.

local STATE_KEY = "uxplay"
local PANEL_ID = "local/uxplay:panel"

local snap = noctalia.state.get(STATE_KEY) or {
	state = "off",
	local_ip = "Offline",
	airplay_name = "nixos-laptop",
	target_width = 2560,
	target_height = 1600,
	target_fps = 60,
	audio_enabled = true,
}

local nonceCounter = 0

local function sendCommand(action)
	nonceCounter = nonceCounter + 1
	noctalia.state.set("command", {
		nonce = noctalia.nowMs() * 1000 + nonceCounter,
		action = action,
	})
end

local function tooltipRows()
	local rows = {}
	local st = snap.state or "off"

	if st == "mirroring" then
		local statusVal = (type(snap.client) == "string" and snap.client ~= "")
			and ("Mirroring (" .. snap.client .. ")")
			or "Mirroring"
		rows[#rows + 1] = { key = "Status", value = statusVal }
	elseif st == "waiting" then
		rows[#rows + 1] = { key = "Status", value = "Waiting for connection" }
	else
		rows[#rows + 1] = { key = "Status", value = "Off" }
	end

	rows[#rows + 1] = { key = "Local IP", value = tostring(snap.local_ip or "Offline") }

	local tw = tonumber(snap.target_width) or 2560
	local th = tonumber(snap.target_height) or 1600
	local tf = tonumber(snap.target_fps) or 60

	if st == "mirroring" then
		local w = tonumber(snap.width) or tw
		local h = tonumber(snap.height) or th
		local f = tonumber(snap.fps) or tf
		rows[#rows + 1] = { key = "Stream", value = string.format("%dx%d @ %d fps", w, h, f) }
	elseif st == "waiting" then
		rows[#rows + 1] = { key = "Stream", value = string.format("Target %dx%d @ %d fps", tw, th, tf) }
	end

	rows[#rows + 1] = { key = "AirPlay", value = tostring(snap.airplay_name or "nixos-laptop") }

	if type(snap.pin) == "string" and snap.pin ~= "" then
		rows[#rows + 1] = { key = "PIN", value = snap.pin }
	end

	return rows
end

local function render()
	local st = snap.state or "off"
	local fgRole = "on_surface_variant"
	local showLabel = false
	local boldLabel = false

	if st == "mirroring" then
		fgRole = "primary"
		showLabel = true
		boldLabel = true
	elseif st == "waiting" then
		fgRole = "tertiary"
		showLabel = true
	end

	-- Separate keys per state so retained nodes never keep stale color/weight props.
	local parts = {
		ui.glyph({
			key = st .. "-glyph",
			name = "device-tablet",
			color = fgRole,
		}),
	}
	if showLabel then
		parts[#parts + 1] = ui.label({
			key = st .. "-label",
			text = "iPad",
			color = fgRole,
			fontWeight = boldLabel and "bold" or nil,
		})
	end

	local container = barWidget.isVertical() and ui.column or ui.row
	barWidget.render(container({ key = st, gap = 5, align = "center" }, parts))
	barWidget.setTooltip(tooltipRows())
end

noctalia.state.watch(STATE_KEY, function(value)
	if type(value) == "table" then
		snap = value
		render()
	end
end)

function onClick()
	sendCommand("toggle")
end

function onRightClick()
	noctalia.togglePanel(PANEL_ID)
end

render()
