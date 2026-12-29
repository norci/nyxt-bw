;;;; SPDX-License-Identifier: BSD-3-Clause

(nyxt:define-package :nyxt/bw
  (:documentation "Bitwarden password interface for `nyxt/mode/password',
backed by the official `bw' command-line client.

The vault is unlocked with `bw unlock'; the master password is asked for in
Nyxt's prompt buffer and passed to `bw' through a private temporary file."))

(in-package :nyxt/bw)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (require :sb-posix))

(defun bw-command ()
  "Command prefix for `bw'.
Inside a Flatpak sandbox the host binary is not on PATH, so run it through
`flatpak-spawn --host'.  Return NIL when the program cannot be found."
  (if (uiop:getenv "FLATPAK_ID")
      (when-let ((spawn (sera:resolve-executable "flatpak-spawn")))
        (list (password::pathname->string spawn) "--host" "bw"))
      (when-let ((bw (sera:resolve-executable "bw")))
        (list (password::pathname->string bw)))))

(defvar *session* nil
  "Session key returned by `bw unlock', passed to every `bw' invocation.
It lives in memory for the life of this Nyxt process.")

(define-class bw-interface (password::password-interface)
  ((password::executable (bw-command)))
  (:export-class-name-p t)
  (:export-accessor-names-p t)
  (:documentation "Password interface backed by the official Bitwarden CLI."))

(pushnew 'bw-interface password::*interfaces*)

(defun bw-args (arguments)
  "ARGUMENTS with the global `bw' options prepended.
`--nointeraction' keeps `bw' from waiting on a terminal prompt; `--session' is
added when a session key is known."
  (append (list "--nointeraction")
          (when *session*
            (list "--session" *session*))
          arguments))

(defun bw-run (interface arguments)
  "Run `bw' with ARGUMENTS and return its stripped standard output."
  (password::execute interface (bw-args arguments)
                     :output '(:string :stripped t)))

(defun bw-json (interface arguments)
  "Run `bw' with ARGUMENTS and decode its JSON output, or NIL on failure."
  (handler-case
      (let ((json:*json-identifier-name-to-lisp* #'identity)
            (json:*identifier-name-to-key*
              (lambda (name) (intern (string-upcase name) :keyword))))
        (json:decode-json-from-string (bw-run interface arguments)))
    (error () nil)))

(defun bw-field (object key)
  "Value of KEY in the cl-json decoded OBJECT, or NIL."
  (cdr (assoc key object)))

(defmethod password::list-passwords ((interface bw-interface))
  (let ((items (bw-json interface '("list" "items"))))
    (remove-if-not #'stringp
                   (mapcar (lambda (item) (bw-field item :name)) items))))

(defmethod password::clip-password ((interface bw-interface) &key password-name service)
  (declare (ignore service))
  (let ((pass (bw-run interface (list "get" "password" password-name))))
    (password::clip-password-string interface pass)
    pass))

(defmethod password::clip-username ((interface bw-interface) &key password-name service)
  (declare (ignore service))
  (let ((username (bw-run interface (list "get" "username" password-name))))
    (unless (alexandria:emptyp username)
      (password::clipboard-copy username)
      username)))

(defmethod password::password-correct-p ((interface bw-interface))
  "Whether `bw' reports the vault as unlocked with the current session key."
  (and *session*
       (let ((status (bw-json interface '("status"))))
         (equal "unlocked" (bw-field status :status)))))

(defun write-master-file (text)
  "Write TEXT to a fresh file only the current user can read; return its pathname.
The file lives in the user's cache directory so that `flatpak-spawn --host' can
read it too (the Flatpak sandbox has a private `$XDG_RUNTIME_DIR')."
  (let* ((directory (merge-pathnames #P".cache/" (user-homedir-pathname)))
         (path (merge-pathnames
                (format nil "nyxt-bw-~d-~36r.tmp"
                        (get-universal-time)
                        (random (expt 36 10) (make-random-state t)))
                (progn (ensure-directories-exist directory) directory))))
    (with-open-file (out path
                         :direction :output
                         :if-exists :supersede
                         :if-does-not-exist :create)
      (write-string text out))
    (sb-posix:chmod (uiop:native-namestring path) #o600)
    path))

(defmethod password::complete-interface ((interface bw-interface))
  "Ask for the master password and unlock the vault with `bw unlock'."
  (let ((master (prompt1 :prompt "Bitwarden master password"
                         :sources 'prompter:raw-source
                         :invisible-input-p t)))
    (if (alexandria:emptyp master)
        (progn
          (setf *session* nil)
          (echo-warning "No master password entered; the Bitwarden vault stays locked."))
        (let ((path (write-master-file master)))
          (unwind-protect
               (multiple-value-bind (key error-output status)
                   (password::execute interface
                                      (list "unlock" "--raw"
                                            "--passwordfile" (uiop:native-namestring path))
                                      :output '(:string :stripped t)
                                      :error-output :string
                                      :ignore-error-status t)
                 (if (zerop status)
                     (setf *session* key)
                     (progn
                       (setf *session* nil)
                       (echo-warning "`bw unlock' failed: ~a"
                                     (first (sera:lines error-output))))))
            (ignore-errors (delete-file path))))))
  interface)

(define-class bw-source (prompter:source)
  ((prompter:name "Bitwarden entries")
   (interface :accessor bw-source-interface :initarg :interface)
   (prompter:constructor
    (lambda (source)
      (password::list-passwords (bw-source-interface source))))))

(define-command-global bw-copy-totp ()
  "Copy the Bitwarden TOTP code of the selected entry to the clipboard."
  (let ((interface (make-instance 'bw-interface)))
    (unless (password::password-correct-p interface)
      (password::complete-interface interface))
    (if (password::password-correct-p interface)
        (let* ((entry (prompt1 :prompt "Bitwarden entry (TOTP)"
                               :sources (make-instance 'bw-source :interface interface)))
               (code (bw-run interface (list "get" "totp" entry))))
          (password::clip-password-string interface code)
          (echo "TOTP code copied to clipboard for ~a seconds."
                (password::sleep-timer interface)))
        (echo-warning "The Bitwarden vault is still locked."))))
