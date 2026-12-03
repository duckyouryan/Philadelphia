TARGET = iphone:clang:11.4:7.0
ARCHS = armv7 arm64
INSTALL_TARGET_PROCESSES = Philadelphia

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = Philadelphia

Philadelphia_FILES = $(wildcard src/*.m)
Philadelphia_FRAMEWORKS = UIKit CoreGraphics QuartzCore GLKit OpenGLES
Philadelphia_CFLAGS = -fobjc-arc -Werror=unguarded-availability
ifeq ($(THEOS_CURRENT_ARCH),armv7)
Philadelphia_CFLAGS += -marm -miphoneos-version-min=5.0
else
Philadelphia_CFLAGS += -miphoneos-version-min=7.0
endif

include $(THEOS_MAKE_PATH)/application.mk

after-Philadelphia-all::
	python3 scripts/patch_min_version.py $(THEOS_OBJ_DIR)/Philadelphia.app/Philadelphia 5.0 armv7=5.0 arm64=7.0
	ldid -S $(THEOS_OBJ_DIR)/Philadelphia.app/Philadelphia

IPA = packages/Philadelphia.ipa
CRASH_DIR ?= ../crashes

.PHONY: ipa deploy fetch-ips icons

ipa:
	@$(MAKE) --no-print-directory all
	@$(MAKE) --no-print-directory stage
	@rm -rf packages/Payload $(IPA)
	@mkdir -p packages/Payload
	@cp -R .theos/_/Applications/Philadelphia.app packages/Payload/
	@cd packages && zip -qr Philadelphia.ipa Payload && rm -rf Payload

deploy: ipa
	@scripts/deploy.sh $(IPA)

fetch-ips:
	@scripts/fetch-ips.sh $(CRASH_DIR)

icons:
	swift scripts/gen-icons.swift assets/icon.svg Resources
