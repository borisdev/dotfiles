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

Secrets live in files outside the repo (for example `~/AZURE_OPENAI_API_KEY`,
`chmod 600`) and are read at shell startup.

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
