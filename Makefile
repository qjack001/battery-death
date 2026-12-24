APP_NAME := Battery Death
DIST_APP := dist/$(APP_NAME).app
INSTALL_DIR := /Applications

.PHONY: build test run app dmg install clean

build:
	swift build

test:
	swift test --disable-xctest

run:
	swift run BatteryDeath

app:
	./scripts/bundle.sh

dmg: app
	./scripts/package-dmg.sh

install: app
	rm -rf "$(INSTALL_DIR)/$(APP_NAME).app"
	cp -R "$(DIST_APP)" "$(INSTALL_DIR)/$(APP_NAME).app"
	@echo "Installed to $(INSTALL_DIR)/$(APP_NAME).app"

clean:
	swift package clean
	rm -rf .build dist
