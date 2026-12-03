//! Login screen: choose between the distribution's LightDM GTK greeter look
//! and Glaze's. The choice is one system file
//! (`/etc/xdg/lightdm/lightdm-gtk-greeter.conf.d/90-glaze.conf`), written by
//! `glaze-login-theme` through pkexec, so it needs an administrator.

use std::path::{Path, PathBuf};

use gtk4 as gtk;
use gtk4::prelude::*;
use gtk4::{gio, glib};

use super::wallpaper::{load_thumb, THUMB_H, THUMB_W};
use crate::catalog::Page;
use crate::ui::widgets::{self, Card, PageBuilder};
use crate::ui::App;

const OVERRIDE: &str = "/etc/xdg/lightdm/lightdm-gtk-greeter.conf.d/90-glaze.conf";
const HELPER: &str = "/usr/libexec/glaze/glaze-login-theme";
const GLAZE_PREVIEW: &str = "/usr/share/glaze/login/preview.png";
const GREETER: &str = "lightdm-gtk-greeter";

/// `greeter-session` from LightDM's config; later files win.
fn greeter_session() -> Option<String> {
    let mut files = vec![PathBuf::from("/etc/lightdm/lightdm.conf")];
    if let Ok(rd) = std::fs::read_dir("/etc/lightdm/lightdm.conf.d") {
        let mut extra: Vec<PathBuf> = rd.flatten().map(|e| e.path()).collect();
        extra.sort();
        files.extend(extra);
    }
    let mut found = None;
    for f in files {
        if let Ok(text) = std::fs::read_to_string(&f) {
            if let Some(v) = parse_key(&text, "greeter-session") {
                found = Some(v);
            }
        }
    }
    found
}

/// Last `key=value` in an ini text, ignoring comments.
fn parse_key(text: &str, key: &str) -> Option<String> {
    text.lines()
        .map(str::trim)
        .filter(|l| !l.starts_with('#') && !l.starts_with(';'))
        .filter_map(|l| l.split_once('='))
        .filter(|(k, _)| k.trim() == key)
        .map(|(_, v)| v.trim().to_string())
        .last()
}

/// Background the greeter shows without Glaze's override.
fn distro_background() -> Option<PathBuf> {
    let mut files: Vec<PathBuf> =
        std::fs::read_dir("/usr/share/lightdm/lightdm-gtk-greeter.conf.d")
            .map(|rd| rd.flatten().map(|e| e.path()).collect())
            .unwrap_or_default();
    files.sort();
    files.push(PathBuf::from("/etc/lightdm/lightdm-gtk-greeter.conf"));
    files
        .iter()
        .filter_map(|f| std::fs::read_to_string(f).ok())
        .filter_map(|t| parse_key(&t, "background"))
        .last()
        .map(PathBuf::from)
        .filter(|p| p.is_file())
}

fn os_value(key: &str) -> Option<String> {
    std::fs::read_to_string("/etc/os-release")
        .ok()
        .and_then(|t| parse_key(&t, key))
        .map(|v| v.trim_matches('"').to_string())
        .filter(|v| !v.is_empty())
}

fn distro_name() -> String {
    os_value("NAME").unwrap_or_else(|| "System".into())
}

fn tile(app: &App, title: &str, image: Option<PathBuf>, selected: bool) -> gtk::Button {
    let b = gtk::Button::new();
    b.add_css_class("fs-tile");
    if selected {
        b.add_css_class("fs-selected");
    }
    let v = gtk::Box::new(gtk::Orientation::Vertical, 4);
    // The overlay's size comes from `slot`, never from the image, so both
    // tiles stay the size of a Wallpaper thumbnail.
    let slot = gtk::Box::new(gtk::Orientation::Vertical, 0);
    slot.set_size_request(THUMB_W, THUMB_H);
    let frame = gtk::Overlay::new();
    frame.set_child(Some(&slot));
    frame.add_css_class("fs-thumb-frame");
    frame.set_overflow(gtk::Overflow::Hidden);
    let thumb: gtk::Widget = match image {
        Some(p) => {
            let pic = gtk::Picture::new();
            pic.set_can_shrink(true);
            pic.set_content_fit(gtk::ContentFit::Cover);
            load_thumb(app, p, &pic);
            pic.upcast()
        }
        // No background configured: the greeter's stock look, a white login
        // box on black under a dark top bar. Drawn, so it never shows
        // anything the real screen doesn't.
        None => {
            frame.add_css_class("fs-thumb-black");
            greeter_mock().upcast()
        }
    };
    thumb.add_css_class("fs-thumb");
    frame.add_overlay(&thumb);
    v.append(&frame);
    let t = gtk::Label::new(Some(title));
    t.add_css_class("fs-tile-title");
    t.set_xalign(0.0);
    t.set_ellipsize(gtk::pango::EllipsizeMode::End);
    v.append(&t);
    b.set_child(Some(&v));
    b.update_property(&[gtk::accessible::Property::Label(&format!(
        "Login screen: {title}"
    ))]);
    b
}

fn greeter_mock() -> gtk::Box {
    let screen = gtk::Box::new(gtk::Orientation::Vertical, 0);
    let bar = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    bar.add_css_class("fs-greeter-bar");
    screen.append(&bar);
    let login = gtk::Box::new(gtk::Orientation::Horizontal, 5);
    login.add_css_class("fs-greeter-box");
    login.set_halign(gtk::Align::Center);
    login.set_valign(gtk::Align::Center);
    login.set_vexpand(true);
    let avatar = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    avatar.add_css_class("fs-greeter-avatar");
    avatar.set_valign(gtk::Align::Center);
    login.append(&avatar);
    let fields = gtk::Box::new(gtk::Orientation::Vertical, 3);
    for class in ["fs-greeter-user", "fs-greeter-field"] {
        let f = gtk::Box::new(gtk::Orientation::Horizontal, 0);
        f.add_css_class(class);
        fields.append(&f);
    }
    login.append(&fields);
    screen.append(&login);
    screen
}

fn select(tiles: &[(gtk::Button, &'static str)], id: &str) {
    for (b, i) in tiles {
        if *i == id {
            b.add_css_class("fs-selected");
        } else {
            b.remove_css_class("fs-selected");
        }
    }
}

pub fn build(app: &App) -> gtk::Widget {
    let page = PageBuilder::new(app, Page::LoginScreen);
    let supported = greeter_session().as_deref().unwrap_or(GREETER) == GREETER
        && Path::new(HELPER).is_file()
        && Path::new("/usr/share/xgreeters/lightdm-gtk-greeter.desktop").is_file();
    if !supported {
        page.add(&widgets::empty_state(
            app,
            "lock",
            "Not available on this system",
            "Glaze can change the login screen when it uses the LightDM GTK greeter.",
        ));
        return page.finish();
    }

    let card = Card::new("Style", None);
    let row = gtk::FlowBox::new();
    row.add_css_class("fs-tiles");
    row.set_selection_mode(gtk::SelectionMode::None);
    row.set_max_children_per_line(4);
    row.set_min_children_per_line(2);
    row.set_halign(gtk::Align::Start);
    row.set_homogeneous(true);
    row.set_column_spacing(4);
    row.set_row_spacing(4);
    row.set_margin_start(12);
    row.set_margin_end(12);
    row.set_margin_bottom(10);
    let glaze_on = Path::new(OVERRIDE).is_file();
    let bg = distro_background();
    let tiles: Vec<(gtk::Button, &'static str)> = vec![
        (tile(app, &distro_name(), bg, !glaze_on), "default"),
        (
            tile(app, "Glaze", Some(PathBuf::from(GLAZE_PREVIEW)), glaze_on),
            "glaze",
        ),
    ];
    for (b, id) in &tiles {
        row.append(b);
        let a = app.clone();
        let id: &'static str = id;
        let all = tiles.clone();
        b.connect_clicked(move |_| {
            let was = if Path::new(OVERRIDE).is_file() {
                "glaze"
            } else {
                "default"
            };
            if was == id {
                return;
            }
            select(&all, id);
            let all = all.clone();
            let a = a.clone();
            let proc = gio::Subprocess::newv(
                &[std::ffi::OsStr::new("pkexec"), HELPER.as_ref(), id.as_ref()],
                gio::SubprocessFlags::STDERR_SILENCE,
            );
            let Ok(proc) = proc else {
                select(&all, was);
                a.toast_error("Couldn't change the login screen.");
                return;
            };
            glib::spawn_future_local(async move {
                let ok = proc.wait_check_future().await.is_ok();
                if !ok {
                    // Cancelled or refused: the file decides what is shown.
                    let now = if Path::new(OVERRIDE).is_file() {
                        "glaze"
                    } else {
                        "default"
                    };
                    select(&all, now);
                    if proc.exit_status() != 126 {
                        a.toast_error("Couldn't change the login screen.");
                    }
                }
            });
        });
    }
    app.register("login.style", &row, &tiles[0].0);
    card.add(&row);
    page.add(&card.frame);
    page.finish()
}

#[cfg(test)]
mod tests {
    use super::parse_key;

    #[test]
    fn last_uncommented_value_wins() {
        let t = "[Seat:*]\n#greeter-session=example\ngreeter-session=nody-greeter\n greeter-session = lightdm-gtk-greeter\n";
        assert_eq!(
            parse_key(t, "greeter-session").as_deref(),
            Some("lightdm-gtk-greeter")
        );
        assert_eq!(parse_key("[greeter]\n", "background"), None);
    }
}
