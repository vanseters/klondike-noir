import CGtk4

/// The app's stylesheet. It sets its own colours throughout, so the game looks the same under any desktop theme.
enum Style {
    static func install() {
        if let settings = gtk_settings_get_default() {
            setProperty(settings, "gtk-application-prefer-dark-theme", true)
        }
        let provider = gtk_css_provider_new()!
        gtk_css_provider_load_from_string(provider, css)
        gtk_style_context_add_provider_for_display(gdk_display_get_default(), OpaquePointer(provider),
                                                   guint(GTK_STYLE_PROVIDER_PRIORITY_APPLICATION))
        g_object_unref(provider)
    }

    private static let css = """
    window.noir { background: #050506; color: #e0d9c9; }
    .noir .bar { background: #111114; border-top: 1px solid rgba(201,161,79,0.22); padding: 8px 12px; }
    .noir button, .noir dropdown > button, .noir menubutton > button {
      background: #1f1f24; color: #e0d9c9; border: 1px solid rgba(201,161,79,0.25); border-radius: 7px;
      box-shadow: none; text-shadow: none; min-height: 28px; padding: 2px 11px; font-weight: normal;
    }
    .noir button.image-button, .noir menubutton > button { padding: 2px 7px; }
    .noir button:hover { background: #2b2b31; }
    .noir button:active, .noir button:checked { background: #c9a14f; color: #141519; }
    .noir button:disabled { color: rgba(224,217,201,0.35); border-color: rgba(201,161,79,0.12); background: #18181b; }
    .noir button:focus-visible { outline: 2px solid #c9a14f; outline-offset: 1px; }
    .noir button.primary { background: #c9a14f; color: #141519; font-weight: bold; }
    .noir button.primary:hover { background: #d8b469; }
    .noir button.danger { background: #7d1524; color: #f1e9da; }
    .noir button.large { min-height: 34px; padding: 3px 18px; }
    .noir .dim { color: rgba(224,217,201,0.6); }
    .noir .value { font-weight: bold; font-feature-settings: "tnum"; }
    .noir .numbers { font-feature-settings: "tnum"; }
    .noir .small { font-size: 0.85em; }
    .noir .strong { font-weight: bold; }
    .noir .gold { color: #c9a14f; }
    .noir .serif { font-family: "Playfair Display", "Noto Serif", "Liberation Serif", serif; }
    .noir .title { font-size: 26px; font-weight: bold; }
    .noir .section { font-size: 1.2em; font-weight: bold; }
    .noir .paused { font-size: 32px; letter-spacing: 10px; }
    .noir .rule { background: rgba(201,161,79,0.6); min-height: 1px; min-width: 70px; }
    .noir .crown { font-size: 40px; }
    .noir .xp { font-size: 20px; font-weight: bold; }
    .noir .shade { background: rgba(0,0,0,0.5); }
    .noir .panel {
      background: #17171b; border: 1px solid rgba(201,161,79,0.35); border-radius: 14px;
      box-shadow: 0 6px 24px rgba(0,0,0,0.6);
    }
    .noir .win { padding: 30px 36px; margin: 16px; }
    .noir .banner { padding: 12px 16px; margin: 16px; }
    .noir .stats { padding: 22px; }
    .noir .table { background: rgba(255,255,255,0.04); border-radius: 10px; padding: 12px 14px; }
    .noir .badge { background: #0f0f12; border: 3px solid #c9a14f; border-radius: 99px; min-width: 60px; min-height: 60px; }
    .noir .badge .tiny { font-size: 8px; font-weight: bold; }
    .noir .badge .number { font-size: 23px; font-weight: bold; }
    .noir .medal { background: rgba(255,255,255,0.08); border-radius: 99px; min-width: 36px; min-height: 36px;
      font-size: 11px; font-weight: bold; }
    .noir .medal.unlocked { background: #c9a14f; color: #141519; }
    .noir .locked { opacity: 0.55; }
    .noir separator { background: rgba(224,217,201,0.15); min-height: 1px; }
    .noir progressbar trough { padding: 0; background: rgba(255,255,255,0.1); border: none; min-height: 6px; border-radius: 3px; }
    .noir progressbar progress { margin: 0; min-width: 1px; background: #c9a14f; border: none; min-height: 6px; border-radius: 3px; }
    .noir popover > contents { background: #1b1b1f; color: #e0d9c9; border: 1px solid rgba(201,161,79,0.3); }
    """
}
