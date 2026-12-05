GODOT ?= /Applications/Godot.app/Contents/MacOS/Godot
JAVA_HOME ?= /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
ANDROID_HOME ?= $(HOME)/Library/Android/sdk
export JAVA_HOME ANDROID_HOME

PROJECT := src/client
BUILD := $(CURDIR)/build
NAME := navseruki
# Отдельные журналы, чтобы тестовые запуски не вытесняли игровые.
HEADLESS = $(GODOT) --headless --path $(PROJECT) --log-file $(BUILD)/logs/$@.log
LOGS_DIR := $(if $(filter Darwin,$(shell uname)),$(HOME)/Library/Application Support/$(NAME)/logs,$(HOME)/.local/share/$(NAME)/logs)

.PHONY: run editor logs import test smoke drive-setup drive-pull drive-push drive-status export export-linux export-windows export-macos export-android export-web clean

run:
	$(GODOT) --path $(PROJECT) $(if $(LOG),-- --log=$(LOG))

editor:
	$(GODOT) --path $(PROJECT) --editor

logs:
	@open "$(LOGS_DIR)" 2>/dev/null || xdg-open "$(LOGS_DIR)" 2>/dev/null || echo "$(LOGS_DIR)"

import:
	@mkdir -p $(BUILD)/logs
	$(HEADLESS) --import

test: import
	$(HEADLESS) -s res://tests/run_tests.gd -- --profile-dir=user://tests/app_profile

smoke: import
	@mkdir -p $(BUILD)
	@$(HEADLESS) res://tests/smoke/smoke_runner.tscn -- --profile-dir=user://smoke/$$(date +%s) > $(BUILD)/smoke.log 2>&1; \
	status=$$?; cat $(BUILD)/smoke.log; \
	if grep -q "SCRIPT ERROR" $(BUILD)/smoke.log; then echo "smoke: в выводе есть ошибки скриптов"; exit 1; fi; \
	exit $$status

drive-setup:
	@src/tools/drive.sh setup "$(DRIVE_FOLDER)"

drive-pull:
	@DRY=$(DRY) src/tools/drive.sh pull

drive-push:
	@DRY=$(DRY) src/tools/drive.sh push

drive-status:
	@src/tools/drive.sh status

export: export-linux export-windows export-macos export-android export-web

export-linux: import
	mkdir -p $(BUILD)/linux
	$(HEADLESS) --export-release "Linux" $(BUILD)/linux/$(NAME).x86_64
	chmod +x $(BUILD)/linux/$(NAME).x86_64

export-windows: import
	mkdir -p $(BUILD)/windows
	$(HEADLESS) --export-release "Windows" $(BUILD)/windows/$(NAME).exe

export-macos: import
	mkdir -p $(BUILD)/macos
	$(HEADLESS) --export-release "macOS" $(BUILD)/macos/$(NAME).zip

export-android: import
	mkdir -p $(BUILD)/android
	$(HEADLESS) --export-debug "Android" $(BUILD)/android/$(NAME).apk

export-web: import
	mkdir -p $(BUILD)/web
	$(HEADLESS) --export-release "Web" $(BUILD)/web/index.html
	@touch $(BUILD)/web/.nojekyll

clean:
	rm -rf $(BUILD)
