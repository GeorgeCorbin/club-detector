.PHONY: build test run data
build:
	bash tools/build.sh
run: build
	open ".build/Club Detector.app"
test: build shots
	".build/Club Detector.app/Contents/MacOS/Detector" --self-test
	python3 -m unittest discover -s Tests
	node Tests/frames.mjs
data:
	bash tools/fetch.sh
	python3 tools/courses.py

SHOT_SOURCES = iOS/Spectrum.swift iOS/Signature.swift iOS/Engine.swift
.PHONY: shots fixtures
shots:
	mkdir -p .build
	swiftc -O $(SHOT_SOURCES) Tests/ShotTests.swift -o .build/shots
	.build/shots
fixtures:
	mkdir -p .build
	swiftc -O $(SHOT_SOURCES) Tests/Fixtures.swift -o .build/fixtures
	.build/fixtures "$(FIXTURES)"
