--!nonstrict
-- Bar widget for local/ai-control:
--   idle:   dimmed sparkles icon ("on_surface_variant"), no text
--   web:    tertiary sparkles + "WebUI"
--   remote: tertiary sparkles + "Remote"
--   gpu:    primary sparkles + bold "AI · X.XG" (or "AI" when VRAM unavailable)
-- Uses Noctalia's native bar capsule (widget.ai_control.capsule = true) with no
-- inner pill and Material 3 semantic roles exclusively.

local STATE_KEY = "ai_control"
local PANEL_ID = "local/ai-control:panel"

local snap = noctalia.state.get(STATE_KEY) or {
	summary_state = "idle",
	active_count = 0,
	services = {},
	gpu = { state = "none" },
	antigravity = {},
}

local function formatTokens(n)
	local num = tonumber(n)
	if not num then
		return nil
	end
	if num >= 1000000 then
		return string.format("%.1fM ctx", num / 1000000)
	elseif num >= 1000 then
		return string.format("%dK ctx", math.floor(num / 1000 + 0.5))
	end
	return string.format("%d ctx", num)
end

local function formatGpuSummary(gpu)
	if type(gpu) ~= "table" or gpu.state == "none" then
		return "None"
	end
	if gpu.state == "d3cold" then
		return "D3cold (Suspended)"
	end
	local used = tonumber(gpu.vram_used_mib)
	local tot = tonumber(gpu.vram_total_mib)
	local temp = tonumber(gpu.temp_c)
	if used and tot then
		local base = string.format("%.1f / %.1f GB", used / 1024, tot / 1024)
		if temp then
			return string.format("%s · %d°C", base, temp)
		end
		return base
	end
	return "Active"
end

local function tooltipRows()
	local rows = {}
	local st = snap.summary_state or "idle"
	local svc = type(snap.services) == "table" and snap.services or {}
	local activeNames = {}
	local ordered = {
		{ "basalt", "Basalt" },
		{ "open_webui", "WebUI" },
		{ "ollama", "Ollama" },
		{ "t3code", "T3 Code" },
		{ "agy_acp", "ACP" },
		{ "agy_remote", "Remote" },
	}
	for i = 1, #ordered do
		if svc[ordered[i][1]] == "active" then
			activeNames[#activeNames + 1] = ordered[i][2]
		end
	end

	rows[#rows + 1] = {
		key = "AI Stack",
		value = (#activeNames > 0) and table.concat(activeNames, ", ") or "Idle",
	}
	rows[#rows + 1] = {
		key = "GPU",
		value = formatGpuSummary(snap.gpu),
	}

	local agy = type(snap.antigravity) == "table" and snap.antigravity or {}
	local g5 = tonumber(agy.gemini_5h_pct)
	local gwk = tonumber(agy.gemini_wk_pct)
	if g5 or gwk then
		local q = string.format(
			"%s (5h) · %s (wk)",
			g5 and (tostring(g5) .. "%") or "—",
			gwk and (tostring(gwk) .. "%") or "—"
		)
		rows[#rows + 1] = { key = "Gemini Quota", value = q }
	end

	local ctxStr = formatTokens(agy.active_context_tokens)
	if (tonumber(agy.active_count) or 0) > 0 then
		local title = type(agy.active_title) == "string" and agy.active_title or "Active session"
		if #title > 28 then
			title = title:sub(1, 27) .. "…"
		end
		rows[#rows + 1] = {
			key = "Antigravity",
			value = ctxStr and (title .. " · " .. ctxStr) or title,
		}
	end

	return rows
end

local function render()
	local st = snap.summary_state or "idle"
	local fgRole = "on_surface_variant"
	local labelText = nil
	local boldLabel = false

	if st == "gpu" then
		fgRole = "primary"
		boldLabel = true
		local gpu = type(snap.gpu) == "table" and snap.gpu or {}
		local used = tonumber(gpu.vram_used_mib)
		if used and used > 0 then
			labelText = string.format("AI · %.1fG", used / 1024)
		else
			labelText = "AI"
		end
	elseif st == "remote" then
		fgRole = "tertiary"
		labelText = "Remote"
	elseif st == "web" then
		fgRole = "tertiary"
		labelText = "WebUI"
	end

	local parts = {
		ui.glyph({
			key = st .. "-glyph",
			name = "sparkles",
			color = fgRole,
		}),
	}
	if labelText ~= nil then
		parts[#parts + 1] = ui.label({
			key = st .. "-label",
			text = labelText,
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
	noctalia.togglePanel(PANEL_ID)
end

function onRightClick()
	noctalia.togglePanel(PANEL_ID)
end

render()
