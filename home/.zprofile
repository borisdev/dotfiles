# ⛔ macOS ONLY. On Linux this file is sourced too, and an unguarded `brew shellenv` /
# `launchctl` produces two errors on EVERY login. Found 2026-10-19 on an Ubuntu dev box
# -- the first real test of these dotfiles outside a Mac.
if [[ "$OSTYPE" == darwin* ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
  # launchctl exports to the GUI session so apps launched from Finder see the key. No Linux analogue.
  [ -f ~/AZURE_OPENAI_API_KEY ] && launchctl setenv AZURE_OPENAI_API_KEY "$(cat ~/AZURE_OPENAI_API_KEY)"
fi

# ⚠️ $HOME, not a hardcoded /Users/borisdev — the same repo is checked out at /home/ubuntu.
export PATH="$PATH:$HOME/.local/bin"
