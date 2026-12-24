.PHONY: build test run data
build:
	bash tools/build.sh
run: build
	open ".build/Club Detector.app"
test: build
	".build/Club Detector.app/Contents/MacOS/Detector" --self-test
	python3 -m unittest discover -s Tests
	node Tests/frames.mjs
data:
	bash tools/fetch.sh
	python3 tools/courses.py
