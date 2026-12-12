return {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = "markdown",
    dependencies = {
        "nvim-treesitter/nvim-treesitter",
        "nvim-tree/nvim-web-devicons",
    },
    keys = {
        { "<leader>mp", "<cmd>RenderMarkdown buf_toggle<cr>", ft = "markdown", desc = "Toggle Markdown preview" },
    },
    opts = {
        enabled = false,
        anti_conceal = { enabled = false },
        heading = {
            icons = {},
            width = "block",
            left_pad = 1,
            right_pad = 1,
        },
        code = { width = "block", left_pad = 1, right_pad = 1 },
        pipe_table = { preset = "round", cell = "trimmed", wrap = true },
        sign = { enabled = false },
        win_options = {
            concealcursor = { default = vim.go.concealcursor, rendered = "nc" },
            wrap = { default = vim.go.wrap, rendered = true },
            linebreak = { default = vim.go.linebreak, rendered = true },
        },
    },
}
