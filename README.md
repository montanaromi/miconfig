<!-- Shields bar -->
[![Contributors][contributors-shield]][contributors-url]
[![Forks][forks-shield]][forks-url]
[![Stargazers][stars-shield]][stars-url]
[![Issues][issues-shield]][issues-url]
[![License][license-shield]][license-url]
[![LinkedIn][linkedin-shield]][linkedin-url]

<!-- Project header -->
<div align="center">
  <h1>miconfig</h1>
  <p>Dev environment provisioning and config management. One repo, one command, any machine.</p>
  <a href="https://github.com/montanaromi/miconfig"><strong>Explore the docs</strong></a>
  &middot;
  <a href="https://github.com/montanaromi/miconfig/issues/new?labels=bug">Report Bug</a>
  &middot;
  <a href="https://github.com/montanaromi/miconfig/issues/new?labels=enhancement">Request Feature</a>
</div>

<details>
  <summary>Table of Contents</summary>
  <ol>
    <li><a href="#about-the-project">About The Project</a></li>
    <li><a href="#built-with">Built With</a></li>
    <li><a href="#getting-started">Getting Started</a></li>
    <li><a href="#usage">Usage</a></li>
    <li><a href="#structure">Structure</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#contact">Contact</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>

---

## About The Project

miconfig is a single repo that provisions a dev machine from scratch and keeps configs in sync across machines. It handles everything from system packages to shell configuration, and works on both macOS and Ubuntu.

The provisioner runs in 6 idempotent phases. Each phase detects what's already installed and skips it, so the script is safe to re-run at any time. Guest accounts get the same dev tools with limited sudo, keeping shared machines clean.

Config management is handled through git submodules (neovim, Claude Code) and a symlink installer that places configs in their OS-specific locations.

## Built With

[![Python][python-shield]][python-url]
[![Bash][bash-shield]][bash-url]
[![JavaScript][javascript-shield]][javascript-url]

## Getting Started

### Prerequisites

- Git
- macOS or Ubuntu/Debian
- Internet connection (for package downloads)

### Installation

**Fresh machine (one command):**

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/montanaromi/miconfig/master/bootstrap.sh)"
```

`bootstrap.sh` does everything in order:

1. Installs git (Xcode Command Line Tools on macOS, apt on Ubuntu).
2. Clones the repo to `~/Lab/Utils/miconfig`.
3. Fetches the submodules over HTTPS, so no SSH key is needed yet.
4. Runs `setup.sh` (it asks for your sudo password).
5. Installs Claude Code if it's missing.
6. Runs `install.py` to link the configs.
7. Offers `gh auth login` to put your new SSH key on GitHub.

Re-running it is safe, and finished steps are skipped. Environment variables:

| Variable | Effect |
|----------|--------|
| `MICONFIG_DIR` | Clone location (default `~/Lab/Utils/miconfig`) |
| `MICONFIG_EXTRAS=all` or `a,c,f` | Pre-answer the optional-extras prompt |
| `MICONFIG_SKIP_SETUP=1` | Configs only; skip package provisioning |
| `MICONFIG_SKIP_NVIM=1` | No Neovim: skips the package, the `nvim/` submodule and the `~/.config/nvim` link (also works with `make setup` / `make install`) |
| `MICONFIG_SKIP_CLAUDE=1` / `MICONFIG_SKIP_GITHUB=1` | Skip the Claude Code install / the GitHub sign-in |

Example of an unattended full install: `MICONFIG_EXTRAS=all /bin/bash -c "$(curl -fsSL …/bootstrap.sh)"`.

**Already cloned:** `make bootstrap`. That runs the same script, or use `make setup` / `make install` separately.

## Usage

### `make setup`

Provisions a dev machine in 6 phases. Detects macOS vs Linux and installs accordingly.

| Phase | What | macOS | Ubuntu |
|-------|------|-------|--------|
| 1 | System packages (git, neovim, ffmpeg, supabase, snyk, ...) | Homebrew | apt |
| 2 | Docker & infrastructure (Docker, gh, kubectl, helm, k3d, UFW) | — | apt repos |
| 3 | Go, pyenv (3.12 + 3.13), nvm (LTS), Rust | same | same |
| 4 | zsh, Oh My Zsh, SSH key, .zshrc integrations | same | same |
| 5 | `~/Lab/{Work,Sandbox,Utils}`, `~/notes/`, journal system | same | same |
| 6 | Optional extras — interactive category prompt (see below) | brew cask | apt / snap |

Phase 6 prompts you to choose from three categories:

| Category | What's included |
|----------|----------------|
| **Apps** | 1Password, Docker Desktop, iTerm2, Arc, Slack, Spotify, Postman, JetBrains Toolbox, Figma, Claude, UTM, ngrok, git-credential-manager |
| **Cloud** | Google Cloud SDK, Azure CLI, Vercel CLI, .NET SDK |
| **Fonts** | Fira Code, JetBrains Mono, Roboto, Noto, Open Sans, Lato, Inconsolata |

Run a single phase:

```bash
./setup.sh --phase 3
```

Pre-select Phase 6 categories non-interactively:

```bash
MICONFIG_EXTRAS=all ./setup.sh --phase 6   # install all categories
MICONFIG_EXTRAS=a,f ./setup.sh --phase 6   # apps + fonts only
```

Guest accounts (limited sudo) automatically skip phases 1, 2, and 6.

### `make guest`

Creates a guest dev account named `agent-<name>` with limited sudo (apt/snap only) and runs setup as that user.

```bash
make guest            # prompts for name + password
make guest NAME=fde   # skip prompt, creates agent-fde
```

### `make install`

Symlinks neovim and Claude Code configs into their OS-specific locations, sets up git aliases, and runs each submodule's installer.

### `make sync`

Updates all git submodules. Temporarily rewrites HTTPS URLs to SSH for environments with only SSH auth, then restores the originals. Pass a branch with `make sync BRANCH=qa`.

### `archie-sync`

Available as a shell command in any git repo, not just miconfig — it acts on whatever repo your current directory belongs to.

```bash
archie-sync                  # sync submodules to their tracked branches
archie-sync qa               # put this repo and every submodule on qa
archie-sync qa --stash       # stash uncommitted work first, restore after
archie-sync qa --no-parent   # submodules only; leave the parent's branch alone
archie-sync qa --json        # machine-readable summary
```

**Branch fallback.** A submodule with no `qa` branch is synced to its own default branch instead, and the run reports which ones fell back. You always end up with a complete working tree.

**Uncommitted changes.** The run aborts before touching anything and lists what's dirty. `--stash` opts in to stashing first and restoring afterwards.

**Stash ledger.** Every auto-stash is recorded in `.archie-sync-stashes.json` at the parent repo root (gitignored) with its stash SHA and an absolute `recover_with` command, so stashed work stays findable by you or an agent even when a restore conflicts. On conflict the branch is left clean and the stash is kept on the stack rather than leaving conflict markers behind.

**Never force-resets.** A branch whose local commits have diverged from its remote is reported and left alone, not overwritten.

## Structure

```
miconfig/
  bootstrap.sh          one-command install: clone, submodules, setup, Claude Code, install
  setup.sh              cross-platform machine provisioner (phases 1-6)
  guest.sh              guest account creator (agent-<name>)
  install.py            config symlinker + git alias setup
  install_repos.py      TUI for cloning Blitzy-Sandbox org repos
  sync-submodules.py    submodule updater (HTTPS-to-SSH rewrite)
  Makefile              entry points: setup, guest, install, sync
  bin/
    archie-sync         run sync-submodules.py against the current repo
  shell-config.d/       drop-ins copied to ~/.shell-config.d by setup.sh
    journal.sh          journal/note/todo commands
    archie-sync.sh      archie-sync shell function (works without PATH changes)
  nvim/                 neovim config (submodule: mivim)
  claude-config/        Claude Code config (submodule)
  nvimcollab/           real-time neovim collaboration prototype
    nvim-plugin/        neovim sidecar client (Yjs + WebSocket)
    server/             WebSocket relay server
    web/                browser-based collaborative editor (CodeMirror + Yjs)
  docs/
    superpowers/        Claude Code skill documentation
```

### Submodules

| Path | Repo | Purpose |
|------|------|---------|
| `nvim/` | [mivim](https://github.com/montanaromi/mivim) | Neovim configuration |
| `claude-config/` | [claude-config](https://github.com/montanaromi/claude-config) | Claude Code settings |

### Shell Config

`setup.sh` installs into `~/.zshrc` and `~/.shell-config.d/`:

- **Oh My Zsh** with `xiong-chiamiov-plus` theme
- **pyenv**, **nvm**, **cargo** PATH integrations
- **Journal system** with `journal`, `note`, `todo`, `todos` commands
- **`archie-sync`** submodule sync, usable from any git repo
- Aliases: `vim` to nvim, `blitz` to `~/Lab/Work`, `sandbox` to `~/Lab/Sandbox`

## Contributing

Contributions make the open source community an amazing place to learn, inspire, and create. Any contributions you make are **greatly appreciated**.

1. Fork the Project
2. Create your Feature Branch (`git checkout -b feature/amazing-feature`)
3. Commit your Changes (`git commit -m 'Add amazing feature'`)
4. Push to the Branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## License

Distributed under the MIT License. See `LICENSE` for more information.

## Contact

Michael Montanaro

Project Link: [https://github.com/montanaromi/miconfig](https://github.com/montanaromi/miconfig)

## Acknowledgments

- [Oh My Zsh](https://ohmyz.sh/)
- [pyenv](https://github.com/pyenv/pyenv)
- [nvm](https://github.com/nvm-sh/nvm)
- [Neovim](https://neovim.io/)

---

<!-- Reference-style links -->
[contributors-shield]: https://img.shields.io/github/contributors/montanaromi/miconfig.svg?style=flat
[contributors-url]: https://github.com/montanaromi/miconfig/graphs/contributors
[forks-shield]: https://img.shields.io/github/forks/montanaromi/miconfig.svg?style=flat
[forks-url]: https://github.com/montanaromi/miconfig/network/members
[stars-shield]: https://img.shields.io/github/stars/montanaromi/miconfig.svg?style=flat
[stars-url]: https://github.com/montanaromi/miconfig/stargazers
[issues-shield]: https://img.shields.io/github/issues/montanaromi/miconfig.svg?style=flat
[issues-url]: https://github.com/montanaromi/miconfig/issues
[license-shield]: https://img.shields.io/github/license/montanaromi/miconfig.svg?style=flat
[license-url]: https://github.com/montanaromi/miconfig/blob/main/LICENSE
[linkedin-shield]: https://img.shields.io/badge/-LinkedIn-blue.svg?style=flat&logo=linkedin
[linkedin-url]: https://linkedin.com/in/michael-montanaro
[python-shield]: https://img.shields.io/badge/Python-3776AB?style=flat&logo=python&logoColor=white
[python-url]: https://python.org
[bash-shield]: https://img.shields.io/badge/Bash-4EAA25?style=flat&logo=gnubash&logoColor=white
[bash-url]: https://www.gnu.org/software/bash/
[javascript-shield]: https://img.shields.io/badge/JavaScript-F7DF1E?style=flat&logo=javascript&logoColor=black
[javascript-url]: https://developer.mozilla.org/en-US/docs/Web/JavaScript
