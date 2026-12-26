#!/bin/sh
# Run from the framework root. Leave the isolated site available for inspection.
set -eu
unset DOTS_USER DOTS_HOSTNAME DOTS_SITE DOTS_SOURCE HARBOR
root=$PWD
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dots-import.XXXXXX")
echo "Testing in $tmp"
cd "$tmp"
dots() { "$root/bin/dots" "$@"; }
mkdir -p dots/emacs/lisp dots/vim/.config/vim dots/unknown
echo ';; example' > dots/emacs/init.el
echo ';; helper' > dots/emacs/lisp/helper.el
echo ignored > dots/emacs/init.el~
echo theme >dots/emacs/theme.el
echo private > dots/emacs/lisp/secrets.el
echo '(error "not code")' > dots/unknown/test.scm
echo 'set number' > dots/vim/.config/vim/vimrc
cp -a dots before
dots init --from ./dots --user ada --host laptop 2>preview
grep -F 'emacs/init.el -> ~/.config/emacs/init.el' preview
test "$(find . -maxdepth 1 -name '*.scm' -print)" = ./site.scm
grep -F 'Unclaimed unknown' preview
grep -F 'Unclaimed emacs/init.el~' preview
if dots init --from ./dots --user ada --host laptop 2>again; then exit 1; fi
grep -F 'refusing to overwrite' again
dots explain emacs | grep -F 'emacs/init.el -> ~/.config/emacs/init.el'
build() {
  out=$(dots build home --user ada --host "$1")
  files=$out/files
  diff -r before dots
  cmp "$files/.config/emacs/init.el" dots/emacs/init.el
  cmp "$files/.config/emacs/lisp/helper.el" dots/emacs/lisp/helper.el
  cmp "$files/.config/vim/vimrc" dots/vim/.config/vim/vimrc
  test ! -e "$files/.config/emacs/init.el~"
  test ! -e "$files/.config/emacs/lisp/secrets.el"
}
build laptop
cmp dots/emacs/theme.el "$files/.config/emacs/theme.el"
cp "$root/tests/fixtures/site.scm" site.scm
build laptop
cmp dots/emacs/theme.el "$files/.config/emacs/theme.el"
test -f "$files/.laptop"
grep -F '%H:%M' "$files/.config/clock/format"
dots explain editor --host laptop | grep -E 'Selected +emacs'
dots explain '~/.config/clock/format' --host laptop | grep -F 'clock-bar component-config-files'
sed 's/(editor emacs vim)/(editor vim emacs)/' "$root/tests/fixtures/site.scm" > site.scm
build tower
test ! -e "$files/.laptop"
dots explain editor --host tower | grep -E 'Selected +vim'
mkdir conflict
cp -a dots site.scm conflict/
cd conflict
sed -i 's|#:desktop desk|#:desktop desk #:config-files (list (list "clock/format" "emacs/init.el"))|' site.scm
if dots explain emacs --host tower 2>err; then exit 1; fi
grep -F 'conflicting file producers' err | grep -F 'component-config-files' | grep -F 'clock/format'
cd ..
mkdir unsafe
cd unsafe
mkdir -p dots/emacs
ln -s "$root" dots/emacs/init.el
if dots init --from dots --user ada --host laptop 2>err; then exit 1; fi
grep -F 'symlink in dotfiles input' err
test ! -e site.scm
echo 'Import checks passed'
