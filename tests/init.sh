#!/bin/sh
# A site can be initialized from its own root and evaluated from elsewhere.
set -eu
unset DOTS_SITE DOTS_HOSTNAME DOTS_USER
framework=$PWD
cli=$framework/bin/dots
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dots-init.XXXXXX")
echo "Testing in $tmp"
mkdir -p "$tmp/a site/emacs"
cd "$tmp/a site"
echo ';; example' > emacs/init.el
if "$cli" init --from . --user ../invalid --host laptop 2> "$tmp/invalid"; then exit 1; fi
test ! -e site.scm
"$cli" init --from . --user ada --host laptop
test "$(find . -maxdepth 1 -type f)" = ./site.scm
cd "$tmp"
export DOTS_SITE="$tmp/a site"
"$cli" explain emacs | grep -F 'emacs/init.el -> ~/.config/emacs/init.el'
if "$cli" explain emacs --host missing 2>missing; then exit 1; fi
grep -F 'no machine' missing
echo 'One-file init passed'

# A split is optional. Only explicitly imported modules should be evaluated.
cat >"$DOTS_SITE/tools.scm" <<'SCM'
(define-module (tools) #:use-module (dots) #:export (greeting))
(define-component greeting <application>
  (packages (c) '("hello"))
  (commands (c d)
    (list (command #:name 'greet #:description "Say hello." #:command "hello"))))
SCM
cat >"$DOTS_SITE/site.scm" <<'SCM'
(use-modules (dots) (tools))
(define owner (user #:name "ada" #:applications (list greeting)))
(site (machine #:host "laptop" #:users (list owner)))
SCM
"$cli" commands | grep -F 'home  greet  greeting  hello'
if "$cli" run greet; then exit 1; fi

# Invalid VM flags must fail before a build or a VM launch.
for flags in 'build vm --example --host other' 'build vm --example --user other' \
             'build vm --serial' 'build vm --run --run' 'build home --example' \
             'build system --run' 'build vm --example --example'; do
  if "$cli" $flags >output 2>error; then
    echo "Unexpected success for $flags" >&2
    exit 1
  fi
  grep -Eq 'selects its own|requires --run|repeated option|are for build vm' error
done
echo 'VM option checks passed'

# The catalog works outside a site and previews the generated application.
unset DOTS_SITE
DOTS_LOAD_PATH= "$cli" applications > catalog
for server in guix-publish jellyfin; do
  export DOTS_SITE="$tmp/$server"
  mkdir "$DOTS_SITE"
  "$cli" init --host cache --server "$server"
  test "$(find "$DOTS_SITE" -type f)" = "$DOTS_SITE/site.scm"
  cp "$DOTS_SITE/site.scm" "$tmp/$server.before"
  if "$cli" init --host other --server guix-publish 2>error; then exit 1; fi
  cmp "$tmp/$server.before" "$DOTS_SITE/site.scm"
  "$cli" explain "$server" --host cache > report
  grep -F "check-$server" report
  grep -F "check-$server" catalog
  grep -F '127.0.0.1:' report
done
export DOTS_SITE="$tmp/vm-host"
mkdir "$DOTS_SITE"
"$cli" init --host lab --server vm-host
"$cli" explain vm-host --host lab > report
grep -F vm-host report
grep -F '(vm-host)' catalog

export DOTS_SITE="$tmp/invalid-server"
mkdir "$DOTS_SITE"
for flags in '--server unknown' '--server jellyfin --user ada' '--server jellyfin --from .'; do
  if "$cli" init --host cache $flags 2>error; then exit 1; fi
  test ! -e "$DOTS_SITE/site.scm"
done
echo 'Server init checks passed'

# Init cannot populate the framework root, even when using a packaged CLI.
if "$cli" init --site "$framework" --desktop --host laptop --user ada --preview 2>error; then exit 1; fi
grep -F 'choose a separate site directory' error

# The site and the caller can be in independent locations. A preview
# emits the exact source on stdout. Diagnostics must stay on stderr.
export DOTS_SITE="$tmp/missing-env-site"
"$cli" init --site "fresh desk" --desktop --user ada --host laptop --preview >pending 2>info
test ! -e "fresh desk"
grep -F "$tmp/fresh desk/site.scm" info
grep -F '#:desktop default-desktop' pending
"$cli" init --site "fresh desk" --desktop --user ada --host laptop
cmp pending "fresh desk/site.scm"
"$cli" explain picker --site "fresh desk" | grep -E 'Selected +fuzzel'
"$cli" init --site cache --host cache --server guix-publish --preview >pending
test ! -e cache
"$cli" init --site cache --host cache --server guix-publish
cmp pending cache/site.scm
test ! -e "$DOTS_SITE"
unset DOTS_SITE

mkdir -p portable/dots/emacs
echo ';; site init' >portable/dots/emacs/init.el
echo ';; private helper' >portable/dots/emacs/extra.el
"$cli" init --site portable --desktop --from dots --user ada --host laptop --preview >pending 2>info
test ! -e portable/site.scm
grep -F 'relative to site' info
grep -F 'emacs packages emacs-pgtk' info
grep -F 'Unclaimed emacs/extra.el' info
grep -F '#:dots "dots"' pending
"$cli" init --site portable --desktop --from dots --user ada --host laptop
cmp pending portable/site.scm
mv portable relocated
"$cli" explain emacs --site relocated | grep -F 'emacs/init.el -> ~/.config/emacs/init.el'
generated=$("$cli" build home --site relocated --user ada --host laptop)
cmp relocated/dots/emacs/init.el "$generated/files/.config/emacs/init.el"
test ! -e "$generated/files/.config/emacs/extra.el"
"$cli" init --site external --from "$tmp/relocated/dots" --user ada --host laptop --preview >pending 2>info
grep -F 'absolute, outside site' info
grep -F "$tmp/relocated/dots" pending
test ! -e external

# Bad combinations and missing inputs must leave the destination alone.
for flags in 'init --desktop --server jellyfin --host media' \
             'init --desktop --user ../ada --host laptop' \
             'init --from missing --user ada --host laptop' \
             'init --desktop --host laptop --user ada --preview --preview' \
             'init --desktop --host laptop --user ada --site cache'; do
  if "$cli" $flags --site invalid-new >out 2>error; then exit 1; fi
  test ! -e invalid-new
done
if "$cli" build home --preview --site relocated 2>error; then exit 1; fi
grep -F 'only valid for init' error
echo 'Preview, new desktop and portable site checks passed'

# Commands are available from both the source site and the built snapshot.
"$cli" commands --site relocated | grep -F 'open-editor  emacs  emacs'
"$generated/files/.local/bin/dots-home" commands --json | grep -F '"commands"'
XDG_CURRENT_DESKTOP=niri "$generated/files/.local/bin/dots-home" run --dry-run open-editor -- 'notes with spaces.org' | grep -F 'notes with spaces.org'

# A generation can be inspected even if the editable site cannot load.
"$generated/files/.local/bin/dots-home" commands --json >installed.json
DOTS_SITE=/nonexistent "$cli" --generation "$generated" commands --json >snapshot.json
cmp installed.json snapshot.json
if "$cli" --generation "$generated" run open-terminal; then exit 1; fi
