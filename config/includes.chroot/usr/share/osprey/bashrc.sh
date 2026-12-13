# Osprey additions for interactive bash (sourced from /etc/bash.bashrc) and zsh (~/.zshrc, written by
# `osprey-get install zsh`). fish gets the same from /usr/share/fish/vendor_conf.d/osprey.fish.
_osprey_sh=bash; [ -z "${ZSH_VERSION:-}" ] || _osprey_sh=zsh

# Coding agents in the current folder (snapshotted, so `osprey-agent undo` can revert a session).
alias a='osprey-agent'              # your default agent (osprey-agent default NAME)
alias c='osprey-agent claude'
alias cx='osprey-agent codex'
alias gem='osprey-agent gemini'
alias oc='osprey-agent opencode'
alias ask='osprey-ask'              # ask "how do I undo a git rebase"

# Per-project tool versions (.tool-versions, mise.toml) switch as you cd.
if command -v mise >/dev/null 2>&1; then eval "$(mise activate $_osprey_sh)"; fi
# The starship prompt, while it's installed (osprey-get install starship; removing it brings the old prompt back).
if command -v starship >/dev/null 2>&1; then eval "$(starship init $_osprey_sh)"; fi
unset _osprey_sh
