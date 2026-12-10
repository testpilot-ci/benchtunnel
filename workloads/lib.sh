# Installs packages on Ubuntu and Debian. Elsewhere, install them yourself.
need() {
  command -v apt-get >/dev/null || return 0
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -qqy --no-install-recommends ca-certificates curl xz-utils "$@"
}
fetch() { curl -fsSL --retry 3 "$1" | tar "x$2" --strip-components=1; }
