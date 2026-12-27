# Sourced by appimage-deps.sh
checkout openssl/openssl openssl-3.5.10
./Configure --prefix=/usr/local --openssldir=/etc/ssl --libdir=lib shared \
  no-tests no-apps no-docs no-legacy no-module no-autoload-config
make -j"$(nproc)"
make DESTDIR="$STAGE" install_sw
