package main

import (
	"fmt"
	"runtime"
	"strconv"
	"strings"
	"time"
	"unsafe"
)

var (
	beginPaint        = user32.NewProc("BeginPaint")
	endPaint          = user32.NewProc("EndPaint")
	fillRect          = user32.NewProc("FillRect")
	drawText          = user32.NewProc("DrawTextW")
	createDC          = gdi32.NewProc("CreateCompatibleDC")
	deleteDC          = gdi32.NewProc("DeleteDC")
	createBitmap      = gdi32.NewProc("CreateCompatibleBitmap")
	selectObject      = gdi32.NewProc("SelectObject")
	deleteObject      = gdi32.NewProc("DeleteObject")
	copyPixels        = gdi32.NewProc("BitBlt")
	createFont        = gdi32.NewProc("CreateFontW")
	createBrush       = gdi32.NewProc("CreateSolidBrush")
	createPen         = gdi32.NewProc("CreatePen")
	stockObject       = gdi32.NewProc("GetStockObject")
	setTextColor      = gdi32.NewProc("SetTextColor")
	setBackgroundMode = gdi32.NewProc("SetBkMode")
	drawPolygon       = gdi32.NewProc("Polygon")
	drawLine          = gdi32.NewProc("Polyline")
	drawEllipse       = gdi32.NewProc("Ellipse")
	saveDC            = gdi32.NewProc("SaveDC")
	restoreDC         = gdi32.NewProc("RestoreDC")
	clipDC            = gdi32.NewProc("IntersectClipRect")
)

type color uint32

const (
	backdrop   color = 0x171b17
	background color = 0x1d241f
	surfaceBG  color = 0x282f29
	lineColor  color = 0x4b5343
	darkInk    color = 0x2c2419
	brass      color = 0xe8ae56
	lightInk   color = 0xf6edda
	muted      color = 0xb2bead
	success    color = 0xc2de94
	warning    color = 0xf7a485
)

func (c color) win() uintptr {
	return uintptr((c&0xff0000)>>16 | (c & 0xff00) | (c&0xff)<<16)
}

const (
	titleFont = iota
	balanceFont
	reelFont
	buttonFont
	bodyFont
	smallFont
	fontCount
)

type surface struct {
	dc, bitmap, initialBitmap uintptr
	width, height             int32
	fonts                     [fontCount]uintptr
}

type paintInfo struct {
	dc              uintptr
	erase           int32
	region          rect
	restore, update int32
	reserved        [32]byte
}

var _ [72]byte = [unsafe.Sizeof(paintInfo{})]byte{}

func (s *surface) resize(target uintptr, width, height int32) {
	if s.width == width && s.height == height && s.dc != 0 {
		return
	}
	s.release()
	s.width, s.height = width, height
	s.dc, _, _ = createDC.Call(target)
	if s.dc == 0 {
		return
	}
	s.bitmap, _, _ = createBitmap.Call(target, uintptr(width), uintptr(height))
	if s.bitmap == 0 {
		deleteDC.Call(s.dc)
		s.dc = 0
		return
	}
	s.initialBitmap, _, _ = selectObject.Call(s.dc, s.bitmap)

	scale := fitLayout(width, height).scale
	family := utf16("Segoe UI")
	for index, spec := range [fontCount][2]int{{54, 700}, {42, 700}, {25, 700}, {24, 700}, {20, 400}, {18, 600}} {
		fontHeight := -max(1, int(float64(spec[0])*scale+0.5))
		s.fonts[index], _, _ = createFont.Call(uintptr(fontHeight), 0, 0, 0, uintptr(spec[1]),
			0, 0, 0, 1, 0, 0, 5, 0, uintptr(unsafe.Pointer(family)))
	}
	runtime.KeepAlive(family)
}

func (s *surface) release() {
	for i, font := range s.fonts {
		if font != 0 {
			deleteObject.Call(font)
			s.fonts[i] = 0
		}
	}
	if s.dc != 0 {
		selectObject.Call(s.dc, s.initialBitmap)
		deleteObject.Call(s.bitmap)
		deleteDC.Call(s.dc)
		s.dc, s.bitmap, s.initialBitmap = 0, 0, 0
	}
}

type painter struct {
	dc uintptr
	layout
	fonts [fontCount]uintptr
}

func (w *slotWindow) paint(window uintptr) {
	var info paintInfo
	target, _, _ := beginPaint.Call(window, uintptr(unsafe.Pointer(&info)))
	defer func() { endPaint.Call(window, uintptr(unsafe.Pointer(&info))) }()
	if target == 0 || w.width <= 0 || w.height <= 0 {
		return
	}
	w.surface.resize(target, w.width, w.height)
	dc := w.surface.dc
	if dc == 0 {
		dc = target
	}
	canvas := painter{dc: dc, layout: fitLayout(w.width, w.height), fonts: w.surface.fonts}
	setBackgroundMode.Call(dc, 1)
	paintRect(dc, box(0, 0, w.width, w.height), backdrop)
	w.paintPanel(canvas)
	if w.raw {
		canvas.paintCursor(w.cursor)
	}
	if dc != target {
		copyPixels.Call(target, 0, 0, uintptr(w.width), uintptr(w.height), dc, 0, 0, 0x00cc0020)
	}
}

func (w *slotWindow) paintPanel(p painter) {
	p.fill(box(12, 12, 1096, 636), background)
	p.frame(box(12, 12, 1096, 636), lineColor)
	p.fill(box(12, 12, 1096, 4), brass)

	p.text("PAYDIRT SLOTS", titleFont, lightInk, box(38, 21, 650, 60), left)
	label := "Leave cabinet"
	if w.preview {
		label = "Close"
		p.text("PREVIEW", smallFont, brass, box(752, 28, 156, 44), right)
	}
	p.button(backControl, label, false, w.hover)

	p.fill(box(38, 96, 1043, 76), surfaceBG)
	p.frame(box(38, 96, 1043, 76), lineColor)
	p.fill(box(38, 96, 5, 76), brass)
	balanceLabel := "Company balance"
	if w.preview {
		balanceLabel = "Preview balance"
	}
	balance := "Syncing…"
	if w.panel.ready {
		balance = amount(w.panel.displayed)
	}
	p.text(balanceLabel, bodyFont, muted, box(61, 99, 300, 70), left)
	p.text(balance, balanceFont, lightInk, box(366, 98, 688, 70), right)

	w.paintReels(p)
	p.text("Bet", buttonFont, muted, box(38, 406, 66, 54), left)
	for i, bet := range bets {
		p.button(firstBet+control(i), amount(int64(bet)), i == w.panel.betIndex, w.hover)
	}
	label = "SPIN"
	if w.panel.delayed {
		label = "AWAITING GAME"
	} else if w.panel.spinning {
		label = "SPINNING"
	}
	p.button(spinControl, label, w.panel.canSpin(), w.hover)

	tones := [...]color{muted, success, warning}
	p.text(w.panel.status, bodyFont, tones[w.panel.tone], box(38, 474, 710, 31), left)
	payout, ink := "Payout  —", muted
	if !w.panel.spinning {
		payout = "Payout  " + amount(int64(w.panel.payout))
		if w.panel.payout > 0 {
			ink = success
		}
	}
	p.text(payout, buttonFont, ink, box(765, 472, 316, 35), right)
	w.paintPaytable(p)
}

func (w *slotWindow) paintReels(p painter) {
	p.fill(box(38, 185, 1043, 198), 0x121814)
	p.frame(box(38, 185, 1043, 198), lineColor)
	now := time.Now()
	for i, symbol := range w.panel.reels {
		well := box(50+int32(i)*344, 197, 330, 174)
		p.fill(well, 0xe9d7ad)
		p.fill(box(well.left, well.top, well.width(), 16), 0xd1ba88)
		p.fill(box(well.left, well.bottom-16, well.width(), 16), 0xd7c293)

		state, _, _ := saveDC.Call(p.dc)
		screen := p.bounds(well)
		clipDC.Call(p.dc, uintptr(screen.left), uintptr(screen.top), uintptr(screen.right), uintptr(screen.bottom))
		moving := w.panel.spinning && !w.panel.delayed && (w.panel.received.IsZero() || now.Sub(w.panel.received) < stopDelays[i])
		if moving {
			elapsed := max(int64(0), now.Sub(w.panel.begun).Milliseconds()) + int64(i)*57
			offset := int32(elapsed%85) * well.height() / 85
			frame := (elapsed/85 + int64(i)) % int64(len(symbols))
			p.reel(well, int32(frame), offset)
			p.reel(well, int32((frame+1)%int64(len(symbols))), offset-well.height())
		} else {
			p.reel(well, symbol, 0)
		}
		restoreDC.Call(p.dc, state)
		p.frame(well, 0x77613d)
	}
}

func (w *slotWindow) paintPaytable(p painter) {
	p.fill(box(38, 518, 1043, 112), surfaceBG)
	p.frame(box(38, 518, 1043, 112), lineColor)
	p.text("Paytable", smallFont, brass, box(57, 527, 146, 23), left)
	p.text("Matching triples", smallFont, muted, box(224, 527, 510, 23), left)
	p.text("Matching left pair  ×2", smallFont, muted, box(744, 527, 318, 23), right)
	for i, name := range symbols {
		x := int32(57 + (i%3)*341)
		y := int32(553 + (i/3)*26)
		p.symbol(i, float64(x+12), float64(y+13), 23, muted, brass)
		p.text(name, smallFont, lightInk, box(x+33, y, 186, 24), left)
		p.text(fmt.Sprintf("×%d", multipliers[i]), smallFont, brass, box(x+227, y, 90, 24), right)
	}
}

func (p painter) button(id control, label string, primary bool, hovered control) {
	bounds := controlBounds[id]
	fill, border, ink := surfaceBG, lineColor, muted
	if primary {
		fill, border, ink = 0x5a4627, brass, lightInk
		if id == spinControl {
			fill, border, ink = brass, 0xffcc76, darkInk
		}
	}
	if id == hovered && (id != spinControl || primary) {
		border, ink = 0xffcc76, lightInk
		if id == spinControl {
			fill, ink = 0xf9c875, darkInk
		}
	}
	p.fill(bounds, fill)
	p.frame(bounds, border)
	p.text(label, buttonFont, ink, bounds, center)
}

func (p painter) reel(well rect, index, offset int32) {
	p.symbol(int(index), float64(well.left+well.width()/2), float64(well.top+68+offset), 95, darkInk, brass)
	p.text(strings.ToUpper(symbols[index]), reelFont, darkInk, box(well.left+8, well.top+116+offset, well.width()-16, 34), center)
}

const (
	left uintptr = iota
	center
	right
)

func (p painter) text(value string, font int, ink color, logical rect, alignment uintptr) {
	bounds := p.bounds(logical)
	if p.fonts[font] != 0 {
		old, _, _ := selectObject.Call(p.dc, p.fonts[font])
		defer selectObject.Call(p.dc, old)
	}
	setTextColor.Call(p.dc, ink.win())
	content := utf16(value)
	const singleLineAndEllipsis = 0x20 | 0x4 | 0x800 | 0x8000
	drawText.Call(p.dc, uintptr(unsafe.Pointer(content)), ^uintptr(0), uintptr(unsafe.Pointer(&bounds)), singleLineAndEllipsis|alignment)
	runtime.KeepAlive(content)
}

func (p painter) fill(logical rect, ink color) { paintRect(p.dc, p.bounds(logical), ink) }

func (p painter) frame(logical rect, ink color) {
	r := p.bounds(logical)
	thickness := max(int32(1), int32(p.scale))
	p.paintEdges(r, thickness, ink)
}

func (p painter) paintEdges(r rect, thickness int32, ink color) {
	brush, _, _ := createBrush.Call(ink.win())
	if brush == 0 {
		return
	}
	defer deleteObject.Call(brush)
	for _, strip := range [...]rect{
		box(r.left, r.top, r.width(), thickness),
		box(r.left, r.bottom-thickness, r.width(), thickness),
		box(r.left, r.top+thickness, thickness, r.height()-2*thickness),
		box(r.right-thickness, r.top+thickness, thickness, r.height()-2*thickness),
	} {
		fillRect.Call(p.dc, uintptr(unsafe.Pointer(&strip)), brush)
	}
}

func paintRect(dc uintptr, r rect, ink color) {
	brush, _, _ := createBrush.Call(ink.win())
	if brush != 0 {
		fillRect.Call(dc, uintptr(unsafe.Pointer(&r)), brush)
		deleteObject.Call(brush)
	}
}

type glyphStroke struct {
	kind   uint8
	coords []float64
}

const (
	segments = iota
	outline
	filled
	oval
)

var glyphs = [...][]glyphStroke{
	{
		{outline, []float64{-16, 9, -12, -5, -4, -13, 8, -12, 16, -2, 17, 9, 7, 14, -9, 13}},
		{segments, []float64{-12, -5, -4, -4, 6, -7, 16, -2}},
		{segments, []float64{-4, -4, 2, 5, 7, 14}},
	},
	{
		{segments, []float64{-9, -7, 6, 7}},
		{outline, []float64{-14, -6, -18, -11, -13, -16, -8, -11}},
		{filled, []float64{2, 8, 9, 1, 16, 7, 17, 13, 11, 17, 4, 15}},
	},
	{
		{oval, []float64{-17, -11, 17, 9}},
		{segments, []float64{-16, 1, -11, 11, -6, 13, 7, 13, 12, 10, 16, 1}},
		{segments, []float64{-11, -1, -7, 3, 6, 3, 11, -1}},
	},
	{
		{filled, []float64{-17, -8, 15, -8, 11, 6, -11, 6}},
		{segments, []float64{-13, -9, -7, -15, -2, -12, 5, -16, 12, -9}},
		{oval, []float64{-11, 8, -4, 15}},
		{oval, []float64{4, 8, 11, 15}},
		{segments, []float64{-19, 17, 19, 17}},
	},
	{
		{filled, []float64{-15, 3, -12, -7, -3, -13, 10, -10, 15, -2, 11, 10, -1, 14, -12, 10}},
		{segments, []float64{-12, -7, -4, 0, 4, 3, 11, 10}},
		{segments, []float64{-4, 0, 2, -7, 10, -10}},
	},
	{
		{filled, []float64{0, -17, 4, -6, 15, -5, 7, 3, 10, 15, 0, 9, -10, 15, -7, 3, -15, -5, -4, -6}},
	},
}

func (p painter) symbol(index int, x, y, size float64, ink, accent color) {
	factor := size / 40
	pen, _, _ := createPen.Call(0, uintptr(max(1, int(2.4*factor*p.scale+0.5))), ink.win())
	brush, _, _ := createBrush.Call(accent.win())
	oldPen, _, _ := selectObject.Call(p.dc, pen)
	defer func() {
		selectObject.Call(p.dc, oldPen)
		deleteObject.Call(pen)
		deleteObject.Call(brush)
	}()
	hollow, _, _ := stockObject.Call(5)
	for _, path := range glyphs[index] {
		points := make([]point, len(path.coords)/2)
		for i := range points {
			points[i] = p.project(x+path.coords[2*i]*factor, y+path.coords[2*i+1]*factor)
		}
		switch path.kind {
		case segments:
			drawLine.Call(p.dc, uintptr(unsafe.Pointer(&points[0])), uintptr(len(points)))
		case outline, filled:
			handle := hollow
			if path.kind == filled {
				handle = brush
			}
			oldBrush, _, _ := selectObject.Call(p.dc, handle)
			drawPolygon.Call(p.dc, uintptr(unsafe.Pointer(&points[0])), uintptr(len(points)))
			selectObject.Call(p.dc, oldBrush)
		case oval:
			oldBrush, _, _ := selectObject.Call(p.dc, brush)
			drawEllipse.Call(p.dc, uintptr(points[0].x), uintptr(points[0].y), uintptr(points[1].x), uintptr(points[1].y))
			selectObject.Call(p.dc, oldBrush)
		}
	}
}

func (p painter) paintCursor(pos point) {
	outline, _, _ := createPen.Call(0, 2, 0x101510)
	brush, _, _ := createBrush.Call(lightInk.win())
	oldPen, _, _ := selectObject.Call(p.dc, outline)
	oldBrush, _, _ := selectObject.Call(p.dc, brush)
	scale := max(1, p.scale*0.9)
	path := [...]point{{0, 0}, {0, 23}, {6, 18}, {10, 26}, {14, 24}, {10, 16}, {18, 14}}
	for i, offset := range path {
		path[i] = point{pos.x + int32(float64(offset.x)*scale), pos.y + int32(float64(offset.y)*scale)}
	}
	drawPolygon.Call(p.dc, uintptr(unsafe.Pointer(&path[0])), uintptr(len(path)))
	selectObject.Call(p.dc, oldBrush)
	selectObject.Call(p.dc, oldPen)
	deleteObject.Call(brush)
	deleteObject.Call(outline)
}

func amount(balance int64) string {
	value := strconv.FormatInt(balance, 10)
	first := 0
	if value[0] == '-' {
		first = 1
	}
	for end := len(value) - 3; end > first; end -= 3 {
		value = value[:end] + "," + value[end:]
	}
	return value
}
