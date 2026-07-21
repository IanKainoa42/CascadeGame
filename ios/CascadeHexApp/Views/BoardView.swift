import SwiftUI
import CascadeEngine

/// The hex board: a single Canvas for the cells (fills, pips, cracks, frozen
/// ice, wall stripes) plus lightweight overlay views for flying orbs and
/// floating labels. Scaled to fit via GeometryReader — universal by default.
struct BoardView: View {
    @Bindable var vm: GameViewModel

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / vm.boardSize.width,
                            geo.size.height / vm.boardSize.height)
            let offset = CGSize(
                width: (geo.size.width - vm.boardSize.width * scale) / 2,
                height: (geo.size.height - vm.boardSize.height * scale) / 2)

            ZStack {
                Canvas { ctx, _ in
                    for i in vm.displayCells.indices {
                        drawCell(ctx: &ctx, index: i, scale: scale, offset: offset)
                    }
                }
                OrbFlightLayer(vm: vm, scale: scale, offset: offset)
                FloatingLabelLayer(vm: vm, scale: scale, offset: offset)
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                if let i = nearestCell(to: location, scale: scale, offset: offset) {
                    vm.tap(cell: i)
                }
            }
        }
        .aspectRatio(vm.boardSize.width / vm.boardSize.height, contentMode: .fit)
    }

    // MARK: hit test

    private func nearestCell(to p: CGPoint, scale: CGFloat, offset: CGSize) -> Int? {
        var best: Int? = nil
        var bestD = CGFloat.greatestFiniteMagnitude
        for (i, c) in vm.centers.enumerated() {
            let x = c.x * scale + offset.width, y = c.y * scale + offset.height
            let d = hypot(p.x - x, p.y - y)
            if d < bestD { bestD = d; best = i }
        }
        // require the tap to land inside the hex circumradius
        return bestD <= scale ? best : nil
    }

    // MARK: drawing

    private func drawCell(ctx: inout GraphicsContext, index i: Int,
                          scale: CGFloat, offset: CGSize) {
        let cell = vm.displayCells[i]
        let c = vm.centers[i]
        let center = CGPoint(x: c.x * scale + offset.width, y: c.y * scale + offset.height)
        let booming = vm.boomCells.contains(i)
        let r = scale * (booming ? 1.06 : 0.94) // slight gap between cells; boom pulse

        let path = hexPath(center: center, radius: r)

        if cell.isVoid {
            ctx.fill(path, with: .color(Theme.cellVoid))
            return
        }
        if cell.wall > 0 {
            drawWall(ctx: &ctx, path: path, center: center, radius: r, turns: cell.wall)
            return
        }

        // fill
        let owner = cell.owner
        let orb = Theme.playerColor(owner)
        var fill = cell.count > 0 || owner != nil ? orb.opacity(0.17) : Theme.cellEmpty
        if cell.cracks == 1 { fill = fill.opacity(0.86) }
        if cell.cracks >= 2 { fill = fill.opacity(0.72) }
        ctx.fill(path, with: .color(fill))

        if booming {
            ctx.stroke(path, with: .color(orb.opacity(0.9)), lineWidth: 2)
        }

        // frozen ice ring
        if cell.frozen > 0 {
            ctx.fill(path, with: .color(Theme.frost.opacity(0.18)))
            ctx.stroke(path, with: .color(Theme.frost.opacity(0.95)), lineWidth: max(2, r * 0.09))
            drawBadge(ctx: &ctx, text: "❄\(cell.frozen)", at:
                        CGPoint(x: center.x, y: center.y - r * 0.62), color: Theme.frost, size: r * 0.3)
        }

        // near-critical glow (breathing handled statically; polish later)
        let cm = critMass(vm.displayCells, vm.adjacency, i)
        if cell.count > 0 && cell.count == cm - 1 && cell.frozen == 0 {
            ctx.stroke(path, with: .color(orb.opacity(0.55)), lineWidth: 1.5)
        }

        // pips
        if cell.count > 0 {
            drawPips(ctx: &ctx, count: cell.count, center: center, radius: r,
                     color: cell.count > 0 ? orb : Theme.neutralOrb)
        }
    }

    private func drawWall(ctx: inout GraphicsContext, path: Path, center: CGPoint,
                          radius r: CGFloat, turns: Int) {
        ctx.fill(path, with: .color(Theme.wallStripeB))
        // hazard stripes clipped to the hex
        var striped = ctx
        striped.clip(to: path)
        let stripe = r * 0.22
        var x = center.x - r * 2
        while x < center.x + r * 2 {
            var band = Path()
            band.move(to: CGPoint(x: x, y: center.y - r * 1.6))
            band.addLine(to: CGPoint(x: x + r * 1.6, y: center.y + r * 1.6))
            striped.stroke(band, with: .color(Theme.wallStripeA), lineWidth: stripe)
            x += stripe * 2
        }
        ctx.stroke(path, with: .color(Theme.wallAccent.opacity(0.6)), lineWidth: max(2, r * 0.07))
        drawBadge(ctx: &ctx, text: "▦\(turns)", at:
                    CGPoint(x: center.x, y: center.y - r * 0.62), color: Theme.wallAccent, size: r * 0.3)
    }

    private func drawPips(ctx: inout GraphicsContext, count: Int, center: CGPoint,
                          radius r: CGFloat, color: Color) {
        if count > 9 {
            drawBadge(ctx: &ctx, text: "\(count)", at: center, color: color, size: r * 0.62)
            return
        }
        let pip = count <= 3 ? r * 0.22 : r * 0.18
        let gap = pip * 2.35
        // rows of up to 3, centered — mirrors the web flex-wrap pip cluster
        var rows: [Int] = []
        var left = count
        while left > 0 { rows.append(min(3, left)); left -= min(3, left) }
        let totalH = CGFloat(rows.count - 1) * gap
        for (ri, n) in rows.enumerated() {
            let y = center.y - totalH / 2 + CGFloat(ri) * gap
            let totalW = CGFloat(n - 1) * gap
            for k in 0..<n {
                let x = center.x - totalW / 2 + CGFloat(k) * gap
                let rect = CGRect(x: x - pip / 2, y: y - pip / 2, width: pip, height: pip)
                ctx.fill(Path(ellipseIn: rect), with: .color(color))
            }
        }
    }

    private func drawBadge(ctx: inout GraphicsContext, text: String, at p: CGPoint,
                           color: Color, size: CGFloat) {
        ctx.draw(Text(text).font(.system(size: size, weight: .heavy)).foregroundStyle(color),
                 at: p)
    }

    private func hexPath(center: CGPoint, radius r: CGFloat) -> Path {
        // pointy-top: matches the CSS clip-path polygon
        var path = Path()
        let pts: [(CGFloat, CGFloat)] = [
            (0, -1), (3.0.squareRoot() / 2, -0.5), (3.0.squareRoot() / 2, 0.5),
            (0, 1), (-(3.0.squareRoot()) / 2, 0.5), (-(3.0.squareRoot()) / 2, -0.5),
        ]
        path.move(to: CGPoint(x: center.x + pts[0].0 * r, y: center.y + pts[0].1 * r))
        for (dx, dy) in pts.dropFirst() {
            path.addLine(to: CGPoint(x: center.x + dx * r, y: center.y + dy * r))
        }
        path.closeSubpath()
        return path
    }
}

/// Flying orbs during wave playback.
struct OrbFlightLayer: View {
    var vm: GameViewModel
    let scale: CGFloat
    let offset: CGSize

    var body: some View {
        ForEach(vm.flights) { f in
            FlyingOrb(flight: f, scale: scale, offset: offset)
        }
    }
}

private struct FlyingOrb: View {
    let flight: FlightAnim
    let scale: CGFloat
    let offset: CGSize
    @State private var arrived = false

    private func pos(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x * scale + offset.width, y: p.y * scale + offset.height)
    }

    var body: some View {
        let from = pos(flight.from)
        var to = pos(flight.to)
        // orbs into a wall only travel to the wall face and splat
        if flight.blockedByWall {
            to = CGPoint(x: from.x + (to.x - from.x) * 0.6, y: from.y + (to.y - from.y) * 0.6)
        }
        return Circle()
            .fill(flight.color)
            .frame(width: max(6, scale * 0.22), height: max(6, scale * 0.22))
            .shadow(color: flight.color, radius: 5)
            .position(arrived ? to : from)
            .task {
                withAnimation(.easeIn(duration: flight.duration)) { arrived = true }
            }
    }
}

/// Floating callouts (move casts, ❄ BLOCKED, replay marker).
struct FloatingLabelLayer: View {
    var vm: GameViewModel
    let scale: CGFloat
    let offset: CGSize

    var body: some View {
        ForEach(vm.labels) { label in
            FloatingLabelView(label: label,
                              at: CGPoint(x: vm.centers[label.cell].x * scale + offset.width,
                                          y: vm.centers[label.cell].y * scale + offset.height - scale * 0.4))
        }
    }
}

private struct FloatingLabelView: View {
    let label: FloatingLabel
    let at: CGPoint
    @State private var lifted = false

    var body: some View {
        Text(label.text)
            .font(.system(size: 15, weight: .heavy))
            .foregroundStyle(label.color)
            .shadow(color: .black, radius: 3, y: 1)
            .shadow(color: label.color.opacity(0.8), radius: 8)
            .position(x: at.x, y: lifted ? at.y - 44 : at.y)
            .opacity(lifted ? 0 : 1)
            .task {
                withAnimation(.easeOut(duration: 1.2)) { lifted = true }
            }
    }
}
