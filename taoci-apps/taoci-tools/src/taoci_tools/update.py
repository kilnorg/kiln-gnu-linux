"""Taoci Update Manager: list pending updates with changelogs; snapshot the system, then install them."""
import os
import re

from gi.repository import Adw, GLib, Gtk

from .common import ToolWindow, button, group, in_thread, run, run_app, wrap_label

# Snapshots exist only on the Btrfs layout the installer sets up (taoci-snapshot configures Snapper).
SNAPSHOTS = os.path.exists("/etc/snapper/configs/root")
INST = re.compile(r"^Inst (\S+) (?:\[(\S+)\] )?\((\S+) ([^)]*)\)")
REMV = re.compile(r"^Remv (\S+)")


def plan():
    """(upgrades [(name, old, new, origin)], new installs, removals) from a simulated full-upgrade (no root needed)."""
    rc, out = run(["apt-get", "-s", "-o", "Debug::NoLocking=1", "full-upgrade"], 120)
    if rc != 0:
        return None
    ups, new, rem = [], [], []
    for line in out.splitlines():
        m = INST.match(line)
        if m:
            name, old, ver, origin = m.groups()
            (ups if old else new).append((name, old or "", ver, origin.split(" [")[0]))
            continue
        m = REMV.match(line)
        if m:
            rem.append(m.group(1))
    return ups, new, rem


def changelog(name, limit=40):
    """Newest entries of the package changelog (apt-get changelog downloads it)."""
    rc, out = run(["apt-get", "changelog", "-qq", name], 60)
    if rc != 0 or not out.strip():
        return "No changelog available for this package."
    lines, heads = [], 0
    for line in out.splitlines():
        if line and not line.startswith(" "):
            heads += 1
            if heads > 2:
                break
        lines.append(line)
        if len(lines) >= limit:
            lines.append("…")
            break
    return "\n".join(lines).strip()


class UpdateWindow(ToolWindow):
    def __init__(self, app):
        super().__init__(app, "Update Manager")
        self.refresh_btn = Gtk.Button(icon_name="view-refresh-symbolic", tooltip_text="Check for updates")
        self.refresh_btn.connect("clicked", lambda *_: self.refresh())
        self.header.pack_start(self.refresh_btn)
        self.install_btn = button("Install updates", self.ask_install, suggested=True)
        self.install_btn.set_sensitive(False)
        self.header.pack_end(self.install_btn)
        self.status = Adw.StatusPage(icon_name="system-software-update-symbolic", title="Looking for updates…")
        self.box.append(self.status)
        self.groups = []
        self.plan = None
        self.reload()

    def reload(self):
        for g in self.groups:
            self.box.remove(g)
        self.groups = []
        self.status.set_visible(True)
        self.status.set_title("Looking for updates…")
        self.status.set_description(None)
        in_thread(plan, self.show)

    def show(self, p):
        self.plan = p
        if p is None:
            self.status.set_title("Could not read the package lists")
            self.status.set_description("Press the refresh button to download them again.")
            self.install_btn.set_sensitive(False)
            return
        ups, new, rem = p
        if not (ups or new or rem):
            self.status.set_title("Your system is up to date")
            self.status.set_description("Taoci checks for updates every day. Press refresh to check now.")
            self.install_btn.set_sensitive(False)
            return
        self.status.set_visible(False)
        self.install_btn.set_sensitive(True)
        g = group(f"{len(ups)} update{'s' if len(ups) != 1 else ''}",
                  "A snapshot of the system is taken first, so you can go back from the boot menu or Snapshots & Repair."
                  if SNAPSHOTS else None)
        for name, old, ver, origin in ups:
            g.add(self.pkg_row(name, f"{old} → {ver}", origin))
        self.add_group(g)
        if new:
            g = group("New packages", "Installed because updated packages need them.")
            for name, _old, ver, origin in new:
                g.add(self.pkg_row(name, ver, origin))
            self.add_group(g)
        if rem:
            g = group("Will be removed", "The update replaces or no longer needs these packages.")
            for name in rem:
                g.add(Adw.ActionRow(title=name))
            self.add_group(g)

    def add_group(self, g):
        self.groups.append(g)
        self.box.append(g)

    def pkg_row(self, name, subtitle, origin):
        row = Adw.ExpanderRow(title=name, subtitle=f"{subtitle}  ·  {origin}")
        body = wrap_label("Loading changelog…", "monospace")
        body.set_margin_start(12); body.set_margin_end(12); body.set_margin_top(8); body.set_margin_bottom(8)
        row.add_row(body)
        loaded = []

        def expanded(*_):
            if row.get_expanded() and not loaded:
                loaded.append(1)
                in_thread(lambda: changelog(name), body.set_label)
        row.connect("notify::expanded", expanded)
        return row

    def refresh(self):
        self.refresh_btn.set_sensitive(False)
        self.privileged(["refresh"], self.refreshed)

    def refreshed(self, rc):
        self.refresh_btn.set_sensitive(True)
        if rc == 0:
            self.log.set_reveal_child(False)
        self.reload()

    def ask_install(self):
        ups, new, rem = self.plan
        body = f"{len(ups)} updates"
        if new:
            body += f", {len(new)} new packages"
        if rem:
            body += f" and {len(rem)} removals ({', '.join(rem[:6])}{'…' if len(rem) > 6 else ''})"
        body += ". A snapshot of the current system is taken first." if SNAPSHOTS else "."
        self.confirm("Install updates?", body, "Install", self.install, destructive=bool(rem))

    def install(self):
        self.install_btn.set_sensitive(False)
        self.refresh_btn.set_sensitive(False)
        snap = []

        def line(text):
            if text.startswith("TAOCI-SNAPSHOT "):
                snap.append(text.split()[1])

        def done(rc):
            self.refresh_btn.set_sensitive(True)
            if rc == 0:
                s = snap[0] if snap else "none"
                self.toast("Updates installed" + (f"; snapshot {s} saved before" if s != "none" else ""))
            else:
                self.toast("The update stopped with an error; see the output below")
            self.reload()
        # The helper re-plans and stops unless apt would remove exactly what the user just saw.
        self.privileged(["update", *self.plan[2]], done, line)


def main(argv):
    return run_app("org.taoci.Update", UpdateWindow, argv)
