# 2026-12-08: lazy.nvim rocks build failures (hererocks, image.nvim)

Machine: Ubuntu 24.04 on WSL2, WezTerm on Windows, Neovim 0.12 from mise.
Config: `~/.config/nvim`, a stow link to `home/.config/nvim` in this repo.

## What broke

On startup lazy.nvim reported 2 failed plugins.

**hererocks**: building Lua 5.1.5 failed:

```
gcc -O2 -Wall -Wextra -DLUA_USE_POSIX -DLUA_USE_DLOPEN -DLUA_USE_READLINE -c -o lua.o lua.c
luaconf.h:275:10: fatal error: readline/readline.h: No such file or directory
```

**image.nvim**: its rock build failed because
`~/.local/share/nvim/lazy-rocks/hererocks/bin/lua` and `luarocks` did not
exist, a knock-on failure from hererocks.

**luarocks.nvim** (in the config at the time) failed its own build too:
`Lua not found on your system!`

## Root cause

- image.nvim ships `image.nvim-scm-1.rockspec`, which depends on the `magick`
  rock. lazy.nvim builds rockspecs whose dependencies go beyond `lua`, so it
  needed luarocks.
- There is no luarocks on this machine, so lazy.nvim fell back to hererocks,
  which compiles Lua 5.1 from source with `-DLUA_USE_READLINE`. `libreadline-dev`
  was not installed, so the compile failed.
- The `magick` rock was never used. image.nvim's default processor is
  `magick_cli`, which runs the ImageMagick commands (`magick`, or `convert` and
  `identify` for ImageMagick 6). Only the `magick_rock` processor loads the rock.
  So the build compiled a Lua toolchain to install a library nothing loaded.
- luarocks.nvim was only there to provide that same `magick` rock (its spec
  said `rocks = { "magick" }`). Nothing else in the config uses it. molten-nvim
  is a Python remote plugin and does not need luarocks.

## Decision

Turn luarocks support off in lazy.nvim, pin image.nvim to `magick_cli`, remove
luarocks.nvim, and install the ImageMagick CLI.

**Why not install `libreadline-dev` and let the rocks build?** That route compiles
Lua 5.1 and luarocks on every new machine, needs a C toolchain and dev headers,
and only installs a rock that `magick_cli` never loads. More moving parts, nothing
gained.

**Why `rocks = { enabled = false }`, not `build = false` on image.nvim?** We tested
`build = false` in a clean Neovim and it does not work: lazy.nvim's rockspec
package source still sets image.nvim's build to `"rockspec"`, still adds hererocks,
and fails the same way. `rocks.enabled = false` is the switch lazy.nvim's own
error message offers. The other plugins with rockspecs (nvim-cmp, nvim-lspconfig,
plenary.nvim, telescope.nvim) depend only on `lua`, so lazy.nvim never built them
anyway. Turning rocks off changes nothing for them.

**Why no `Lazy! sync`?** It would update 21 unrelated plugins and move the pinned
versions the Mac uses too. That is a separate change.

## Changes

`home/.config/nvim/init.lua`:

```diff
-    {
-        "vhyrro/luarocks.nvim",
-        priority = 1001, -- this plugin needs to run before molten-nvim
-        opts = {
-            rocks = { "magick" },
-        },
-    },
     {
         "3rd/image.nvim",
 ...
         opts = {
             backend = "kitty",
+            -- Runs the ImageMagick commands (magick or convert), so no Lua rock is
+            -- needed. See docs/2026-12-08-lazy-rocks-fix.md
+            processor = "magick_cli",
 ...
+}, {
+    -- No luarocks: the only plugin that wanted rocks was image.nvim (for the
+    -- magick rock), and it uses the magick_cli processor instead. With rocks on,
+    -- lazy.nvim compiles Lua 5.1 via hererocks, which needs readline headers.
+    -- See docs/2026-12-08-lazy-rocks-fix.md
+    rocks = { enabled = false },
 })
```

`packages.txt` (installed by `bootstrap.sh`):

```diff
+imagemagick       # convert/identify: image.nvim's magick_cli processor
```

`home/.config/nvim/lazy-lock.json`: lazy.nvim dropped the `hererocks` and
`luarocks.nvim` entries.

## Commands run

```bash
# Tests in a throwaway Neovim (XDG_CONFIG_HOME/XDG_DATA_HOME etc. pointed at a
# scratch folder), one image.nvim spec each:
#   default spec          -> reproduced the readline.h failure
#   build = false         -> same failure: build stays "rockspec"
#   rocks.enabled = false -> no hererocks, no lazy-rocks, no errors; image.nvim loads

# Real config:
rm -rf ~/.local/share/nvim/lazy-rocks
nvim --headless "+Lazy! install" +qa   # see "Gotcha" below
nvim --headless "+Lazy! install" +qa
rm -rf ~/.local/share/nvim/lazy-rocks  # the first run had recreated it
nvim --headless "+checkhealth lazy" "+w! <scratch>/health-lazy.txt" +qa
```

**Gotcha:** the first `Lazy! install` after the change still built hererocks once,
because lazy.nvim's package cache (`~/.local/state/nvim/lazy/pkg-cache.lua`) still
held image.nvim's old rockspec spec. That run rewrote the cache, and every run
after it was clean. A machine with no old cache does not hit this.

## Verification

- `:checkhealth lazy`: every item OK, including `luarocks disabled`.
- Headless startup, checking every plugin's lazy.nvim tasks: **0 failed**. The
  spec has 35 plugins, with no hererocks or luarocks.nvim, and image.nvim has
  no build step.
- `~/.local/share/nvim/lazy-rocks` is not recreated on startup.
- `require("image")` and the `magick_cli` processor module load.
- After `sudo apt install -y imagemagick` (ImageMagick 6.9.12, which has
  `convert`/`identify` but no `magick`): on a 40x20 PNG made with
  `convert -size 40x20 xc:red test.png`, the processor's `get_format` returned
  `"png"` and `get_dimensions` returned `{ width = 40, height = 20 }`.
- image.nvim has no `:checkhealth` of its own.
- The `goose: not found` message seen at startup came from goose.nvim, which was
  removed from the config afterwards (separate change).

Known limitation: drawing images needs terminal graphics. The config uses the
`kitty` backend. WezTerm only accepts kitty graphics with `enable_kitty_graphics = true`
in `wezterm.lua`, and through WSL it may still not draw. A build that succeeds
does not mean images will show.

## Roll back

The fix is one commit on branch `fix/lazy-rocks`, so `git revert <that commit>`
restores luarocks.nvim, the rocks setting, and the old lockfile entries. Then
start Neovim. With rocks back on, it rebuilds hererocks, which needs
`sudo apt install libreadline-dev`.

## If this happens again on a fresh machine

1. Run `bootstrap.sh`: it installs `imagemagick` from `packages.txt`.
2. Start `nvim` and let lazy.nvim install plugins. Nothing should build rocks.
3. If hererocks or a rockspec build still shows up, check that `rocks.enabled = false`
   is in the `require("lazy").setup(..., opts)` call. Then start Neovim once more
   to refresh `pkg-cache.lua`.
4. If a new plugin really needs rocks, turn rocks back on and add `libreadline-dev`
   to `packages.txt` (hererocks compiles Lua with readline), or install a system
   `luarocks` so hererocks is not needed.
5. `:checkhealth lazy` should report `luarocks disabled` and no errors.
