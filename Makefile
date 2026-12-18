.PHONY: build run test assets format check

build:
	./Scripts/build.sh

run: build
	open dist/Nimblurt.app

test:
	swift test

assets:
	./Scripts/artwork.sh

format:
	swift format --in-place --recursive Sources Tests Scripts/verify-update.swift Package.swift

check:
	swift format lint --strict --recursive Sources Tests Scripts/verify-update.swift Package.swift
	swift test
