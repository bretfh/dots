#!/bin/sh
# Exercise the actual Guix Home editor and normal startup in a disposable HOME.
set -eu
unset DOTS_USER DOTS_HOSTNAME DOTS_SITE
root=$PWD
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dots-editor.XXXXXX")
echo "Testing Emacs in $tmp"
"$root/bin/dots" init --desktop --user ada --host laptop --site "$tmp/site"
home=$("$root/bin/dots" build home --site "$tmp/site" --host laptop --user ada)
profile=$home/profile
test ! -e "$home/files/.config/emacs/init.el"
test -f "$profile/share/emacs/site-lisp/dots-starter.el"
export PATH="$profile/bin:$PATH" EMACSLOADPATH="$profile/share/emacs/site-lisp:"
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME EMACSDATA EMACSPATH
cd "$tmp"
export HOME="$tmp/empty"
mkdir "$HOME"
# Ordinary terminal startup, with no --eval or file to change the welcome choice.
# Emacs processes queued input once initialization is complete.
run_editor() {
  : >checked
  printf '\033:(let ((b (buffer-name))) (with-temp-file "checked" (princ b (current-buffer))) (kill-emacs))\r' |
    TERM=xterm timeout 45 script -qec "$1" /dev/null > screen
  test "$(cat checked)" = "$2"
}
run_editor 'emacs -nw' '*Welcome to Dots*'
timeout 110 emacs --batch -l default -l "$root/tests/lisps.el"
run_editor 'emacs -nw "two words.org"' 'two words.org'
emacs -Q --batch -l "$profile/share/emacs/site-lisp/default.el" --eval '
(progn
  (require (quote cl-lib)) (require (quote subr-x))
  (cl-assert (and which-key-mode savehist-mode save-place-mode show-paren-mode))
  (cl-assert (eq (key-binding (kbd "C-h t")) (quote help-with-tutorial)))
  (cl-assert (eq (key-binding (kbd "C-h k")) (quote describe-key)))
  (with-current-buffer (dots-welcome-buffer) (search-forward "Learn") (cl-assert (button-at (point))))
  (find-file "two words.org")
  (insert "A saved line")
  (save-buffer)
  (kill-buffer)
  (find-file "two words.org")
  (cl-assert (equal (string-trim-right (buffer-string)) "A saved line")))'
for path in .emacs .emacs.d/init.el .config/emacs/init.el; do
  export HOME="$tmp/user-$path"
  mkdir -p "$(dirname "$HOME/$path")"
  echo '(setq my-site-loaded t)' > "$HOME/$path"
  emacs -Q --batch -l "$HOME/$path" --eval "(setq user-init-file (expand-file-name \"~/$path\"))" \
    -l "$profile/share/emacs/site-lisp/default.el" \
    --eval '(unless (and my-site-loaded (not (fboundp (quote dots-welcome)))) (kill-emacs 1))'
done
echo 'Emacs starter checks passed'

# Exercise only the evaluation used by update-home, never reconfigure.
cd "$root"
export DOTS_SITE="$root/examples"
guard() {
  guix repl -L "$root/src" -- "$tmp/guard.scm"
}
cat > "$tmp/guard.scm" <<'SCM'
(use-modules (dots))
(select-home (load-site) #:host "laptop" #:user "ada" #:check-existing? #t)
SCM
export HOME="$tmp/migration"
mkdir -p "$HOME/.config/emacs"
echo ';; unmanaged' >"$HOME/.config/emacs/init.el"
if guard >"$tmp/guard.log" 2>&1; then exit 1; fi
grep -F 'existing Emacs configuration outside Guix Home' "$tmp/guard.log"
grep -Fx ';; unmanaged' "$HOME/.config/emacs/init.el"
export HOME="$tmp/managed"
mkdir -p "$HOME/.config/emacs" "$HOME/.guix-home/files/.config/emacs"
ln -s "$root/examples/dots/emacs/init.el" "$HOME/.config/emacs/init.el"
ln -s "$root/examples/dots/emacs/init.el" "$HOME/.guix-home/files/.config/emacs/init.el"
guard
echo 'Emacs migration checks passed'
