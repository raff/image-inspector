BINARY  = ImageInspector
APP     = $(BINARY).app
RELEASE = .build/release/$(BINARY)

.PHONY: app run clean

# Build a release .app bundle and ad-hoc sign it for local use.
app:
	swift build -c release
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp $(RELEASE)  $(APP)/Contents/MacOS/$(BINARY)
	cp Info.plist  $(APP)/Contents/Info.plist
	codesign --sign - --force $(APP)
	@echo ""
	@echo "Done →  open $(APP)"

# Quick dev run (no .app, runs in terminal — keyboard focus limited).
run:
	swift run

clean:
	rm -rf .build $(APP)
