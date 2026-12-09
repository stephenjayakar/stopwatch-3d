.PHONY: build test run app open install clean

build:
	swift build

test:
	swift test

run:
	swift run Stopwatch3D

app:
	./scripts/build-app.sh

open: app
	open "build/Stopwatch 3D.app"

install: app
	rm -rf "/Applications/Stopwatch 3D.app"
	cp -R "build/Stopwatch 3D.app" "/Applications/Stopwatch 3D.app"
	@echo "Installed to /Applications/Stopwatch 3D.app"

clean:
	rm -rf .build build
