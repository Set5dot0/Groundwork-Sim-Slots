package main

import (
	"fmt"
	"testing"
	"time"
	"unsafe"
)

func TestFullscreenHitTargets(t *testing.T) {
	for _, screen := range []point{{800, 600}, {1280, 720}, {1920, 1080}, {2048, 1067}, {3440, 1440}, {3840, 2160}, {1200, 1920}} {
		t.Run(fmt.Sprintf("%dx%d", screen.x, screen.y), func(t *testing.T) {
			layout := fitLayout(screen.x, screen.y)
			for id := spinControl; id <= thirdBet; id++ {
				r := layout.bounds(controlBounds[id])
				if r.left < 0 || r.top < 0 || r.right > screen.x || r.bottom > screen.y || r.width() < 30 || r.height() < 28 {
					t.Fatalf("button %d is not comfortably inside the screen: %+v", id, r)
				}
				for _, p := range []point{{r.left, r.top}, {r.right - 1, r.bottom - 1}, {r.left + r.width()/2, r.top + r.height()/2}} {
					if hit := layout.hit(p); hit != id {
						t.Errorf("button %d hit as %d at %+v", id, hit, p)
					}
				}
			}
			if hit := layout.hit(layout.project(995, 50)); hit != noControl {
				t.Errorf("exit instruction received a mouse action: %d", hit)
			}
			if hit := layout.hit(point{0, 0}); hit != noControl {
				t.Errorf("edge of the full-screen backdrop triggered button %d", hit)
			}
		})
	}
}

func TestMouseClickMustStartAndEndInSameControl(t *testing.T) {
	var c clicks
	if c.up(spinControl) != noControl {
		t.Fatal("unexpected spin from a release with no matching press")
	}
	c.down(spinControl)
	if c.up(firstBet) != noControl {
		t.Fatal("drag from Spin to Bet triggered a button")
	}
	c.down(secondBet)
	if c.up(secondBet) != secondBet || c.up(secondBet) != noControl {
		t.Fatal("single mouse click did not select bet exactly once")
	}

}

func TestPanelDoesNotReopenForSameSeat(t *testing.T) {
	var p panel
	if p.showWhenSeated(false, true, true) || p.showWhenSeated(true, false, true) ||
		p.showWhenSeated(true, true, false) || !p.showWhenSeated(true, true, true) {
		t.Fatal("overlay must only show for a fresh cabinet session in the foreground")
	}
	p.dismissed = true
	if p.showWhenSeated(true, true, true) || p.showWhenSeated(true, false, true) ||
		p.showWhenSeated(true, true, true) {
		t.Fatal("dismissal or a stale heartbeat reopened the same seat")
	}
	p.showWhenSeated(false, false, true)
	if !p.showWhenSeated(true, true, true) {
		t.Fatal("reentering the cabinet failed to show the overlay")
	}
}

func TestNativeProtocol(t *testing.T) {
	c := slotChannel{magic: channelMagic, version: channelVersion, heartbeat: 10000, active: 1}
	if unsafe.Sizeof(c) != channelSize || unsafe.Offsetof(c.balance) != 16 || unsafe.Offsetof(c.request) != 24 ||
		unsafe.Offsetof(c.response) != 32 || unsafe.Offsetof(c.payout) != 52 ||
		unsafe.Offsetof(c.heartbeat) != 56 || unsafe.Offsetof(c.deadline) != 64 ||
		unsafe.Offsetof(c.seatSerial) != 72 || unsafe.Offsetof(c.exitSerial) != 76 || unsafe.Offsetof(c.exitDeadline) != 80 {
		t.Fatal("native bridge memory layout drift")
	}
	if !c.valid() || !c.seated() || !c.fresh(10001, 1000) || c.fresh(12000, 1000) || c.fresh(9999, 1000) {
		t.Fatal("channel validation or heartbeat window regressed")
	}
	if seq := c.startSpin(bets[1], 13000); seq != 1 || c.bet != 2500 || c.deadline != 13000 || c.startSpin(bets[2], 13001) != 0 {
		t.Fatal("spin must publish exactly one pending request with its own bet and deadline")
	}
	if seq, deadline := c.pending(); seq != 1 || deadline != 13000 {
		t.Fatal("pending spin was not recoverable")
	}
	c.response, c.status, c.reels, c.payout = 1, settled, [3]int32{0, 0, 0}, 17500
	if result := c.readSpin(); result.status != settled || result.payout != 17500 || result.reels != [3]int32{0, 0, 0} {
		t.Fatal("valid native receipt did not read back")
	}
	c.reels[1] = int32(len(symbols))
	if c.readSpin().status != unavailable {
		t.Fatal("out-of-range native reel value was not rejected")
	}
	c.request, c.response = ^uint32(0), ^uint32(0)
	if c.startSpin(bets[0], 14000) != 1 {
		t.Fatal("sequence wrap published the reserved zero value")
	}
}

func TestPreviewPaytableAndAnimation(t *testing.T) {
	counts := [6]int{}
	for percent := 0; percent < 100; percent++ {
		counts[reelSymbol(percent)]++
	}
	if counts != weights {
		t.Errorf("preview weights differ from native: %v", counts)
	}
	if bets != [...]int32{500, 2500, 5000} {
		t.Fatalf("unexpected bet choices: %v", bets)
	}
	for _, bet := range bets {
		for i, factor := range multipliers {
			reel := int32(i)
			if grossPayout(bet, [3]int32{reel, reel, reel}) != bet*factor {
				t.Fatalf("preview payout differs from native for %s at %d", symbols[i], bet)
			}
		}
		if grossPayout(bet, [3]int32{2, 2, 3}) != 2*bet || grossPayout(bet, [3]int32{2, 3, 3}) != 0 {
			t.Fatalf("preview pairs differ from native paytable at %d", bet)
		}
		funds := int64(bet - 1)
		if result, balance := previewSpin(bet, funds); result.status != insufficient || balance != funds {
			t.Fatalf("insufficient funds changed the preview balance at %d", bet)
		}
	}
	p := makePanel(true)
	if p.balance < int64(bets[len(bets)-1]) {
		t.Fatal("the preview starts below the highest bet")
	}
	initialBalance := p.balance
	now := time.Now()
	p.begin(now)
	p.setBalance(true, initialBalance+3000)
	p.finish(now, receipt{status: settled, payout: 3500, reels: [3]int32{0, 0, 0}}, true)
	p.animate(now.Add(stopDelays[2] - time.Millisecond))
	if !p.spinning || p.displayed != initialBalance {
		t.Fatal("balance was shown before the reels stopped")
	}
	p.animate(now.Add(stopDelays[2]))
	if p.spinning || p.displayed != initialBalance+3000 || p.status != "Payout added." {
		t.Fatal("settled spin did not show the payout and new balance")
	}
}

func TestExitRequestBelongsToTheActiveSeat(t *testing.T) {
	c := slotChannel{magic: channelMagic, version: channelVersion, heartbeat: 10000, active: 1, seatSerial: 14}
	if c.requestExit(14000, 1000) != 0 || c.exitSerial != 0 {
		t.Fatal("a stale heartbeat accepted an exit")
	}
	if deadline := c.requestExit(10010, 1000); deadline != 11010 || c.exitSerial != 14 || c.exitDeadline != deadline {
		t.Fatal("the exit did not name and expire within the current seat")
	}
	c.active, c.exitSerial = 0, 0
	if c.requestExit(10010, 1000) != 0 || c.exitSerial != 0 {
		t.Fatal("the overlay requested an exit while on foot")
	}
}
