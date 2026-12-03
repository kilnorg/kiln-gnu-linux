"""Shared bits of the Taoci Tools: theme, privileged helper, async commands, window scaffold.

The theme and the polkit-agent/apt helpers come from Taoci Store (installed alongside),
so all Taoci apps look and behave the same.
"""
import os
import shutil
import subprocess
import sys
import threading

import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk, Pango  # noqa: E402

STORE_DIR = os.environ.get("TAOCI_STORE_DIR", "@storedir@")
# Root side, packaged separately (taoci-tools-helper .deb) so polkit's exec.path points at a dpkg-owned file.
HELPER = os.environ.get("TAOCI_TOOLS_HELPER", "/usr/lib/taoci-tools/taoci-tools-helper")
LISTER = os.environ.get("TAOCI_SNAPSHOTS_LIST", "/usr/lib/taoci-tools/taoci-snapshots-list")
BINDIR = "@bindir@"
sys.path.insert(0, STORE_DIR)
try:
    from taoci_store import backends as store  # noqa: E402
except ImportError:  # Store not installed: tools still work, without the polkit-agent fallback
    store = None


def load_theme():
    """Taoci light/dark CSS (Taoci Store's files), following the system colour scheme."""
    provider = Gtk.CssProvider()
    sm = Adw.StyleManager.get_default()
    force = os.environ.get("TAOCI_SCHEME")
    if force in ("dark", "light"):
        sm.set_color_scheme(Adw.ColorScheme.FORCE_DARK if force == "dark" else Adw.ColorScheme.FORCE_LIGHT)

    def apply(*_):
        path = os.path.join(STORE_DIR, "taoci-dark.css" if sm.get_dark() else "taoci-light.css")
        if os.path.exists(path):
            provider.load_from_path(path)
    Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_USER)
    sm.connect("notify::dark", apply)
    apply()
    Gtk.Settings.get_default().set_property("gtk-icon-theme-name", "Taoci")


def run(cmd, timeout=60):
    """Run a command without privileges; returns (rc, stdout)."""
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env={**os.environ, "LC_ALL": "C.UTF-8"})
        return r.returncode, r.stdout
    except (OSError, subprocess.TimeoutExpired) as e:
        return 127, str(e)


def helper_cmd(*args, prog=None):
    """argv for a privileged helper verb: pkexec (shows the org.taoci.tools message), else sudo -n (live session)."""
    prog = prog or HELPER
    if store is not None:
        store.ensure_polkit_agent()
    if shutil.which("pkexec"):
        return ["pkexec", prog, *args]
    if shutil.which("sudo") and run(["sudo", "-n", "true"], 5)[0] == 0:
        return ["sudo", "-n", prog, *args]
    return None


def run_async(cmd, on_line, on_done):
    """Run cmd in a thread; on_line(str) per output line and on_done(rc) are called on the GTK main loop."""
    def work():
        rc = 127
        try:
            p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1,
                                 env={**os.environ, "LC_ALL": "C.UTF-8"})
            for line in p.stdout:
                GLib.idle_add(on_line, line.rstrip("\n"))
            rc = p.wait()
        except OSError as e:
            GLib.idle_add(on_line, str(e))
        GLib.idle_add(on_done, rc)
    threading.Thread(target=work, daemon=True).start()


def in_thread(fn, done):
    """fn() in a thread, done(result) on the main loop."""
    threading.Thread(target=lambda: GLib.idle_add(done, fn()), daemon=True).start()


def dpkg_installed(*pkgs):
    """True when every package is installed."""
    for p in pkgs:
        rc, out = run(["dpkg-query", "-W", "-f=${db:Status-Status}", p], 10)
        if rc != 0 or out.strip() != "installed":
            return False
    return True


def launch(tool):
    """Start another Taoci tool (taoci-update, taoci-drivers, ...)."""
    path = os.path.join(BINDIR, tool)
    try:
        subprocess.Popen([path if os.path.exists(path) else tool], start_new_session=True)
    except OSError:
        pass


class LogView(Gtk.Revealer):
    """Collapsible monospace output of a running command."""

    def __init__(self):
        super().__init__(transition_type=Gtk.RevealerTransitionType.SLIDE_UP)
        self.buf = Gtk.TextBuffer()
        view = Gtk.TextView(buffer=self.buf, editable=False, cursor_visible=False, monospace=True,
                            wrap_mode=Gtk.WrapMode.WORD_CHAR, top_margin=8, bottom_margin=8, left_margin=12, right_margin=12)
        self.scroll = Gtk.ScrolledWindow(child=view, min_content_height=180, max_content_height=260, propagate_natural_height=True)
        self.scroll.add_css_class("card")
        self.scroll.set_margin_start(12); self.scroll.set_margin_end(12); self.scroll.set_margin_bottom(12)
        self.set_child(self.scroll)

    def clear(self):
        self.buf.set_text("")
        self.set_reveal_child(True)

    def append(self, line):
        self.buf.insert(self.buf.get_end_iter(), line + "\n")
        adj = self.scroll.get_vadjustment()
        GLib.idle_add(lambda: adj.set_value(adj.get_upper()))


class ToolWindow(Adw.ApplicationWindow):
    """Header bar + scrolled, clamped content + log + toast overlay; subclasses fill self.box."""

    def __init__(self, app, title, width=760, height=620):
        super().__init__(application=app, title=title, default_width=width, default_height=height)
        self.toasts = Adw.ToastOverlay()
        tv = Adw.ToolbarView()
        self.header = Adw.HeaderBar()
        tv.add_top_bar(self.header)
        self.box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18, margin_top=18, margin_bottom=18,
                           margin_start=12, margin_end=12)
        clamp = Adw.Clamp(child=self.box, maximum_size=760)
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        outer.append(Gtk.ScrolledWindow(child=clamp, vexpand=True, hscrollbar_policy=Gtk.PolicyType.NEVER))
        self.log = LogView()
        outer.append(self.log)
        tv.set_content(outer)
        self.toasts.set_child(tv)
        self.set_content(self.toasts)
        self.busy = False

    def toast(self, text):
        self.toasts.add_toast(Adw.Toast(title=text, timeout=5))

    def confirm(self, heading, body, action_label, on_yes, destructive=False):
        d = Adw.AlertDialog(heading=heading, body=body)
        d.add_response("cancel", "Cancel")
        d.add_response("go", action_label)
        d.set_response_appearance("go", Adw.ResponseAppearance.DESTRUCTIVE if destructive else Adw.ResponseAppearance.SUGGESTED)
        d.set_default_response("cancel")
        d.connect("response", lambda _d, r: on_yes() if r == "go" else None)
        d.present(self)

    def privileged(self, args, done, on_line=None):
        """Run a helper verb with live output; done(rc) afterwards. One at a time."""
        if self.busy:
            self.toast("Another task is still running")
            return
        cmd = helper_cmd(*args)
        if cmd is None:
            self.toast("No way to get administrator rights: install pkexec")
            return
        self.busy = True
        self.log.clear()

        def line(text):
            self.log.append(text)
            if on_line:
                on_line(text)

        def finish(rc):
            self.busy = False
            if rc in (126, 127) and cmd[0] == "pkexec":
                self.toast("Not authorised")
            done(rc)
        run_async(cmd, line, finish)


def group(title, description=None):
    g = Adw.PreferencesGroup(title=title)
    if description:
        g.set_description(description)
    return g


def button(label, cb, suggested=False, destructive=False):
    b = Gtk.Button(label=label, valign=Gtk.Align.CENTER)
    if suggested:
        b.add_css_class("suggested-action")
    if destructive:
        b.add_css_class("destructive-action")
    b.connect("clicked", lambda *_: cb())
    return b


def wrap_label(text, css=None):
    lbl = Gtk.Label(label=text, xalign=0, wrap=True, wrap_mode=Pango.WrapMode.WORD_CHAR, selectable=True)
    if css:
        lbl.add_css_class(css)
    return lbl


def run_app(app_id, make_window, argv):
    app = Adw.Application(application_id=app_id, flags=Gio.ApplicationFlags.NON_UNIQUE)

    def activate(a):
        load_theme()
        make_window(a).present()
    app.connect("activate", activate)
    return app.run(argv[:1])
