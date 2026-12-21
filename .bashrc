#!/usr/bin/env bash

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$HOME/.local/bin"

# WSL detection: the kernel string is reliable even under sudo/ssh, where WSL_DISTRO_NAME may be unset.
# WSL-only settings live in ~/.bashrc.wsl so this file stays portable to the Alma servers.
# Uses the read builtin rather than grep to avoid starting a process on every shell.
kernelRelease=""
[[ -r /proc/sys/kernel/osrelease ]] && read -r kernelRelease < /proc/sys/kernel/osrelease
if [[ -n "${WSL_DISTRO_NAME:-}" || "${kernelRelease,,}" == *microsoft* ]]; then
    export IS_WSL=1
    [[ -f "$HOME/.bashrc.wsl" ]] && source "$HOME/.bashrc.wsl"
fi
unset kernelRelease

[[ -d /usr/local/cuda/bin ]] && export PATH="$PATH:/usr/local/cuda/bin"
[[ -d /usr/local/cuda-13.3/bin ]] && export PATH="$PATH:/usr/local/cuda-13.3/bin"
[[ -d "$HOME/.fzf/bin" ]] && export PATH="$PATH:$HOME/.fzf/bin"

if [[ -x /usr/local/go/bin/go ]]; then
    export PATH="$HOME/code/go/bin:$PATH"
fi

if command -v cargo &> /dev/null; then
    export PATH="$PATH:$HOME/.cargo/bin"
    export RUSTFLAGS="-C target-cpu=native -C codegen-units=1 -C strip=symbols"
    export CARGO_PROFILE_RELEASE_LTO="thin"
fi

# System-wide bashrc. Ubuntu/Debian, Arch and Void build bash to load theirs
# (/etc/bash.bashrc, /etc/bash/bashrc) automatically for interactive shells, so
# sourcing it here would run it twice. Fedora/RHEL/Alma don't, so we must.
# Costs ~25 ms on Fedora (mostly bash_completion); worth it for system tab completion.
# shellcheck disable=SC1091 # system file, not present on every distro
[[ -f /etc/bashrc ]] && source /etc/bashrc

# Per-distro settings: ~/.bashrc.<ID>, ID from /etc/os-release (ubuntu, fedora, void, ...).
# If no file matches ID, each ID_LIKE entry is tried in order, so Alma (ID_LIKE="rhel centos
# fedora") and RHEL (ID_LIKE="fedora") use ~/.bashrc.fedora until they get their own file.
# DISTRO_RC records which file was loaded (empty if none). Parsed with builtins: no subshell.
DISTRO_ID="" DISTRO_RC="" distroLike=""
if [[ -r /etc/os-release ]]; then
    while IFS='=' read -r osKey osValue; do
        osValue="${osValue//\"/}"
        case "$osKey" in
            ID) DISTRO_ID="$osValue" ;;
            ID_LIKE) distroLike="$osValue" ;;
        esac
    done < /etc/os-release
fi
export DISTRO_ID
# shellcheck disable=SC2086 # ID_LIKE is a space-separated list; splitting is intended
for distroName in $DISTRO_ID $distroLike; do
    if [[ -f "$HOME/.bashrc.$distroName" ]]; then
        DISTRO_RC="$HOME/.bashrc.$distroName"
        # shellcheck disable=SC1090 # path depends on the distro
        source "$DISTRO_RC"
        break
    fi
done
export DISTRO_RC
unset osKey osValue distroLike distroName

[[ -d "/usr/local/cuda-13.3/lib64" ]] && export LD_LIBRARY_PATH="${LD_LIBRARY_PATH}:/usr/local/cuda-13.3/lib64"

# Editor is set per distro (~/.bashrc.<distro>). Fallback for a distro with no file:
if [[ -z "$DISTRO_RC" ]]; then
    if [[ -x "$HOME/.cargo/bin/hx" ]]; then
        export EDITOR="$HOME/.cargo/bin/hx" SYSTEMD_EDITOR="$HOME/.cargo/bin/hx" VISUAL="$HOME/.cargo/bin/hx"
    elif [[ -e "/usr/bin/hx" ]]; then
        export EDITOR="/usr/bin/hx" SYSTEMD_EDITOR="/usr/bin/hx" VISUAL="/usr/bin/hx"
    else
        export EDITOR="/usr/bin/vi" SYSTEMD_EDITOR="/usr/bin/vi" VISUAL="/usr/bin/vi"
    fi
fi

export TERM='xterm-256color'
export LS_COLORS='di=1;97;100:ln=36:ex=31'

# fzf key bindings/completion. Running `fzf --bash` costs ~11 ms per shell, so its output is
# cached and regenerated only when the fzf binary is newer than the cache (after an upgrade).
# `hash` fills BASH_CMDS with fzf's path without starting a subshell. Delete the cache to force a refresh.
if hash fzf 2> /dev/null; then
    fzfCache="$HOME/.cache/fzf.bash"
    if [[ ! -s "$fzfCache" || "${BASH_CMDS[fzf]}" -nt "$fzfCache" ]]; then
        mkdir -p "${fzfCache%/*}"
        fzf --bash > "$fzfCache"
    fi
    # shellcheck disable=SC1090 # cache file is generated above at runtime
    source "$fzfCache"
    unset fzfCache
fi
command -v zellij &> /dev/null && eval "$(zellij setup --generate-completion bash)"

shopt -s histappend
shopt -s cmdhist
HISTCONTROL=ignoredups:ignorespace
HISTSIZE=-1
HISTFILESIZE=-1
HISTFILE="$HOME/.bash_history"

bind '"\e[A": history-search-backward'
bind '"\e[B": history-search-forward'

shopt -s cdable_vars 2>/dev/null

[[ -d "$HOME/.nvm" ]] && export NVM_DIR="$HOME/.nvm"
[[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"

if [[ -s ~/.todo ]]; then
    echo -e "\033[36m--- TODOs ---\033[0m"
    cat ~/.todo
    echo -e "\033[36m-------------\033[0m"
fi

for file in "$HOME/.aliases" "$HOME/.cargo/env" "$HOME/.functions" "$HOME/.nav" "$HOME/.prompt" "$HOME/.fzf_commands.sh"; do
    [[ -f "$file" ]] && source "$file"
done

set -o vi

[[ -f "$HOME/.inputrc" ]] && bind -f ~/.inputrc
