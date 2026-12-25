.PHONY: build test icon check
build:
	@bash Scripts/compile.sh
test:
	@bash Scripts/compile.sh test
icon:
	@mkdir -p .build
	@xcrun swiftc -module-cache-path "$${FOLDBAR_CACHE:-$$PWD/.build/cache}" Scripts/Icon.swift -o .build/icon
	@.build/icon .build/FoldBar.iconset
check: test build
	@plutil -lint Resources/Info.plist
	@codesign --verify --strict --deep "$${FOLDBAR_PRODUCT:-.build/FoldBar.app}"
