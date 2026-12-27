# Sourced by appimage-deps.sh
checkout libusb/libusb v1.0.30
./bootstrap.sh
./configure --disable-static
make -j"$(nproc)"
make DESTDIR="$STAGE" install
publish

checkout libsdl-org/SDL e02f6860c2290c527e01edbcd0647add4863ab33
cmake -DSDL_KMSDRM=OFF -DSDL_TEST_LIBRARY=OFF -DSDL_INSTALL_DOCS=OFF -DSDL_HIDAPI_LIBUSB=ON -DSDL_HIDAPI_LIBUSB_SHARED=ON -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON -S . -B build
grep -rqE '#define[[:space:]]+SDL_LIBUSB_DYNAMIC[[:space:]]+"libusb-1\.0\.so\.0"' build/include-config-*
cmake --build build -j"$(nproc)"
DESTDIR="$STAGE" cmake --install build
publish

checkout libsdl-org/sdl2-compat 70eb2f9ca687eefa25400b2d1cca5c7a835da98f
cmake -DSDL2COMPAT_TESTS=OFF -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON -S . -B build
cmake --build build -j"$(nproc)"
DESTDIR="$STAGE" cmake --install build
publish

checkout libsdl-org/SDL_ttf a883e490e30fb44a5336ea3dcb990c6982c5216f recursive
./autogen.sh
./configure
make -j"$(nproc)"
make DESTDIR="$STAGE" install
