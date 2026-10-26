GODOT ?= /Applications/Godot.app/Contents/MacOS/Godot
JAVA_HOME ?= /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
ANDROID_HOME ?= $(HOME)/Library/Android/sdk
export JAVA_HOME ANDROID_HOME

PROJECT := src/client
BUILD := $(CURDIR)/build
NAME := navseruki
HEADLESS := $(GODOT) --headless --path $(PROJECT)

.PHONY: run editor import test smoke drive-setup drive-pull drive-push drive-status export export-linux export-windows export-macos export-android clean

## Запустить игру (главная сцена — тестовая комната); make run LOG=debug — подробный журнал
run:
	$(GODOT) --path $(PROJECT) $(if $(LOG),-- --log=$(LOG))

## Открыть проект в редакторе
editor:
	$(GODOT) --path $(PROJECT) --editor

## Импорт ресурсов и обновление кэша class_name (нужно перед тестами в чистом клоне)
import:
	$(HEADLESS) --import

## Юнит-тесты без окна
test: import
	$(HEADLESS) -s res://tests/run_tests.gd

## Прогон сцен мини-игр ботом без окна; профиль — во временной папке.
## Падает и при ненулевом коде, и при любой ошибке скрипта в выводе.
smoke: import
	@mkdir -p $(BUILD)
	@$(HEADLESS) res://tests/smoke/smoke_runner.tscn -- --profile-dir=user://smoke/$$(date +%s) > $(BUILD)/smoke.log 2>&1; \
	status=$$?; cat $(BUILD)/smoke.log; \
	if grep -q "SCRIPT ERROR" $(BUILD)/smoke.log; then echo "smoke: в выводе есть ошибки скриптов"; exit 1; fi; \
	exit $$status

## Ассеты ↔ общая папка Google Drive (rclone, src/tools/drive.sh). Один раз на машину:
## make drive-setup — откроется вход в Google (другая папка — DRIVE_FOLDER=<ссылка>).
## Копирование без удаления, более новый файл не перезаписывается; DRY=1 — только показать.
drive-setup:
	@src/tools/drive.sh setup "$(DRIVE_FOLDER)"

## Drive → src/client/assets
drive-pull:
	@DRY=$(DRY) src/tools/drive.sh pull

## src/client/assets → Drive
drive-push:
	@DRY=$(DRY) src/tools/drive.sh push

## Чем локальные ассеты отличаются от Drive
drive-status:
	@src/tools/drive.sh status

## Все сборки в build/
export: export-linux export-windows export-macos export-android

export-linux: import
	mkdir -p $(BUILD)/linux
	$(HEADLESS) --export-release "Linux" $(BUILD)/linux/$(NAME).x86_64

export-windows: import
	mkdir -p $(BUILD)/windows
	$(HEADLESS) --export-release "Windows" $(BUILD)/windows/$(NAME).exe

export-macos: import
	mkdir -p $(BUILD)/macos
	$(HEADLESS) --export-release "macOS" $(BUILD)/macos/$(NAME).zip

## Android — debug-подпись: для установки на телефон и демо этого достаточно
export-android: import
	mkdir -p $(BUILD)/android
	$(HEADLESS) --export-debug "Android" $(BUILD)/android/$(NAME).apk

clean:
	rm -rf $(BUILD)
