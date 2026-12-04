local arg1 = "obsidian"

--- 取文件的创建时间，格式与 frontmatter 一致（如 "2026-12-04 17:52:29"）。
--- Linux 上部分文件系统没有 birthtime，依次退回 mtime、当前时间。
---@param path obsidian.Path|string
---@return string
local function file_create_date(path)
    local stat = (vim.uv or vim.loop).fs_stat(tostring(path))
    local timestamp = 0
    if stat ~= nil then
        if stat.birthtime ~= nil and stat.birthtime.sec ~= 0 then
            timestamp = stat.birthtime.sec
        elseif stat.mtime ~= nil then
            timestamp = stat.mtime.sec
        end
    end
    if timestamp == 0 then
        timestamp = os.time()
    end
    return os.date("%Y-%m-%d %H:%M:%S", timestamp)
end

return {
    "obsidian-nvim/obsidian.nvim",
    version = "*",
    lazy = vim.fn.argv()[1] ~= arg1,
    event = {
        vim.g.obsidianPath and "BufReadPre " .. vim.g.obsidianPath .. "/*.md" or nil,
        vim.g.obsidianPath and "BufNewFile  " .. vim.g.obsidianPath .. "/*.md" or nil,
    },
    dependencies = {
        "nvim-lua/plenary.nvim",
        -- "saghen/blink.cmp",
        "nvim-telescope/telescope.nvim",
    },
    opts = {
        legacy_commands = false,
        workspaces = {
            {
                name = "main",
                path = vim.g.obsidianPath,
            },
        },
        -- completion = {
        --     nvim_cmp = false,
        --     blink = true,
        -- },
        log_level = vim.log.levels.INFO,
        daily_notes = {
            folder = "Diary",
            default_tags = { "日记" },
            -- template = "diary.md",
        },
        new_notes_location = "current_dir",
        ---@class obsidian.config.FrontmatterOpts
        frontmatter = {
            -- 目录级开关：Templates 下的模板文件不写入/更新 frontmatter。
            -- 参数是相对 vault 根目录的路径（如 "Templates/diary.md"），返回 false 表示不归插件管。
            enabled = function(fname)
                if fname == nil then
                    return true
                end
                return not vim.startswith(vim.fs.normalize(fname), "Templates/")
            end,
            --- 生成要写入的 frontmatter 属性；返回空表则保持原有内容不动。
            ---@param note obsidian.Note
            ---@return table<string, any>
            func = function(note)
                --- key已存在默认不覆盖
                --- 不属于格式化范围的key原样保留
                --- 格式化范围内的key不存在就写默认值

                local relpath = ""
                if note.path ~= nil then
                    -- 相对 vault 根目录的路径，用来区分不同文件夹；不在 vault 内时留空
                    local ok, relative = pcall(function()
                        return note.path:vault_relative_path { strict = true }
                    end)
                    relpath = ok and relative and vim.fs.normalize(relative) or ""
                end

                local filename = vim.fn.fnamemodify(tostring(note.path), ":t:r")
                local dirname = vim.fn.fnamemodify(tostring(note.path), ":p:h:t")

                -- 已存在的属性先整体保留，实现「默认已存在就不 Override」
                local properties = vim.deepcopy(note.metadata or {})

                -- <vault>/skills：ensure name/description,不存在时用dirname为默认
                if relpath == "skills" or vim.startswith(relpath, "skills/") then
                    properties.name = properties.name or dirname

                    properties.description = properties.description or dirname
                else
                    -- 普通笔记：title/create_date 已存在就保留，modify_date 每次保存都刷新
                    properties.title = properties.title or filename
                    properties.create_date = properties.create_date or file_create_date(note.path)
                    properties.modify_date = os.date("%Y-%m-%d %H:%M:%S")
                end

                -- aliases 为空时不写；tags 为空时写成裸的 `tags:`（null）
                if #properties.tags == 0 then
                    properties.tags = vim.NIL
                end
                if #properties.aliases == 0 then
                    properties.aliases = nil
                end
                return properties
            end,
            sort = {
                "title",
                "name",
                "description",
                "create_date",
                "modify_date",
                "tags",
            },
        },
        picker = {
            name = "telescope.nvim",
            -- Optional, configure key mappings for the picker. These are the defaults.
            -- Not all pickers support all mappings.
            note_mappings = {
                -- Create a new note from your query.
                new = "<C-x>",
                -- Insert a link to the selected note.
                insert_link = "<C-l>",
            },
            tag_mappings = {
                -- Add tag(s) to current note.
                tag_note = "<C-x>",
                -- Insert a tag at the current location.
                insert_tag = "<C-l>",
            },
        },
        search = { max_lines = 1000, sort_by = "modified", sort_reversed = true },
        ---@type "current"|"vsplit"|"hsplit"
        open_notes_in = "current",
        ui = {
            enable = false,
            update_debounce = 200,
            max_file_length = 5000,
            checkbox = {
                order = { " ", "x", ">", "~", "!" },
            },
        },
        attachments = {
            folder = "assets",
        },
    },
    config = function(_, opts)
        require("obsidian").setup(opts)
        ---@type fun(templateName:string):string[]
        local function loadTemplates(templateName)
            local templateFilePath =
                vim.fs.joinpath(vim.g.obsidianPath, "/Templates", templateName .. ".lua")
            if vim.fn.filereadable(templateFilePath) == 0 then
                return {}
            end
            local ok, content = pcall(
                loadfile(templateFilePath) or function() end,
                vim.g.obsidianPath,
                "Templates",
                "Templates/scripts"
            )
            if ok and type(content) == "string" then
                return vim.split(content, "\n")
            end
            return {}
        end

        -- --https://github.com/epwalsh/obsidian.nvim/issues/669  (无法跳转中文标题)
        -- require("obsidian.util").ANCHOR_LINK_PATTERN = "#[%w%d\u{4e00}-\u{9fff}][^#]*"
        -- local Patterns = require("obsidian.search").Patterns
        -- Patterns.TagCharsOptional = "[A-Za-z\u{4e00}-\u{9fff}0-9_/-]*"
        -- Patterns.TagCharsRequired =
        --     "[A-Za-z\u{4e00}-\u{9fff}]+[A-Za-z\u{4e00}-\u{9fff}0-9_/-]*[A-Za-z\u{4e00}-\u{9fff}0-9]+"
        -- Patterns.Tag =
        --     "#[A-Za-z\u{4e00}-\u{9fff}]+[A-Za-z\u{4e00}-\u{9fff}0-9_/-]*[A-Za-z\u{4e00}-\u{9fff}0-9]+"
        if vim.fn.argv()[1] == arg1 then
            vim.schedule(function()
                local bufnr = vim.fn.bufnr("obsidian")
                local buf_exists = bufnr and bufnr ~= -1
                if buf_exists then
                    vim.api.nvim_buf_delete(bufnr, { force = true })
                end
                vim.cmd.cd(vim.g.obsidianPath)
                local diary_file = vim.g.obsidianPath .. "/Diary/" .. os.date("%Y-%m-%d") .. ".md"
                -- 打开今日日记文件(Dairy/YYYY-MM-DD.md)
                vim.cmd.edit(diary_file)
                -- 不存在则创建并保存
                if vim.fn.filereadable(diary_file) == 0 then
                    vim.api.nvim_buf_set_lines(0, 0, -1, false, loadTemplates("diary"))
                    vim.cmd.write()
                end
                vim.keymap.set("n", "<localleader>", "<cmd>Obsidian<cr>")
            end)
        end
    end,
}
