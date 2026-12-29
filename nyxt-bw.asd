;;;; SPDX-License-Identifier: BSD-3-Clause

(asdf:defsystem "nyxt-bw"
  :description "Bitwarden interface for Nyxt password-mode, backed by the official bw CLI."
  :author "norci"
  :license "BSD-3-Clause"
  :homepage "https://github.com/norci/nyxt-bw"
  :depends-on ("nyxt")
  :components ((:file "bw")))
