# Sourced by appimage-deps.sh
checkout haasn/libplacebo v7.387.0 recursive
meson setup build -Dvulkan=enabled -Dopengl=disabled -Ddemos=false
ninja -C build
DESTDIR="$STAGE" ninja install -C build
