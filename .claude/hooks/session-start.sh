#!/bin/bash
# SessionStart hook for MixtapeTools.
#
# Installs the runtime dependencies the skills shell out to, so a fresh
# Claude Code on the web session can actually execute /compiledeck,
# /beautiful_deck, /compiletex, /tikz, /newbook, /split-pdf, and the
# referee2 / blindspot / bibcheck pipelines end-to-end.
#
# Skipped: Stata (commercial, can't be installed in the sandbox).
# Optional: R — set MIXTAPETOOLS_INSTALL_R=true to include it.
#
# Idempotent: re-running is safe; each step short-circuits if the
# dependency is already present.

set -euo pipefail

# Only run in the managed remote sandbox. On a local machine we leave the
# user's system alone.
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

log() { echo "[session-start] $*" >&2; }

export DEBIAN_FRONTEND=noninteractive

apt_updated=false
apt_update_once() {
  if [ "$apt_updated" = false ]; then
    # Some web sandboxes ship third-party PPAs (deadsnakes, ondrej/php) that
    # are blocked by the network policy. They have nothing to do with our
    # deps — restrict update to the main Ubuntu archive so a 403 on an
    # unrelated PPA doesn't take down the whole hook.
    apt-get update -qq \
      -o Dir::Etc::sourceparts=- \
      -o Dir::Etc::sourcelist=/etc/apt/sources.list.d/ubuntu.sources \
      -o APT::Get::List-Cleanup=0
    apt_updated=true
  fi
}

# --- LaTeX (beamer-capable subset) -------------------------------------
# Needed by: compiledeck, beautiful_deck, compiletex, newbook,
# referee2 (deck mode), tikz (math mode only reads source, but the
# downstream compile uses these packages).
if ! command -v pdflatex >/dev/null 2>&1; then
  log "Installing LaTeX (beamer-capable subset)..."
  apt_update_once
  apt-get install -y --no-install-recommends \
    texlive-latex-recommended \
    texlive-latex-extra \
    texlive-fonts-recommended \
    texlive-fonts-extra \
    texlive-pictures \
    texlive-science \
    latexmk
else
  log "pdflatex already present — skipping LaTeX install."
fi

# --- Python: PyPDF2 ----------------------------------------------------
# Needed by: split-pdf (splits academic PDFs into 4-page chunks).
# Ubuntu 24.04 enforces PEP 668; --break-system-packages is appropriate
# in this ephemeral container.
if ! python3 -c "import PyPDF2" >/dev/null 2>&1; then
  log "Installing PyPDF2..."
  python3 -m pip install --quiet --break-system-packages PyPDF2
else
  log "PyPDF2 already present — skipping."
fi

# --- Optional: R -------------------------------------------------------
# Needed by: referee2 code-mode cross-language replication. Big install
# (~200MB), so opt-in via env var.
if [ "${MIXTAPETOOLS_INSTALL_R:-false}" = "true" ] && ! command -v Rscript >/dev/null 2>&1; then
  log "Installing R (r-base-core)..."
  apt_update_once
  apt-get install -y --no-install-recommends r-base-core
fi

log "Done."
