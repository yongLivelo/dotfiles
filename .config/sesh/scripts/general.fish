#!/usr/bin/fish

set -l cwd (pwd)
tmux rename-window console
tmux split-window -h -p 50 -c "$cwd"
tmux new-window -n editor -c "$cwd"

# Neovim only: restore the session, open the CodeCompanion chat beside it, keep focus on the code
set -l nvim 'nvim -c "lua require[[persistence]].load()"'
if test -f project.godot
    set nvim "$nvim -c GodotPin"
end
tmux send-keys "$nvim -c 'CodeCompanionChat Toggle' -c 'wincmd p'" C-m
tmux select-window -t ":editor"
