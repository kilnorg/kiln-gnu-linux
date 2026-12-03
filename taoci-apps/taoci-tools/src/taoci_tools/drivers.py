"""Taoci Driver Manager: detect NVIDIA graphics, Broadcom Wi-Fi, missing firmware and CPU microcode; one-click install."""
import glob
import os
import platform
import re

from gi.repository import Adw, Gtk

from .common import ToolWindow, button, dpkg_installed, group, in_thread, run, run_app

# Broadcom chips served only by the proprietary wl driver (Debian broadcom-sta-dkms); others use brcmfmac/b43 firmware.
BROADCOM_WL = {"4311", "4312", "4313", "4315", "4328", "4329", "432a", "432b", "432c", "432d", "4353", "4357",
               "4358", "4359", "4360", "4365", "43a0", "43b1"}
# kernel firmware file prefix -> Debian package
FIRMWARE = [("iwlwifi", "firmware-iwlwifi"), ("intel/ibt", "firmware-iwlwifi"), ("ibt-", "firmware-iwlwifi"),
            ("rtw88", "firmware-realtek"), ("rtw89", "firmware-realtek"), ("rtl", "firmware-realtek"),
            ("amdgpu", "firmware-amd-graphics"), ("radeon", "firmware-amd-graphics"),
            ("ath", "firmware-atheros"), ("qca", "firmware-atheros"), ("brcm", "firmware-brcm80211"),
            ("b43", "firmware-b43-installer"), ("mediatek", "firmware-mediatek"), ("mt76", "firmware-mediatek"),
            ("intel/sof", "firmware-sof-signed"), ("i915", "firmware-misc-nonfree"), ("xe", "firmware-misc-nonfree"),
            ("nvidia", "firmware-misc-nonfree"), ("", "firmware-misc-nonfree")]
FW_LINE = re.compile(r"(?:Direct firmware load for|firmware: failed to load) (\S+?)(?: |$)")


def pci_devices():
    """[(vendor, device, class)] as lowercase hex strings without 0x."""
    devs = []
    for d in glob.glob("/sys/bus/pci/devices/*"):
        try:
            v, dev, cls = (open(os.path.join(d, f)).read().strip().lower().removeprefix("0x") for f in ("vendor", "device", "class"))
        except OSError:
            continue
        devs.append((v, dev, cls, os.path.basename(d)))
    return devs


def pci_name(slot, fallback):
    rc, out = run(["lspci", "-s", slot], 5)
    return out.split(": ", 1)[1].strip() if rc == 0 and ": " in out else fallback


def headers_pkg():
    if re.search(r"-taoci\d*$", platform.release()):  # 7.3.6-1.1-taoci; the first build: 7.3.6-taoci
        return "linux-headers-taoci"
    return "linux-headers-arm64" if platform.machine() == "aarch64" else "linux-headers-amd64"


def firmware_for(lines):
    pkgs = {}
    for line in lines:
        m = FW_LINE.search(line)
        if not m:
            continue
        f = m.group(1)
        for prefix, pkg in FIRMWARE:
            if f.startswith(prefix):
                pkgs.setdefault(pkg, []).append(f)
                break
    return pkgs


def detect(fw_lines=None):
    """Driver suggestions: dicts with title, detail, packages."""
    found = []
    for v, dev, cls, slot in pci_devices():
        if v == "10de" and cls.startswith("03"):
            found.append({"title": "NVIDIA graphics (proprietary driver)",
                          "detail": pci_name(slot, f"NVIDIA GPU {v}:{dev}") + ". Built for the running kernel with DKMS.",
                          "packages": ["nvidia-driver", "firmware-misc-nonfree", headers_pkg()], "dkms": True})
        elif v == "14e4" and cls.startswith("0280"):
            if dev in BROADCOM_WL:
                found.append({"title": "Broadcom Wi-Fi (wl driver)",
                              "detail": pci_name(slot, f"Broadcom {v}:{dev}") + ". Needs the proprietary wl driver (DKMS).",
                              "packages": ["broadcom-sta-dkms", headers_pkg()], "dkms": True})
            else:
                found.append({"title": "Broadcom Wi-Fi firmware", "detail": pci_name(slot, f"Broadcom {v}:{dev}"),
                              "packages": ["firmware-brcm80211"]})
    if fw_lines is None:
        rc, out = run(["journalctl", "-k", "-b", "--no-pager", "-o", "cat"], 20)
        fw_lines = out.splitlines() if rc == 0 else []
    for pkg, files in sorted(firmware_for(fw_lines).items()):
        if any(pkg in f["packages"] for f in found):
            continue
        found.append({"title": f"Missing firmware ({pkg})",
                      "detail": "The kernel asked for " + ", ".join(sorted(set(files))[:4]) + (" …" if len(files) > 4 else ""),
                      "packages": [pkg]})
    try:
        cpu = open("/proc/cpuinfo").read()
    except OSError:
        cpu = ""
    if "GenuineIntel" in cpu:
        found.append({"title": "Intel CPU microcode", "detail": "Processor bug and security fixes, loaded at boot.", "packages": ["intel-microcode"]})
    elif "AuthenticAMD" in cpu:
        found.append({"title": "AMD CPU microcode", "detail": "Processor bug and security fixes, loaded at boot.", "packages": ["amd64-microcode"]})
    for f in found:
        f["installed"] = dpkg_installed(*f["packages"])
    return found


def secure_boot_on():
    rc, out = run(["mokutil", "--sb-state"], 5)
    return rc == 0 and "enabled" in out.lower()


class DriversWindow(ToolWindow):
    def __init__(self, app):
        super().__init__(app, "Driver Manager")
        rescan = Gtk.Button(icon_name="view-refresh-symbolic", tooltip_text="Scan again")
        rescan.connect("clicked", lambda *_: self.scan())
        self.header.pack_start(rescan)
        self.status = Adw.StatusPage(icon_name="preferences-system-symbolic", title="Looking at your hardware…")
        self.box.append(self.status)
        self.groups = []
        self.scan()

    def scan(self, fw_lines=None):
        for g in self.groups:
            self.box.remove(g)
        self.groups = []
        self.status.set_visible(True)
        in_thread(lambda: detect(fw_lines), self.show)

    def show(self, found):
        self.status.set_visible(False)
        g = group("Drivers for this computer",
                  "Everything here comes from the Debian and Taoci repositories. Installed drivers start after a restart.")
        if not found:
            g.add(Adw.ActionRow(title="No extra drivers needed", subtitle="Your hardware works with the drivers already installed."))
        for f in found:
            row = Adw.ActionRow(title=f["title"], subtitle=f["detail"] + "\nPackages: " + " ".join(f["packages"]))
            row.set_subtitle_lines(4)
            if f["installed"]:
                lbl = Gtk.Label(label="Installed", valign=Gtk.Align.CENTER)
                lbl.add_css_class("dim-label")
                row.add_suffix(lbl)
            else:
                row.add_suffix(button("Install", lambda f=f: self.install(f), suggested=True))
            g.add(row)
        self.groups.append(g)
        self.box.append(g)
        fw = group("Firmware scan", "Reading the kernel log may need your password on some systems.")
        r = Adw.ActionRow(title="Check the kernel log for missing firmware")
        r.add_suffix(button("Scan", self.firmware_scan))
        fw.add(r)
        self.groups.append(fw)
        self.box.append(fw)

    def firmware_scan(self):
        lines = []
        self.privileged(["firmware-scan"], lambda rc: self.scan(lines) if rc == 0 else self.toast("Scan failed"), lines.append)

    def install(self, f):
        def done(rc):
            if rc != 0:
                self.toast("Installation failed; see the output below")
            elif f.get("dkms") and secure_boot_on():
                self.enroll_mok()
                return
            else:
                self.toast(f"{f['title']}: installed. Restart to use it.")
            self.scan()
        self.privileged(["install", *f["packages"]], done)


    def enroll_mok(self):
        """Secure Boot is on: DKMS signed the module with its own key, which the firmware must trust (one-time)."""
        pw = []

        def line(text):
            if text.startswith("TAOCI-MOK-PASSWORD "):
                pw.append(text.split()[1])

        def done(rc):
            self.scan()
            if rc != 0:
                self.toast("Could not queue the Secure Boot key; see the output below")
            elif pw:
                self.confirm("Restart to finish",
                             "Secure Boot is on, so the driver's signing key must be enrolled once. At the next start a blue "
                             f"MOK manager screen appears: choose Enroll MOK, Continue, Yes, then type the password {pw[0]} "
                             "and choose Reboot. Write the password down now.", "Got it", lambda: None)
            else:
                self.toast("Driver installed; its key is already enrolled. Restart to use it.")
        self.privileged(["mok-enroll"], done, line)


def main(argv):
    return run_app("org.taoci.Drivers", DriversWindow, argv)
