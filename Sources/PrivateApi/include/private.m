// This file exists purely because xcode doesn't like header only targets, SPM is fine with them
#import "private.h"
#import <Carbon/Carbon.h> // GetProcessForPID, ProcessSerialNumber
#import <dlfcn.h>         // dlopen, dlsym
#import <string.h>        // memcpy

// Private SkyLight (WindowServer) symbols, resolved at runtime rather than linked.
//
// Linking them would abort at launch if Apple ever removes one, which no in-app
// guard can catch because the app never reaches its own startup code. Resolved
// this way a missing symbol is just a NULL and the caller falls back to the
// public API.
typedef CGError (*AeroSetFrontProcessWithOptions)(ProcessSerialNumber *psn, uint32_t wid, uint32_t mode);
typedef CGError (*AeroPostEventRecordTo)(ProcessSerialNumber *psn, uint8_t *bytes);

static AeroSetFrontProcessWithOptions aeroSetFrontProcess = NULL;
static AeroPostEventRecordTo aeroPostEventRecord = NULL;
static bool aeroSkyLightResolved = false;

static bool aeroLoadSkyLight(void) {
    if (!aeroSkyLightResolved) {
        aeroSkyLightResolved = true;
        void *handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);
        if (handle != NULL) {
            // The leading underscore is part of the symbol name for the first one only.
            aeroSetFrontProcess = (AeroSetFrontProcessWithOptions)dlsym(handle, "_SLPSSetFrontProcessWithOptions");
            aeroPostEventRecord = (AeroPostEventRecordTo)dlsym(handle, "SLPSPostEventRecordTo");
        }
    }
    return aeroSetFrontProcess != NULL && aeroPostEventRecord != NULL;
}

bool aeroMakeKeyWindow(pid_t pid, uint32_t wid) {
    if (!aeroLoadSkyLight()) { return false; }

    ProcessSerialNumber psn;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations" // GetProcessForPID is the documented way to obtain a PSN
    if (GetProcessForPID(pid, &psn) != noErr) { return false; }
#pragma clang diagnostic pop

    // 0x200 == kCPSUserGenerated: mark the activation as user-initiated.
    aeroSetFrontProcess(&psn, wid, 0x200);

    // A synthesized WindowServer event addressed to a window by id, which is what
    // actually makes that specific window key.
    //
    // The buffer is 0x100 even though the record declares 0xf8: CGSEncodeEventRecord
    // reads past the declared length on macOS 14.7.4 and later and aborts on whatever
    // follows it.
    uint8_t bytes[0x100] = {0};
    bytes[0x04] = 0xf8;                          // declared record length
    bytes[0x3a] = 0x10;
    memcpy(bytes + 0x3c, &wid, sizeof(uint32_t)); // target window

    // A location far outside any window. The obvious choice of an all-0xff fill is a
    // NaN point, and apps that sanitize NaN turn it into (0, 0) and act on a real
    // click in their top-left corner.
    CGPoint location = CGPointMake(300000, 300000);
    memcpy(bytes + 0x20, &location, sizeof(CGPoint));

    // Mouse-down only. The matching up contributes nothing to making the window key
    // and only risks completing a click on whatever is under the location.
    bytes[0x08] = 0x01;
    aeroPostEventRecord(&psn, bytes);
    return true;
}
