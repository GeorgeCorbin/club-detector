.PHONY: build test run data
build:
	bash tools/build.sh
run: build
	open ".build/Club Detector.app"
test: build shots rounds strategy performance bridge
	".build/Club Detector.app/Contents/MacOS/Detector" --self-test
	python3 -m unittest discover -s Tests
	node Tests/frames.mjs
data:
	bash tools/fetch.sh
	python3 tools/courses.py

SHOT_SOURCES = iOS/Spectrum.swift iOS/Signature.swift iOS/Engine.swift
.PHONY: shots fixtures replay
shots:
	mkdir -p .build
	swiftc -O $(SHOT_SOURCES) Tests/ShotTests.swift -o .build/shots
	.build/shots
replay:
	mkdir -p .build
	swiftc -D CHECK_SHOT_ENGINE $(SHOT_SOURCES) Tests/Replay.swift -o .build/replay
	.build/replay "$(CSV)"
fixtures:
	mkdir -p .build
	swiftc -O $(SHOT_SOURCES) Tests/Fixtures.swift -o .build/fixtures
	.build/fixtures "$(FIXTURES)"

.PHONY: rounds strategy performance bridge
rounds:
	mkdir -p .build
	swiftc -O $(SHOT_SOURCES) iOS/RoundArchive.swift iOS/RoundStore.swift Tests/RoundTests.swift -o .build/round-tests
	.build/round-tests
strategy:
	mkdir -p .build
	swiftc -O iOS/Strategy.swift Tests/StrategyTests.swift -o .build/strategy
	.build/strategy
performance:
	mkdir -p .build
	swiftc -O iOS/Performance.swift iOS/Analysis.swift Tests/PerformanceTests.swift -o .build/performance
	.build/performance $(if $(HISTORY),"$(HISTORY)")
bridge:
	mkdir -p .build
	swiftc -O $(SHOT_SOURCES) iOS/RoundArchive.swift iOS/Performance.swift iOS/Analysis.swift iOS/Strategy.swift iOS/HistoryBridge.swift Tests/BridgeTests.swift -o .build/bridge
	.build/bridge $(if $(HISTORY),"$(HISTORY)")
