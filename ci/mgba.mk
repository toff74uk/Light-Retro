# Invoked by build_core.py in .cores/mgba. This revision uses CMake.
# Keep Apple's SDK and target, but let CMake discover the compiler. Make
# exports CC and CXX as multi-word xcrun commands which would otherwise
# leak into CMake's compiler checks and generated Makefiles.
.PHONY: all
IOS_MIN = $(patsubst -miphoneos-version-min=%,%,$(MINVERSION))
CMAKE_IOS = env -u MAKEFLAGS -u MAKEOVERRIDES -u MFLAGS -u CC -u CXX cmake

all:
	test "$(platform)" = ios-arm64 && test -n "$(IOS_MIN)" && test -d "$(IOSSDK)"
	$(CMAKE_IOS) -S . -B build-ios -G "Unix Makefiles" \
	  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64 \
	  -DCMAKE_OSX_DEPLOYMENT_TARGET="$(IOS_MIN)" -DCMAKE_OSX_SYSROOT="$(IOSSDK)" \
	  -DCMAKE_BUILD_TYPE=Release -DLIBMGBA_ONLY=ON -DSKIP_LIBRARY=ON \
	  -DM_CORE_GB=ON -DM_CORE_GBA=ON -DBUILD_LIBRETRO=ON -DLIBRETRO_STATIC=OFF
	$(CMAKE_IOS) --build build-ios --target mgba_libretro --parallel 2
