//! Keyboard settings from the session, the Glaze config and the installer.

use std::path::PathBuf;

use crate::config::KeyboardConfig;

pub const SYSTEM_CONFIG_PATHS: [&str; 3] = [
    "/etc/X11/xorg.conf.d/00-keyboard.conf",
    "/etc/default/keyboard",
    "/etc/X11/xorg.conf.d/10-keyboard.conf",
];

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Keymap {
    pub rules: String,
    pub model: String,
    pub layout: String,
    pub variant: String,
    pub options: String,
}

impl Keymap {
    pub fn system() -> Self {
        let installer = SYSTEM_CONFIG_PATHS
            .iter()
            .find_map(|path| {
                let text = std::fs::read_to_string(path).ok()?;
                if path.ends_with("/default/keyboard") {
                    let keymap = parse_default(&text);
                    (!keymap.layout.is_empty()).then_some(keymap)
                } else {
                    parse_xorg(&text)
                }
            })
            .unwrap_or_default();
        resolve_system(installer, |key| std::env::var(key).ok())
    }

    pub fn with_preference(&self, config: &KeyboardConfig) -> Self {
        prefer(self.clone(), config, session_overrides_layout())
    }

    pub fn english_us() -> Self {
        Self {
            rules: "evdev".into(),
            model: "pc105".into(),
            layout: "us".into(),
            // Explicitly select the base variant despite session defaults.
            variant: "basic".into(),
            options: String::new(),
        }
    }

    pub fn names_are_valid(&self) -> bool {
        [
            &self.rules,
            &self.model,
            &self.layout,
            &self.variant,
            &self.options,
        ]
        .iter()
        .all(|name| !name.contains('\0'))
    }

    #[cfg(all(target_os = "linux", feature = "keyboard-validation"))]
    pub fn is_supported(&self) -> bool {
        use xkbcommon::xkb;

        if !self.names_are_valid() {
            return false;
        }
        let mut context = xkb::Context::new(xkb::CONTEXT_NO_FLAGS);
        context.set_log_level(xkb::LogLevel::Critical);
        xkb::Keymap::new_from_names(
            &context,
            &self.rules,
            &self.model,
            &self.layout,
            &self.variant,
            Some(self.options.clone()),
            xkb::KEYMAP_COMPILE_NO_FLAGS,
        )
        .is_some()
    }
}

pub fn session_overrides_layout() -> bool {
    ["XKB_DEFAULT_LAYOUT", "XKB_DEFAULT_VARIANT"]
        .iter()
        .any(|name| std::env::var(name).is_ok_and(|value| !value.trim().is_empty()))
}

fn prefer(mut system: Keymap, config: &KeyboardConfig, session_override: bool) -> Keymap {
    if !session_override && !config.layout.is_empty() {
        system.layout.clone_from(&config.layout);
        system.variant.clone_from(&config.variant);
    }
    system
}

fn resolve_system(mut installer: Keymap, env: impl Fn(&str) -> Option<String>) -> Keymap {
    let layout = env("XKB_DEFAULT_LAYOUT").filter(|value| !value.trim().is_empty());
    let variant = env("XKB_DEFAULT_VARIANT").filter(|value| !value.trim().is_empty());
    if let Some(layout) = layout {
        installer.layout = layout;
        installer.variant = variant.unwrap_or_default();
    } else if let Some(variant) = variant {
        installer.variant = variant;
    }
    if let Some(rules) = env("XKB_DEFAULT_RULES") {
        installer.rules = rules;
    }
    if let Some(model) = env("XKB_DEFAULT_MODEL") {
        installer.model = model;
    }
    if let Some(options) = env("XKB_DEFAULT_OPTIONS") {
        installer.options = options;
    }
    installer
}

fn parse_xorg(text: &str) -> Option<Keymap> {
    let mut section = None;
    for line in text.lines() {
        let line = line.split('#').next()?.trim();
        let keyword = line.split_whitespace().next().unwrap_or("");
        let mut values = line.split('"').skip(1).step_by(2);
        let value = values.next().unwrap_or("");
        if keyword.eq_ignore_ascii_case("Section") {
            section = value
                .eq_ignore_ascii_case("InputClass")
                .then(|| (false, Keymap::default()));
        } else if keyword.eq_ignore_ascii_case("EndSection") {
            if let Some((true, keymap)) = section.take() {
                if !keymap.layout.is_empty() {
                    return Some(keymap);
                }
            }
        } else if let Some((is_keyboard, keymap)) = &mut section {
            if (keyword.eq_ignore_ascii_case("Identifier")
                && value.eq_ignore_ascii_case("system-keyboard"))
                || (keyword.eq_ignore_ascii_case("MatchIsKeyboard")
                    && matches!(
                        value.to_ascii_lowercase().as_str(),
                        "on" | "yes" | "true" | "1"
                    ))
            {
                *is_keyboard = true;
            }
            if keyword.eq_ignore_ascii_case("Option") {
                if let Some(setting) = values.next() {
                    set_option(keymap, value, setting);
                }
            }
        }
    }
    None
}

fn parse_default(text: &str) -> Keymap {
    let mut keymap = Keymap::default();
    for line in text.lines() {
        if let Some((key, value)) = line.trim().split_once('=') {
            let value = value
                .split('#')
                .next()
                .unwrap_or("")
                .trim_matches(|c: char| c.is_whitespace() || c == '"' || c == '\'');
            set_option(&mut keymap, key.trim(), value);
        }
    }
    keymap
}

fn set_option(keymap: &mut Keymap, name: &str, value: &str) {
    let field = match name.to_ascii_lowercase().replace('_', "").as_str() {
        "xkbrules" => &mut keymap.rules,
        "xkbmodel" => &mut keymap.model,
        "xkblayout" => &mut keymap.layout,
        "xkbvariant" => &mut keymap.variant,
        "xkboptions" => &mut keymap.options,
        _ => return,
    };
    value.clone_into(field);
}

/// US labels by XKB (evdev + 8) position, used only for shortcuts on non-Latin layouts.
pub fn shortcut_letter(keycode: u32) -> Option<char> {
    [(24, "qwertyuiop"), (38, "asdfghjkl"), (52, "zxcvbnm")]
        .iter()
        .find_map(|(start, row)| {
            let column = keycode.checked_sub(*start)?;
            row.as_bytes().get(column as usize).copied().map(char::from)
        })
}

#[derive(Debug, PartialEq, Eq)]
pub struct Layout {
    pub layout: String,
    pub variant: String,
    pub name: String,
}

pub fn layouts() -> Vec<Layout> {
    let candidates = [
        std::env::var_os("XKB_CONFIG_ROOT").map(|p| PathBuf::from(p).join("rules/evdev.lst")),
        Some(PathBuf::from("/usr/share/X11/xkb/rules/evdev.lst")),
        Some(PathBuf::from(
            "/usr/share/xkeyboard-config-2/rules/evdev.lst",
        )),
    ];
    candidates
        .into_iter()
        .flatten()
        .find_map(|path| {
            let layouts = parse_layouts(&std::fs::read_to_string(path).ok()?);
            (!layouts.is_empty()).then_some(layouts)
        })
        .unwrap_or_else(|| {
            parse_layouts(
                "! layout\n us English (US)\n tr Turkish (Q)\n! variant\n f tr: Turkish (F)",
            )
        })
}

fn parse_layouts(text: &str) -> Vec<Layout> {
    let mut group = "";
    let mut choices = Vec::new();
    for line in text.lines().map(str::trim) {
        if let Some(header) = line.strip_prefix('!') {
            group = header.trim();
            continue;
        }
        let Some((first, rest)) = line.split_once(char::is_whitespace) else {
            continue;
        };
        let (layout, variant, name) = match group {
            "layout" => (first, "", rest.trim()),
            "variant" => {
                let Some((layout, name)) = rest.trim().split_once(':') else {
                    continue;
                };
                (layout, first, name.trim())
            }
            _ => continue,
        };
        choices.push(Layout {
            layout: layout.into(),
            variant: variant.into(),
            name: name.into(),
        });
    }
    choices.sort_by(|a, b| a.name.cmp(&b.name));
    choices
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn installer_layout_and_variant_are_used_and_can_be_overridden() {
        let installer = parse_xorg(
            r#"
            Section "InputClass"
                Identifier "touchpad"
                Option "XkbLayout" "invalid"
            EndSection
            Section "InputClass"
                Identifier "system-keyboard"
                MatchIsKeyboard "on"
                Option "XkbLayout" "tr"
                Option "XkbVariant" "f"
                Option "XkbOptions" "compose:ralt"
            EndSection
        "#,
        )
        .unwrap();
        assert_eq!(
            prefer(installer.clone(), &KeyboardConfig::default(), false),
            installer
        );
        let config = KeyboardConfig {
            layout: "us".into(),
            variant: String::new(),
        };
        let applied = prefer(installer.clone(), &config, false);
        assert_eq!(
            (
                applied.layout.as_str(),
                applied.variant.as_str(),
                applied.options.as_str()
            ),
            ("us", "", "compose:ralt")
        );
        let session = resolve_system(installer, |key| {
            (key == "XKB_DEFAULT_LAYOUT").then(|| "gb".into())
        });
        let session = prefer(session, &config, true);
        assert_eq!(
            (session.layout.as_str(), session.variant.as_str()),
            ("gb", "")
        );
    }

    #[test]
    fn shortcut_letters_use_hardware_positions() {
        assert_eq!(shortcut_letter(24), Some('q'));
        assert_eq!(shortcut_letter(41), Some('f'));
        assert_eq!(shortcut_letter(46), Some('l'));
        assert_eq!(shortcut_letter(61), None);
    }

    #[test]
    fn reads_distributor_defaults_and_layout_list() {
        let installer =
            parse_default("XKBMODEL=\"pc105\"\nXKBLAYOUT=\"tr\" # Turkish\nXKBVARIANT='f'\n");
        assert_eq!(
            (
                installer.model.as_str(),
                installer.layout.as_str(),
                installer.variant.as_str()
            ),
            ("pc105", "tr", "f")
        );
        let list = parse_layouts(
            "! layout\n tr Turkish\n! variant\n f tr: Turkish (F)\n! option\n some option\n",
        );
        assert_eq!(list.len(), 2);
        assert_eq!((&*list[1].layout, &*list[1].variant), ("tr", "f"));
    }
}
