import CGtk4

// Small helpers that make GTK's C API pleasant from Swift: pointer casts, closures as signal handlers,
// and property access (the usual C macros and variadic functions aren't available here).

typealias Widget = UnsafeMutablePointer<GtkWidget>

extension UnsafeMutablePointer where Pointee == GtkWidget {
    var opaque: OpaquePointer { OpaquePointer(self) }
    /// The C cast macros, e.g. `GTK_BOX(widget)`.
    func cast<T>(_ type: T.Type = T.self) -> UnsafeMutablePointer<T> {
        UnsafeMutableRawPointer(self).assumingMemoryBound(to: type)
    }

    func addClasses(_ names: String...) { names.forEach { gtk_widget_add_css_class(self, $0) } }

    func setClass(_ name: String, _ on: Bool) {
        if on { gtk_widget_add_css_class(self, name) } else { gtk_widget_remove_css_class(self, name) }
    }

    var isVisible: Bool {
        get { gtk_widget_get_visible(self) != 0 }
        nonmutating set { gtk_widget_set_visible(self, newValue ? 1 : 0) }
    }

    var isSensitive: Bool {
        get { gtk_widget_get_sensitive(self) != 0 }
        nonmutating set { gtk_widget_set_sensitive(self, newValue ? 1 : 0) }
    }

    /// Text of a GtkLabel.
    func setText(_ text: String) { gtk_label_set_text(opaque, text) }
}

private final class Handler {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}

private final class Timer {
    let run: () -> Bool
    init(_ run: @escaping () -> Bool) { self.run = run }
}

/// Connects a closure to a signal. Only for signals that return nothing; their arguments are ignored
/// (the connection is "swapped", so the closure's box is always the first argument).
func connect(_ object: OpaquePointer, _ signal: String, _ run: @escaping () -> Void) {
    let call: @convention(c) (UnsafeMutableRawPointer) -> Void = {
        Unmanaged<Handler>.fromOpaque($0).takeUnretainedValue().run()
    }
    g_signal_connect_data(UnsafeMutableRawPointer(object), signal, unsafeBitCast(call, to: GCallback.self),
                          Unmanaged.passRetained(Handler(run)).toOpaque(),
                          { data, _ in Unmanaged<Handler>.fromOpaque(data!).release() },
                          G_CONNECT_SWAPPED)
}

/// Runs a closure every `milliseconds` for as long as it returns true.
func every(milliseconds: UInt32, _ run: @escaping () -> Bool) {
    g_timeout_add_full(G_PRIORITY_DEFAULT, milliseconds,
                       { Unmanaged<Timer>.fromOpaque($0!).takeUnretainedValue().run() ? 1 : 0 },
                       Unmanaged.passRetained(Timer(run)).toOpaque(),
                       { Unmanaged<Timer>.fromOpaque($0!).release() })
}

// MARK: - Widget builders

func label(_ text: String, _ classes: String..., align: GtkAlign = GTK_ALIGN_CENTER, wrap: Bool = false) -> Widget {
    let widget = gtk_label_new(text)!
    classes.forEach { gtk_widget_add_css_class(widget, $0) }
    gtk_widget_set_halign(widget, align)
    if wrap {
        gtk_label_set_wrap(widget.opaque, 1)
        gtk_label_set_xalign(widget.opaque, align == GTK_ALIGN_START ? 0 : 0.5)
    }
    return widget
}

func box(_ orientation: GtkOrientation, spacing: Int32, _ children: [Widget]) -> Widget {
    let widget = gtk_box_new(orientation, spacing)!
    children.forEach { gtk_box_append(widget.cast(), $0) }
    return widget
}

func hbox(spacing: Int32, _ children: Widget...) -> Widget { box(GTK_ORIENTATION_HORIZONTAL, spacing: spacing, children) }
func vbox(spacing: Int32, _ children: Widget...) -> Widget { box(GTK_ORIENTATION_VERTICAL, spacing: spacing, children) }

/// An empty widget that takes up the spare width in a row.
func spacer() -> Widget {
    let widget = hbox(spacing: 0)
    gtk_widget_set_hexpand(widget, 1)
    return widget
}

func button(_ text: String, _ classes: String..., action: @escaping () -> Void) -> Widget {
    let widget = gtk_button_new_with_label(text)!
    classes.forEach { gtk_widget_add_css_class(widget, $0) }
    prepare(button: widget, action)
    return widget
}

func iconButton(_ icon: String, tooltip: String, action: @escaping () -> Void) -> Widget {
    let widget = gtk_button_new_from_icon_name(icon)!
    gtk_widget_set_tooltip_text(widget, tooltip)
    prepare(button: widget, action)
    return widget
}

private func prepare(button: Widget, _ action: @escaping () -> Void) {
    // Clicking a button must not steal the keyboard, or Space would press it again instead of pausing.
    gtk_widget_set_focus_on_click(button, 0)
    connect(button.opaque, "clicked", action)
}

func clearChildren(of widget: Widget) {
    while let child = gtk_widget_get_first_child(widget) { gtk_widget_unparent(child) }
}

/// Reads or writes a boolean GObject property.
func setProperty(_ object: OpaquePointer, _ name: String, _ on: Bool) {
    var value = GValue()
    g_value_init(&value, GType(5 << 2)) // G_TYPE_BOOLEAN
    g_value_set_boolean(&value, on ? 1 : 0)
    g_object_set_property(UnsafeMutablePointer(object), name, &value)
    g_value_unset(&value)
}

func property(_ object: OpaquePointer, _ name: String) -> Bool {
    var value = GValue()
    g_value_init(&value, GType(5 << 2)) // G_TYPE_BOOLEAN
    g_object_get_property(UnsafeMutablePointer(object), name, &value)
    defer { g_value_unset(&value) }
    return g_value_get_boolean(&value) != 0
}

func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> graphene_rect_t {
    graphene_rect_t(origin: graphene_point_t(x: Float(x), y: Float(y)),
                    size: graphene_size_t(width: Float(width), height: Float(height)))
}

func rgba(_ hex: UInt32, _ alpha: Double = 1) -> GdkRGBA {
    GdkRGBA(red: Float((hex >> 16) & 0xFF) / 255, green: Float((hex >> 8) & 0xFF) / 255,
            blue: Float(hex & 0xFF) / 255, alpha: Float(alpha))
}
