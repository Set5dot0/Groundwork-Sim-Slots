package main

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"
)

const (
	wmDestroy       = 0x0002
	wmSize          = 0x0005
	wmPaint         = 0x000f
	wmClose         = 0x0010
	wmErase         = 0x0014
	wmSetCursor     = 0x0020
	wmMouseActivate = 0x0021
	wmInput         = 0x00ff
	wmKeyDown       = 0x0100
	wmTimer         = 0x0113
	wmMouseMove     = 0x0200
	wmLeftDown      = 0x0201
	wmLeftUp        = 0x0202
	wmHotkey        = 0x0312

	hotkeyClose = 0x50d0
	hotkeyBet   = 0x50d1
	hotkeySpin  = 0x50d2
	keyE        = 0x45
	keyEscape   = 0x1b
	keyF6       = 0x75
	keyF7       = 0x76
)

var (
	user32   = syscall.NewLazyDLL("user32.dll")
	kernel32 = syscall.NewLazyDLL("kernel32.dll")
	gdi32    = syscall.NewLazyDLL("gdi32.dll")

	moduleHandle = kernel32.NewProc("GetModuleHandleW")
	createMutex  = kernel32.NewProc("CreateMutexW")
	closeHandle  = kernel32.NewProc("CloseHandle")
	openProcess  = kernel32.NewProc("OpenProcess")
	waitProcess  = kernel32.NewProc("WaitForSingleObject")
	processPath  = kernel32.NewProc("QueryFullProcessImageNameW")
	openMapping  = kernel32.NewProc("OpenFileMappingW")
	mapView      = kernel32.NewProc("MapViewOfFile")
	unmapView    = kernel32.NewProc("UnmapViewOfFile")
	counter      = kernel32.NewProc("QueryPerformanceCounter")
	frequency    = kernel32.NewProc("QueryPerformanceFrequency")

	dpiAware        = user32.NewProc("SetProcessDPIAware")
	dpiAwareContext = user32.NewProc("SetProcessDpiAwarenessContext")
	registerClass   = user32.NewProc("RegisterClassExW")
	createWindow    = user32.NewProc("CreateWindowExW")
	showWindow      = user32.NewProc("ShowWindow")
	setWindowPos    = user32.NewProc("SetWindowPos")
	destroyWindow   = user32.NewProc("DestroyWindow")
	defWindow       = user32.NewProc("DefWindowProcW")
	postQuit        = user32.NewProc("PostQuitMessage")
	loadCursor      = user32.NewProc("LoadCursorW")
	setCursor       = user32.NewProc("SetCursor")
	cursorPos       = user32.NewProc("GetCursorPos")
	monitorFromWnd  = user32.NewProc("MonitorFromWindow")
	monitorFromPt   = user32.NewProc("MonitorFromPoint")
	monitorInfoProc = user32.NewProc("GetMonitorInfoW")
	systemMetrics   = user32.NewProc("GetSystemMetrics")
	foregroundWnd   = user32.NewProc("GetForegroundWindow")
	windowPID       = user32.NewProc("GetWindowThreadProcessId")
	getMessage      = user32.NewProc("GetMessageW")
	translate       = user32.NewProc("TranslateMessage")
	dispatch        = user32.NewProc("DispatchMessageW")
	messageBox      = user32.NewProc("MessageBoxW")
	setTimer        = user32.NewProc("SetTimer")
	killTimer       = user32.NewProc("KillTimer")
	invalidate      = user32.NewProc("InvalidateRect")
	registerInput   = user32.NewProc("RegisterRawInputDevices")
	getInput        = user32.NewProc("GetRawInputData")
	registerHotkey  = user32.NewProc("RegisterHotKey")
	removeHotkey    = user32.NewProc("UnregisterHotKey")

	activeWindow *slotWindow
)

type winMessage struct {
	window         uintptr
	message        uint32
	wParam, lParam uintptr
	time           uint32
	position       point
	private        uint32
}

type winClass struct {
	size, style             uint32
	windowProc              uintptr
	classExtra, windowExtra int32
	instance, icon, cursor  uintptr
	background, menu        uintptr
	className               *uint16
	smallIcon               uintptr
}

type monitorInfo struct {
	size         uint32
	bounds, work rect
	flags        uint32
}

type rawInputDevice struct {
	usagePage, usage uint16
	flags            uint32
	window           uintptr
}
type rawInputHeader struct {
	kind, size     uint32
	device, wParam uintptr
}
type rawMouse struct {
	flags, padding uint16
	buttons, wheel uint16
	rawButtons     uint32
	dx, dy         int32
	extra          uint32
}
type rawInput struct {
	header rawInputHeader
	mouse  rawMouse
}

// Win64 message and input ABI. Fail the build if these layouts drift.
var _ [48]byte = [unsafe.Sizeof(winMessage{})]byte{}
var _ [80]byte = [unsafe.Sizeof(winClass{})]byte{}
var _ [40]byte = [unsafe.Sizeof(monitorInfo{})]byte{}
var _ [16]byte = [unsafe.Sizeof(rawInputDevice{})]byte{}
var _ [48]byte = [unsafe.Sizeof(rawInput{})]byte{}

type gameSession struct {
	pid                 uint32
	process, mapping    uintptr
	channel             *slotChannel
	started, retryAt    time.Time
	frequency, deadline int64
	exitUntil           int64
	pending             uint32
}

type slotWindow struct {
	handle                uintptr
	preview, visible, raw bool
	hotkeys               [3]bool
	screen                rect
	width, height         int32
	cursor                point
	hover                 control
	clicks                clicks
	panel                 panel
	session               *gameSession
	surface               surface
}

func utf16(value string) *uint16 {
	result, _ := syscall.UTF16PtrFromString(value)
	return result
}

func main() {
	runtime.LockOSThread()
	w := &slotWindow{}
	if len(os.Args) != 2 {
		showError("Enter the Paydirt cabinet in Groundwork, or run PaydirtSlots.exe --preview.")
		return
	}
	w.preview = os.Args[1] == "--preview"
	w.panel = makePanel(w.preview)
	if !w.preview {
		pid, err := strconv.ParseUint(os.Args[1], 10, 32)
		if err != nil || pid == 0 {
			return
		}
		session, ok := connectGame(uint32(pid))
		if !ok {
			return
		}
		w.session = session
		defer session.close()
	}
	if err := w.run(); err != nil {
		showError(err.Error())
	}
}

func showError(text string) {
	message, title := utf16(text), utf16("Paydirt Slots")
	messageBox.Call(0, uintptr(unsafe.Pointer(message)), uintptr(unsafe.Pointer(title)), 0x10)
	runtime.KeepAlive(message)
	runtime.KeepAlive(title)
}

func connectGame(pid uint32) (*gameSession, bool) {
	const queryAndSynchronize = 0x1000 | 0x00100000
	handle, _, _ := openProcess.Call(queryAndSynchronize, 0, uintptr(pid))
	if handle == 0 {
		return nil, false
	}
	name := make([]uint16, 32768)
	size := uint32(len(name))
	ok, _, _ := processPath.Call(handle, 0, uintptr(unsafe.Pointer(&name[0])), uintptr(unsafe.Pointer(&size)))
	runtime.KeepAlive(name)
	if ok == 0 || !strings.EqualFold(filepath.Base(syscall.UTF16ToString(name[:size])), "game.exe") {
		closeHandle.Call(handle)
		return nil, false
	}
	qpf := query(frequency)
	if qpf <= 0 {
		closeHandle.Call(handle)
		return nil, false
	}
	return &gameSession{pid: pid, process: handle, frequency: qpf, started: time.Now()}, true
}

func (s *gameSession) close() {
	if s.channel != nil {
		unmapView.Call(uintptr(unsafe.Pointer(s.channel)))
		closeHandle.Call(s.mapping)
	}
	closeHandle.Call(s.process)
}

func (s *gameSession) openChannel() {
	name := utf16(fmt.Sprintf(`Local\PaydirtSlots-%d`, s.pid))
	const mapReadWrite = 0x0006
	mapping, _, _ := openMapping.Call(mapReadWrite, 0, uintptr(unsafe.Pointer(name)))
	runtime.KeepAlive(name)
	if mapping == 0 {
		return
	}
	address, _, _ := mapView.Call(mapping, mapReadWrite, 0, 0, channelSize)
	if address == 0 {
		closeHandle.Call(mapping)
		return
	}
	channel := (*slotChannel)(unsafe.Pointer(address))
	if !channel.valid() {
		unmapView.Call(address)
		closeHandle.Call(mapping)
		return
	}
	s.channel, s.mapping = channel, mapping
}

func (w *slotWindow) run() error {
	if dpiAwareContext.Find() == nil {
		if ok, _, _ := dpiAwareContext.Call(^uintptr(3)); ok == 0 {
			dpiAware.Call()
		}
	} else {
		dpiAware.Call()
	}

	if !w.preview {
		name := utf16(fmt.Sprintf(`Local\PaydirtSlots-Overlay-%d`, w.session.pid))
		mutex, _, lastErr := createMutex.Call(0, 0, uintptr(unsafe.Pointer(name)))
		runtime.KeepAlive(name)
		if mutex == 0 {
			return fmt.Errorf("Could not start Paydirt Slots: %w", lastErr)
		}
		defer closeHandle.Call(mutex)
		if lastErr == syscall.ERROR_ALREADY_EXISTS {
			return nil
		}
	}
	activeWindow = w
	defer func() { activeWindow = nil }()
	instance, _, _ := moduleHandle.Call(0)
	cursor, _, _ := loadCursor.Call(0, 32512)
	className := utf16("PaydirtSlotsFullScreen")
	title := utf16("Paydirt Slots")
	class := winClass{windowProc: syscall.NewCallback(windowProc), instance: instance, cursor: cursor, className: className}
	class.size = uint32(unsafe.Sizeof(class))
	atom, _, err := registerClass.Call(uintptr(unsafe.Pointer(&class)))
	if atom == 0 {
		return fmt.Errorf("Could not register the slot panel: %w", err)
	}

	// Live overlay stays above Groundwork but leaves keyboard focus in the game.
	var extended uintptr = 0x00040000 // WS_EX_APPWINDOW for preview.
	if !w.preview {
		extended = 0x08000000 | 0x00000080 | 0x00000008 // NOACTIVATE, TOOLWINDOW, TOPMOST.
	}
	handle, _, err := createWindow.Call(extended, uintptr(unsafe.Pointer(className)), uintptr(unsafe.Pointer(title)),
		0x80000000, 0, 0, 1, 1, 0, 0, instance, 0)
	runtime.KeepAlive(className)
	runtime.KeepAlive(title)
	if handle == 0 {
		return fmt.Errorf("Could not create the slot panel: %w", err)
	}
	w.handle = handle
	if timer, _, err := setTimer.Call(handle, 1, 24, 0); timer == 0 {
		destroyWindow.Call(handle)
		return fmt.Errorf("Could not start the slot panel: %w", err)
	}

	if w.preview {
		var cursorAt point
		cursorPos.Call(uintptr(unsafe.Pointer(&cursorAt)))
		packed := uintptr(uint64(uint32(cursorAt.y))<<32 | uint64(uint32(cursorAt.x)))
		monitor, _, _ := monitorFromPt.Call(packed, 2)
		w.openOnMonitor(monitor)
	}

	var m winMessage
	for {
		status, _, err := getMessage.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		switch int32(status) {
		case 0:
			return nil
		case -1:
			destroyWindow.Call(handle)
			return fmt.Errorf("The slot panel message loop stopped: %w", err)
		}
		translate.Call(uintptr(unsafe.Pointer(&m)))
		dispatch.Call(uintptr(unsafe.Pointer(&m)))
	}
}

func (w *slotWindow) openOnMonitor(monitor uintptr) {
	info := monitorInfo{size: uint32(unsafe.Sizeof(monitorInfo{}))}
	ok, _, _ := monitorInfoProc.Call(monitor, uintptr(unsafe.Pointer(&info)))
	if ok == 0 {
		x, _, _ := systemMetrics.Call(0)
		y, _, _ := systemMetrics.Call(1)
		info.bounds = box(0, 0, int32(x), int32(y))
	}
	if info.bounds != w.screen || !w.visible {
		w.screen = info.bounds
		b := info.bounds
		setWindowPos.Call(w.handle, 0, uintptr(b.left), uintptr(b.top), uintptr(b.width()), uintptr(b.height()), 0x0014) // NOZORDER, NOACTIVATE.
	}
	if w.visible {
		return
	}

	w.visible = true
	w.cursor = point{w.width / 2, w.height / 2}
	w.hover = noControl
	if w.preview {
		showWindow.Call(w.handle, 5)
	} else {
		w.raw = registerMouse(w.handle)
		// Groundwork receives its Enter Machine key directly and toggles the cabinet seat.
		for i, spec := range [3][2]uintptr{{0x4000, keyEscape}, {0x4004, keyF6}, {0x4004, keyF7}} {
			ok, _, _ := registerHotkey.Call(w.handle, uintptr(hotkeyClose+i), spec[0], spec[1])
			w.hotkeys[i] = ok != 0
		}
		showWindow.Call(w.handle, 4) // SW_SHOWNOACTIVATE.
	}
	w.repaint()
}

func (w *slotWindow) hide() {
	if !w.visible {
		return
	}
	w.visible = false
	w.clicks.pressed = noControl
	if w.raw {
		registerMouse(0)
		w.raw = false
	}
	for i, registered := range w.hotkeys {
		if registered {
			removeHotkey.Call(w.handle, uintptr(hotkeyClose+i))
			w.hotkeys[i] = false
		}
	}
	showWindow.Call(w.handle, 0)
}

func (w *slotWindow) dismiss() {
	if w.preview {
		destroyWindow.Call(w.handle)
		return
	}
	s := w.session
	if s.channel == nil || foreground(s.pid) == 0 {
		return
	}
	s.exitUntil = s.channel.requestExit(query(counter), s.frequency)
	if s.exitUntil != 0 {
		w.panel.dismissed = true
		w.hide()
	}
}

func (w *slotWindow) repaint() {
	if w.visible {
		invalidate.Call(w.handle, 0, 0)
	}
}

func query(proc *syscall.LazyProc) int64 {
	var value int64
	ok, _, _ := proc.Call(uintptr(unsafe.Pointer(&value)))
	if ok == 0 {
		return 0
	}
	return value
}

func foreground(pid uint32) uintptr {
	window, _, _ := foregroundWnd.Call()
	var actual uint32
	windowPID.Call(window, uintptr(unsafe.Pointer(&actual)))
	if actual == pid {
		return window
	}
	return 0
}

func (w *slotWindow) tick() {
	now := time.Now()
	dirty := w.panel.animate(now)
	if !w.preview {
		s := w.session
		status, _, _ := waitProcess.Call(s.process, 0)
		if status != 258 { // WAIT_TIMEOUT.
			destroyWindow.Call(w.handle)
			return
		}
		if s.channel == nil {
			if now.After(s.retryAt) {
				s.openChannel()
				s.retryAt = now.Add(500 * time.Millisecond)
			}
			if s.channel == nil {
				if now.Sub(s.started) >= 15*time.Second {
					destroyWindow.Call(w.handle)
				}
				return
			}
			s.pending, s.deadline = s.channel.pending()
			if s.pending != 0 {
				w.panel.begin(now)
			}
		}
		c := s.channel
		qpc := query(counter)
		if s.pending != 0 {
			if atomic.LoadUint32(&c.response) == s.pending {
				w.panel.finish(now, c.readSpin(), false)
				s.pending = 0
				dirty = true
			} else if qpc >= s.deadline && !w.panel.delayed {
				w.panel.wait()
				dirty = true
			}
		}
		seated := c.seated()
		if s.exitUntil != 0 && (!seated || qpc >= s.exitUntil) {
			s.exitUntil = 0
			w.panel.dismissed = false
		}
		fresh := c.fresh(qpc, s.frequency)
		active := seated && fresh
		ready := active && atomic.LoadUint32(&c.ready) == 1
		dirty = w.panel.setBalance(ready, atomic.LoadInt64(&c.balance)) || dirty
		gameWindow := foreground(s.pid)
		if w.panel.showWhenSeated(seated, fresh, gameWindow != 0) {
			monitor, _, _ := monitorFromWnd.Call(gameWindow, 2)
			w.openOnMonitor(monitor)
		} else {
			w.hide()
		}
	}
	if dirty {
		w.repaint()
	}
}

func (w *slotWindow) activate(id control) {
	if !w.visible || (!w.preview && foreground(w.session.pid) == 0) {
		return
	}
	switch id {
	case spinControl:
		w.spin()
	case firstBet, secondBet, thirdBet:
		if !w.panel.spinning {
			w.panel.betIndex = int(id - firstBet)
			w.repaint()
		}
	}
}

func (w *slotWindow) spin() {
	if !w.panel.canSpin() {
		return
	}
	bet := bets[w.panel.betIndex]
	now := time.Now()
	if w.preview {
		w.panel.begin(now)
		reply, balance := previewSpin(bet, w.panel.balance)
		w.panel.setBalance(true, balance)
		w.panel.finish(now, reply, true)
		w.repaint()
		return
	}
	s := w.session
	c := s.channel
	qpc := query(counter)
	if c == nil || s.pending != 0 || !c.seated() || !c.fresh(qpc, s.frequency) || atomic.LoadUint32(&c.ready) != 1 {
		return
	}
	deadline := qpc + s.frequency*4
	if sequence := c.startSpin(bet, deadline); sequence != 0 {
		s.pending, s.deadline = sequence, deadline
		w.panel.begin(now)
		w.repaint()
	}
}

func (w *slotWindow) moveMouse(p point) control {
	before := w.hover
	w.cursor = p
	w.hover = fitLayout(w.width, w.height).hit(p)
	if w.raw || w.hover != before {
		w.repaint()
	}
	return w.hover
}

func registerMouse(window uintptr) bool {
	device := rawInputDevice{usagePage: 1, usage: 2, flags: 0x100, window: window} // RIDEV_INPUTSINK.
	if window == 0 {
		device.flags = 1 // RIDEV_REMOVE.
	}
	ok, _, _ := registerInput.Call(uintptr(unsafe.Pointer(&device)), 1, unsafe.Sizeof(device))
	return ok != 0
}

func (w *slotWindow) rawMouse(handle uintptr) {
	if !w.visible || foreground(w.session.pid) == 0 {
		return
	}
	var input rawInput
	size := uint32(unsafe.Sizeof(input))
	copied, _, _ := getInput.Call(handle, 0x10000003, uintptr(unsafe.Pointer(&input)), uintptr(unsafe.Pointer(&size)), unsafe.Sizeof(input.header))
	if uint32(copied) != uint32(unsafe.Sizeof(input)) || input.header.kind != 0 {
		return
	}
	m := input.mouse
	p := w.cursor
	if m.flags&1 != 0 { // MOUSE_MOVE_ABSOLUTE.
		screen := w.screen
		if m.flags&2 != 0 { // MOUSE_VIRTUAL_DESKTOP.
			x, _, _ := systemMetrics.Call(76)
			y, _, _ := systemMetrics.Call(77)
			width, _, _ := systemMetrics.Call(78)
			height, _, _ := systemMetrics.Call(79)
			screen = box(int32(x), int32(y), int32(width), int32(height))
		}
		p.x = screen.left - w.screen.left + int32(int64(m.dx)*int64(screen.width()-1)/65535)
		p.y = screen.top - w.screen.top + int32(int64(m.dy)*int64(screen.height()-1)/65535)
	} else {
		p.x += m.dx
		p.y += m.dy
	}
	p.x = max(0, min(p.x, w.width-1))
	p.y = max(0, min(p.y, w.height-1))
	hit := w.moveMouse(p)
	if m.buttons&1 != 0 { // RI_MOUSE_LEFT_BUTTON_DOWN.
		w.clicks.down(hit)
	}
	if m.buttons&2 != 0 { // RI_MOUSE_LEFT_BUTTON_UP.
		w.activate(w.clicks.up(hit))
	}
}

func windowProc(handle uintptr, msg uint32, wParam, lParam uintptr) uintptr {
	w := activeWindow
	if w == nil {
		result, _, _ := defWindow.Call(handle, uintptr(msg), wParam, lParam)
		return result
	}
	switch msg {
	case wmSize:
		w.width, w.height = int32(uint16(lParam)), int32(uint16(lParam>>16))
		return 0
	case wmPaint:
		w.paint(handle)
		return 0
	case wmErase:
		return 1
	case wmMouseActivate:
		if !w.preview {
			return 3 // MA_NOACTIVATE.
		}
	case wmSetCursor:
		if w.raw {
			setCursor.Call(0)
			return 1
		}
	case wmInput:
		if w.raw {
			w.rawMouse(lParam)
		}
		// DefWindowProc releases foreground raw input data when necessary.
	case wmMouseMove, wmLeftDown, wmLeftUp:
		if !w.raw {
			p := point{int32(int16(lParam)), int32(int16(lParam >> 16))}
			hit := w.moveMouse(p)
			if msg == wmLeftDown {
				w.clicks.down(hit)
			}
			if msg == wmLeftUp {
				w.activate(w.clicks.up(hit))
			}
		}
		return 0
	case wmKeyDown:
		if w.preview && lParam&0x40000000 == 0 {
			switch wParam {
			case keyE, keyEscape:
				w.dismiss()
			case 0x20, 0x0d:
				w.activate(spinControl)
			}
		}
	case wmHotkey:
		if !w.preview {
			switch wParam {
			case hotkeyClose:
				if w.visible {
					w.dismiss()
				}
			case hotkeyBet:
				w.activate(firstBet + control((w.panel.betIndex+1)%len(bets)))
			case hotkeySpin:
				w.activate(spinControl)
			}
		}
		return 0
	case wmTimer:
		w.tick()
		return 0
	case wmClose:
		w.dismiss()
		return 0
	case wmDestroy:
		w.hide()
		w.surface.release()
		killTimer.Call(handle, 1)
		postQuit.Call(0)
		return 0
	}
	result, _, _ := defWindow.Call(handle, uintptr(msg), wParam, lParam)
	return result
}
