import CGtk4
import Foundation
import KlondikeCore

/// The card table: a custom GTK widget that draws the cards as GPU textures, animates them with springs,
/// and turns clicks and drags into moves.
final class BoardWidget {
    let widget: Widget
    private let session: GameSession
    /// Called with the new width whenever the table is resized.
    var onResize: (Int) -> Void = { _ in }
    var onAutoFinish: () -> Void = {}

    /// Where a card is drawn right now, on its way to where it belongs.
    private struct Sprite {
        var x = 0.0, y = 0.0, vx = 0.0, vy = 0.0
        var faceUp = false
        /// Time left in a turn-over, 1...0. The old side shows during the first half.
        var flip = 0.0
    }

    private struct Drag {
        let placement: Placement
        let startX: Double, startY: Double
        var dx = 0.0, dy = 0.0
        /// False until the pointer has moved far enough to count as a drag rather than a click.
        var moving = false
        var target: PileID?
    }

    private static let clickSlop = 4.0
    private static let flipDuration = 0.22

    private var layout = BoardLayout(size: .zero)
    private var placements: [Placement] = []
    private var sprites = [Sprite](repeating: Sprite(), count: 52)
    private var placed = false
    private var response = 0.3
    private var ticking = false
    private var lastTick: Int64 = 0
    private var drag: Drag?

    private var textures: [String: OpaquePointer] = [:]
    /// Pixels per card width the cached textures were drawn at.
    private var textureResolution = 0.0
    private var refreshScheduled = false

    /// The one table in the app, for GTK's C callbacks.
    private static weak var current: BoardWidget?

    init(session: GameSession) {
        self.session = session
        widget = g_object_new_with_properties(Self.type, 0, nil, nil)
            .map { UnsafeMutableRawPointer($0).assumingMemoryBound(to: GtkWidget.self) }!
        gtk_widget_set_hexpand(widget, 1)
        gtk_widget_set_vexpand(widget, 1)
        gtk_widget_set_overflow(widget, GTK_OVERFLOW_HIDDEN)
        // The table normally holds the keyboard focus, so Space pauses rather than pressing a button.
        gtk_widget_set_focusable(widget, 1)
        Self.current = self
        addDragGesture()
    }

    private static let type: GType = g_type_register_static_simple(
        gtk_widget_get_type(), "KlondikeBoard",
        guint(MemoryLayout<GtkWidgetClass>.size),
        { classPointer, _ in
            let widgetClass = classPointer!.assumingMemoryBound(to: GtkWidgetClass.self)
            widgetClass.pointee.snapshot = { _, snapshot in
                if let snapshot { BoardWidget.current?.draw(snapshot) }
            }
        },
        guint(MemoryLayout<GtkWidget>.size), nil, GTypeFlags(rawValue: 0))

    // MARK: - Following the game

    /// Moves the cards to match the session's table.
    func update(_ change: GameSession.Change) {
        switch change {
        case .deal:
            drag = nil
            response = 0.45
        case .move:
            response = session.isAutoFinishing ? 0.2 : 0.3
        case .status:
            // Pausing mid-drag puts the card back, so it can't be left hanging behind the overlay.
            if session.isPaused { drag = nil }
        }
        arrange()
        gtk_widget_queue_draw(widget)
    }

    private func arrange() {
        guard layout.size.width > 0 else { return }
        placements = layout.placements(for: session.game.state, drawCount: session.drawCount)
        let animate = gtk_settings_get_default().map { property($0, "gtk-enable-animations") } ?? true
        for p in placements where sprites[p.card.id].faceUp != p.card.isFaceUp {
            sprites[p.card.id].faceUp = p.card.isFaceUp
            sprites[p.card.id].flip = animate && placed ? 1 : 0
        }
        if !placed {
            // The opening deal flies out of the stock.
            let stock = layout.slotCenter(.stock)
            for i in sprites.indices {
                sprites[i].x = stock.x
                sprites[i].y = stock.y
            }
            placed = true
            response = 0.45
        }
        if animate { startTicking() } else { settle() }
    }

    /// Puts every card where it belongs, without animating.
    private func settle() {
        for p in placements {
            sprites[p.card.id].x = p.center.x
            sprites[p.card.id].y = p.center.y
            sprites[p.card.id].vx = 0
            sprites[p.card.id].vy = 0
        }
    }

    private func startTicking() {
        guard !ticking else { return }
        ticking = true
        lastTick = 0
        gtk_widget_add_tick_callback(widget, { _, clock, _ in
            guard let board = BoardWidget.current else { return 0 }
            return board.tick(Int64(gdk_frame_clock_get_frame_time(clock))) ? 1 : 0
        }, nil, nil)
    }

    /// Advances the animation. Returns false once everything has come to rest.
    private func tick(_ time: Int64) -> Bool {
        let dt = lastTick == 0 ? 1.0 / 60 : min(0.05, Double(time - lastTick) / 1_000_000)
        lastTick = time
        var moving = false
        // A lightly damped spring, integrated in small steps so it stays stable at any frame rate.
        let omega = 2 * Double.pi / response, damping = 2 * 0.86 * omega
        let steps = max(1, Int((dt * 480).rounded(.up))), h = dt / Double(steps)
        for p in placements {
            var s = sprites[p.card.id]
            if s.flip > 0 {
                s.flip = max(0, s.flip - dt / Self.flipDuration)
                moving = true
            }
            if isDragged(p) {
                s.x = p.center.x + drag!.dx
                s.y = p.center.y + drag!.dy
                s.vx = 0
                s.vy = 0
            } else if abs(s.x - p.center.x) + abs(s.y - p.center.y) > 0.1 || abs(s.vx) + abs(s.vy) > 1 {
                for _ in 0..<steps {
                    s.vx += (omega * omega * (p.center.x - s.x) - damping * s.vx) * h
                    s.vy += (omega * omega * (p.center.y - s.y) - damping * s.vy) * h
                    s.x += s.vx * h
                    s.y += s.vy * h
                }
                moving = true
            } else {
                s.x = p.center.x
                s.y = p.center.y
                s.vx = 0
                s.vy = 0
            }
            sprites[p.card.id] = s
        }
        gtk_widget_queue_draw(widget)
        ticking = moving
        return moving
    }

    // MARK: - Pointer

    private func addDragGesture() {
        let gesture = gtk_gesture_drag_new()!
        gtk_gesture_single_set_button(gesture, 1)
        connect(gesture, "drag-begin") { [unowned self] in
            var x = 0.0, y = 0.0
            gtk_gesture_drag_get_start_point(gesture, &x, &y)
            press(x, y)
        }
        connect(gesture, "drag-update") { [unowned self] in
            var dx = 0.0, dy = 0.0
            gtk_gesture_drag_get_offset(gesture, &dx, &dy)
            pointerMoved(dx, dy)
        }
        connect(gesture, "drag-end") { [unowned self] in release() }
        connect(gesture, "cancel") { [unowned self] in
            drag = nil
            arrange()
        }
        gtk_widget_add_controller(widget, gesture)
    }

    private func press(_ x: Double, _ y: Double) {
        drag = nil
        gtk_widget_grab_focus(widget)
        guard session.acceptsMoves else { return }
        let point = CGPoint(x: x, y: y)
        if session.canAutoFinish, plaqueRect.contains(point) {
            onAutoFinish()
        } else if let hit = placements.filter({ layout.rect(centeredAt: $0.center).contains(point) })
            .max(by: { $0.z < $1.z }) {
            drag = Drag(placement: hit, startX: x, startY: y)
        } else if layout.rect(centeredAt: layout.slotCenter(.stock)).contains(point) {
            session.draw() // the empty stock: turn the waste back over
        }
    }

    private func pointerMoved(_ dx: Double, _ dy: Double) {
        guard var current = drag else { return }
        if !current.moving {
            guard dx * dx + dy * dy > Self.clickSlop * Self.clickSlop,
                  session.acceptsMoves,
                  session.game.canPickUp(from: current.placement.pile, index: current.placement.index)
            else { return }
            current.moving = true
        }
        current.dx = dx
        current.dy = dy
        let p = current.placement
        let center = CGPoint(x: p.center.x + dx, y: p.center.y + dy)
        current.target = layout.dropTarget(for: layout.rect(centeredAt: center), state: session.game.state) {
            session.game.canMove(from: p.pile, index: p.index, to: $0)
        }
        drag = current
        for p in placements where isDragged(p) {
            sprites[p.card.id].x = p.center.x + dx
            sprites[p.card.id].y = p.center.y + dy
        }
        gtk_widget_queue_draw(widget)
    }

    private func release() {
        guard let finished = drag else { return }
        drag = nil
        let p = finished.placement
        if !finished.moving {
            // Moved a little without being a legal pick-up: still a click if it ended near where it began.
            session.tap(p.pile, index: p.index)
        } else if finished.target.map({ session.move(from: p.pile, index: p.index, to: $0) }) != true {
            response = 0.3
            arrange() // glide back
        }
    }

    private func isDragged(_ p: Placement) -> Bool {
        guard let drag, drag.moving else { return false }
        return drag.placement.pile == p.pile && p.index >= drag.placement.index
    }

    /// Auto Finish sits on the table between the waste and the first foundation.
    private var plaqueRect: CGRect {
        let (w, h) = Painter.plaqueSize(layout.cardWidth)
        let x = layout.columnX(2) + layout.cardWidth * 0.14
        return CGRect(x: x - w / 2, y: layout.topRowY - h / 2, width: w, height: h)
    }

    // MARK: - Drawing

    private func draw(_ snapshot: OpaquePointer) {
        let width = Double(gtk_widget_get_width(widget)), height = Double(gtk_widget_get_height(widget))
        guard width > 0, height > 0 else { return }
        if layout.size != CGSize(width: width, height: height) {
            let first = !placed
            layout = BoardLayout(size: CGSize(width: width, height: height))
            drag = nil
            arrange()
            if !first { settle() } // cards stick to their piles while the window is resized
            every(milliseconds: 0) { [weak self] in
                self?.onResize(Int(width))
                return false
            }
        }
        chooseTextureResolution()

        drawTable(snapshot, width, height)
        if session.isPaused { gtk_snapshot_push_blur(snapshot, 18) }
        drawPiles(snapshot)
        if session.isPaused {
            gtk_snapshot_pop(snapshot)
            var shade = rgba(Palette.tableDark, 0.72), bounds = rect(0, 0, width, height)
            gtk_snapshot_append_color(snapshot, &shade, &bounds)
        }
    }

    /// Black baize under a single overhead spotlight, with a faint Art Deco pinstripe.
    private func drawTable(_ snapshot: OpaquePointer, _ width: Double, _ height: Double) {
        var bounds = rect(0, 0, width, height)
        var center = graphene_point_t(x: Float(width / 2), y: Float(height * 0.32))
        let radius = Float(max(width, height) * 0.75)
        let stops = [GskColorStop(offset: 0, color: rgba(Palette.tableLight)),
                     GskColorStop(offset: 0.5, color: rgba(Palette.tableMid)),
                     GskColorStop(offset: 1, color: rgba(Palette.tableDark))]
        gtk_snapshot_append_radial_gradient(snapshot, &bounds, &center, radius, radius, 0, 1, stops, gsize(stops.count))
        var stripe = rgba(0xFFFFFF, 0.018), line = rect(0, 0, 1, height), period = rect(0, 0, 9, height)
        gtk_snapshot_push_repeat(snapshot, &bounds, &period)
        gtk_snapshot_append_color(snapshot, &stripe, &line)
        gtk_snapshot_pop(snapshot)
    }

    private func drawPiles(_ snapshot: OpaquePointer) {
        let state = session.game.state
        let w = Double(layout.cardWidth), h = Double(layout.cardHeight)
        let target = drag?.target

        for pile in [.stock, .waste] + PileID.allFoundations + PileID.allTableaus {
            let recycle = pile == .stock && !state.waste.isEmpty
            let center = layout.slotCenter(pile)
            append(snapshot, "slot \(kind(pile)) \(recycle)", x: center.x - w / 2, y: center.y - h / 2,
                   width: w, height: h) { $0.slot(pile, w, canRecycle: recycle) }
            if target == pile, state[pile].isEmpty { highlight(snapshot, center.x, center.y) }
        }
        if session.canAutoFinish {
            let r = plaqueRect
            append(snapshot, "plaque", x: r.minX, y: r.minY, width: r.width, height: r.height,
                   margin: w * 0.08) { $0.plaque(w) }
        }

        func z(_ p: Placement) -> Double {
            if isDragged(p) { return 2000 + Double(p.index) }
            return session.recentlyMoved.contains(p.card.id) ? 1000 + p.z : p.z
        }
        for p in visiblePlacements.map({ ($0, z($0)) }).sorted(by: { $0.1 < $1.1 }).map(\.0) {
            let s = sprites[p.card.id]
            let zoom = isDragged(p) ? 1.04 : 1.0
            gtk_snapshot_save(snapshot)
            var origin = graphene_point_t(x: Float(s.x), y: Float(s.y))
            gtk_snapshot_translate(snapshot, &origin)
            gtk_snapshot_scale(snapshot, Float(zoom * max(0.02, abs(2 * s.flip - 1))), Float(zoom))
            var face = p.card
            face.isFaceUp = s.flip > 0.5 ? !s.faceUp : s.faceUp
            append(snapshot, face.isFaceUp ? "card \(face.id)" : "back", x: -w / 2, y: -h / 2,
                   width: w, height: h, margin: w * 0.06) {
                $0.cardShadow(w)
                $0.card(face, w)
            }
            gtk_snapshot_restore(snapshot)
            if target == p.pile, p.index == state[p.pile].count - 1 { highlight(snapshot, s.x, s.y) }
        }
    }

    /// Leaves out cards that lie exactly under another one, as in the stock. Besides saving work, this stops
    /// their soft shadows from adding up to a hard black edge.
    private var visiblePlacements: [Placement] {
        func resting(_ p: Placement) -> Bool {
            let s = sprites[p.card.id]
            return s.flip == 0 && s.x == p.center.x && s.y == p.center.y
        }
        return placements.enumerated().filter { i, p in
            guard i + 1 < placements.count else { return true }
            let above = placements[i + 1]
            return !(above.pile == p.pile && above.center == p.center && resting(p) && resting(above))
        }.map(\.element)
    }

    /// Every foundation and every column shares one empty marker.
    private func kind(_ pile: PileID) -> String {
        switch pile {
        case .stock: return "stock"
        case .waste: return "waste"
        case .foundation: return "foundation"
        case .tableau: return "tableau"
        }
    }

    /// Gold outline around the pile a dragged card would land on.
    private func highlight(_ snapshot: OpaquePointer, _ x: Double, _ y: Double) {
        let w = Double(layout.cardWidth), h = Double(layout.cardHeight)
        var bounds = rect(x - w / 2, y - h / 2, w, h)
        var outline = GskRoundedRect()
        gsk_rounded_rect_init_from_rect(&outline, &bounds, Float(w * 0.08))
        let line = [Float](repeating: Float(max(2, w * 0.03)), count: 4)
        let colors = [GdkRGBA](repeating: rgba(Palette.gold), count: 4)
        gtk_snapshot_append_border(snapshot, &outline, line, colors)
    }

    /// Draws a cached texture, painting it first if needed. `margin` leaves room around the item for its shadow.
    private func append(_ snapshot: OpaquePointer, _ key: String, x: Double, y: Double, width: Double, height: Double,
                        margin: Double = 0, paint: (Painter) -> Void) {
        let w = width + 2 * margin, h = height + 2 * margin
        let texture = textures[key] ?? Painter.texture(width: w, height: h,
                                                       scale: textureResolution / Double(layout.cardWidth)) {
            $0.translate(margin, margin)
            paint($0)
        }
        textures[key] = texture
        var bounds = rect(x - margin, y - margin, w, h)
        gtk_snapshot_append_texture(snapshot, texture, &bounds)
    }

    /// Card textures are drawn at the exact size they appear on screen, fractional scaling included. While the
    /// window is being resized the old ones are stretched, then redrawn sharp once it settles.
    private func chooseTextureResolution() {
        let wanted = Double(layout.cardWidth) * displayScale
        guard abs(wanted - textureResolution) > 0.01 else { return }
        if textures.isEmpty {
            textureResolution = wanted
        } else if !refreshScheduled {
            refreshScheduled = true
            var last = wanted
            every(milliseconds: 100) { [weak self] in
                guard let self else { return false }
                let now = Double(layout.cardWidth) * displayScale
                if now != last {
                    last = now
                    return true
                }
                refreshScheduled = false
                textures.values.forEach { g_object_unref(UnsafeMutableRawPointer($0)) }
                textures = [:]
                gtk_widget_queue_draw(widget)
                return false
            }
        }
    }

    private var displayScale: Double {
        guard let native = gtk_widget_get_native(widget), let surface = gtk_native_get_surface(native) else { return 1 }
        return gdk_surface_get_scale(surface)
    }
}
