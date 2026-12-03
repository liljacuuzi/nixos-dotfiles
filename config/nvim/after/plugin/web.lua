-- HTML/Web editing & formatting plugins (managed declaratively in modules/neovim.nix)

-- Auto-close and auto-rename HTML/XML tags via Tree-sitter
require("nvim-ts-autotag").setup({
    opts = {
        enable_close = true,
        enable_rename = true,
        enable_close_on_slash = false,
    },
})

-- Auto-pair quotes, brackets, and parentheses + integrate with nvim-cmp
local npairs = require("nvim-autopairs")
npairs.setup({})

local ok_cmp, cmp = pcall(require, "cmp")
if ok_cmp then
    local cmp_autopairs = require("nvim-autopairs.completion.cmp")
    cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())
end

-- Formatting via conform.nvim + prettierd for web/markdown/yaml filetypes
-- (non-web filetypes continue using LSP formatting from plugin/lsp.lua)
local conform = require("conform")
conform.setup({
    formatters_by_ft = {
        html = { "prettierd" },
        css = { "prettierd" },
        scss = { "prettierd" },
        less = { "prettierd" },
        javascript = { "prettierd" },
        javascriptreact = { "prettierd" },
        typescript = { "prettierd" },
        typescriptreact = { "prettierd" },
        json = { "prettierd" },
        jsonc = { "prettierd" },
        markdown = { "prettierd" },
        yaml = { "prettierd" },
    },
    format_on_save = function(bufnr)
        local ft = vim.bo[bufnr].filetype
        if conform.formatters_by_ft[ft] then
            return { timeout_ms = 1000, lsp_format = "fallback" }
        end
    end,
})

vim.keymap.set({ "n", "x" }, "<F3>", function()
    conform.format({ async = true, lsp_format = "fallback" })
end, { desc = "Format buffer (conform / LSP fallback)" })
