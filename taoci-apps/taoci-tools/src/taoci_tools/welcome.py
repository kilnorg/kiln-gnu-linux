"""Welcome to Taoci: first-run setup for codecs, Flathub, appearance and privacy, plus shortcuts to the other tools."""
import os
import shutil

from gi.repository import Adw, Gio, Gtk

from .common import ToolWindow, button, dpkg_installed, group, in_thread, launch, run, run_app

CODECS = ["ffmpeg", "libavcodec-extra", "gstreamer1.0-libav", "gstreamer1.0-plugins-good", "gstreamer1.0-plugins-bad",
          "gstreamer1.0-plugins-ugly"]
STAMP = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")), "taoci", "welcome-done")
# (schema, key, title, subtitle, value meaning "private")
PRIVACY = [
    ("org.gnome.system.location", "enabled", "Location services", "Let apps ask where you are", False),
    ("org.gnome.desktop.privacy", "remember-recent-files", "Remember recently used files", "Shown in file pickers and app menus", False),
    ("org.gnome.desktop.privacy", "remove-old-trash-files", "Empty old files from the trash", "After 30 days", True),
    ("org.gnome.desktop.privacy", "remove-old-temp-files", "Delete old temporary files", "After 30 days", True),
]


def settings(schema):
    src = Gio.SettingsSchemaSource.get_default()
    return Gio.Settings.new(schema) if src and src.lookup(schema, True) else None


def flathub_enabled():
    rc, out = run(["flatpak", "remotes", "--columns=name"], 10)
    return rc == 0 and "flathub" in out.split()


class WelcomeWindow(ToolWindow):
    def __init__(self, app):
        super().__init__(app, "Welcome to Taoci", 720, 700)
        intro = Adw.StatusPage(icon_name="taoci-logo", title="Welcome to Taoci GNU/Linux",
                               description="A few choices to finish setting up. Everything here can be changed later.")
        intro.set_vexpand(False)
        self.box.append(intro)

        g = group("Media and apps")
        self.codecs_row = Adw.ActionRow(title="Media codecs", subtitle="Play MP4, H.264/H.265, AAC and MP3 in every app")
        g.add(self.codecs_row)
        self.flathub_row = Adw.ActionRow(title="Flathub", subtitle="Thousands of apps in Taoci Store, sandboxed")
        g.add(self.flathub_row)
        self.box.append(g)

        g = group("Appearance")
        row = Adw.ActionRow(title="Style", subtitle="Light or dark windows, panel and apps")
        box = Gtk.Box(css_classes=["linked"], valign=Gtk.Align.CENTER)
        dark = settings("org.gnome.desktop.interface")
        is_dark = dark is not None and dark.get_string("color-scheme") == "prefer-dark"
        light_b = Gtk.ToggleButton(label="Light", active=not is_dark)
        dark_b = Gtk.ToggleButton(label="Dark", active=is_dark, group=light_b)
        light_b.connect("toggled", lambda b: b.get_active() and self.scheme("light"))
        dark_b.connect("toggled", lambda b: b.get_active() and self.scheme("dark"))
        box.append(light_b); box.append(dark_b)
        row.add_suffix(box)
        g.add(row)
        self.box.append(g)

        self.keep = []  # Gio.Settings objects must outlive their bindings
        g = group("Privacy", "Taoci sends no telemetry. These are the settings apps can use.")
        for schema, key, title, sub, _private in PRIVACY:
            s = settings(schema)
            if s is None:
                continue
            r = Adw.SwitchRow(title=title, subtitle=sub)
            s.bind(key, r, "active", Gio.SettingsBindFlags.DEFAULT)
            self.keep.append(s)
            g.add(r)
        priv = Adw.ActionRow(title="Most private choices", subtitle="Location off, no recent files, clean trash and temp files")
        priv.add_suffix(button("Apply", self.private))
        g.add(priv)
        self.box.append(g)

        g = group("Your system")
        for title, sub, tool in (("Drivers", "NVIDIA, Broadcom Wi-Fi, firmware", "taoci-drivers"),
                                 ("Updates", "Snapshot first, then update", "taoci-update"),
                                 ("Snapshots & Repair", "Go back to an earlier state, fix the boot loader", "taoci-repair")):
            r = Adw.ActionRow(title=title, subtitle=sub, activatable=True)
            r.add_suffix(Gtk.Image(icon_name="go-next-symbolic"))
            r.connect("activated", lambda _r, t=tool: launch(t))
            g.add(r)
        startup = Adw.SwitchRow(title="Show this window at next login", active=False)
        startup.connect("notify::active", lambda r, _p: self.set_startup(r.get_active()))
        g.add(startup)
        self.box.append(g)
        self.refresh_state()
        self.connect("close-request", lambda *_: self.set_startup(startup.get_active()) or False)

    def refresh_state(self):
        def state():
            return dpkg_installed(*CODECS), flathub_enabled() if shutil.which("flatpak") else None
        in_thread(state, self.show_state)

    def show_state(self, st):
        codecs, flathub = st
        for row, ok, action in ((self.codecs_row, codecs, self.install_codecs), (self.flathub_row, flathub, self.enable_flathub)):
            old = getattr(row, "_suffix", None)
            if old is not None:
                row.remove(old)
            if ok is None:
                w = Gtk.Label(label="Flatpak not installed", valign=Gtk.Align.CENTER)
            elif ok:
                w = Gtk.Image(icon_name="emblem-ok-symbolic", tooltip_text="Done")
            else:
                w = button("Install" if row is self.codecs_row else "Enable", action, suggested=True)
            row._suffix = w
            row.add_suffix(w)

    def install_codecs(self):
        self.privileged(["install", *CODECS], lambda rc: (self.toast("Codecs installed" if rc == 0 else "Codec install failed"), self.refresh_state()))

    def enable_flathub(self):
        self.privileged(["flathub"], lambda rc: (self.toast("Flathub enabled" if rc == 0 else "Could not add Flathub"), self.refresh_state()))

    def scheme(self, which):
        if shutil.which("glaze-colour-scheme"):
            run(["glaze-colour-scheme", which], 20)
        else:
            s = settings("org.gnome.desktop.interface")
            if s is not None:
                s.set_string("color-scheme", "prefer-dark" if which == "dark" else "default")

    def private(self):
        for schema, key, _t, _s, value in PRIVACY:
            s = settings(schema)
            if s is not None:
                s.set_boolean(key, value)
        self.toast("Private choices applied")

    def set_startup(self, show):
        if show:
            if os.path.exists(STAMP):
                os.remove(STAMP)
        else:
            os.makedirs(os.path.dirname(STAMP), exist_ok=True)
            open(STAMP, "w").close()


def main(argv):
    if "--first-run" in argv:
        if os.path.exists(STAMP):
            return 0
        # Shown once by itself; "Show this window at startup" in the window brings it back next login.
        os.makedirs(os.path.dirname(STAMP), exist_ok=True)
        open(STAMP, "w").close()
    return run_app("org.taoci.Welcome", WelcomeWindow, [a for a in argv if a != "--first-run"])
