package recorder

/*
#cgo CFLAGS: -x objective-c -fobjc-arc
#cgo LDFLAGS: -framework ScreenCaptureKit -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework CoreGraphics -framework Foundation

#include "recorder.h"
#include <stdlib.h>
*/
import "C"
import (
	"fmt"
	"unsafe"
)

func Start(outputPath string) error {
	return StartWithBitrate(outputPath, 6000000)
}

func StartWithBitrate(outputPath string, bitrate int) error {
	cPath := C.CString(outputPath)
	defer C.free(unsafe.Pointer(cPath))
	rc := C.recorder_start_with_bitrate(cPath, C.int(bitrate))
	if rc != 0 {
		if cErr := C.recorder_get_error(); cErr != nil {
			defer C.recorder_free_string(cErr)
			return fmt.Errorf("recorder start failed: %s", C.GoString(cErr))
		}
		return fmt.Errorf("recorder start failed with code %d", rc)
	}
	return nil
}

func Stop()                { C.recorder_stop() }
func IsRecording() bool    { return C.recorder_is_recording() != 0 }
func Duration() float64    { return float64(C.recorder_get_duration_seconds()) }
func CheckPermission() bool { return C.recorder_check_permission() != 0 }
func RequestPermission() bool { return C.recorder_request_permission() != 0 }
func GetLastError() string {
	cErr := C.recorder_get_error()
	if cErr == nil { return "" }
	defer C.recorder_free_string(cErr)
	return C.GoString(cErr)
}
