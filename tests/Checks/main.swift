import CoreGraphics
import Foundation
import MenuBarCore

var failures = 0
func check(_ condition: Bool, _ message: String) {
    print("\(condition ? "ok  " : "FAIL") \(message)")
    if !condition { failures += 1 }
}

// Measured on a 14-inch MacBook Pro running macOS 26, with two items macOS had no room for.
let bar = CGRect(x: 0, y: 0, width: 1800, height: 39)
let notch = CGRect(x: 790, y: 0, width: 220, height: 38)
func item(_ x: CGFloat, _ width: CGFloat) -> CGRect { CGRect(x: x, y: 0, width: width, height: 39) }
let windows = [
    BarWindow(frame: item(984, 33), isOnScreen: false),
    BarWindow(frame: item(1017, 47), isOnScreen: false),
    BarWindow(frame: item(1064, 64), isOnScreen: true),
    BarWindow(frame: item(1656, 146), isOnScreen: true),
    BarWindow(frame: CGRect(x: 1019, y: 31, width: 426, height: 300), isOnScreen: false),
    BarWindow(frame: CGRect(x: 0, y: 1169, width: 0, height: 0), isOnScreen: false),
]
func hidden(_ frame: CGRect, _ windows: [BarWindow] = windows, notch: CGRect? = notch) -> Bool {
    HiddenItems.isHidden(frame, windows: windows, barFrame: bar, notch: notch)
}

check(hidden(item(984, 33)), "an item under the notch is hidden")
check(hidden(item(1017, 47)), "an item beside the notch that macOS isn't drawing is hidden")
check(!hidden(item(1064, 64)), "a drawn item is visible")
check(hidden(CGRect(x: 986, y: 7, width: 29, height: 24)), "a shorter accessibility frame still matches its window")
check(!hidden(.zero), "an item with no size is ignored")
check(hidden(item(900, 30), []), "without windows, overlapping the notch counts as hidden")
check(!hidden(item(1100, 30), []), "without windows, clear of the notch counts as visible")
check(!hidden(item(900, 30), [], notch: nil), "a display without a notch hides nothing by geometry")
check(windows.filter { HiddenItems.isItem($0.frame, barFrame: bar) }.count == 4, "panels and placeholders are not items")

check(HiddenItems.name(app: "Notes", label: "Notes menu", hasSiblings: false) == "Notes", "a single item uses its app's name")
check(HiddenItems.name(app: "Stats", label: "RAM: Mini", hasSiblings: true) == "Stats · RAM: Mini", "several items from one app are told apart")
check(HiddenItems.name(app: "Stats", label: nil, hasSiblings: true) == "Stats", "an unlabeled item falls back to its app")
var wider = windows
wider[2].frame.size.width += 9
check(HiddenItems.visibility(wider, barFrame: bar) == HiddenItems.visibility(windows, barFrame: bar), "a width change alone is not news")
wider[2].isOnScreen = false
check(HiddenItems.visibility(wider, barFrame: bar) != HiddenItems.visibility(windows, barFrame: bar), "an item disappearing is news")

check(HiddenItems.stripX(anchorMidX: 900, width: 160, screen: 0...1800) == 820, "the strip centers on its anchor")
check(HiddenItems.stripX(anchorMidX: 1790, width: 160, screen: 0...1800) == 1632, "the strip stays on screen at the right")
check(HiddenItems.stripX(anchorMidX: 10, width: 160, screen: 0...1800) == 8, "the strip stays on screen at the left")

// Frames measured from Stats, Local AI, and Google Drive.
let hiddenItem = CGRect(x: 1016, y: 7.5, width: 33, height: 24)
let panel = CGRect(x: 892, y: 42, width: 280, height: 696)
check(Placement.isAttached(panel, to: hiddenItem, barFrame: bar), "a panel under its item is attached")
check(Placement.isAttached(CGRect(x: 777, y: 31, width: 426, height: 300), to: hiddenItem, barFrame: bar), "a popover is attached")
check(!Placement.isAttached(CGRect(x: 388, y: 269, width: 1024, height: 732), to: hiddenItem, barFrame: bar), "an ordinary window is left alone")
func origin(_ window: CGRect, midX: CGFloat, popover: Bool = false) -> CGPoint {
    Placement.origin(for: window, midX: midX, top: 82, screen: 0...1800, screenBottom: 1169, isPopover: popover)
}
check(origin(panel, midX: 1400) == CGPoint(x: 1260, y: 87), "a panel centers under its icon")
check(origin(panel, midX: 1790) == CGPoint(x: 1512, y: 87), "a panel stays on screen")
check(origin(panel, midX: 1400, popover: true) == CGPoint(x: 1260, y: 82), "a popover's arrow meets the strip")
check(origin(CGRect(x: 0, y: 42, width: 280, height: 1100), midX: 1400) == CGPoint(x: 1260, y: 42), "a panel too tall for below the strip takes its place")

let command = Shortcut.command, shift = Shortcut.shift, option = Shortcut.option, control = Shortcut.control
func allowed(_ key: UInt32, _ modifiers: UInt32) -> Bool { Shortcut(keyCode: key, modifiers: modifiers).isAllowed }
check(Shortcut.standard.isAllowed && Shortcut.standard.symbols == "⌃⌥", "the standard shortcut is Control-Option")
check(Shortcut(keyCode: 1, modifiers: command | shift | option | control).symbols == "⌃⌥⇧⌘", "modifiers are in macOS order")
check(!allowed(8, command), "Command-C can't be taken over")
check(!allowed(8, 0) && !allowed(8, option | shift), "typing can't be taken over")
check(allowed(8, command | shift) && allowed(96, 0), "two modifiers or a function key are enough")
check(Shortcut(stored: Shortcut.standard.stored) == .standard, "a shortcut survives being saved")
check(Shortcut(stored: "") == nil && Shortcut(stored: "8-256") == nil && Shortcut(stored: "x-1") == nil, "a bad saved shortcut is ignored")

check(Hop.pose(at: 0) == Hop.Pose() && Hop.pose(at: Hop.duration) == Hop.Pose() && Hop.pose(at: 9) == Hop.Pose(), "a hop starts and ends at rest")
let hop = stride(from: 0, through: Hop.duration, by: 1.0 / 60).map(Hop.pose)
check(hop.allSatisfy { (0...1).contains($0.lift) && $0.width <= 1.12 }, "a hop stays within the icon")
check(hop.contains { $0.lift > 0.95 }, "a hop leaves the ground")

let launch = Date(timeIntervalSince1970: 0)
func later(_ seconds: Double) -> Date { launch.addingTimeInterval(seconds) }
var news = HiddenNews(start: launch)
check(!news.isNews(["a"], at: later(1)) && !news.isNews(["a", "b"], at: later(4)), "launching isn't news")
check(news.isNews(["a", "b", "c"], at: later(60)), "a newly hidden app is news")
check(!news.isNews(["a", "b", "c", "d"], at: later(62)), "one more straight after isn't news again")
check(!news.isNews(["a", "b"], at: later(100)) && !news.isNews(["a", "b", "c"], at: later(130)), "an app that flickers isn't news")
check(!news.isNews(["a"], at: later(200)) && news.isNews(["a", "b"], at: later(5000)), "an app hidden again much later is news")
check(!news.isNews([], at: later(9000)) && !news.isNews(["a"], at: later(9100)), "an app hidden for hours, then back briefly, isn't news")

print(failures == 0 ? "All checks passed" : "\(failures) checks failed")
exit(failures == 0 ? 0 : 1)
