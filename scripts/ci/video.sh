# Sourced by appimage-deps.sh
checkout intel/libva 2.24.1
./autogen.sh
./configure --enable-x11=yes --enable-glx=no --enable-drm=no --enable-wayland=no
make -j"$(nproc)"
make DESTDIR="$STAGE" install
publish

checkout videolan/dav1d 1.5.5
meson setup build -Ddefault_library=static -Dbuildtype=release -Denable_tools=false -Denable_tests=false
ninja -C build
DESTDIR="$STAGE" ninja install -C build
publish

checkout FFmpeg/FFmpeg n9.1
./configure --enable-pic --enable-lto --disable-static --enable-shared --disable-all --disable-autodetect \
  --enable-avcodec --enable-avformat --enable-swscale \
  --enable-decoder=h264 --enable-decoder=hevc --enable-decoder=av1 \
  --enable-vaapi --enable-hwaccel=h264_vaapi --enable-hwaccel=hevc_vaapi --enable-hwaccel=av1_vaapi \
  --enable-vdpau --enable-hwaccel=h264_vdpau  --enable-hwaccel=hevc_vdpau --enable-hwaccel=av1_vdpau \
  --enable-libdrm --enable-vulkan --enable-hwaccel=h264_vulkan --enable-hwaccel=hevc_vulkan --enable-hwaccel=av1_vulkan \
  --enable-libdav1d --enable-decoder=libdav1d
make -j"$(nproc)"
make DESTDIR="$STAGE" install
