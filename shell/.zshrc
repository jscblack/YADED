# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
# Initialization code that may require console input (password prompts, [y/n]
# confirmations, etc.) must go above this block; everything else may go below.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

export LANG='en_US.UTF-8'
export LANGUAGE='en_US:en'
export LC_ALL='en_US.UTF-8'
export TERM="${TERM:-xterm-256color}"

##### Zsh / Oh-My-Zsh Configuration
export ZSH="/opt/oh-my-zsh"
zstyle ':omz:update' mode disabled
ZSH_THEME="powerlevel10k/powerlevel10k"

mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}"
ZSH_COMPDUMP="${XDG_CACHE_HOME:-$HOME/.cache}/.zcompdump-${HOST}-${ZSH_VERSION}"
fpath+="${ZSH}/custom/plugins/zsh-completions/src"

plugins=(git zsh-autosuggestions zsh-completions zsh-safe-rm zsh-syntax-highlighting)

source "$ZSH/oh-my-zsh.sh"

##### NVM & User Local Binaries
export NVM_DIR="/opt/nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"
export PATH="$HOME/.local/bin:$PATH"

# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
