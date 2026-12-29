#!/bin/sh
# Install nyxt-bw: clone into Nyxt's extensions directory and load it from config.
set -eu

repo=${NYXT_BW_REPO:-https://github.com/norci/nyxt-bw.git}
target="$HOME/.local/share/nyxt/extensions/nyxt-bw"
config="$HOME/.config/nyxt/config.lisp"

mkdir -p "$HOME/.local/share/nyxt/extensions"

if [ -d "$target/.git" ]; then
  git -C "$target" pull --ff-only
elif [ -e "$target" ]; then
  echo "$target exists and is not a git clone" >&2
  exit 1
else
  git clone "$repo" "$target"
fi

mkdir -p "$HOME/.config/nyxt"

if [ -f "$config" ] && grep -q 'nyxt-bw.asd' "$config"; then
  echo "Config already loads nyxt-bw: $config"
else
  cat >> "$config" <<'LISP'
;; nyxt-bw setup
(when (not (uiop:absolute-pathname-p (files:expand *source-directory*)))
  ;; Empty source directory (Flatpak image) makes nyxt-source-registry add a
  ;; (:tree #P"") entry to ASDF, which breaks every lookup.
  (setf asdf:*default-source-registries*
        (remove 'nyxt-source-registry asdf:*default-source-registries*))
  (asdf:clear-configuration))
(asdf:load-asd (merge-pathnames "nyxt-bw/nyxt-bw.asd" (files:expand *extensions-directory*)))
(asdf:load-system "nyxt-bw")
LISP
  echo "Added nyxt-bw loader to $config"
fi

command -v bw >/dev/null 2>&1 || echo "Note: bw is not on PATH; install it (bitwarden-cli) and run bw login" >&2
echo "Done. Restart Nyxt, then use copy-password, copy-username or bw-copy-totp."
