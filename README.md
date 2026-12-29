# nyxt-bw

A [Nyxt](https://nyxt-browser.com) extension that wires the official
[Bitwarden CLI](https://bitwarden.com/help/cli/) (`bw`) into Nyxt's
`password-mode`.

It adds a `bw-interface` for `password-mode` and a global command for TOTP.

## Features

- `copy-password` / `copy-username` (from `password-mode`): pick a Bitwarden entry and
  copy its password or username. The clipboard is cleared after
  `password::sleep-timer` seconds.
- `bw-copy-totp`: pick an entry and copy its current 6-digit TOTP code.
- Unlocking asks for the master password in Nyxt's prompt buffer (hidden
  input), runs `bw unlock --raw`, and keeps the session key in memory for the
  rest of the Nyxt session.
- Works inside the Flatpak build of Nyxt: when `FLATPAK_ID` is set, `bw` is
  run on the host through `flatpak-spawn --host`.

## Requirements

- Nyxt 5.3.3 or newer (needs `password-mode`).
- The Bitwarden CLI (`bw`) installed and logged in (`bw login`), with a vault
  synced (`bw sync`).
- For a native Nyxt build, `bw` on PATH; Flathub Nyxt already has the
  `org.freedesktop.Flatpak=talk` permission it needs.

## Install

One command:

```sh
curl -fsSL https://raw.githubusercontent.com/norci/nyxt-bw/main/install.sh | sh
```

It clones the repository into `~/.local/share/nyxt/extensions/nyxt-bw` (or
`git pull`s it if already cloned) and, if `~/.config/nyxt/config.lisp` does not
load nyxt-bw yet, appends the loader block from `install.sh` once. It also
notes when `bw` is missing from PATH.

Restart Nyxt afterwards.

The appended block also works around the Flatpak image of Nyxt, where an empty
source directory makes `nyxt-source-registry` add a `(:tree #P"")` entry to
ASDF and break every lookup. On a native Nyxt build with a proper source
directory, `(asdf:load-system "nyxt-bw")` in the config alone is enough.

Loading the system pushes `bw-interface` to the front of the interface list, so
`password-mode` selects it by default when `bw` is available. To force it:

```lisp
(define-configuration nyxt/mode/password::password-mode
  ((nyxt/mode/password::password-interface
    (make-instance 'nyxt/bw:bw-interface))))
```

## Usage

- `copy-password` / `copy-username`: `password-mode` commands (enabled by default in
  buffers).
- `bw-copy-totp`: copy the selected entry's TOTP code.

If the vault is locked, the first use asks for the master password in Nyxt's
prompt buffer and runs `bw unlock --raw`. The master password is written to a
mode-0600 temporary file in `~/.cache` for the duration of that call
and removed right after.

## Limitations

- `save-password` is not implemented.
- The session key lives in memory only: restarting Nyxt means unlocking again.
- Entries whose names are not unique may make `bw get` complain about ambiguous
  search terms; the prompt only passes the entry name.
- Bitwarden passkeys (WebAuthn) are not supported by `bw`.

## License

BSD-3-Clause, see [LICENSE](LICENSE).
