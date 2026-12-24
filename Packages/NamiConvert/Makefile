# `make` builds the package and `make test` runs its tests.
# The module is the Swift package (Package.swift); this file only wraps SwiftPM.

.PHONY: all build test release demo screenshot selftest clean

all: build

APP := build/NamiConvert.app

# `make` builds the package and wraps the demo in a small .app bundle,
# so it starts like a normal Mac app (and picks the system language).
build:
	swift build
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources/en.lproj $(APP)/Contents/Resources/it.lproj
	cp Tools/Info.plist $(APP)/Contents/Info.plist
	cp .build/debug/NamiConvertDemo $(APP)/Contents/MacOS/NamiConvertDemo
	cp -R .build/debug/NamiConvert_NamiConvertCore.bundle .build/debug/NamiConvert_NamiConvertUI.bundle $(APP)/Contents/Resources/

test:
	swift test

release:
	swift build -c release

demo: build
	$(APP)/Contents/MacOS/NamiConvertDemo

screenshot: build
	mkdir -p shots && $(APP)/Contents/MacOS/NamiConvertDemo --screenshot shots/now.png

selftest: build
	mkdir -p shots && $(APP)/Contents/MacOS/NamiConvertDemo --self-test shots/selftest.json

clean:
	swift package clean
	rm -rf build
