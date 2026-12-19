# Cautiously export 'vim' as an editor - it will immediately break ^R and so on
# keybindings in some cases.
export EDITOR="nvim"
export LANG=en_US.UTF-8
export LC_ALL=${LANG}

# Plugin manager: zinit (https://github.com/zdharma-continuum/zinit)
source "$HOME/.zinit/zinit.zsh"

# Notifications in system UI when a command is done
zinit light marzocchi/zsh-notify
# Show suggestions in the same line while typing
zinit light zsh-users/zsh-autosuggestions
# Extra command completions (only adds to fpath, compinit runs later in ~/.rc)
zinit light zsh-users/zsh-completions

# Settings for zsh-notify plugin
zstyle ':notify:*' error-title "Failed in #{time_elapsed}"
zstyle ':notify:*' success-title "Success in #{time_elapsed}"
zstyle ':notify:*' command-complete-timeout 5
zstyle ':notify:*' enable-on-ssh yes

# Prompt: cwd + git (branch, ⇡/⇣ and dirty markers — all computed by
# vcs_info in ~/.rc/zsh-git-functions) + python environment.
# It MUST be in singlequotes. Otherwise, promptsubst will not be working
_PROMPT_FULL='
%{$fg_no_bold[cyan]%}%3~%{$reset_color%} ${vcs_info_msg_0_} $(pyvenv)
$(red_green) '
_PROMPT_MIN='
$(red_green) '
PROMPT="$_PROMPT_FULL"

# On Enter, temporarily simplify the prompt (clean scrollback), then
# execute the line. Both variants live in one place.
del-prompt-on-enter() {
  PROMPT="$_PROMPT_MIN"
  zle reset-prompt
  PROMPT="$_PROMPT_FULL"
  zle accept-line
}

# Show the vi-mode indicator in the right prompt
function zle-line-init zle-keymap-select {
    VIM_PROMPT="%{$fg_bold[yellow]%} [% NORMAL]% %{$reset_color%}"
    RPS1="${${KEYMAP/vicmd/$VIM_PROMPT}/(main|)/}"
    zle reset-prompt
}

# To avoid getting this rc file bigger, just get settings from other files
for FILE in "$HOME"/.rc/* ; do
  source "$FILE"
done

# fzf shell integration: ^R history, ^T files, Alt-C cd, ** completion.
# Loaded after ~/.rc so it owns ^R; its ^I widget chains onto the Tab
# handler from zsh-interactive-cd instead of replacing it.
source <(fzf --zsh)

# yandex-cloud CLI: PATH eagerly, completions lazily (the file is 3.7 MB
# and used rarely)
[ -f "$HOME/yandex-cloud/path.bash.inc" ] && source "$HOME/yandex-cloud/path.bash.inc"
yc() {
  unfunction yc
  [ -f "$HOME/yandex-cloud/completion.zsh.inc" ] && source "$HOME/yandex-cloud/completion.zsh.inc"
  yc "$@"
}

code () { VSCODE_CWD="$PWD" open -n -b "com.microsoft.VSCode" --args "$@" ; }
export PATH="/opt/homebrew/opt/mysql-client/bin:$PATH"

# Syntax highlighting must be loaded last
zinit light zsh-users/zsh-syntax-highlighting