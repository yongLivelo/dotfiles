return {
  {
    "folke/tokyonight.nvim",
    opts = {
      transparent = true,
      styles = {
        sidebars = "transparent",
        floats = "transparent",
      },
    },
  },
  {
    "gbprod/cutlass.nvim",
    opts = {
      cut_key = "x",
    },
  },
  {
    "gbprod/yanky.nvim",
    opts = {
      system_clipboard = {
        -- LazyVim defers unnamedplus until VeryLazy; pin "+" so yanky doesn't fall back to "*" (primary)
        clipboard_register = "+",
      },
    },
  },
  {
    "max397574/better-escape.nvim",
    opts = {
      mappings = {
        t = {
          j = {
            k = false,
          },
        },
      },
    },
  },
  {
    "mikavilpas/yazi.nvim",
    keys = {
      {
        "<leader>y",
        "<cmd>Yazi<cr>",
        mode = { "n", "v" },
        desc = "Open yazi at the current file",
      },
    },
  },
  {
    "folke/noice.nvim",
    enabled = false,
  },
  {
    "folke/snacks.nvim",
    opts = {
      image = {
        enabled = true,
      },
      lazygit = {
        configure = false,
      },
      picker = {
        sources = {
          files = { hidden = true },
          grep = { hidden = true },
          explore = { hidden = true },
          git_status = {
            confirm = function(picker, item)
              if not item then
                return
              end

              local ok, lib = pcall(require, "diffview.lib")
              local view = ok and lib.get_current_view() or nil

              if view and view.set_file then
                picker:close()

                local raw_path = item.cwd and item.file and (item.cwd .. "/" .. item.file)
                  or Snacks.picker.util.path(item)
                local target = vim.uv.fs_realpath(raw_path) or vim.fn.fnamemodify(raw_path, ":p")

                -- Traverse all file entries across working, staged, and conflicting sections
                local found
                if view.files and view.files.iter then
                  for _, file in view.files:iter() do
                    local fpath = vim.uv.fs_realpath(file.absolute_path) or vim.fn.fnamemodify(file.absolute_path, ":p")
                    if fpath == target then
                      found = file
                      break
                    end
                  end
                end

                if found then
                  if view.panel and view.panel.set_cur_file then
                    view.panel:set_cur_file(found)
                  end
                  view:set_file(found, true)
                else
                  vim.notify("File not found in current Diffview", vim.log.levels.WARN)
                end
                return
              end

              -- Default behavior outside Diffview: open the file buffer
              picker:action("jump")
            end,
          },
        },
      },
      dashboard = {
        preset = {
          pick = function(cmd, opts)
            return LazyVim.pick(cmd, opts)()
          end,
          header = [[
        ██╗      █████╗ ███████╗██╗   ██╗██╗   ██╗██╗███╗   ███╗          Z
        ██║     ██╔══██╗╚══███╔╝╚██╗ ██╔╝██║   ██║██║████╗ ████║      Z    
        ██║     ███████║  ███╔╝  ╚████╔╝ ██║   ██║██║██╔████╔██║   z       
        ██║     ██╔══██║ ███╔╝    ╚██╔╝  ╚██╗ ██╔╝██║██║╚██╔╝██║ z         
        ███████╗██║  ██║███████╗   ██║    ╚████╔╝ ██║██║ ╚═╝ ██║           
        ╚══════╝╚═╝  ╚═╝╚══════╝   ╚═╝     ╚═══╝  ╚═╝╚═╝     ╚═╝           
 ]],
        -- stylua: ignore
        ---@type snacks.dashboard.Item[]
        keys = {
          { icon = " ", key = "f", desc = "Find File", action = ":lua Snacks.dashboard.pick('files')" },
          { icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
          { icon = " ", key = "g", desc = "Find Text", action = ":lua Snacks.dashboard.pick('live_grep')" },
          { icon = " ", key = "r", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('oldfiles')" },
          { icon = " ", key = "c", desc = "Config", action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})" },
          { icon = " ", key = "s", desc = "Restore Session", section = "session" },
          { icon = " ", key = "x", desc = "Lazy Extras", action = ":LazyExtras" },
          { icon = "󰒲 ", key = "l", desc = "Lazy", action = ":Lazy" },
          { icon = " ", key = "C", desc = "Competitest", action = ":CompetiTest receive problem" },
          { icon = " ", key = "v", desc = "Leetcode", action = ":Leet" },
          { icon = "", key = "q", desc = "Quit", action = ":qa" },
        },
        },
      },
    },
  },
  {
    "christoomey/vim-tmux-navigator",
    cmd = {
      "TmuxNavigateLeft",
      "TmuxNavigateDown",
      "TmuxNavigateUp",
      "TmuxNavigateRight",
      "TmuxNavigatePrevious",
      "TmuxNavigatorProcessList",
    },
    keys = {
      { "<c-h>", "<cmd><C-U>TmuxNavigateLeft<cr>" },
      { "<c-j>", "<cmd><C-U>TmuxNavigateDown<cr>" },
      { "<c-k>", "<cmd><C-U>TmuxNavigateUp<cr>" },
      { "<c-l>", "<cmd><C-U>TmuxNavigateRight<cr>" },
      { "<c-\\>", "<cmd><C-U>TmuxNavigatePrevious<cr>" },
    },
  },
  {

    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        gdscript = { "gdscript-formatter" },
        sql = { "pg_format" },
      },
    },
  },
  {
    "kawre/leetcode.nvim",
    build = ":TSUpdate html",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
    },
    opts = {
      lang = "python3",
      plugins = {
        non_standalone = true,
      },
    },
  },
  {
    "xeluxee/competitest.nvim",
    dependencies = "MunifTanjim/nui.nvim",
    cmd = "CompetiTest",
    keys = {
      { "<leader>Crp", "<cmd>CompetiTest receive problem<cr>", desc = "Receive Problem" },
      { "<leader>Crc", "<cmd>CompetiTest receive contest<cr>", desc = "Receive Contest" },
      { "<leader>Ct", "<cmd>CompetiTest run<cr>", desc = "Run Testcases" },
    },
    opts = {
      received_problems_path = "$(HOME)/CompetitiveProgramming/$(JUDGE)/$(PROBLEM)/$(PROBLEM).$(FEXT)",
      received_contests_directory = "$(HOME)/CompetitiveProgramming/$(JUDGE)/$(CONTEST)",
      received_contests_problems_path = "$(PROBLEM)/$(PROBLEM).$(FEXT)",
    },
  },
  {
    "mason-org/mason.nvim",
    opts = {
      ensure_installed = {
        "gdscript-formatter",
        "gdtoolkit",
        "pgformatter",
        "postgres-language-server",
        "badness",
      },
    },
  },
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        vtsls = {
          settings = {
            typescript = {
              preferences = { importModuleSpecifier = "non-relative" },
            },
          },
        },
        gdscript = {},
      },
    },
  },
  {
    "nickjvandyke/opencode.nvim",
    config = function()
      vim.g.opencode_opts = {}

      -- Recommended/example keymaps
      vim.keymap.set({ "n", "x" }, "<C-o>", function()
        require("opencode").ask("@this: ")
      end, { desc = "Ask OpenCode…" })
      local select_opencode = function()
        require("opencode").select()
      end
      vim.keymap.set({ "n", "x" }, "<C-x>", select_opencode, { desc = "Select OpenCode…" })

      -- obsidian.nvim sets a buffer-local <C-x> (decrement/embed scroll); re-apply ours after it
      vim.api.nvim_create_autocmd("BufEnter", {
        callback = function(ev)
          vim.schedule(function()
            if vim.api.nvim_buf_is_valid(ev.buf) and vim.b[ev.buf].obsidian_buffer then
              vim.keymap.set("n", "<C-x>", select_opencode, { buffer = ev.buf, desc = "Select OpenCode…" })
            end
          end)
        end,
      })
      vim.keymap.set({ "n", "x" }, "go", function()
        return require("opencode").operator("@this")
      end, { desc = "Send range to OpenCode", expr = true })
      vim.keymap.set({ "n" }, "goo", function()
        return require("opencode").operator("@this") .. "_"
      end, { desc = "Send line to OpenCode", expr = true })
    end,
  },
  {
    "pwntester/octo.nvim",
    keys = {
      { "<leader>gC", "<cmd>Octo pr create<cr>", desc = "Create PR (Octo)" },
    },
  },
  {
    "obsidian-nvim/obsidian.nvim",
    version = "*", -- use latest release, remove to use latest commit
    lazy = false,
    ---@module 'obsidian'
    ---@type obsidian.config
    opts = {
      legacy_commands = false,
      ui = {
        enable = false,
      },
      workspaces = {
        {
          name = "personal",
          path = "~/vaults/personal/",
        },
      },
      checkbox = {
        order = { " ", "x" },
      },
    },
    keys = {
      { "<leader>on", "<cmd>Obsidian new<cr>", desc = "New Obsidian note" },
      { "<leader>oq", "<cmd>Obsidian quick_switch<cr>", desc = "Open Obsidian note" },
      { "<leader>os", "<cmd>Obsidian search<cr>", desc = "Search Obsidian vault" },
      { "<leader>ob", "<cmd>Obsidian backlinks<cr>", desc = "Show backlinks" },
    },
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = {
      pipe_table = {
        enabled = true,
        preset = "round", -- Options: "none", "round", "double", "heavy"
        style = "full", -- Draws top and bottom borders
      },
      checkbox = {
        enabled = true, -- Re-enables checkboxes if using LazyVim's markdown extra
      },
    },
  },

  {
    "stevearc/overseer.nvim",
    keys = {
      { "<leader>or", "<cmd>OverseerRun<cr>", desc = "Run task" },
      { "<leader>ol", "<cmd>OverseerRestartLast<cr>", desc = "Restart last task" },
    },
    -- LazyVim's overseer extra already calls overseer.setup(); only add the custom command here.
    init = function()
      vim.api.nvim_create_user_command("OverseerRestartLast", function()
        local overseer = require("overseer")
        -- default sort is newest first; finished-first would restart an older task
        local tasks = overseer.list_tasks()
        if vim.tbl_isempty(tasks) then
          vim.notify("No tasks found", vim.log.levels.WARN)
        else
          overseer.run_action(tasks[1], "restart")
        end
      end, {})
    end,
  },
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewFileHistory", "DiffviewClose", "DiffviewToggleFiles" },
    keys = {
      {
        "<leader>gH",
        function()
          vim.g._diffview_prev_tab = vim.api.nvim_get_current_tabpage()
          vim.cmd("DiffviewFileHistory %")
        end,
        desc = "File History (Diffview)",
      },
      {
        "<leader>gv",
        function()
          vim.g._diffview_prev_tab = vim.api.nvim_get_current_tabpage()
          vim.g._diffview_hide_panel = true
          vim.cmd("DiffviewOpen")
        end,
        desc = "Open Diffview (Hidden Panel)",
      },
    },
    opts = function()
      local function close_and_restore()
        if vim.t.diffview_view_initialized then
          vim.cmd("DiffviewClose")
        end
        local prev = vim.g._diffview_prev_tab
        if prev and vim.api.nvim_tabpage_is_valid(prev) then
          vim.api.nvim_set_current_tabpage(prev)
        end
        vim.g._diffview_prev_tab = nil
      end

      return {
        hooks = {
          view_opened = function(view)
            -- Hide the file panel cleanly once the view finishes opening
            if vim.g._diffview_hide_panel then
              vim.g._diffview_hide_panel = false
              vim.schedule(function()
                if view.panel and view.panel:is_open() then
                  view.panel:close()
                end
              end)
            end
          end,
          -- Only auto-close after files have actually been loaded once, then emptied
          view_post_layout = function(view)
            if not view.files then
              return
            end
            local count = view.files:len()
            if count > 0 then
              view._had_files = true
            elseif view._had_files and count == 0 then
              vim.schedule(close_and_restore)
            end
          end,
        },
        keymaps = {
          view = {
            { "n", "q", close_and_restore, { desc = "Close Diffview & Return" } },
          },
          file_panel = {
            { "n", "q", close_and_restore, { desc = "Close Diffview & Return" } },
          },
          file_history_panel = {
            { "n", "q", close_and_restore, { desc = "Close Diffview & Return" } },
          },
        },
      }
    end,
  },
}
