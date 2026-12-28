// Undocumented Apple Silicon entry points used to reach the monitor's I2C bus.
#include <IOKit/IOKitLib.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>

CF_ASSUME_NONNULL_BEGIN
CFTypeRef _Nullable IOAVServiceCreateWithService(CFAllocatorRef _Nullable, io_service_t) CF_RETURNS_RETAINED;
IOReturn IOAVServiceReadI2C(CFTypeRef, uint32_t chip, uint32_t offset, void *buffer, uint32_t size);
IOReturn IOAVServiceWriteI2C(CFTypeRef, uint32_t chip, uint32_t offset, void *buffer, uint32_t size);
CFDictionaryRef _Nullable CoreDisplay_DisplayCreateInfoDictionary(CGDirectDisplayID) CF_RETURNS_RETAINED;
CF_ASSUME_NONNULL_END
