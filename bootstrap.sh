#!/usr/bin/env bash
# bootstrap.sh — take a bare macOS or Ubuntu machine to a working miconfig in one command.
#
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/montanaromi/miconfig/master/bootstrap.sh)"
#
# Steps: git → clone → submodules (HTTPS, no SSH key needed) → setup.sh → Claude Code
#        → install.py → optional GitHub SSH login. Idempotent: re-run it any time.
#
# Environment knobs:
#   MICONFIG_DIR=~/Lab/Utils/miconfig   where to clone
#   MICONFIG_BRANCH=master              branch to clone
#   MICONFIG_EXTRAS=all|a,c,f           pre-answer setup.sh's optional-extras prompt
#   MICONFIG_SKIP_SETUP=1               configs only (skip package provisioning)
#   MICONFIG_SKIP_NVIM=1                no neovim package, mivim submodule or ~/.config/nvim link
#   MICONFIG_SKIP_CLAUDE=1              don't install Claude Code
#   MICONFIG_SKIP_GITHUB=1              don't offer `gh auth login`
set -euo pipefail

REPO_URL="https://github.com/montanaromi/miconfig.git"
DIR="${MICONFIG_DIR:-$HOME/Lab/Utils/miconfig}"
BRANCH="${MICONFIG_BRANCH:-master}"
OS="$(uname -s)"
WARNINGS=""

say()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '  \033[33m! %s\033[0m\n' "$*"; WARNINGS="${WARNINGS}  - $*\n"; }
has()  { command -v "$1" >/dev/null 2>&1; }

# Prompts in setup.sh and install.py need a terminal. Under `curl … | bash` stdin is the
# pipe, so reattach the controlling terminal when there is one.
if [ ! -t 0 ] && (exec </dev/tty) 2>/dev/null; then
  exec </dev/tty
fi

# ─── 1. git ──────────────────────────────────────────────────────────
say "Checking for git"
if [ "$OS" = "Darwin" ]; then
  if ! xcode-select -p >/dev/null 2>&1; then
    echo "  Installing Xcode Command Line Tools (accept the dialog that opens)..."
    xcode-select --install >/dev/null 2>&1 || true
    until xcode-select -p >/dev/null 2>&1 && git --version >/dev/null 2>&1; do sleep 10; done
  fi
elif ! has git || ! has make || ! has curl || ! has python3; then
  sudo apt-get update -qq
  sudo apt-get install -y -qq git make curl python3
fi
echo "  $(git --version)"

# ─── 2. clone or update ──────────────────────────────────────────────
say "Getting miconfig into $DIR"
if [ -d "$DIR/.git" ]; then
  if [ -z "$(git -C "$DIR" status --porcelain --ignore-submodules)" ]; then
    git -C "$DIR" pull --ff-only --quiet || warn "could not fast-forward $DIR; using it as is"
  else
    warn "$DIR has local changes; not pulling"
  fi
else
  mkdir -p "$(dirname "$DIR")"
  git clone --quiet --branch "$BRANCH" "$REPO_URL" "$DIR"
fi
cd "$DIR"

# ─── 3. submodules ───────────────────────────────────────────────────
# .gitmodules uses SSH URLs, but a new machine has no key on GitHub yet. Fetch over
# HTTPS for this one command; the stored remotes stay SSH for later pushes.
if [ "${MICONFIG_SKIP_NVIM:-0}" = "1" ]; then
  SUBMODULES="claude-config"
else
  SUBMODULES="nvim claude-config"
fi
export MICONFIG_SKIP_NVIM="${MICONFIG_SKIP_NVIM:-0}"   # setup.sh and install.py read it too
say "Fetching submodules ($SUBMODULES)"
# shellcheck disable=SC2086
git -c url."https://github.com/".insteadOf="git@github.com:" \
  submodule update --init --recursive --quiet -- $SUBMODULES
git submodule status | sed 's/^/  /'

# ─── 4. provision ────────────────────────────────────────────────────
if [ "${MICONFIG_SKIP_SETUP:-0}" != "1" ]; then
  say "Provisioning packages, languages and shell (setup.sh; asks for your sudo password)"
  bash ./setup.sh || warn "setup.sh exited with an error; re-run 'make setup' after fixing it"
else
  say "Skipping setup.sh (MICONFIG_SKIP_SETUP=1)"
fi

# setup.sh writes PATH changes into ~/.zshrc, which this shell never reads. Pick up the
# tools it just installed so the remaining steps can use them.
for brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  [ -x "$brew" ] && eval "$("$brew" shellenv)" && break
done
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
# shellcheck disable=SC1091
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" >/dev/null 2>&1 || true
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# ─── 5. Claude Code ──────────────────────────────────────────────────
if [ "${MICONFIG_SKIP_CLAUDE:-0}" != "1" ]; then
  say "Checking for Claude Code"
  if has claude; then
    echo "  $(claude --version 2>/dev/null || echo installed)"
  elif curl -fsSL https://claude.ai/install.sh | bash; then
    export PATH="$HOME/.local/bin:$PATH"
  elif has npm; then
    npm install -g @anthropic-ai/claude-code || warn "Claude Code install failed"
  else
    warn "Claude Code not installed (no installer reachable and no npm); see https://docs.anthropic.com/en/docs/claude-code"
  fi
fi

# ─── 6. link configs ─────────────────────────────────────────────────
say "Linking configs (Claude skills, git aliases, bin commands$([ "$MICONFIG_SKIP_NVIM" = 1 ] || echo ', nvim'))"
mkdir -p "$HOME/.claude"
python3 ./install.py || warn "install.py reported an error; re-run 'make install'"

# ─── 7. GitHub over SSH (optional, needed only to push) ─────────────
if [ "${MICONFIG_SKIP_GITHUB:-0}" != "1" ] && has gh && [ -t 0 ]; then
  if gh auth status >/dev/null 2>&1; then
    say "GitHub CLI already signed in"
  else
    say "Sign in to GitHub (uploads ~/.ssh/id_ed25519.pub so you can push)"
    read -rp "  Do it now? [Y/n] " answer
    case "${answer:-Y}" in
      [Nn]*) echo "  Later: gh auth login -h github.com -p ssh -w" ;;
      *) gh auth login -h github.com -p ssh -w || warn "gh auth login did not finish" ;;
    esac
  fi
fi

# ─── done ────────────────────────────────────────────────────────────
say "miconfig is ready in $DIR"
if [ -n "$WARNINGS" ]; then
  printf '\n  Finished with warnings:\n%b' "$WARNINGS"
fi
cat <<EOF

  Next:
    exec zsh          # load the new shell config
    claude            # sign in once; your skills are already linked

  Re-run this script any time; finished steps are skipped.
EOF
