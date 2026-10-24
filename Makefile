GODOT ?= /Applications/Godot.app/Contents/MacOS/Godot
JAVA_HOME ?= /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
ANDROID_HOME ?= $(HOME)/Library/Android/sdk
export JAVA_HOME ANDROID_HOME

PROJECT := src/client
BUILD := $(CURDIR)/build
NAME := navseruki
HEADLESS := $(GODOT) --headless --path $(PROJECT)

.PHONY: run editor import test export export-linux export-windows export-macos export-android clean

## Запустить игру (главная сцена — тестовая комната)
run:
	$(GODOT) --path $(PROJECT)

## Открыть проект в редакторе
editor:
	$(GODOT) --path $(PROJECT) --editor

## Импорт ресурсов и обновление кэша class_name (нужно перед тестами в чистом клоне)
import:
	$(HEADLESS) --import

## Юнит-тесты без окна
test: import
	$(HEADLESS) -s res://tests/run_tests.gd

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
