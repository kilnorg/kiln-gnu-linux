"""Taoci Snapshots & Repair: restore a Snapper snapshot, reinstall the boot loader, reset desktop settings."""
import json
import os
import re
import shutil
import subprocess
import time

from gi.repository import Adw, Gtk

from .common import LISTER, ToolWindow, button, group, helper_cmd, in_thread, run, run_app


def booted_snapshot():
    """Snapshot number when running from the GRUB 'Taoci snapshots' menu, else None."""
    try:
        m = re.search(r"rootflags=\S*@snapshots/(\d+)/snapshot", open("/proc/cmdline").read())
    except OSError:
        return None
    return m.group(1) if m else None


def snapshots():
    """(list of snapshot dicts newest first, error text). Snapper is root-only; the read-only lister runs through
    pkexec without a password for the active user (polkit action org.taoci.tools.snapshots-list)."""
    if not os.path.exists("/etc/snapper/configs/root") and not os.path.isdir("/.snapshots"):
        return None, "Snapshots need the Btrfs layout that the Taoci installer sets up."
    cmd = helper_cmd(prog=LISTER)
    if cmd is None:
        return None, "Cannot read the snapshot list: pkexec is missing."
    rc, out = run(cmd, 30)
    if rc != 0:
        return None, "Snapper did not answer: " + (out.strip().splitlines() or ["unknown error"])[-1]
    try:
        snaps = json.loads(out).get("root", [])
    except ValueError:
        return None, "Snapper returned something unexpected."
    snaps = [s for s in snaps if s.get("number", 0) != 0]
    return sorted(snaps, key=lambda s: s["number"], reverse=True), None


# The GNOME keys Glaze writes (theme switcher); everything else in dconf (input sources, accessibility) stays.
GLAZE_KEYS = [("org.gnome.desktop.interface", k) for k in ("color-scheme", "gtk-theme", "icon-theme", "cursor-theme")]


def reset_desktop():
    """Move the Glaze config aside, restore the defaults from /etc/skel, reset Glaze's GSettings keys.
    Returns the backup path."""
    cfg = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")))
    stamp = time.strftime("%Y%m%d-%H%M%S")
    backup = os.path.join(cfg, f"glaze.before-reset-{stamp}")
    glaze = os.path.join(cfg, "glaze")
    if os.path.exists(glaze):
        shutil.move(glaze, backup)
    if os.path.isdir("/etc/skel/.config/glaze"):
        shutil.copytree("/etc/skel/.config/glaze", glaze)
    if shutil.which("gsettings"):
        for schema, key in GLAZE_KEYS:
            subprocess.run(["gsettings", "reset", schema, key], check=False)
    return backup


class RepairWindow(ToolWindow):
    def __init__(self, app):
        super().__init__(app, "Snapshots & Repair")
        self.snap_group = self.banner = None
        b = booted_snapshot()
        if b:
            banner = Adw.Banner(title=f"You are running snapshot {b}. Changes are lost at shutdown unless you keep it.",
                                button_label="Keep this snapshot", revealed=True)
            banner.connect("button-clicked", lambda *_: self.ask_restore({"number": int(b), "description": "the running snapshot"}))
            self.box.append(banner)
            self.banner = banner
        self.create_btn = button("Take snapshot", self.create)
        self.header.pack_end(self.create_btn)
        self.load()

        g = group("Repair")
        r = Adw.ActionRow(title="Reinstall the boot loader", subtitle="Fixes a computer that no longer starts Taoci (GRUB)")
        r.add_suffix(button("Repair", lambda: self.confirm("Reinstall the boot loader?", "GRUB is installed again and its menu "
                                                            "rebuilt. Your files are not touched.", "Repair", self.grub)))
        g.add(r)
        r = Adw.ActionRow(title="Reset desktop settings", subtitle="Panel, wallpaper, theme and shortcuts back to the Taoci defaults")
        r.add_suffix(button("Reset", lambda: self.confirm("Reset desktop settings?", "Your Glaze settings are moved aside "
                                                           "(kept in ~/.config) and the defaults restored, with the Taoci "
                                                           "theme. Log out and in afterwards. Files, apps, keyboard and "
                                                           "accessibility settings are not touched.", "Reset", self.reset, True)))
        g.add(r)
        self.box.append(g)

    def load(self):
        in_thread(snapshots, self.show)

    def show(self, res):
        snaps, err = res
        if self.snap_group is not None:
            self.box.remove(self.snap_group)
        g = self.snap_group = group("Snapshots", "Taken before and after every update, and when you ask. Restoring one "
                                    "replaces the system; your home folder and logs stay as they are.")
        if self.banner is not None:
            self.box.insert_child_after(g, self.banner)
        else:
            self.box.prepend(g)
        self.create_btn.set_sensitive(err is None)
        if err:
            g.add(Adw.ActionRow(title="No snapshots", subtitle=err))
            return
        if not snaps:
            g.add(Adw.ActionRow(title="No snapshots yet", subtitle="One is taken before the next update."))
        for s in snaps[:40]:
            desc = s.get("description") or s.get("type", "")
            when = s.get("date", "")
            sub = f"{when}  ·  {s.get('type', '')}"
            if s.get("pre-number"):
                sub += f" (after #{s['pre-number']})"
            r = Adw.ActionRow(title=f"#{s['number']}  {desc}", subtitle=sub)
            r.add_suffix(button("Restore", lambda s=s: self.ask_restore(s)))
            g.add(r)

    def ask_restore(self, s):
        self.confirm(f"Restore snapshot {s['number']}?",
                     f"From the next start, the system is as it was in snapshot {s['number']} ({s.get('description', '')}). "
                     "The current system is kept, so this can be undone. Your home folder is not changed.",
                     "Restore", lambda: self.restore(s["number"]), destructive=True)

    def restore(self, n):
        def done(rc):
            if rc != 0:
                self.toast("Restore failed; see the output below")
                return
            self.confirm("Restart now?", f"Snapshot {n} becomes the system when the computer starts again.", "Restart",
                         lambda: subprocess.Popen(["systemctl", "reboot"]))
        self.privileged(["rollback", str(n)], done)

    def create(self):
        n = []

        def line(text):
            if text.startswith("TAOCI-SNAPSHOT "):
                n.append(text.split()[1])

        def done(rc):
            self.toast(f"Snapshot {n[0]} taken" if rc == 0 and n and n[0] != "none" else "No snapshot taken")
            self.load()
        self.privileged(["snapshot", "Manual snapshot"], done, line)

    def grub(self):
        self.privileged(["grub"], lambda rc: self.toast("Boot loader repaired" if rc == 0 else "Repair failed; see the output below"))

    def reset(self):
        try:
            backup = reset_desktop()
            self.toast(f"Defaults restored; old settings in {os.path.basename(backup)}. Log out to finish.")
        except OSError as e:
            self.toast(f"Reset failed: {e}")


def main(argv):
    return run_app("org.taoci.Repair", RepairWindow, argv)
