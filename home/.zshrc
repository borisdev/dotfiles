export TERM=xterm-256color
export CLAUDE_CODE_NO_FLICKER=1
# ==============================================================================
# UV .env FILE AUTO-DISCOVERY
# ==============================================================================
# Problem: Hard-coding UV_ENV_FILE to a specific repo breaks when working in
#          multiple projects. Each repo has its own .env at the project root.
#
# Solution: Automatically find the nearest .env file by walking up the directory
#           tree from wherever you run `uv`. This works across all repos without
#           manual configuration.
#
# How it works:
#   1. Start from current directory ($PWD)
#   2. Check if .env exists in current dir
#   3. If not, check parent directories up to filesystem root (/)
#   4. Stop early if we hit a git root (don't search outside the repo)
#   5. Export UV_ENV_FILE if found, otherwise uv uses its defaults
#
# Why this is better than static path:
#   - Works in any repo with a .env at its root
#   - Run `uv` from any subdirectory and it finds the project .env
#   - No manual updates needed when switching repos
# ==============================================================================

find_project_env() {
    local dir="$PWD"

    # Walk up directory tree looking for .env file
    while [[ "$dir" != "/" ]]; do
        # Found .env in current directory
        if [[ -f "$dir/.env" ]]; then
            echo "$dir/.env"
            return 0
        fi

        # If we hit git root, check there and stop searching
        # (don't search outside the repository boundary)
        if [[ -d "$dir/.git" ]]; then
            if [[ -f "$dir/.env" ]]; then
                echo "$dir/.env"
                return 0
            fi
            # No .env at git root, give up
            break
        fi

        # Move up one directory
        dir="$(dirname "$dir")"
    done

    # No .env found - uv will use its default behavior
    return 1
}

# Set UV_ENV_FILE dynamically based on current location
# This runs every time a new shell starts or when you cd to a new directory
if env_file=$(find_project_env); then
    export UV_ENV_FILE="$env_file"
else
    # No .env found - unset so uv uses defaults
    unset UV_ENV_FILE
fi

[ -f ~/GITHUB_PERSONAL_ACCESS_TOKEN ] && export GITHUB_PERSONAL_ACCESS_TOKEN="$(cat ~/GITHUB_PERSONAL_ACCESS_TOKEN)"
export EDITOR=nvim
export VISUAL=nvim
export GOOSE_DISABLE_KEYRING=1
export GOOSE_TELEMETRY_ENABLED=false
export GOOSE_MODE=approve
# Goose provider, Azure OpenAI endpoint and models are per machine: ~/.zshrc.local
alias vim=nvim
# Guard against `rm`. The old form was `alias rm="echo use: trash"`, which printed to
# STDOUT and exited 0 — so scripts, CI and coding agents read the refusal as success and
# carried on believing files were deleted. (2026-07-22: a cleanup pass "freed" 4 GB that
# was still on disk, and nearly deleted a 3 GB backup source against a backup that had
# silently failed to upload.) A refusal must FAIL: stderr + non-zero exit.
# A function, not an alias — aliases win at parse time and would shadow this.
rm() {
  print -u2 "rm is disabled on this machine."
  print -u2 "  recoverable : trash $*"
  print -u2 "  permanent   : /bin/rm $*"
  return 1
}
# /opt/homebrew/bin/python3.10 -m pip install black --break-system-packages
#
# Make sure python3 points to Homebrew python@3.14
unalias python3 2>/dev/null || true
# alias python3="/opt/homebrew/opt/python@3.14/bin/python3"
[[ "$OSTYPE" == darwin* ]] && alias python3='/opt/homebrew/bin/python3'
[[ "$OSTYPE" == darwin* ]] && alias pip3="/opt/homebrew/bin/python3/bin/pip3"

export PYTHONBREAKPOINT=ipdb.set_trace
# oh-my-zsh's fzf plugin prints a two-line warning on EVERY login when fzf is
# absent. Point it at the system install when there is one.
[ -d /usr/share/doc/fzf ] && export FZF_BASE=/usr/share/doc/fzf
export ZSH="$HOME/.oh-my-zsh"
export DOCKER_SCAN_SUGGEST=false
export LC_ALL=en_US.UTF-8
export LANG=en_US.UTF-8

DISABLE_MAGIC_FUNCTIONS="true"
ENABLE_CORRECTION="true"
COMPLETION_WAITING_DOTS="true"
HIST_STAMPS="mm/dd/yyyy"
ZSH_THEME="robbyrussell"


plugins=(
    zsh-syntax-highlighting
    zsh-autosuggestions
    fzf  # fuzzy file and dir finder with ctrl-t 
)
# ⚠️ oh-my-zsh is NOT vendored in this repo (987 files of someone elses code).
# Install: sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
[ -f $ZSH/oh-my-zsh.sh ] && source $ZSH/oh-my-zsh.sh
# fuzzy file and dir finder with ctrl-t
[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh


# export PATH="$HOME/.poetry/bin:$PATH"
# Created by `pipx` on 2022-12-20 23:26:31
# export PATH="$PATH:/Users/borisdev/.local/bin"
# languagetool to check grammar in markdown files using neovim
export PATH="$PATH:$HOME/workspace/languagetool/languagetool-standalone/target/LanguageTool-6.1-SNAPSHOT/LanguageTool-6.1-SNAPSHOT/languagetool-commandline.jar"
alias languagetool="java -jar $HOME/workspace/languagetool/languagetool-standalone/target/LanguageTool-6.1-SNAPSHOT/LanguageTool-6.1-SNAPSHOT/languagetool-commandline.jar"

# this has to be below something above to work
# alias ls='ls -aGFhl'
# alias ls='ls -GFhl'
command -v lsd >/dev/null && alias ls='lsd -alh'


# stuff like sound alerts, and list images files using the actual images
test -e "${HOME}/.iterm2_shell_integration.zsh" && source "${HOME}/.iterm2_shell_integration.zsh"
[[ "$OSTYPE" == darwin* ]] && export PATH="/opt/homebrew/opt/node@22/bin:$PATH"

autoload -U +X bashcompinit && bashcompinit
[ -x /opt/homebrew/bin/terraform ] && complete -o nospace -C /opt/homebrew/bin/terraform terraform

# Set up fzf key bindings and fuzzy completion
if command -v fzf >/dev/null; then
    if fzf --zsh >/dev/null 2>&1; then
        source <(fzf --zsh)    # fzf 0.48+ (Homebrew)
    elif [ -f /usr/share/doc/fzf/examples/key-bindings.zsh ]; then
        # Ubuntu's older fzf has no --zsh; it ships the same scripts here
        source /usr/share/doc/fzf/examples/key-bindings.zsh
        source /usr/share/doc/fzf/examples/completion.zsh
    fi
fi

# Ensure Homebrew paths take priority (no conda interference)
[[ "$OSTYPE" == darwin* ]] && export PATH="/opt/homebrew/bin:$PATH"

# Force use of Homebrew uv (not miniforge remnants)
[[ "$OSTYPE" == darwin* ]] && alias uv="/opt/homebrew/bin/uv"
[[ "$OSTYPE" == darwin* ]] && export PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
[[ "$OSTYPE" == darwin* ]] && export JAVA_HOME="/opt/homebrew/opt/openjdk@17"
[[ "$OSTYPE" == darwin* ]] && export PATH=/Library/TeX/texbin:$PATH
export NVM_DIR="$HOME/.nvm"
# nvm via Homebrew is macOS-only; `brew --prefix` runs EVEN INSIDE `[ -s ... ]`, so an
# unguarded test still shells out to a command that does not exist.
if command -v brew >/dev/null; then
    [ -s "$(brew --prefix nvm)/nvm.sh" ] && . "$(brew --prefix nvm)/nvm.sh"
    [ -s "$(brew --prefix nvm)/etc/bash_completion.d/nvm" ] && . "$(brew --prefix nvm)/etc/bash_completion.d/nvm"
else
    [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
fi

# direnv — auto-load .envrc per-directory (for loading .secret into project shells)
command -v direnv >/dev/null && eval "$(direnv hook zsh)"

# mise: dev tool versions shared by all machines (~/dotfiles/mise.toml)
if command -v mise >/dev/null; then
    eval "$(mise activate zsh)"
elif [ -x "$HOME/.local/bin/mise" ]; then
    eval "$("$HOME/.local/bin/mise" activate zsh)"
fi

# Per-machine settings, never committed (template: ~/dotfiles/examples/zshrc.local.example)
[ -f ~/.zshrc.local ] && source ~/.zshrc.local
