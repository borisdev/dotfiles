# dotfiles

One development environment for two machines: a macOS laptop (side projects) and an
Ubuntu/WSL2 machine (work). Improve something on either one, push, and `git pull`
on the other.

- [What's here](#whats-here)
- [Why it's built this way](#why-its-built-this-way)
- [Set up a new Mac](#set-up-a-new-mac)
- [Set up a new Linux / WSL2 machine](#set-up-a-new-linux--wsl2-machine)
- [Per-machine files](#per-machine-files-never-committed)
- [Day to day](#day-to-day)
- [Keeping secrets out](#keeping-secrets-out)
- [Windows side (WSL machine)](#windows-side-wsl-machine)

## What's here

| Path | What |
|---|---|
| `home/` | the dotfiles (zsh, git, Neovim, tmux, kitty, neomutt, Claude Code's `settings.json`), linked into `$HOME` with [GNU stow](https://www.gnu.org/software/stow/) |
| `mise.toml` | dev tools, same versions on both machines: neovim, node LTS, just, uv, gh, glow, go-grip |
| `Brewfile` | Homebrew packages (macOS) |
| `packages.txt` | apt packages (Linux) |
| `bootstrap.sh` | sets up a Linux/WSL2 machine in one run: apt, Azure CLI, Docker, mise, Claude Code, SSH keys, links. Safe to rerun |
| `windows/` | the Windows side of the WSL machine: `wezterm.lua`, copied by `bootstrap.sh` |
| `examples/` | templates for the per-machine files |
| `hooks/pre-commit` | refuses commits containing secrets, private files, emails or IPs |
| `.github/workflows/` | reruns that check over the whole history on every push |

## Why it's built this way

- **One repo, both machines.** A fix made at work is on the laptop after a `git pull`,
  and the other way round. Nothing is copied by hand.
- **Symlinks, not copies (stow).** `~/.zshrc` *is* `~/dotfiles/home/.zshrc`, so there
  is no sync step to forget. stow never overwrites a file; it lists conflicts instead.
- **mise for dev tools.** The same versions of Neovim, Node and the rest on macOS and
  Linux, installed per user without sudo. Homebrew and apt handle only what mise
  doesn't (system libraries, databases, GUI apps).
- **Rerunnable setup.** `bootstrap.sh` checks each step and skips what's already done,
  so it doubles as "bring this machine up to date". It asks for sudo only when a
  system package is actually missing.
- **What differs per machine stays on the machine.** Git identity, API endpoints,
  mail accounts and keys live in `*.local` files that are never committed.
  Templates are in `examples/`.
- **Public, so it's easy to reuse.** Any machine can clone it without logging in.
  That only works if nothing private gets in, so four separate checks guard it
  (see [Keeping secrets out](#keeping-secrets-out)).
- **Work and personal kept apart.** The work machine commits to this repo as the
  personal GitHub *no-reply* address, through a deploy key that can reach only
  this repo. It never signs in to the personal GitHub account.

## Set up a new Mac

1. **Install the Command Line Tools and Homebrew**, then make `brew` work in this
   terminal (the repo's `.zprofile` does it for later ones):

   ```bash
   xcode-select --install
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   eval "$(/opt/homebrew/bin/brew shellenv)"
   ```

2. **Clone, and turn on the secret check first**, so no commit can skip it:

   ```bash
   git clone https://github.com/borisdev/dotfiles ~/dotfiles
   git -C ~/dotfiles config core.hooksPath hooks
   ```

3. **Install the Homebrew packages:**

   ```bash
   brew bundle --file ~/dotfiles/Brewfile
   ```

4. **Link the dotfiles into `$HOME`:**

   ```bash
   mkdir -p ~/.claude
   stow -d ~/dotfiles -t ~ home
   ```

   The `mkdir` comes first so that stow links only Claude Code's `settings.json`.
   Without a `~/.claude` folder, stow would link the whole folder into the repo, and
   Claude Code would then write your login and history there.

   If it lists conflicts, those files already exist. Move each aside
   (`mv ~/.zshrc ~/.zshrc.pre-dotfiles`) and run it again. For
   `~/.claude/settings.json`, first copy any setting you want to keep into the repo's
   copy.

5. **Install the dev tools**, then **open a new terminal** so the new shell config,
   which activates mise, takes effect:

   ```bash
   mkdir -p ~/.config/mise && ln -s ~/dotfiles/mise.toml ~/.config/mise/config.toml
   mise install
   ```

   mise's neovim, node, uv, gh and glow now come first on `PATH`, so the Homebrew
   copies of those can be dropped from the `Brewfile`.

6. **Set up Neovim's Python host** (used by molten-nvim, Jupyter in Neovim):

   ```bash
   uv venv ~/.venvs/nvim
   uv pip install --python ~/.venvs/nvim/bin/python pynvim jupyter_client nbformat
   ```

7. **Install Claude Code** and its MCP server, from `~`:

   ```bash
   curl -fsSL https://claude.ai/install.sh | bash
   cd ~ && claude mcp add arize-ax-docs --transport http https://arize.com/docs/mcp
   ```

   In Claude Code, `/config` → turn on **Show last response in external editor**
   (Ctrl+G).

8. **Create the per-machine files** from the templates and fill them in (see
   [Per-machine files](#per-machine-files-never-committed)):

   ```bash
   cp ~/dotfiles/examples/gitconfig.local.example ~/.gitconfig.local
   cp ~/dotfiles/examples/zshrc.local.example ~/.zshrc.local
   ```

   In `~/.gitconfig.local`, use your GitHub no-reply address (GitHub → Settings →
   Emails), not a real email.

9. **Sign in to GitHub so you can push:** `gh auth login`. The shared `.gitconfig`
   uses `gh` for GitHub passwords.

10. **Check:** in a new terminal, `mise ls` lists the tools. On its first start,
    `nvim` installs its plugins.

**Moving an existing Mac off the old setup** (the bare repo in `~/workspace/dotfiles.git`
with the `dotgit` alias). Do this before step 4:

1. Save anything newer on the laptop. This lists the files changed there since that
   repo's last commit:

   ```bash
   git --git-dir="$HOME/workspace/dotfiles.git" --work-tree="$HOME" status
   ```

   Copy any improvements into `~/dotfiles/home/` and commit them.

2. Retire the bare repo, which you can delete once everything works:

   ```bash
   mv ~/workspace/dotfiles.git ~/workspace/dotfiles.git.old
   ```

3. Continue at step 4. stow will list your current dotfiles as conflicts; move them
   aside.

## Set up a new Linux / WSL2 machine

```bash
git clone https://github.com/borisdev/dotfiles ~/dotfiles
~/dotfiles/bootstrap.sh
```

The script covers everything in Mac steps 2–7. It asks for your password only
when a system package is missing. Then:

1. Create the per-machine files (Mac step 8). On a work machine, use the second
   block of `examples/gitconfig.local.example`: the work email everywhere, and the
   personal no-reply address only inside `~/dotfiles`.
2. Open a new terminal.

**Pushing from a work machine: use a deploy key**, an SSH key that GitHub accepts
for this one repo only:

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_dotfiles -N "" -C dotfiles-deploy-key
cat >> ~/.ssh/config <<'EOF'
Host github-dotfiles
    HostName github.com
    User git
    IdentityFile ~/.ssh/id_ed25519_dotfiles
    IdentitiesOnly yes
EOF
git -C ~/dotfiles remote set-url origin git@github-dotfiles:borisdev/dotfiles.git
```

Then add `~/.ssh/id_ed25519_dotfiles.pub` on GitHub: the repo's Settings → Deploy keys,
with **Allow write access** ticked. If that machine goes away, delete its key there.

## Per-machine files (never committed)

| File | Holds | Template |
|---|---|---|
| `~/.gitconfig.local` | git name and email. On the work machine: the work email, plus an `includeIf` so commits in `~/dotfiles` use the personal no-reply address | `examples/gitconfig.local.example` |
| `~/.zshrc.local` | AI provider endpoints and models, machine-only paths | `examples/zshrc.local.example` |
| `~/.config/neomutt/account.muttrc` | mail account | `examples/neomutt-account.muttrc.example` |
| `~/MINUET_ANTHROPIC_API_KEY` | Anthropic API key for Neovim's AI completion (minuet-ai.nvim), `chmod 600`; without it the plugin stays off | none: the key on one line |

Keys live in files outside the repo (for example `~/AZURE_OPENAI_API_KEY`, `chmod 600`),
read at shell startup by `~/.zshrc.local`. The exception is Neovim's minuet-ai.nvim:
it reads `~/MINUET_ANTHROPIC_API_KEY` itself, so the key never enters the shell
environment, where Claude Code would pick up an `ANTHROPIC_API_KEY` and bill it.

## Day to day

- **Edit in place.** The files in `$HOME` are symlinks into `home/`, so editing
  `~/.zshrc` edits the repo.
- **Share it:** `cd ~/dotfiles && git add -A && git commit -m "..." && git push`.
- **Pick it up on the other machine:** `git -C ~/dotfiles pull`, then `mise install`
  if `mise.toml` changed, and `brew bundle --file ~/dotfiles/Brewfile` (Mac) or
  `~/dotfiles/bootstrap.sh` (Linux) if packages changed.
- **A new tool** goes in `mise.toml` if mise has it (`mise registry`), so both machines
  get it. Otherwise it goes in `packages.txt` (Linux) or the `Brewfile` (Mac).
- **A new dotfile** goes under `home/` at the same path it has under `$HOME`. Then
  run `stow -d ~/dotfiles -t ~ home` again.
- **Upgrade the dev tools:** `mise upgrade`.

## Keeping secrets out

This repo is public: anything pushed can be copied before it is deleted. Four
checks stand in the way, each catching what the one before might miss:

| Check | Runs | Catches |
|---|---|---|
| `.gitignore` | when you `git add` | common secret files (`.env`, keys, `*.local`, ...) never get staged |
| `hooks/pre-commit` | every commit, on your machine | API keys and tokens, private keys, passwords in config, private file types, email addresses, IPs |
| GitHub Action `secret check` | every push, on GitHub | the same rules over every version of every file, so it also catches a machine where the hook was never turned on. A failure emails you |
| GitHub push protection | every push | known token formats; GitHub refuses the push |

Your commits use the GitHub no-reply address, so no email gets into the history.

**Rule of thumb:** if a value differs between machines, or identifies a person, a
company or a machine, it goes in a per-machine file, not in the repo.

- **The hook blocks a commit:** move the value to a `*.local` file. If it's a
  false positive, fix the pattern in `hooks/pre-commit`. Never use `--no-verify`.
- **Something gets out anyway:** treat it as public. Revoke or rotate the secret
  first, then remove it from the history.

## Windows side (WSL machine)

`bootstrap.sh` copies `windows/wezterm.lua` to `%USERPROFILE%\.wezterm.lua` (the old
file is kept as `.bak.<date>`). Edit the repo copy, not the Windows one.

**Pasted text shows `^[[200~` in WSL.** The `^[[200~` and `^[[201~` markers wrap
pasted text so a shell can tell a paste from typing. They leak through as text
when the ConPTY layer between WezTerm and WSL double-encodes them. Microsoft fixed
a bug like this in ConPTY in 2025 ([microsoft/terminal#18579]). WezTerm
20240203 ships its own older `conpty.dll` and `OpenConsole.exe`, and uses those in
place of Windows' own ConPTY. To use the Windows one, rename them. Windows
refuses ("Access to the path is denied", even as administrator) while WezTerm is
running, so first quit every WezTerm window. Then, in an administrator
PowerShell in another terminal (such as Windows Terminal), run:

```powershell
cd "C:\Program Files\WezTerm"
if (Get-Process | Where-Object { $_.Path -like "$PWD\*" }) { "WezTerm is still running: close every WezTerm window first" } else { Rename-Item conpty.dll conpty.dll.bak; Rename-Item OpenConsole.exe OpenConsole.exe.bak; Get-ChildItem conpty*, OpenConsole* | Select-Object Name }
```

Start WezTerm again and paste something to check.

To undo, rename them back. Installing or upgrading WezTerm puts the files back;
`bootstrap.sh` prints a note while they are present.

**Voice mode in Claude Code (`/voice`).** WSL has no sound card of its own. WSLg
passes the Windows microphone in through a PulseAudio server
(`PULSE_SERVER=unix:/mnt/wslg/PulseServer`, set by WSL). Claude Code records with
SoX's `rec`, which reaches PulseAudio only through the `libsox-fmt-pulse` plugin.
Both are in `packages.txt`.

Voice calls (`/voice call`: you talk, Claude talks back) are built into Claude Code
but not switched on yet: as of 2.1.354 (December 2026) `/voice` accepts only `hold`,
`tap` and `off`. The setup for them is ready. Calls use ALSA rather than SoX, and
ALSA reaches PulseAudio through `libasound2-plugins` (also in `packages.txt`).
ALSA's default device points at a sound card WSL doesn't have, so `home/.asoundrc`
points it at PulseAudio.

To check the microphone, record three seconds and play them back:

```bash
rec -q /tmp/mic.wav trim 0 3 && play -q /tmp/mic.wav
```

If it records silence, allow desktop apps to use the microphone in Windows
(Settings → Privacy & security → Microphone). It needs WSLg, so WSL1 can't do it.
The Mac needs nothing: Claude Code records through macOS itself and needs SoX
(`brew install sox`) only if it says so.

How dictation starts and stops is set in the `voice` block of
`home/.claude/settings.json`, which both machines share. With `"mode": "hold"` (the
default) you hold Space while you talk and press Enter to send. With `"tap"`, you tap
Space to start and tap it again to stop and send.

[microsoft/terminal#18579]: https://github.com/microsoft/terminal/issues/18579
