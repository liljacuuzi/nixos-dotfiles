-- Jekyll live-reload preview commands (:JekyllPreview, :JekyllStop, :JekyllStatus, :JekyllLogs)
-- Uses `bundle exec jekyll serve --livereload` so Minimal Mistakes, Liquid tags,
-- and _config.yml render identically to GitHub Pages and auto-reload on `:w`.

local job_id = nil
local server_root = nil
local server_port = 4000
local opened_browser = false
local log_lines = {}
local max_logs = 200

local function append_log(data)
    if not data then return end
    for _, line in ipairs(data) do
        if line ~= "" then
            table.insert(log_lines, line)
            if #log_lines > max_logs then
                table.remove(log_lines, 1)
            end
        end
    end
end

local function find_jekyll_root()
    local buf_path = vim.api.nvim_buf_get_name(0)
    local start_dir = (buf_path ~= "" and vim.fn.fnamemodify(buf_path, ":p:h")) or vim.fn.getcwd()
    local cfg = vim.fs.find("_config.yml", { path = start_dir, upward = true })[1]
    if cfg then
        return vim.fn.fnamemodify(cfg, ":h")
    end
    local fallback = vim.fn.expand("~/liljacuuzi.github.io")
    if vim.uv.fs_stat(fallback .. "/_config.yml") then
        return fallback
    end
    return nil
end

local function open_url(url)
    vim.fn.jobstart({ "firefox", url }, { detach = true })
end

local function stop_jekyll(silent)
    if job_id then
        vim.fn.jobstop(job_id)
        job_id = nil
        opened_browser = false
        if not silent then
            vim.notify("Jekyll preview stopped", vim.log.levels.INFO)
        end
    elseif not silent then
        vim.notify("Jekyll preview is not running", vim.log.levels.WARN)
    end
end

vim.api.nvim_create_user_command("JekyllPreview", function(opts)
    local port = tonumber(opts.args) or 4000
    if job_id then
        local url = ("http://127.0.0.1:%d/"):format(server_port)
        vim.notify("Jekyll preview already running at " .. url, vim.log.levels.INFO)
        open_url(url)
        return
    end

    local root = find_jekyll_root()
    if not root then
        vim.notify("No Jekyll site (_config.yml) found in current directory or ~/liljacuuzi.github.io", vim.log.levels.ERROR)
        return
    end

    server_root = root
    server_port = port
    opened_browser = false
    log_lines = {}

    vim.notify(("Starting Jekyll live-reload in %s (port %d)..."):format(root, port), vim.log.levels.INFO)

    local shim = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h") .. "/jekyll_taint_shim.rb"
    local existing_rubyopt = vim.env.RUBYOPT or ""
    local rubyopt = (existing_rubyopt ~= "" and (existing_rubyopt .. " ") or "") .. "-r" .. shim

    job_id = vim.fn.jobstart(
        { "bundle", "exec", "jekyll", "serve", "--livereload", "--port", tostring(port) },
        {
            cwd = root,
            env = { RUBYOPT = rubyopt },
            stdout_buffered = false,
            stderr_buffered = false,
            on_stdout = function(_, data)
                append_log(data)
                if not opened_browser and data then
                    for _, line in ipairs(data) do
                        local addr = line:match("Server address:%s*(https?://%S+)")
                        if addr then
                            opened_browser = true
                            vim.schedule(function()
                                vim.notify("Jekyll ready at " .. addr, vim.log.levels.INFO)
                                open_url(addr)
                            end)
                            break
                        end
                    end
                end
            end,
            on_stderr = function(_, data)
                append_log(data)
            end,
            on_exit = function(_, code)
                job_id = nil
                opened_browser = false
                if code ~= 0 and code ~= 143 then
                    vim.schedule(function()
                        vim.notify(("Jekyll exited with code %d — run :JekyllLogs for details"):format(code), vim.log.levels.ERROR)
                    end)
                end
            end,
        }
    )
end, { nargs = "?", desc = "Start Jekyll --livereload server and open browser (optional port)" })

vim.api.nvim_create_user_command("JekyllStop", function()
    stop_jekyll(false)
end, { desc = "Stop the running Jekyll preview server" })

vim.api.nvim_create_user_command("JekyllStatus", function()
    if job_id then
        vim.notify(("Jekyll running on http://127.0.0.1:%d/ (%s)"):format(server_port, server_root), vim.log.levels.INFO)
    else
        vim.notify("Jekyll preview is not running", vim.log.levels.INFO)
    end
end, { desc = "Show Jekyll preview server status" })

vim.api.nvim_create_user_command("JekyllLogs", function()
    vim.cmd("botright 12new")
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, #log_lines > 0 and log_lines or { "(no Jekyll logs yet)" })
end, { desc = "Show recent Jekyll preview server logs" })

vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("JekyllPreviewCleanup", { clear = true }),
    callback = function()
        stop_jekyll(true)
    end,
})
