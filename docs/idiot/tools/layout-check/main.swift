import Foundation
import CoreGraphics

// See run.sh.

/// The page added up a second time, term by term from the views (IdiotGameView, IdiotOpponentsView,
/// IdiotTableView, IdiotStacksView, IdiotPlayerHandView), without IdiotTableLayout's constants.
func pageHeight(scale s: CGFloat, width: CGFloat, opponents: Int, seated: Bool, label: CGFloat, utilityRow: CGFloat) -> CGFloat {
    let rows = opponents <= 3 ? 1 : 2
    let plateWidth = width / CGFloat(opponents <= 3 ? opponents : 2)
    let stackCard = min(150 * 0.58 * s, (plateWidth - 16) / (0.7 * 3 + 0.7 * 0.18 * 2))
    let fan = 150 * 0.3 * s + 14
    let name = label + 2                                    // the seat's name and its glyph
    let secondLine: CGFloat = opponents == 3 ? label : 0    // three across, a name can take two
    let plate = 4 + fan + 4 + name + secondLine + 4 + stackCard * 1.24 // top padding, fan, name, stack
    var total: CGFloat = 8 + CGFloat(rows) * plate + CGFloat(rows - 1) * 10 * s
    total += 4 + 84 * s + 4 + label + 4                     // spacer, pile, its label, spacer
    total += utilityRow
    if seated {
        total += 90 * s * 1.24 + 6 + (130 * s + 24)         // the viewer's stack and hand
    } else {
        total += 4 + 90 * s * 1.24 + 6 + name + 6 + (150 * 0.6 * s + 14) + 4 // a watcher's bottom seat
    }
    return total + 12
}

var failures = 0
var checked = 0
func fail(_ what: String) {
    failures += 1
    if failures <= 10 { print("FAILED: \(what)") }
}

for opponents in 1...4 {
    for seated in [true, false] {
        for width in stride(from: CGFloat(320), through: 520, by: 5) {
            for label in stride(from: CGFloat(13), through: 24, by: 0.5) {
                for utilityRow in [CGFloat(44), 50] {
                    for available in stride(from: CGFloat(480), through: 1000, by: 3) {
                        let scale = IdiotTableLayout.scale(fitting: available, width: width, opponents: opponents, isSeated: seated, labelHeight: label, utilityRowHeight: utilityRow)
                        let needed = IdiotTableLayout.height(scale: scale, width: width, opponents: opponents, isSeated: seated, labelHeight: label, utilityRowHeight: utilityRow)
                        let again = pageHeight(scale: scale, width: width, opponents: opponents, seated: seated, label: label, utilityRow: utilityRow)
                        let situation = "\(opponents) opponent(s), \(seated ? "seated" : "watching"), \(width) x \(available), label \(label), row \(utilityRow)"
                        checked += 1
                        if abs(needed - again) > 0.001 { fail("the two sums differ (\(needed) and \(again)): \(situation)") }
                        if scale < IdiotTableLayout.minimumScale || scale > 1 { fail("scale \(scale) out of range: \(situation)") }
                        guard scale > IdiotTableLayout.minimumScale else { continue } // at the minimum the page may be too tall: that is what the minimum means
                        if needed > available { fail("scale \(scale) needs \(needed): \(situation)") }
                        if scale < 1 {
                            let larger = IdiotTableLayout.height(scale: scale + 0.001, width: width, opponents: opponents, isSeated: seated, labelHeight: label, utilityRowHeight: utilityRow)
                            if larger <= available - 8 { fail("scale \(scale) is not the largest that fits: \(situation)") }
                        }
                    }
                }
            }
        }
    }
}
print("layout: \(checked) combinations, \(failures) failure(s)")

/// What the host lays an expanded table out at on a sheet of this size: 375 x 790 at least, drawn smaller to fit
/// (MessagesViewController.tableDesignSize).
func laidOut(_ sheet: (width: CGFloat, height: CGFloat)) -> (width: CGFloat, height: CGFloat) {
    let fit = min(1, sheet.width / 375, sheet.height / 790)
    return (sheet.width / fit, sheet.height / fit)
}

// The expanded sheet of a few phones: an SE, a 13 mini, a 15 or 16, a Plus; and the narrowest page there can be.
print("\nseats  width  height  text     scale   page   too tall by")
for (text, label, utilityRow) in [("default", CGFloat(13), CGFloat(44)), ("largest", 24, 50)] {
    for seats in 2...5 {
        for (width, available) in [(CGFloat(375), CGFloat(590)), (375, 678), (393, 793), (430, 873), (375, 790)].map(laidOut) {
            let scale = IdiotTableLayout.scale(fitting: available, width: width, opponents: seats - 1, isSeated: true, labelHeight: label, utilityRowHeight: utilityRow)
            let page = IdiotTableLayout.height(scale: scale, width: width, opponents: seats - 1, isSeated: true, labelHeight: label, utilityRowHeight: utilityRow)
            print(String(format: "%d      %3.0f    %3.0f     %@  %.3f   %5.1f  %@", seats, width, available, text, scale, page,
                         page > available ? String(format: "%.1f", page - available) : "-"))
        }
    }
}
print(failures == 0 ? "layout check PASSED" : "layout check FAILED")
exit(failures == 0 ? 0 : 1)
