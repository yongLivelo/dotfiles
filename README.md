# Setup

Machine rebuild guide for EndeavourOS.

## How my projects fit together

Three projects of mine are part of this setup. Each has its own repo, and each README says what it needs.

| Project | What it is | Works with |
| --- | --- | --- |
| [codecompanion-agents.nvim](https://github.com/yongLivelo/codecompanion-agents.nvim) | AI agent chats in Neovim | works on its own; workmux optional |
| [agent-console](https://github.com/yongLivelo/agent-console) | those chats, the agent CLIs and tmux on the phone | needs tmux and Tailscale; its Sessions list needs codecompanion-agents.nvim |
| lockout (private for now) | site and app blocker for Android and Linux | works on its own; its Android app can open agent-console |

## 1. OS Installation

Install EndeavourOS (Titan Nova) with graphical defaults. Set timezone and sync clock:

```bash
sudo timedatectl set-timezone Asia/Manila
sudo timedatectl set-ntp true
timedatectl  # verify NTP service: active
```

## 2. Packages

### Official Repos (`pacman`)

```bash
# Desktop, terminal, shell & essentials
sudo pacman -Syu niri xwayland-satellite xdg-desktop-portal-gnome \
  xdg-desktop-portal-gtk noctalia kitty neovim tmux opencode openai-codex \
  steam zoxide eza fzf fd git fish btop ncdu trash-cli yazi stow docker kwallet bluez bluez-utils openssh

# Development & tools (stylua and shellcheck are used by the pre-commit hook)
sudo pacman -S base-devel pacman-contrib github-cli lazygit keychain \
  nodejs npm go rust zig clang jdk-openjdk uv dbeaver mariadb zed unzip zip\
  texlive cairo pango python-matplotlib tk stylua shellcheck jq

# Media, fonts & desktop apps
# ttf-jetbrains-mono-nerd supplies the Nerd Font icons used by the fish prompt
# and LazyVim; the plain package is what kitty's font family resolves to.
sudo pacman -S ttf-jetbrains-mono ttf-jetbrains-mono-nerd noto-fonts noto-fonts-cjk noto-fonts-emoji \
  mpv ffmpeg imagemagick easyeffects kdenlive audacity obs-studio haruna cava rnote \
  handbrake handbrake-cli \
  imv gwenview zathura zathura-pdf-mupdf okular wl-clipboard wtype wl-clip-persist wl-mirror satty grim slurp\
  firefox firefoxpwa telegram-desktop discord libreoffice-fresh godot
```

### Docker

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker $USER  # log out and back in to apply
```

### Bluetooth

```bash
sudo systemctl enable --now bluetooth
```

### SSH server

Only your own account may log in; sshd lets every account with a password in by default, the `user` one from KDE Plasma below included.

```bash
echo "AllowUsers $USER" | sudo tee /etc/ssh/sshd_config.d/10-allow.conf
sudo systemctl enable sshd.service
sudo systemctl restart sshd.service  # restart: a running sshd doesn't reread its config
```

### Tailscale

```bash
sudo pacman -S tailscale
sudo systemctl enable --now tailscaled
sudo tailscale up   # prints a login URL
tailscale ip -4     # this machine's Tailscale IPv4
```

### KDE Connect

EndeavourOS's firewalld blocks KDE Connect by default, so phones never show up until its ports are opened:

```bash
sudo pacman -S kdeconnect
sudo firewall-cmd --permanent --zone=public --add-service=kdeconnect
sudo firewall-cmd --reload
```

Then pair from the phone, on the same network.

Remote input (the phone as mouse and keyboard) needs `xdg-desktop-portal-luminous` (AUR, below): niri lacks the API the GNOME portal uses for it, so `.config/xdg-desktop-portal/niri-portals.conf` sends only RemoteDesktop to luminous.

### AUR (`yay`)

```bash
yay -S google-chrome sesh-bin python-pywalfox claude-code antigravity-cli zoom xdg-desktop-portal-termfilechooser xdg-desktop-portal-luminous peaclock xytz-bin voxtype-bin
```

### Standalone Installers

```bash
# oh-my-posh (theme in ~/.config/fish/theme.json)
curl -s https://ohmyposh.dev/install.sh | bash -s

# workmux (run `workmux setup` only after stow, see §5 "AI agents")
curl -fsSL https://raw.githubusercontent.com/raine/workmux/main/scripts/install.sh | bash

# ACP adapters so Neovim (CodeCompanion) can drive Claude Code and Codex; user prefix, no sudo
npm i -g --prefix ~/.local @agentclientprotocol/claude-agent-acp @agentclientprotocol/codex-acp
```

The AI agents' skills, plugins and hooks are set up after stow: see §5 "AI agents".

## 3. Dotfiles (stow)

Repo root mirrors `$HOME`. Symlink all configs:

```bash
git clone https://github.com/yongLivelo/dotfiles.git ~/dotfiles  # HTTPS: no SSH key yet, §5 "Git & GitHub" switches to SSH
cd ~/dotfiles
git config core.hooksPath .githooks
stow --no-folding .           # --restow to refresh, --delete to undo
```

`--no-folding` links files, never a whole directory: without it, a fresh home gets `~/.local` as one symlink into the repo, and every program that writes there (Neovim plugins, the installers below) writes into git.

`.stow-local-ignore` keeps `others/`, `tests/` and `.githooks/` out of `$HOME`. `others/` (wallpapers, Vimium C settings export with its Tokyo Night theme) is tracked but not stowed; configs point at `~/dotfiles/others/` directly.

## 4. Shell & Terminal

### Fish

Set fish as login shell:

```bash
chsh -s /usr/bin/fish
```

Plugins (`fisher`, `nvm.fish`) are vendored in `.config/fish/` so a fresh stow gives a working shell offline; `fisher update` writes through the symlink, so it edits tracked files (commit the result). The prompt and aliases are configured in `.config/fish/`. In all vi modes, `Ctrl-Y` runs `y` (yazi, auto-cd on exit) and `Ctrl-Z` runs zoxide's interactive `cdi` picker; both repaint the prompt afterwards.

### Tmux

Install plugins (`C-a I` after cloning):

```bash
git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
```

`extended-keys on` is set so modified keys (e.g. `Ctrl-Shift-C`) reach Neovim intact, and `allow-passthrough on` lets Kitty images through; in tmux `C-a E` opens the pane's full scrollback in a Neovim popup with its colors (baleia.nvim) and whole, searchable lines (`q` closes), `C-a w` opens the workmux menu and `C-a C-t` toggles the workmux sidebar (`C-a C-s` is tmux-resurrect's save; the dashboard is `C-a w d`). In Neovim `Ctrl-C` (normal mode) quits, `Ctrl-Alt-C` closes the window (`:q`, refuses on unsaved changes), `Ctrl-Shift-C` saves and quits, and `<leader>ay` (normal/visual) yanks `@relative/path#Lstart-Lend` to the system clipboard.

### GUI-launched terminals

`.config/environment.d/terminal.conf` sets `TERMINAL=kitty` explicitly so Noctalia opens `.desktop` entries with `Terminal=true` (e.g. the system Neovim entry) in kitty without relying on auto-detection. Log out and back in after changing it. The yazi file picker likewise uses `$TERMINAL` (falling back to kitty) via `.config/xdg-desktop-portal-termfilechooser/config`. `.local/share/applications/cava.desktop` and `peaclock.desktop` launch those terminal apps in Kitty.

## 5. App Setup

### AI agents: OpenCode, Claude Code, Antigravity (`agy`) & Codex

On a new machine, after stow (§3), run these once and in this order, in `bash` (type `bash` first: fish can't run the `for` loop in step 4). Stow alone already gives every agent your own skills (`/push`, `socratic-tutor`, `nvim-subagents` in `~/.agents/skills`; `nvim-subagents` makes an orchestrating agent dispatch tasks as Neovim CodeCompanion chats in workmux worktrees, through Agent Console (`~/Projects/agent-console`)'s API), the global rules, keybindings, themes, notification hooks (all four alert through `agent-notify`; OpenCode through its tracked `plugins/agent-notify` TUI plugin) and the list of plugins to enable; these steps add what is not in the repo. Nothing is linked automatically after that: rerun `agent-skills-link` whenever you add or remove a skill. All four get the same MCP servers (Context7, Playwright with your installed Chrome, Photopea, DaVinci Resolve); OpenCode, agy and Codex read them from the repo; Claude, Resolve's Python env and the Photopea service need step 5.

```bash
# 1. log in to each agent
opencode auth login; claude; agy; codex login

# 2. third-party skills into ~/.agents/skills (not tracked here), then link every skill for Claude
#    and agy, which only read their own folders (OpenCode and Codex read ~/.agents/skills directly)
npm i -g --prefix ~/.local ui-ux-pro-max-cli
(cd ~ && uipro init --ai universal --global)  # UI/UX Pro Max; rerun with --force to update
git clone --depth 1 https://github.com/mattpocock/skills /tmp/mattpocock-skills
cp -r /tmp/mattpocock-skills/skills/{engineering,productivity}/*/ ~/.agents/skills/ && rm -rf /tmp/mattpocock-skills
agent-skills-link

# 3. fetch superpowers and ponytail (the stowed configs only enable them; OpenCode installs its
#    npm plugins from opencode.jsonc on first start, which takes about a minute, so nothing to run for it)
claude plugin marketplace add DietrichGebert/ponytail
claude plugin install superpowers@claude-plugins-official
claude plugin install ponytail@ponytail
codex plugin marketplace add DietrichGebert/ponytail && codex plugin add ponytail@ponytail
codex plugin marketplace add obra/superpowers && codex plugin add superpowers@superpowers-dev
agy plugin install https://github.com/obra/superpowers
agy plugin install https://github.com/DietrichGebert/ponytail
# then open Codex, type /hooks once and trust ponytail's two hooks

# 4. workmux hooks (it rewrites .claude/settings.json and .gemini/config/hooks.json through the
#    stow links): check the diff and keep the agent-notify entries (agents inside Neovim are muted by
#    codecompanion-agents.nvim's workmux shim, so workmux's own hooks can stay as written); Codex's go to
#    ~/.codex/hooks.json (untracked): open Codex, type /hooks and trust them too
workmux setup
git -C ~/dotfiles diff
#    it installs its skills only for Claude and OpenCode: move them to ~/.agents/skills so all four
#    get them (use the skill names its setup printed)
for s in coordinator merge open-pr rebase workmux worktree; do
  mv ~/.claude/skills/$s ~/.agents/skills/ && rm -rf ~/.config/opencode/skills/$s
done
agent-skills-link

# 5. MCP: Resolve's Python env in ~/.local/share/davinci-resolve-mcp (writes no agent configs),
#    then the servers for Claude, which keeps them in ~/.claude.json (not in the repo)
#    (Playwright MCP is pinned to one version in all four configs; bump it in all four on purpose)
#    Before Resolve is installed, setup ends with "Setup incomplete": fine, the server works once it is.
#    Any `npx davinci-resolve-mcp` command, even --help, first updates an older install to the newest version
npx davinci-resolve-mcp setup --clients manual --update-policy never
#    Photopea: one server for all four agents and the Photopea window, run by a user service
npm install --prefix ~/.local/share/photopea-mcp photopea-mcp-server@0.2.1
systemctl --user daemon-reload && systemctl --user enable --now photopea
claude mcp add -s user -t http context7 https://mcp.context7.com/mcp
claude mcp add -s user playwright -- npx -y @playwright/mcp@0.0.86
claude mcp add -s user -t http photopea http://127.0.0.1:4118/mcp
claude mcp add -s user davinci-resolve -e RESOLVE_SCRIPT_API=/opt/resolve/Developer/Scripting \
  -e RESOLVE_SCRIPT_LIB=/opt/resolve/libs/Fusion/fusionscript.so -e PYTHONPATH=/opt/resolve/Developer/Scripting/Modules \
  -- sh -c 'exec "$HOME/.local/share/davinci-resolve-mcp/venv/bin/python" "$HOME/.local/share/davinci-resolve-mcp/src/server.py"'

# 6. check: each lists context7, playwright, photopea and davinci-resolve (OpenCode says "No MCP servers
#    configured" the first time, while it starts them: run it again); in agy, type /mcp
cd ~/dotfiles && claude mcp list; codex mcp list; opencode mcp list
#    and each lists superpowers and ponytail
claude plugin list; codex plugin list | grep installed; opencode plugin list; agy plugin list
```

If Claude loses its MCP servers (`~/.claude.json` was reset or recreated), run the four `claude mcp add` commands of step 5 again and restart Claude.

Then:

1. All four follow the same global rules (`.agents/AGENTS.md`, linked as each agent's global rules file: never commit or push unless you ask, no AI co-author lines, check work the way you use it, parallel work in its own worktree) and have the same skills (your own and mattpocock/UI-UX Pro Max from `~/.agents/skills`, superpowers and ponytail as plugins), open `$EDITOR` with `Ctrl-E`, scroll half a page with `Ctrl-Alt-U`/`Ctrl-Alt-D` (Neovim too), use Tokyo Night, and send a desktop notification when a turn finishes or needs input (see "AI agents" in `AGENTS.md` for where each setting lives).
2. In Neovim, CodeCompanion chats with any of them over ACP: `<leader>ac` toggles the chat, `<leader>ah` picks the agent, `<leader>aa` (visual) adds the selection, `<leader>as` opens the session picker: every agent's sessions here (including ones started in the agent's own TUI), the open chat first; type to filter, `<CR>` opens the one under the cursor, `<Tab>` selects several for `<C-x>` (close) and `<C-d>` (delete). One chat per Neovim: a new chat (`<leader>an`, `<leader>ah`, the picker, Agent Console) replaces the open one, whose session stays with its agent for `<leader>as` to reopen; it's refused with a warning while that chat is working, still loading, or holds an unsent prompt. Parallel work goes in a workmux worktree (§5 "Daily workflow"). You type in a prompt split under the read-only chat: `/` completes the agent's commands and skills, `@` files and folders (a folder sends every file in it), `<C-p>`/`<C-n>` recall prompts (or jump between answers in the history), `<leader>af` finds a prompt, `Esc` `Esc` stops the agent, and permission requests and multiple-choice questions open as popups. `<leader>az` zooms the chat and prompt to the whole screen (the dashboard's `a` opens the chat zoomed). The chat and its unsent prompt come back with LazyVim's session (or the first `<leader>ac`), loading in the background, even after the terminal was closed; when an agent hits its usage limit in a chat, "continue" goes out by itself a minute after the reset it names (Claude, Codex), or every 30 min when it names none (agy), unless you write in that chat first; outside Neovim only Claude does this itself (`autoContinueAtUsageLimit` in `.claude/settings.json`), the Codex and agy TUIs have no such setting; lualine shows the agent, session and the folder the agent works in. Claude chats also show in `claude --resume` (Neovim sets `CLAUDE_CODE_ENTRYPOINT=nvim-acp`; Claude hides sessions marked as SDK ones). Neovim sends the desktop alerts for its agents (when unfocused) and sets the workmux window status, so its chats show in the workmux sidebar. Most of this comes from my plugin [codecompanion-agents.nvim](https://github.com/yongLivelo/codecompanion-agents.nvim), which lazy.nvim installs; its README has the details and its tests.
3. agy replaces its stowed `settings.json` symlink when you change a setting such as the model; copy the change into the repo, delete the live file and restow. Codex and Claude write through their symlinks, so their changes just appear as repo diffs.

### Daily workflow

One tool per level, and agents are Neovim chats (a CLI only for what a chat can't do):

| Level              | Tool                                                                     | Key                                        |
| ------------------ | ------------------------------------------------------------------------ | ------------------------------------------ |
| Project            | tmux session (sesh)                                                      | `C-a C-a`                                  |
| Task               | workmux worktree window (Neovim with only its chat, zoomed)              | `C-a w a`                                  |
| Conversation       | CodeCompanion chat                                                       | `<leader>ac` / `<leader>an` / `<leader>ah` |
| Away from the desk | Agent Console (`~/Projects/agent-console`), the same agents on the phone | phone                                      |

1. `C-a C-a`, pick the project: sesh opens `console` and `editor`, Neovim restores its chats.
2. Small things (a question, a quick fix I review right away): `<leader>ac` in `editor`, on the main branch.
3. Anything longer than a few minutes or touching many files: `C-a w a <name>`, type the prompt in the new window's chat, go back to my own work. Long work never runs in the window I'm coding in.
4. Watch with the sidebar (`C-a C-t`) and alerts, not by checking windows.
5. Done: review the diff in that window (`<leader>az` leaves the zoom, `C-a "` opens a shell under it for `lazygit` or tests), then `C-a w m` to merge or `C-a w r` to throw it away.
6. Three or more tasks at once: ask the main chat to split them up (`coordinator` with `nvim-subagents` makes the worktrees and chats); I answer their popups and review the merges.

Agent Console: at the desk, ignore it. Before leaving, start the long tasks (step 3 or 6); on the phone, answer "needs you" cards and queue follow-ups. A new idea while away: Sessions → Open project → New → Neovim chat, and it's waiting in that project's Neovim when I'm back. Don't start CLI agents from the phone.

### Yazi

The plugins `action-history.yazi`, `sys-clipboard.yazi` and `zoxide-add.yazi` live here in `.config/yazi/plugins/` and are stowed. Only `compress.yazi` comes from the tracked `package.toml`; after stow, install it:

```bash
ya pkg install
```

- `u`/`U` run unified undo/redo (`action-history.yazi`) across tracked file creation (`a`), rename, move, paste, and trash. With no history left, `u` falls back to `trash-undo` (and `U` can redo that); `U` with nothing to redo does nothing. A permanent delete (`D`) can't be undone: `u` says so once and moves on to the older entries; so does an entry whose files are gone since (a created file you deleted, a trashed one you emptied from the trash), so it never blocks the older ones. All yazi windows share one history; its README has the details. `trash-undo` itself only handles the home trash.
- `y`/`x` also copy the yanked files to the system clipboard and `<C-p>` (`sys-clipboard.yazi`) pastes files or clipboard images (via `wl-paste` or `xclip`; Linux only) into the active directory; a file replaced by "overwrite" goes to the trash, and `u` on that paste puts it back. Its README has the details.
- `c` `a` `a` (`compress.yazi`) archives the selected files.

### Screenshots (niri + Satty)

- `Print` a region, `Shift+Print` all screens, `Ctrl+Print` the focused monitor: each opens in Satty (`grim`/`slurp`).
- `Alt+Print` opens the image in the clipboard in Satty to edit it again (needs `wl-clipboard`; a notification says so when the clipboard holds no image).

### Dictation (Voxtype)

Hold `Mod+D` while you speak and release it: the text is typed at the cursor (60 s at most), usually under a second later, because Gemini already listens while you speak. If that live connection fails, the finished recording is sent instead, which takes about 1 second plus a quarter of its length (30 s of speech: 9 s). Voxtype reads the key itself, since niri binds can't act on release, so your user must be in the `input` group (which lets every program you run read every keystroke).

**What you say goes to Google while you hold the keys**, even if you cancel: the script `.local/bin/whisper-cli`, which Voxtype runs when a recording starts and when it ends, sends it to Gemini (`gemini-transcribe-live-1`), which detects the language. The script has a list of words Gemini should know (`words`, at the top); edit it there. If nothing could be transcribed, nothing is typed and a notification says why; after a failure Voxtype keeps the recording and shows the command that retries it (it prints the text).

After stow, get a key from [Google AI Studio](https://aistudio.google.com/apikey), save it (it stays out of this public repo) and start the service:

```bash
sudo usermod -aG input $USER  # log out and back in to apply
(umask 077 && read -rsp 'Gemini API key: ' key && echo "$key" >~/.config/gemini-api-key)  # in bash, not fish
systemctl --user enable --now voxtype
```

Cost (December 2026): the free tier costs nothing, but Google may use the recordings to improve its products and people may read them, so dictate nothing private on it. With billing on, Google doesn't use them for that, and it costs about $0.0064 per minute of speech ($0.38 an hour).

Back to Cohere Transcribe, which runs on this machine (1.5 GB, set to English): set `engine = "cohere"` in `.config/voxtype/config.toml`, then:

```bash
voxtype setup --download --model cohere-transcribe-03-2026-Q4_K_M.gguf  # only if it isn't downloaded yet
systemctl --user restart voxtype
```

From the phone: KDE Connect commands fire once per tap, so there's no hold; a button toggles recording instead. It is saved per paired phone, so it isn't tracked here: after pairing, open KDE Connect on the PC, pick the phone, and in the Run commands plugin's settings add `Dictate (tap to start/stop)` with the command `voxtype record toggle`. On the phone it's under Run command; the laptop's mic records.

Settings are in `.config/voxtype/config.toml`; after changing them, run `systemctl --user restart voxtype`. `voxtype setup model` picks another model, and `voxtype doctor` checks the setup. The service runs the GPU (Vulkan) build through `.config/systemd/user/voxtype.service.d/vulkan.conf`, which needs `vulkan-radeon` on this AMD laptop; delete that file to go back to the CPU (only Cohere uses the GPU; Gemini runs at Google).

### Godot

In Editor → Editor Settings → **Text Editor → External**:

- Enable **Use External Editor**
- Exec Path: `~/.local/bin/godot-nvim`
- Exec Flags: `{file} {line}`

Instances register sockets per project (startup config in `.config/nvim/lua/plugins/godot.lua`); running `:GodotPin` locks focus to the current Neovim instance until its next `:cd`.

### VS Code

Run `.local/bin/vscode-task-gen [dir]` to create `.vscode/tasks.json` with a shell task; it prompts for the label, command, and working directory.

### Laptop keyboard

`laptop-kbd` toggles the built-in keyboard off and on (`laptop-kbd off` / `laptop-kbd on` to force one). `Mod+Alt+K` in niri runs it and shows the result as a notification. It asks for your password through Noctalia's polkit dialog (`polkit_agent = true`), refuses to turn the keyboard off when no other keyboard is attached, and a reboot always turns it back on. **Once it's off, only another keyboard (`Mod+Alt+K` or `laptop-kbd on`) or a restart turns it back on**; the notification says so too.

### Noctalia bar

- The power button's menu has **Hibernate** (key `6`) and **Screen Off** (key `7`; any key or a move of the mouse turns it on again) besides Noctalia's own entries (`1` to `5`). The lock screen has them too.
- The Wi-Fi icon: left-click opens the network panel, where you also disconnect and reconnect; right-click turns the hotspot on or off; middle-click (three fingers on the touchpad) opens the hotspot's settings (next section).
- What you change in Noctalia's settings window lands in `~/.local/state/noctalia/settings.toml`, which wins over `.config/noctalia/noctalia-config.toml`. If a change in the repo's file doesn't show up, move `settings.toml` away: `mv ~/.local/state/noctalia/settings.toml{,.old}` (Noctalia reloads by itself).

### Wi-Fi hotspot

Right-click the Wi-Fi icon in the Noctalia bar to share the Wi-Fi you're on (you stay connected), and again to stop; it runs `hotspot`, and a notification shows the result. An icon next to it shows the hotspot, however it was started: blue is on, an open circle is starting or stopping, red and crossed out is waiting for the Wi-Fi, and no icon is off. Clicking that icon turns the hotspot off too. Middle-click the Wi-Fi icon to open `wihotspot-gui` and set the name and password. Noctalia's own hotspot plugins go through NetworkManager, which can't run a hotspot and Wi-Fi together on this card (RTL8852BE).

It stays on until you turn it off. When the Wi-Fi drops, you change networks or the laptop sleeps, the hotspot goes off and comes back by itself with the Wi-Fi, and the phone rejoins it, usually within 20 seconds. It can't run without Wi-Fi: the card has one channel, so a running hotspot would keep the laptop from joining a network on another one. Turned on without Wi-Fi, it waits for it. After three failed starts in a row it gives up, and the notification says why (log: `$XDG_RUNTIME_DIR/hotspot.log`). It runs as the user service `hotspot`; one created in `wihotspot-gui` can be turned off the same way, but doesn't repair itself.

On a new machine, install it, then middle-click the Wi-Fi icon, pick the Wi-Fi interface for both fields, set a name and password and create the hotspot once (saved in `/etc/create_ap.conf`); stop it there and use the Wi-Fi icon from then on:

```bash
yay -S linux-wifi-hotspot
# only with firewalld: let the phones get an address and DNS
sudo firewall-cmd --permanent --zone=nm-shared --add-interface=ap0 && sudo firewall-cmd --reload
```

It never asks for your password: the package's polkit rules let your user run `create_ap` as root without one. Don't add a rule that asks: `wihotspot-gui` calls it over and over, and three dismissed prompts lock your account for 10 minutes.

### Canva (offline PWA)

Open [canva.com](https://www.canva.com/) in Chrome and install it as an app: menu → **Cast, save, and share → Install page as app** (or the install icon in the address bar). With Firefox, use the PWAsForFirefox extension, or `firefoxpwa runtime install` then `firefoxpwa site install https://www.canva.com/`.

Sign in, then mark designs for offline use: **Projects → Available offline → More → Make available offline** (also listed at `canva.com/offline-designs`). Offline editing works only for designs marked this way — you cannot create new ones — and needs Chrome, Edge, Safari, Firefox 152+, or the Canva desktop app (not private/incognito windows).

While offline, edits save locally and sync when you reconnect. Work offline for at most 14 days, keep ~2 GB free, avoid adding video/audio, and stay signed in until **All changes synced** (signing out removes offline designs).

### Git & GitHub

```bash
ssh-keygen -t ed25519 -C "<email>"  # skip if ~/.ssh/id_ed25519 exists
gh auth login  # SSH -> uploads ~/.ssh/id_ed25519.pub -> paste token
git -C ~/dotfiles remote set-url origin git@github.com:yongLivelo/dotfiles.git  # cloned over HTTPS in §3; push over SSH
```

### Files in `others/` (import by hand)

`others/` is never stowed, so nothing in it is set up by §3. Go through every file there once after a rebuild (`ls ~/dotfiles/others`), and when you add a new file, add a line here saying where it goes:

- `backgrounds/`: wallpapers. Noctalia uses `~/dotfiles/others/backgrounds/` directly (`.config/noctalia/noctalia-config.toml`), so niri needs nothing; for KDE Plasma pick one by hand (see below).
- `vimium-settings.json`: Vimium C settings (key mappings, Tokyo Night CSS). Install Vimium C in Firefox, open its options (`about:addons` → Vimium C → Options), click **Import settings** at the bottom, and choose this file. To update the file after changing settings, use **Export settings** on the same page and save over it.

### KDE Plasma (Fallback Session)

Log into Plasma once to configure:

1. **Login screen:** Select wallpaper from `others/backgrounds/`.
2. **Theme:** Breeze Dark.
3. **User:** Create standard account `user`; choose a strong password.
4. **Mouse:** Acceleration Profile: **Flat**, Speed: `0.4`.

### DaVinci Resolve Studio 21

Download Linux `.zip` from Blackmagic support, then install with OpenCL support:

```bash
unzip DaVinci_Resolve_*_Linux.zip
chmod +x DaVinci_Resolve_*_Linux.run
sudo pacman -S opencl-mesa
./DaVinci_Resolve_*_Linux.run
```

Apply license bypass patches:

```bash
cd /opt/resolve
sudo perl -pi -e 's/\x03\x00\x89\x45\xFC\x83\x7D\xFC\x00\x74\x11\x48\x8B\x45\xC8\x8B/\x03\x00\x89\x45\xFC\x83\x7D\xFC\x00\xEB\x11\x48\x8B\x45\xC8\x8B/g' bin/resolve
sudo perl -pi -e 's/\x74\x11\x48\x8B\x45\xC8\x8B\x55\xFC\x89\x50\x58\xB8\x00\x00\x00/\xEB\x11\x48\x8B\x45\xC8\x8B\x55\xFC\x89\x50\x58\xB8\x00\x00\x00/g' bin/resolve
sudo perl -0777 -pi -e 's/(\x40\x84\xED)\x74(.\xBF\x16\x00\x00\x00\xBE.\x01\x00\x00\xE8)/$1\x75$2/g' bin/resolve
```

The Resolve MCP server is set up with the other agents' MCP servers (AI agents, step 5). Agents reach Resolve only while it is open with Preferences → System → General → **External scripting using: Local**.

Before importing media, run `.local/bin/to_resolve [-d]` to stream-copy video and convert any audio Resolve can't decode (AAC, Opus, Vorbis, MP3…) to PCM (`.mov`, `.mkv` for AV1/VP9 video, `.wav` for audio-only; files already PCM are skipped). It works on the whole current folder; it refuses a filename argument and skips symlinks so their targets stay untouched. It never replaces an existing file: when `name.mov` already exists (an earlier conversion, or your own master such as a ProRes export), `name.mp4` is skipped; move the old file away to convert again. A file with an audio track ffmpeg can't decode is skipped (exit 1) when converting would replace or delete the original, since that track would be lost. The same goes for a file with data tracks (GoPro telemetry, Apple metadata), a phone's own tags (Apple: GPS position, camera model; Android: camera model, slow-motion or time-lapse frame rate; an `.mkv` keeps them) or cover art, which aren't copied, and for an audio file with chapters (a `.wav` can't hold them); a video's chapters and a camera's timecode track are kept. The recording date stored in a video and the file's modified date are kept too. Holes in converted audio (dropped packets in a stream capture or screen recording) are filled with silence, so the sound after them stays in sync to within about 0.1 s; sound whose timestamps jump back by more than that is cut by the overlap, for the same reason. A `.wav` over 4 GB is written as RF64, the large-file form of `.wav`; an `.aiff` has no such form, so one that would pass 4 GB is skipped (exit 1) and left as it was. A file that hits a read or decoding error (a failing card, a damaged file) isn't converted either (exit 1, original kept): copy it again, or convert a damaged one by hand. A half-copied `.mp4` or `.mov` is kept too, but one with its index at the end is only reported as `no audio to convert` (exit 0). A half-copied `.mkv`, `.ts`, `.avi`, `.mp3` or `.opus` can't be told from a short one, so what is there gets converted, and `-d` then deletes it.

### Photo editing (Photopea)

It works like Resolve: open **Photopea** from the app menu, open a photo with File → Open, edit as long as you like, and start any agent when you want help. It works in the window you have open, on the photo in front, with your layers. No Photopea account is needed, but it is the website in its own window, so it needs internet.

The app installed from photopea.com can't be used for this: agents can't see it. Save what's open there as a PSD, open that here, and uninstall it.

- "Look at the photo I have open in Photopea and fix the light and color. Use only adjustment layers and keep mine."
- "I changed the layers. Look again, keep my changes, and save `x-edit.psd` and `x-edit.jpg` in `~/Pictures/edited`."
- "Open `~/Pictures/x.jpg` in Photopea" opens the window too, if there is none.

Things to know:

- Closing or refreshing the window loses unsaved work. Save a PSD first (File → Save as PSD, or ask the agent).
- The agents' exports overwrite a file with the same name without asking: have them save under another name or folder, never over the original.
- All agents share the one window, so let one of them edit at a time.
- Agents can add brightness/contrast, hue/saturation and levels as adjustment layers. Their curves and filters change the layer's pixels, so ask them to duplicate the layer first.
- For a batch that resizes, the script must give both width and height; with only one, Photopea hangs until the 30 s timeout.
- Previews go to the agent's AI provider.

How it's made: the user service `photopea` runs `.local/bin/photopea serve`, which shares one [photopea-mcp-server](https://github.com/attalla1/photopea-mcp-server) (a community project) at `http://127.0.0.1:4118` between the window and all four agents. It is installed in AI agents, step 5. If something is off: `systemctl --user restart photopea` (an open window reconnects by itself within 10 seconds and keeps its photo) and `journalctl --user -u photopea`. To update the server, change its version in step 5, run that `npm install` line, restart the service and run `tests/photopea.sh`.

### Manim

Create and verify a project with `uv` (system dependencies are in §2):

```bash
uv init my-project
cd my-project
uv add manim
uv run manim checkhealth
echo '
[tool.pyright]
venvPath = "."
venv = ".venv"
typeCheckingMode = "off"' >> pyproject.toml
source .venv/bin/activate.fish
```

## 6. Rebuild Checklist

1. Install OS defaults, timezone & NTP (§1).
2. Install packages via `pacman` and `yay` (§2).
3. Stow dotfiles: `cd ~/dotfiles && stow --no-folding .` (§3).
4. Run standalone installers (oh-my-posh, workmux, ACP adapters) and set `chsh -s /usr/bin/fish` (§2, §4); `ya pkg install` for yazi's `compress` plugin (§5 "Yazi").
5. Clone TPM and press `C-a I` in tmux (§4).
6. Log in to Firefox sync, then import every file in `others/` (Vimium C settings, wallpapers, …) (§5 "Files in `others/`").
7. Set up the AI agents in order: log in, third-party skills + `agent-skills-link`, plugins (+ Codex `/hooks`), `workmux setup`, MCP servers, then the check in step 6 (§5 "AI agents").
8. Set up the SSH key and GitHub CLI, then point `~/dotfiles` at the SSH address (§5 "Git & GitHub").
9. Configure KDE Plasma settings (§5).
10. Save the Gemini API key and enable the Voxtype service (§5 "Dictation").
11. Install Canva as an offline PWA (§5).
12. Install DaVinci Resolve (§5).
13. Want the phone in the workflow? Install the Agent Console app (`~/Projects/agent-console`, from `git@github.com:yongLivelo/agent-console.git`) to follow and answer the agents, and Lockout (`~/Projects/lockout`, from the private `git@github.com:yongLivelo/lockout.git`) to block apps and sites on both. Each README has the install steps; the phone reaches this machine over Tailscale (§2).

## 7. Tests

Run `tests/trash.sh`, `tests/to_resolve.sh`, `tests/godot-nvim.sh`, `tests/laptop-kbd.sh`, `tests/hotspot.sh`, `tests/photopea.sh`, `tests/vscode-task-gen.sh`, `tests/pre-commit.sh`, `tests/agent-skills-link.sh`, `tests/agent-notify.sh`, `tests/scrollback.sh`, `tests/sesh-term.sh`, `tests/whisper-cli.sh`, `tests/workmux-popups.sh` and `tests/zoxide-add.sh` from the repo root. The yazi plugins carry their own: run `lua tests/main.lua` in `.config/yazi/plugins/action-history.yazi` and in `.config/yazi/plugins/sys-clipboard.yazi`. codecompanion-agents.nvim has its tests in its own repo.
