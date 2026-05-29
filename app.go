package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"time"

	"screenrecorder/internal/recorder"
)

type App struct {
	ctx       context.Context
	outputDir string
}

func NewApp() *App {
	home, _ := os.UserHomeDir()
	return &App{outputDir: filepath.Join(home, "Movies", "ScreenRecordings")}
}

func (a *App) startup(ctx context.Context) {
	a.ctx = ctx
	os.MkdirAll(a.outputDir, 0o755)
}

func (a *App) Status() map[string]interface{} {
	return map[string]interface{}{
		"recording":     recorder.IsRecording(),
		"duration":      recorder.Duration(),
		"hasPermission": recorder.CheckPermission(),
		"lastError":     recorder.GetLastError(),
		"outputDir":     a.outputDir,
	}
}

func (a *App) RequestPermission() bool { return recorder.RequestPermission() }

func (a *App) StartRecording() map[string]interface{} {
	return a.StartRecordingWithBitrate(6000000)
}

func (a *App) StartRecordingWithBitrate(bitrate int) map[string]interface{} {
	if recorder.IsRecording() {
		return map[string]interface{}{"ok": false, "error": "Already recording"}
	}
	filename := fmt.Sprintf("recording_%s.mp4", time.Now().Format("20060102_150405"))
	fullPath := filepath.Join(a.outputDir, filename)
	if err := recorder.StartWithBitrate(fullPath, bitrate); err != nil {
		return map[string]interface{}{"ok": false, "error": err.Error()}
	}
	return map[string]interface{}{"ok": true, "path": fullPath}
}

func (a *App) StopRecording() map[string]interface{} {
	if !recorder.IsRecording() {
		return map[string]interface{}{"ok": false, "error": "Not recording"}
	}
	go recorder.Stop()
	return map[string]interface{}{"ok": true}
}

func (a *App) GetOutputDir() string { return a.outputDir }

func (a *App) OpenFolder(path string) {
	if info, err := os.Stat(path); err == nil && !info.IsDir() {
		path = filepath.Dir(path)
	}
	exec.Command("open", path).Start()
}
