export THEOS ?= $(HOME)/theos
export THEOS_PACKAGE_SCHEME = rootless
export TARGET = iphone:16.5:16.0
export ARCHS = arm64 arm64e

FINALPACKAGE = 1
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CarDots CarDotsAccessibility

# In SpringBoard and in Settings.
DOTS_FILES = CarDotsView.m CarDotsModel.c

CarDots_FILES = Tweak.m CarDotsVehicle.m CarDotsBanner.m $(DOTS_FILES)
CarDots_FRAMEWORKS = UIKit QuartzCore CoreGraphics CoreMotion
CarDots_CFLAGS = -Wall -Wextra -Wno-unused-parameter
CarDots_OBJCFLAGS = -fobjc-arc

CarDotsAccessibility_FILES = CarDotsAccessibility/CarDotsAccessibility.m CarDotsAccessibility/CarDotsLearnMore.m $(DOTS_FILES)
CarDotsAccessibility_FRAMEWORKS = UIKit QuartzCore CoreGraphics
CarDotsAccessibility_PRIVATE_FRAMEWORKS = Preferences
CarDotsAccessibility_CFLAGS = -Wall -Wextra -Wno-unused-parameter
CarDotsAccessibility_OBJCFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk

internal-stage::
	$(ECHO_NOTHING)chmod -R a+rX $(THEOS_STAGING_DIR)$(ECHO_END) # SpringBoard and Settings run as mobile.
