# Shepherd may still be loading the user's init when the first key is pressed.
# Poll only the harmless readiness check. Never replay a request to open a file.
attempt=0
until emacsclient -a false -w 1 -e t >/dev/null 2>&1; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
        echo "Emacs is not ready. Check herd status emacs-daemon." >&2
        exit 1
    fi
    sleep .5
done
exec emacsclient -a false "$@"
