#!/usr/bin/env bash
# Bootstrap a WSL2 Ubuntu 24.04 dev machine. Safe to rerun: each step checks
# the current state first and skips what is already done.
#
#   apt packages   packages.txt (next to this script)
#   Azure CLI      Microsoft's official apt repo
#   Docker Engine  Docker's official apt repo (not Docker Desktop)
#   dev tools      mise + mise.toml: neovim, node LTS, just, uv, gh, glow, go-grip
#   shell config   mise activation, nvim as $VISUAL/$EDITOR (.bashrc, .zshrc)
#   Neovim Python  ~/.venvs/nvim with pynvim, jupyter_client, nbformat (molten-nvim)
#   Windows side   WezTerm config from windows/wezterm.lua (WSL only)
#   Claude Code    native installer, plus its MCP servers
#   SSH keys       default ed25519 key, Azure DevOps RSA key + ssh config
#   dotfiles       home/ linked into $HOME with GNU stow; secret check enabled
#
# Run as your normal user: ./bootstrap.sh
# sudo is used only for apt, the Microsoft and Docker repos and the docker
# group, and only when one of those is missing, so a rerun on a set-up
# machine needs no sudo.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER="${USER:-$(id -un)}"
MISE="$HOME/.local/bin/mise"
CLAUDE="$HOME/.local/bin/claude"

log() { printf '\n==> %s\n' "$*"; }
ok()  { printf '    ok: %s\n' "$*"; }

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as your normal user, not root: it calls sudo where needed." >&2
  exit 1
fi

# Installs whichever of the given apt packages are missing (no sudo if none).
apt_install() {
  local p missing=()
  for p in "$@"; do
    dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'install ok installed' || missing+=("$p")
  done
  if [ ${#missing[@]} -eq 0 ]; then
    ok "all $# packages installed"
    return
  fi
  echo "    installing with sudo: ${missing[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}

# ---------------------------------------------------------------------------
log "apt packages ($DOTFILES/packages.txt)"
mapfile -t PACKAGES < <(sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$DOTFILES/packages.txt")
apt_install "${PACKAGES[@]}"

# ---------------------------------------------------------------------------
log "Azure CLI (Microsoft's apt repo)"
if [ -f /etc/apt/sources.list.d/azure-cli.sources ] || [ -f /etc/apt/sources.list.d/azure-cli.list ]; then
  ok "Microsoft apt repo already added"
else
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | sudo tee /etc/apt/keyrings/microsoft.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/microsoft.gpg
  sudo tee /etc/apt/sources.list.d/azure-cli.sources >/dev/null <<SRC
Types: deb
URIs: https://packages.microsoft.com/repos/azure-cli/
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: main
Architectures: $(dpkg --print-architecture)
Signed-by: /etc/apt/keyrings/microsoft.gpg
SRC
fi
apt_install azure-cli
if [ "$(command -v az)" != /usr/bin/az ]; then
  echo "    warning: 'az' runs $(command -v az), not the apt one at /usr/bin/az"
fi

# ---------------------------------------------------------------------------
log "Docker Engine"
if [ -f /etc/apt/sources.list.d/docker.list ] || [ -f /etc/apt/sources.list.d/docker.sources ]; then
  ok "Docker apt repo already added"
else
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
fi
apt_install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
if id -nG "$USER" | grep -qw docker; then
  ok "$USER is in the docker group"
else
  sudo usermod -aG docker "$USER"
  echo "    added $USER to the docker group: run 'wsl --shutdown' in Windows, then reopen the terminal"
fi
if [ "$(ps -p 1 -o comm=)" != systemd ]; then
  echo "    warning: systemd is not running, so dockerd will not start by itself."
  echo "             Add '[boot]' / 'systemd=true' to /etc/wsl.conf, then 'wsl --shutdown'."
fi

# ---------------------------------------------------------------------------
log "mise and dev tools ($DOTFILES/mise.toml)"
if [ -x "$MISE" ]; then
  ok "mise $("$MISE" --version | cut -d' ' -f1) installed"
else
  curl -fsSL https://mise.run | sh
fi

# mise.toml becomes mise's global config, so its tools work in every directory.
cfg="$HOME/.config/mise/config.toml"
if [ "$(readlink "$cfg" 2>/dev/null || true)" = "$DOTFILES/mise.toml" ]; then
  ok "$cfg -> $DOTFILES/mise.toml"
else
  mkdir -p "$(dirname "$cfg")"
  if [ -e "$cfg" ] || [ -L "$cfg" ]; then
    mv "$cfg" "$cfg.bak.$(date +%Y%m%d%H%M%S)"
    echo "    moved the existing $cfg aside (.bak)"
  fi
  ln -s "$DOTFILES/mise.toml" "$cfg"
fi
"$MISE" install

# Shell config: the script changes .bashrc and .zshrc only here, appending
# mise activation and nvim as the editor, each skipped if already present.
activate_mise() { # <rc file> <shell>
  [ -f "$1" ] || return 0
  if grep -qE 'mise"? activate' "$1"; then
    ok "mise activated in $1"
  else
    # shellcheck disable=SC2016  # $HOME is meant to expand in the rc file, not here
    printf '\n# mise: dev tool versions from ~/dotfiles/mise.toml\neval "$("$HOME/.local/bin/mise" activate %s)"\n' "$2" >> "$1"
    echo "    added mise activation to $1"
  fi
}
activate_mise "$HOME/.bashrc" bash
activate_mise "$HOME/.zshrc" zsh

# nvim as the editor. Claude Code's Ctrl+G, git and others try $VISUAL first,
# then $EDITOR, so set both.
set_editor() { # <rc file>
  [ -f "$1" ] || return 0
  if grep -qE '^export VISUAL=nvim' "$1"; then
    ok "VISUAL=nvim in $1"
  else
    # shellcheck disable=SC2016  # $VISUAL and $EDITOR are literal text in the comment
    printf '\n# Editor for Claude Code Ctrl+G, git and others: $VISUAL first, then $EDITOR\nexport VISUAL=nvim\nexport EDITOR=nvim\n' >> "$1"
    echo "    set VISUAL and EDITOR to nvim in $1"
  fi
}
set_editor "$HOME/.bashrc"
set_editor "$HOME/.zshrc"

# ---------------------------------------------------------------------------
log "Neovim Python host (~/.venvs/nvim)"
# init.lua points python3_host_prog here. molten-nvim (Jupyter in Neovim) needs
# pynvim and jupyter_client in it; nbformat lets it read and write .ipynb output.
# A project that runs code also needs ipykernel in its own venv (molten docs).
NVIM_VENV="$HOME/.venvs/nvim"
NVIM_PY_PKGS=(pynvim jupyter_client nbformat)
if [ -x "$NVIM_VENV/bin/python" ] && "$NVIM_VENV/bin/python" -c 'import pynvim, jupyter_client, nbformat' 2>/dev/null; then
  ok "$NVIM_VENV has ${NVIM_PY_PKGS[*]}"
else
  [ -x "$NVIM_VENV/bin/python" ] || "$MISE" exec -- uv venv "$NVIM_VENV"
  "$MISE" exec -- uv pip install --python "$NVIM_VENV/bin/python" "${NVIM_PY_PKGS[@]}"
  echo "    installed ${NVIM_PY_PKGS[*]} into $NVIM_VENV; then in Neovim: :Lazy build molten-nvim"
fi

# ---------------------------------------------------------------------------
log "Dotfiles (home/ -> \$HOME)"
# home/.claude holds only Claude Code's settings.json. If ~/.claude did not exist
# yet, stow would link the whole folder into this public repo, and Claude Code
# would then write its login and history there. A real folder makes stow link
# just the one file.
mkdir -p "$HOME/.claude"
# Links only if nothing in $HOME would be overwritten; otherwise lists what to move aside.
if ! command -v stow >/dev/null; then
  echo "    stow is not installed (it is in packages.txt); skipping links"
elif out=$(stow --no -d "$DOTFILES" -t "$HOME" home 2>&1); then
  stow -d "$DOTFILES" -t "$HOME" home
  ok "home/ is linked into \$HOME"
else
  echo "    not linked: these already exist in \$HOME and are not links into the repo."
  echo "    Move each aside (e.g. mv ~/.zshrc ~/.zshrc.pre-dotfiles), then rerun:"
  printf '%s\n' "$out" | grep -E '^[[:space:]]*\*' | sed 's/^/    /'
fi
if [ -d "$DOTFILES/.git" ]; then
  git -C "$DOTFILES" config core.hooksPath hooks
  ok "secret check on commit enabled (hooks/pre-commit)"
fi
[ -f "$HOME/.gitconfig.local" ] || echo "    note: create ~/.gitconfig.local from examples/gitconfig.local.example"

# ---------------------------------------------------------------------------
log "Windows side (WSL only): WezTerm"
if ! grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
  ok "not WSL, skipped"
elif ! command -v wslvar >/dev/null; then
  echo "    wslvar not found (wslu is in packages.txt); skipping"
else
  winhome=$(wslpath "$(wslvar USERPROFILE 2>/dev/null)" 2>/dev/null || true)
  wez="$winhome/.wezterm.lua"
  if [ -z "$winhome" ] || [ ! -d "$winhome" ]; then
    echo "    could not find the Windows home folder; skipping"
  elif cmp -s "$DOTFILES/windows/wezterm.lua" "$wez"; then
    ok "$wez matches windows/wezterm.lua"
  else
    if [ -e "$wez" ]; then
      cp "$wez" "$wez.bak.$(date +%Y%m%d%H%M%S)"
      echo "    saved the old $wez as .bak"
    fi
    cp "$DOTFILES/windows/wezterm.lua" "$wez"
    echo "    installed $wez (WezTerm reloads it on its own)"
  fi
  # Pastes that show ^[[200~ come from the ConPTY copy WezTerm ships (README, "Windows side").
  if [ -f "/mnt/c/Program Files/WezTerm/conpty.dll" ]; then
    echo "    note: WezTerm's bundled conpty.dll is in use. If pasted text shows ^[[200~,"
    echo "          rename it and OpenConsole.exe as the README says (\"Windows side\")."
  fi
fi

# ---------------------------------------------------------------------------
log "Claude Code"
if [ -x "$CLAUDE" ]; then
  ok "claude $("$CLAUDE" --version | cut -d' ' -f1) installed (it updates itself)"
else
  curl -fsSL https://claude.ai/install.sh | bash
fi
# MCP servers: local scope for $HOME, as originally added.
(
  cd "$HOME"
  if "$CLAUDE" mcp get arize-ax-docs >/dev/null 2>&1; then
    ok "MCP server arize-ax-docs configured"
  else
    "$CLAUDE" mcp add arize-ax-docs --transport http https://arize.com/docs/mcp
  fi
)
# Ctrl+G opens the prompt in $VISUAL with Claude's last reply above it as
# comments, to copy from ("Show last response in external editor" in /config).
# The setting lives in ~/.claude.json, which also holds account data and so is
# never committed: set just this key. A Claude Code session that is running
# can write over it; if so, rerun this script once it is closed.
cj="$HOME/.claude.json"
if [ "$(jq -r '.externalEditorContext // false' "$cj" 2>/dev/null)" = true ]; then
  ok "Claude Code shows the last response in the external editor"
elif [ -f "$cj" ]; then
  tmp=$(mktemp)
  jq '.externalEditorContext = true' "$cj" > "$tmp" && cat "$tmp" > "$cj"
  rm -f "$tmp"
  echo "    turned on: show last response in external editor (Ctrl+G)"
else
  echo "    note: start claude once, then rerun to turn on the last response in Ctrl+G"
fi

# ---------------------------------------------------------------------------
log "SSH keys"
mkdir -p ~/.ssh && chmod 700 ~/.ssh
if [ -f ~/.ssh/id_ed25519 ]; then
  ok "~/.ssh/id_ed25519 exists"
else
  ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -C "$USER@$(hostname)-wsl"
fi
# Azure DevOps only accepts ssh-rsa keys.
if [ -f ~/.ssh/id_rsa_azuredevops ]; then
  ok "~/.ssh/id_rsa_azuredevops exists"
else
  ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa_azuredevops -C "$USER@$(hostname)-wsl-azuredevops"
fi
if grep -q 'id_rsa_azuredevops' ~/.ssh/config 2>/dev/null; then
  ok "Azure DevOps host entry in ~/.ssh/config"
else
  cat >> ~/.ssh/config <<'CFG'
Host ssh.dev.azure.com vs-ssh.visualstudio.com
    User git
    IdentityFile ~/.ssh/id_rsa_azuredevops
    IdentitiesOnly yes
CFG
  chmod 600 ~/.ssh/config
fi

# ---------------------------------------------------------------------------
log "Versions"
"$MISE" exec -- bash -c 'echo "nvim   $(nvim --version | head -1)"
echo "node   $(node --version)"
echo "npx    $(npx --version)"
echo "just   $(just --version)"
echo "uv     $(uv --version)"
echo "gh     $(gh --version | head -1)"'
echo "fzf    $(fzf --version)"
echo "psql   $(psql --version)"
echo "sox    $(sox --version 2>/dev/null)"
echo "az     $(az --version 2>/dev/null | head -1)"
echo "docker $(docker --version)"
echo "claude $("$CLAUDE" --version)"
echo
echo "Done. Open a new terminal (or 'exec bash') so mise is active in this shell."
