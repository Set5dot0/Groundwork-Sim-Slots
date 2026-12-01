package main

import (
	"crypto/rand"
	"math/big"
	"sync/atomic"
	"time"
)

const canvasWidth = 1120
const canvasHeight = 660

type rect struct{ left, top, right, bottom int32 }
type point struct{ x, y int32 }

func box(x, y, w, h int32) rect { return rect{x, y, x + w, y + h} }
func (r rect) width() int32     { return r.right - r.left }
func (r rect) height() int32    { return r.bottom - r.top }
func (r rect) contains(p point) bool {
	return p.x >= r.left && p.x < r.right && p.y >= r.top && p.y < r.bottom
}

type layout struct {
	scale  float64
	origin point
}

func fitLayout(width, height int32) layout {
	scale := min(float64(width)/canvasWidth, float64(height)/canvasHeight)
	return layout{scale, point{
		int32((float64(width) - canvasWidth*scale) / 2),
		int32((float64(height) - canvasHeight*scale) / 2),
	}}
}

func (l layout) project(x, y float64) point {
	return point{l.origin.x + int32(x*l.scale+0.5), l.origin.y + int32(y*l.scale+0.5)}
}

func (l layout) bounds(r rect) rect {
	a := l.project(float64(r.left), float64(r.top))
	b := l.project(float64(r.right), float64(r.bottom))
	return rect{a.x, a.y, b.x, b.y}
}

type control int

const (
	noControl control = iota
	backControl
	spinControl
	firstBet
	secondBet
	thirdBet
)

var (
	bets          = [...]int32{500, 2500, 5000}
	symbols       = [...]string{"Rock", "Shovel", "Gold Pan", "Mine Cart", "Nugget", "Jackpot"}
	weights       = [...]int{30, 23, 18, 13, 10, 6}
	multipliers   = [...]int32{7, 10, 20, 35, 65, 175}
	stopDelays    = [...]time.Duration{260 * time.Millisecond, 420 * time.Millisecond, 580 * time.Millisecond}
	controlBounds = [...]rect{
		backControl: box(930, 27, 151, 46),
		spinControl: box(715, 402, 366, 62),
		firstBet:    box(115, 406, 100, 54),
		secondBet:   box(226, 406, 100, 54),
		thirdBet:    box(337, 406, 100, 54),
	}
)

func (l layout) hit(p point) control {
	for id := backControl; id <= thirdBet; id++ {
		if l.bounds(controlBounds[id]).contains(p) {
			return id
		}
	}
	return noControl
}

type clicks struct{ pressed control }

func (c *clicks) down(at control) { c.pressed = at }
func (c *clicks) up(at control) control {
	pressed := c.pressed
	c.pressed = noControl
	if at == pressed {
		return at
	}
	return noControl
}

// slotChannel mirrors the 88-byte cabinet-native shared memory ABI.
type slotChannel struct {
	magic, version, active, ready uint32
	balance                       int64
	request                       uint32
	bet                           int32
	response                      uint32
	status                        int32
	reels                         [3]int32
	payout                        int32
	heartbeat, deadline           int64
	seatSerial, exitSerial        uint32
	exitDeadline                  int64
}

const (
	channelMagic   = 0x544f4c53
	channelVersion = 2
	channelSize    = 88
	settled        = 1
	insufficient   = 2
	unavailable    = 3
)

func (c *slotChannel) valid() bool {
	return c.magic == channelMagic && atomic.LoadUint32(&c.version) == channelVersion
}

func (c *slotChannel) requestExit(now, frequency int64) int64 {
	serial := atomic.LoadUint32(&c.seatSerial)
	if serial == 0 || !c.seated() || !c.fresh(now, frequency) {
		return 0
	}
	deadline := now + frequency
	atomic.StoreInt64(&c.exitDeadline, deadline)
	atomic.StoreUint32(&c.exitSerial, serial)
	return deadline
}

func (c *slotChannel) seated() bool { return atomic.LoadUint32(&c.active) == 1 }
func (c *slotChannel) fresh(now, frequency int64) bool {
	last := atomic.LoadInt64(&c.heartbeat)
	return last > 0 && frequency > 0 && last <= now && now-last < frequency*2
}
func (c *slotChannel) startSpin(bet int32, deadline int64) uint32 {
	current := atomic.LoadUint32(&c.request)
	if current != atomic.LoadUint32(&c.response) {
		return 0
	}
	next := current + 1
	if next == 0 {
		next = 1
	}
	atomic.StoreInt32(&c.bet, bet)
	atomic.StoreInt64(&c.deadline, deadline)
	atomic.StoreUint32(&c.request, next)
	return next
}
func (c *slotChannel) pending() (uint32, int64) {
	request := atomic.LoadUint32(&c.request)
	if request == atomic.LoadUint32(&c.response) {
		return 0, 0
	}
	return request, atomic.LoadInt64(&c.deadline)
}

type receipt struct {
	status int32
	reels  [3]int32
	payout int32
}

func (c *slotChannel) readSpin() receipt {
	reply := receipt{
		status: atomic.LoadInt32(&c.status),
		payout: atomic.LoadInt32(&c.payout),
	}
	if reply.status == insufficient {
		return receipt{status: insufficient}
	}
	if reply.status != settled || reply.payout < 0 {
		return receipt{status: unavailable}
	}
	for i := range reply.reels {
		index := atomic.LoadInt32(&c.reels[i])
		if index < 0 || index >= int32(len(symbols)) {
			return receipt{status: unavailable}
		}
		reply.reels[i] = index
	}
	return reply
}

type panel struct {
	betIndex                 int
	balance, displayed       int64
	ready, spinning, delayed bool
	dismissed                bool
	begun, received          time.Time
	reels                    [3]int32
	payout                   int32
	status                   string
	tone                     int
}

func makePanel(preview bool) panel {
	p := panel{reels: [3]int32{2, 4, 3}, status: "Choose a bet to spin."}
	if preview {
		p.setBalance(true, 10000)
	}
	return p
}
func (p *panel) setBalance(ready bool, balance int64) bool {
	if p.ready == ready && p.balance == balance {
		return false
	}
	p.ready, p.balance = ready, balance
	if !p.spinning {
		p.displayed = balance
	}
	return true
}
func (p *panel) canSpin() bool { return p.ready && !p.spinning }
func (p *panel) showWhenSeated(seated, fresh, focused bool) bool {
	if !seated {
		p.dismissed = false
	}
	return seated && fresh && focused && !p.dismissed
}

func (p *panel) begin(now time.Time) {
	p.spinning, p.delayed = true, false
	p.begun, p.received = now, time.Time{}
	p.payout = 0
	p.status, p.tone = "Reels spinning…", 0
}
func (p *panel) stop() {
	p.spinning, p.delayed = false, false
	p.received = time.Time{}
	p.displayed = p.balance
}
func (p *panel) finish(now time.Time, reply receipt, preview bool) {
	if reply.status == settled {
		p.reels, p.payout = reply.reels, reply.payout
		p.delayed, p.received = false, now
		return
	}
	p.stop()
	p.tone = 2
	switch {
	case reply.status == insufficient && preview:
		p.status = "Insufficient preview funds."
	case reply.status == insufficient:
		p.status = "Insufficient company funds."
	default:
		p.status = "Cabinet unavailable. Try again when it reconnects."
	}
}
func (p *panel) wait() {
	p.delayed = true
	p.status, p.tone = "Awaiting game confirmation…", 2
}
func (p *panel) animate(now time.Time) bool {
	if !p.spinning || p.delayed {
		return false
	}
	if !p.received.IsZero() && now.Sub(p.received) >= stopDelays[2] {
		p.stop()
		p.status, p.tone = "No match. Try another spin.", 0
		if p.payout > 0 {
			p.status, p.tone = "Payout added.", 1
		}
	}
	return true
}

func reelSymbol(percent int) int32 {
	for index, weight := range weights {
		if percent < weight {
			return int32(index)
		}
		percent -= weight
	}
	return 0
}
func grossPayout(bet int32, reels [3]int32) int32 {
	if reels[0] != reels[1] {
		return 0
	}
	if reels[1] != reels[2] {
		return bet * 2
	}
	return bet * multipliers[reels[0]]
}
func previewSpin(bet int32, balance int64) (receipt, int64) {
	if balance < int64(bet) {
		return receipt{status: insufficient}, balance
	}
	reply := receipt{status: settled}
	limit := big.NewInt(100)
	for i := range reply.reels {
		value, err := rand.Int(rand.Reader, limit)
		if err != nil {
			return receipt{status: unavailable}, balance
		}
		reply.reels[i] = reelSymbol(int(value.Int64()))
	}
	reply.payout = grossPayout(bet, reply.reels)
	return reply, balance - int64(bet) + int64(reply.payout)
}
