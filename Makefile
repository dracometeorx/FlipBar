.PHONY: build test icon check install run clean
build:
	@bash Scripts/compile.sh
test:
	@bash Scripts/compile.sh test
icon:
	@mkdir -p .build
	@xcrun swiftc -module-cache-path "$${FLIPBAR_CACHE:-$$PWD/.build/cache}" Scripts/Icon.swift -o .build/icon
	@.build/icon .build/FlipBar.iconset
check: test build
	@plutil -lint Resources/Info.plist
	@codesign --verify --strict --deep "$${FLIPBAR_PRODUCT:-.build/FlipBar.app}"
install:
	@bash Scripts/install.sh
run: build
	@open "$${FLIPBAR_PRODUCT:-.build/FlipBar.app}"
clean:
	@rm -rf .build
