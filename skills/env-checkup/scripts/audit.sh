#!/bin/bash
# env-checkup read-only audit. NO edits, NO secret values printed.
# Steps 1-2 (Inventory + Triple-check) of the env-checkup skill.
# Usage: bash audit.sh
set -u
H="$HOME"
say() { printf '\n=== %s ===\n' "$*"; }

say "SHELL / login env"
echo "SHELL=$SHELL  ($($SHELL --version 2>/dev/null | head -1))"
echo "ZDOTDIR=${ZDOTDIR:-(unset -> rc files load from \$HOME)}"

say "Standard dotfiles (present/absent)"
for f in .zshrc .zshenv .zprofile .zlogin .zenv .bashrc .bash_profile .profile \
         .inputrc .gitconfig .gitignore_global .npmrc .nvmrc .vimrc .tmux.conf \
         .mackup.cfg .config/fish/config.fish .node_path .zshrc.pre-oh-my-zsh; do
  if [ -e "$H/$f" ]; then printf '  [x] %-26s %s bytes\n' "$f" "$(stat -f '%z' "$H/$f" 2>/dev/null || stat -c '%s' "$H/$f" 2>/dev/null)"
  else printf '  [ ] %-26s (absent)\n' "$f"; fi
done

say "Backup tooling (Mackup) + storage mount"
if [ -e "$H/.mackup.cfg" ]; then
  cat "$H/.mackup.cfg"
  p="$(awk -F'= *' '/^path/{print $2}' "$H/.mackup.cfg")"
  eng="$(awk -F'= *' '/^engine/{print $2}' "$H/.mackup.cfg")"
  if [ "$eng" = "file_system" ] && [ -n "${p:-}" ]; then
    [ -d "$p" ] && echo "  storage MOUNTED: $p" || echo "  storage NOT mounted: $p (rely on local backup)"
  fi
else echo "  no ~/.mackup.cfg"; fi
echo "  mackup binary: $(command -v mackup || echo 'not installed')"

say "Referenced tools exist?"
for t in zsh bash fish starship eza brew gh git git-lfs node vim tmux; do
  printf '  %-9s %s\n' "$t" "$(command -v "$t" 2>/dev/null || echo MISSING)"
done
# nvm is a shell FUNCTION (loaded in interactive zsh), invisible to `command -v`
# in this non-interactive probe — detect it by its install instead, or the skill's
# "remove config for missing tools" rule would wrongly target a present nvm.
if [ -s "$H/.nvm/nvm.sh" ] || [ -s "$(brew --prefix 2>/dev/null)/opt/nvm/nvm.sh" ]; then
  printf '  %-9s %s\n' "nvm" "present (shell function; NVM_DIR=$H/.nvm)"
else printf '  %-9s %s\n' "nvm" "MISSING"; fi

say "zcompdump caches (clear ones older than ~a few days; fresh ones are fine)"
ls -1t "$H"/.zcompdump* "${ZDOTDIR:-$H}"/.zcompdump* 2>/dev/null | sort -u \
  | while read -r f; do printf '  %s  %s\n' "$(stat -f '%Sm' -t '%Y-%m-%d' "$f" 2>/dev/null)" "$f"; done \
  || echo "  none"

say "Load-order audit (compinit / fpath / ZDOTDIR / nvm / PATH / NODE_OPTIONS)"
for f in .zshenv .zprofile .zshrc .zshrc.pre-oh-my-zsh; do
  [ -e "$H/$f" ] || continue
  echo "  --- $f ---"
  grep -nE 'compinit|fpath|zcompdump|ZDOTDIR|typeset -U|path=\(|PATH=|nvm|NODE_OPTIONS' "$H/$f" \
    | sed -E 's/(=")[^"]*(")/\1<redacted>\2/g' | sed 's/^/    /'
done

say "Orphan check (confirm with grep before flagging)"
for cand in .zshrc.pre-oh-my-zsh .zenv .node_path; do
  [ -e "$H/$cand" ] || continue
  if grep -rqs "$cand" "$H"/.zsh* "$H"/.bash* "$H"/.profile 2>/dev/null; then
    echo "  $cand: referenced (NOT an orphan)"
  else echo "  $cand: NOT sourced anywhere -> orphan candidate"; fi
done

say "git-lfs config vs binary"
git config --list 2>/dev/null | grep -q 'filter.lfs' && {
  command -v git-lfs >/dev/null && echo "  lfs filters present + git-lfs installed (OK)" \
    || echo "  lfs filters present but git-lfs MISSING -> 'brew install git-lfs && git lfs install'"; } \
  || echo "  no lfs filters"

say "LIVE PATH dup measurement (fresh login+interactive shell)"
if [ "$(basename "$SHELL")" = "zsh" ]; then
  zsh -lic '
    print -r -- "  rc loaded: ok"
    print -r -- "  PATH_TOTAL=${#path}  PATH_UNIQUE=$(printf "%s\n" $path | sort -u | wc -l | tr -d " ")"
    d=$(printf "%s\n" $path | sort | uniq -d); print -r -- "  duplicates: ${d:-(none)}"
    print -r -- "  nvm entries: $(printf "%s\n" $path | grep -c "\.nvm")"
    print -r -- "  NODE_OPTIONS exported: ${NODE_OPTIONS:-(unset)}"
  ' 2>&1 | grep -viE 'KEY|TOKEN|PASSWORD|SECRET'
else
  echo "  (non-zsh shell: adapt — e.g. bash -lic, fish -lc)"
fi
echo
echo "audit complete (read-only)."
