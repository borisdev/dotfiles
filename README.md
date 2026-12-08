# dotfiles

One dev environment, two machines: a macOS laptop (side projects) and an
Ubuntu/WSL2 box (work). Improve something on either one, commit, pull on the other.

| Path | What |
|---|---|
| `home/` | the dotfiles, linked into `$HOME` with [GNU stow](https://www.gnu.org/software/stow/) |
| `mise.toml` | dev tools for both machines: neovim, node LTS, just, uv, gh, glow, go-grip |
| `packages.txt` | apt packages (Linux) |
| `Brewfile` | Homebrew packages (macOS) |
| `bootstrap.sh` | Linux setup: apt, Azure CLI, Docker, mise, Claude Code, SSH keys, links. Safe to rerun |
| `windows/` | the Windows side of the WSL machine: `wezterm.lua`, copied by `bootstrap.sh` |
| `examples/` | templates for the per-machine files below |
| `hooks/pre-commit` | refuses commits containing secrets, private files, emails or IPs |

## New machine

**Linux / WSL2**

```bash
git clone https://github.com/borisdev/dotfiles ~/dotfiles
~/dotfiles/bootstrap.sh
```

**macOS**

```bash
git clone https://github.com/borisdev/dotfiles ~/dotfiles
brew bundle --file ~/dotfiles/Brewfile
stow -d ~/dotfiles -t ~ home
git -C ~/dotfiles config core.hooksPath hooks
mkdir -p ~/.config/mise && ln -s ~/dotfiles/mise.toml ~/.config/mise/config.toml
mise install
# Neovim's Python host (bootstrap.sh does this on Linux)
[ -x ~/.venvs/nvim/bin/python ] || uv venv ~/.venvs/nvim
uv pip install --python ~/.venvs/nvim/bin/python pynvim jupyter_client nbformat
```

Once mise is active, its versions of neovim, node, uv, gh and glow come first on
`PATH`; the Homebrew copies of those can be removed from the `Brewfile`.

If stow reports conflicts, an existing file is in the way: move it aside
(`mv ~/.zshrc ~/.zshrc.pre-dotfiles`) and run it again. Nothing is overwritten.

## Per-machine files (never committed)

| File | Holds | Template |
|---|---|---|
| `~/.gitconfig.local` | git name and email; on the work machine, the work email plus an `includeIf` so commits here use the personal no-reply address | `examples/gitconfig.local.example` |
| `~/.zshrc.local` | AI provider endpoints and models, machine-only paths | `examples/zshrc.local.example` |
| `~/.config/neomutt/account.muttrc` | mail account | `examples/neomutt-account.muttrc.example` |
| `~/MINUET_ANTHROPIC_API_KEY` | Anthropic API key for Neovim's AI completion (minuet-ai.nvim), `chmod 600`; without it the plugin stays off | none: the key on one line |

Secrets live in files outside the repo (for example `~/AZURE_OPENAI_API_KEY`,
`chmod 600`) and are read at shell startup. One exception: Neovim's minuet-ai.nvim
reads `~/MINUET_ANTHROPIC_API_KEY` itself, so the key never enters the shell
environment, where Claude Code would pick up an `ANTHROPIC_API_KEY` and bill it.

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

[microsoft/terminal#18579]: https://github.com/microsoft/terminal/issues/18579

## Day to day

The files in `$HOME` are symlinks into `home/`, so editing `~/.zshrc` edits the repo.
Commit and push; `git pull` on the other machine. A new tool goes in `mise.toml`
(both machines), `packages.txt` (Linux) or the `Brewfile` (macOS).

## This repo is public

- `hooks/pre-commit` scans every commit. If it blocks something, move the value to a
  `*.local` file rather than skipping the check.
- GitHub push protection is on as a second check.
- Machine names, IPs, employer names, project paths and emails stay in the
  per-machine files.
