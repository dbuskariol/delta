# Standardized local dev entrypoint for dbuskariol macOS apps.

APP_NAME  ?= Delta
SCHEME    ?= $(APP_NAME)
XCODEPROJ ?= $(APP_NAME).xcodeproj
DERIVED   := $(HOME)/Library/Developer/Xcode/DerivedData/$(APP_NAME)
ARCH      := $(shell uname -m)

.PHONY: generate build test run verify clean bootstrap-tools

generate:
	@if [ -f project.yml ] && command -v xcodegen >/dev/null 2>&1; then xcodegen generate --spec project.yml; fi

build: generate
	xcodebuild \
	  -project "$(XCODEPROJ)" \
	  -scheme "$(SCHEME)" \
	  -configuration Debug \
	  -destination "platform=macOS,arch=$(ARCH)" \
	  -derivedDataPath "$(DERIVED)/Debug" \
	  build

test: generate
	xcodebuild \
	  -project "$(XCODEPROJ)" \
	  -scheme "$(SCHEME)" \
	  -configuration Debug \
	  -destination "platform=macOS,arch=$(ARCH)" \
	  -derivedDataPath "$(DERIVED)/Test" \
	  CODE_SIGNING_ALLOWED=NO \
	  test

run: build
	open "$(DERIVED)/Debug/Build/Products/Debug/$(APP_NAME).app"

verify: test
	git diff --check
	xcodebuild \
	  -project "$(XCODEPROJ)" \
	  -scheme "$(SCHEME)" \
	  -configuration Release \
	  -derivedDataPath "$(DERIVED)/ReleaseVerify" \
	  ARCHS="arm64 x86_64" \
	  ONLY_ACTIVE_ARCH=NO \
	  CODE_SIGNING_ALLOWED=NO \
	  CODE_SIGNING_REQUIRED=NO \
	  CODE_SIGN_IDENTITY="" \
	  build

clean:
	rm -rf "$(DERIVED)" dist

bootstrap-tools:
	Scripts/bootstrap-tools.sh
	Scripts/verify-tools.sh
