# Osprey additions for interactive fish, the same as bash and zsh get (/usr/share/osprey/bashrc.sh).
status is-interactive; or exit

alias a='osprey-agent'
alias c='osprey-agent claude'
alias cx='osprey-agent codex'
alias gem='osprey-agent gemini'
alias oc='osprey-agent opencode'
alias ask='osprey-ask'

if command -q mise; mise activate fish | source; end
if command -q starship; starship init fish | source; end
