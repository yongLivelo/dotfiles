#!/bin/bash
# pre-commit hook should syntax-check staged fish/shell scripts in config dirs and refuse secret
# files at any depth, and staged lines that look like API keys or private keys.
set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/precommit-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
cd "$work" || exit 1
source "$repo/tests/lib.sh"

git init -q
git config user.email test@example.com
git config user.name test
git config core.hooksPath .githooks
mkdir -p .githooks .config/sesh/scripts .config/tmux
cp "$repo/.githooks/pre-commit" .githooks/pre-commit
chmod +x .githooks/pre-commit

cat > .config/sesh/scripts/bad.fish <<'FISH'
#!/usr/bin/fish
if true
  echo nope
FISH
git add .config/sesh/scripts/bad.fish
git commit -m bad >/dev/null 2>&1
status=$?
check 1 "$status" 'bad fish in config dir is rejected'

git reset -q
cat > .config/tmux/bad.sh <<'SH'
#!/usr/bin/env bash
if then
  echo nope
fi
SH
git add .config/tmux/bad.sh
git commit -m bad >/dev/null 2>&1
status=$?
check 1 "$status" 'bad tmux shell script is rejected'

# the staged copy is what gets committed: fixing only the file on disk must not pass the hook
printf '#!/usr/bin/env bash\necho fixed\n' > .config/tmux/bad.sh
git commit -m bad >/dev/null 2>&1
status=$?
check 1 "$status" 'broken staged script with an unstaged fix is rejected'

# the workmux shim Neovim's agents run first on PATH is a shell script too
git reset -q
mkdir -p .config/nvim/agent-bin
printf '#!/bin/sh\ncase x in\n' > .config/nvim/agent-bin/workmux
git add .config/nvim/agent-bin/workmux
git commit -m bad >/dev/null 2>&1
status=$?
check 1 "$status" 'bad agent-bin script is rejected'

# a rename is staged as "R": it must still be checked (renaming a file to .env must not sneak it in)
git reset -q
rm -rf .config/nvim/agent-bin
printf 'KEY=1\na\nb\nc\n' > notes.txt
git add notes.txt
git commit -qm notes >/dev/null 2>&1
git mv notes.txt prod.env
git commit -m bad >/dev/null 2>&1
status=$?
check 1 "$status" 'file renamed to .env is rejected'

# secrets are refused at any depth: this repo mirrors $HOME, so a key sits at .ssh/id_ed25519;
# a non-ASCII name too (git quotes those by default, which hid the .pem ending)
for secret in .ssh/id_ed25519 .config/app/.env.local certs/chave-ção.pem; do
  git reset -q
  mkdir -p "${secret%/*}"
  echo secret >"$secret"
  git add "$secret"
  git commit -m bad >/dev/null 2>&1
  check 1 "$?" "nested secret is rejected: $secret"
done
# ...while a normal file beside them still goes in
git reset -q
echo 'Host *' >.ssh/config
git add .ssh/config
git commit -m ok >/dev/null 2>&1
check 0 "$?" 'a normal file in .ssh is committed'

# a key inside a harmless-looking config (an agent wrote it through the symlink) is refused
mkdir -p .codex
printf '[mcp_servers.x.env]\nAPI_KEY = "sk-%s"\n' abcdefghijklmnopqrstuvwxyz0123 >.codex/config.toml
git add .codex/config.toml
git commit -m bad >/dev/null 2>&1
check 1 "$?" 'a key inside a tracked config is rejected'
printf '[mcp_servers.x]\nurl = "https://example.com/mcp"\n' >.codex/config.toml
git add .codex/config.toml
git commit -m ok >/dev/null 2>&1
check 0 "$?" 'a config without a key is committed'
# "sk-" inside a longer word is no key
printf 'path = "/mnt/disk-%s"\n' abcdefghijklmnopqrstuvwxyz0123 >.codex/config.toml
git add .codex/config.toml
git commit -m ok >/dev/null 2>&1
check 0 "$?" 'a word ending in sk- is not taken for a key'

[ "$fails" = 0 ] && echo "ok: pre-commit hook"
exit "$fails"
