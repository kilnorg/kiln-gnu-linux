//! A temporary BlueZ agent for pairing started in Settings.

use std::cell::RefCell;
use std::rc::Rc;

use glib::variant::{ObjectPath, ToVariant};
use glib::Variant;
use gtk4 as gtk;
use gtk4::prelude::*;
use gtk4::{gio, glib};

use crate::radios::{Device, Service};

const BLUEZ: &str = "org.bluez";
const AGENT_PATH: &str = "/org/glaze/Settings/BluetoothAgent";
const MANAGER: &str = "org.bluez.AgentManager1";
const XML: &str = r#"<node>
  <interface name="org.bluez.Agent1">
    <method name="Release"/>
    <method name="Cancel"/>
    <method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
    <method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
    <method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
    <method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
    <method name="RequestAuthorization"><arg type="o" direction="in"/></method>
    <method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
  </interface>
</node>"#;

pub struct Agent {
    bus: gio::DBusConnection,
    id: Option<gio::RegistrationId>,
    dialog: Rc<RefCell<Option<Prompt>>>,
}

struct Prompt {
    window: gtk::Window,
    message: gtk::Label,
    display_only: bool,
    reply: Rc<RefCell<Option<gio::DBusMethodInvocation>>>,
}

#[derive(Clone, Copy)]
enum Input {
    None,
    Pin,
    Passkey,
    Display,
}

impl Agent {
    pub async fn register(
        service: &Service,
        parent: glib::WeakRef<gtk::Window>,
        device: &Device,
    ) -> Result<Self, String> {
        let bus = service.bus().clone();
        let reply = bus
            .call_future(
                Some("org.freedesktop.DBus"),
                "/org/freedesktop/DBus",
                "org.freedesktop.DBus",
                "GetNameOwner",
                Some(&(BLUEZ,).to_variant()),
                None,
                gio::DBusCallFlags::NONE,
                3000,
            )
            .await
            .map_err(|_| "Bluetooth service is unavailable.".to_string())?;
        let (owner,) = reply
            .get::<(String,)>()
            .ok_or("Bluetooth service could not be identified.")?;
        let info = gio::DBusNodeInfo::for_xml(XML).map_err(|error| error.to_string())?;
        let interface = info
            .lookup_interface("org.bluez.Agent1")
            .ok_or("Missing pairing interface.")?;
        let dialog = Rc::new(RefCell::new(None));
        let prompts = dialog.clone();
        let device_path = device.path.clone();
        let device_name = device.name.clone();
        let id = bus
            .register_object(AGENT_PATH, &interface)
            .method_call(move |bus, sender, _, _, method, args, invocation| {
                if sender != Some(owner.as_str()) {
                    invocation.return_dbus_error(
                        "org.bluez.Error.Rejected",
                        "Unexpected pairing request.",
                    );
                    return;
                }
                if matches!(method, "Cancel" | "Release") {
                    close_prompt(&prompts);
                    invocation.return_value(None);
                    return;
                }
                if args
                    .try_child_value(0)
                    .and_then(|child| child.get::<ObjectPath>())
                    .as_ref()
                    != Some(&device_path)
                {
                    invocation.return_dbus_error(
                        "org.bluez.Error.Rejected",
                        "Pairing request for another device.",
                    );
                    return;
                }
                let Some(parent) = parent.upgrade() else {
                    invocation
                        .return_dbus_error("org.bluez.Error.Canceled", "Settings was closed.");
                    return;
                };
                let passkey = || args.child_value(1).get::<u32>().unwrap_or_default();
                let (message, input) = match method {
                    "RequestPinCode" => (format!("Enter the PIN for {device_name}."), Input::Pin),
                    "RequestPasskey" => (
                        format!("Enter the passkey for {device_name}."),
                        Input::Passkey,
                    ),
                    "RequestConfirmation" => (
                        format!("Confirm that {device_name} shows {:06}.", passkey()),
                        Input::None,
                    ),
                    "RequestAuthorization" => (format!("Pair with {device_name}?"), Input::None),
                    "AuthorizeService" => (
                        format!("Allow {device_name} to use Bluetooth services?"),
                        Input::None,
                    ),
                    "DisplayPasskey" => (
                        format!("Type {:06} on {device_name}, then press Enter.", passkey()),
                        Input::Display,
                    ),
                    "DisplayPinCode" => {
                        let pin = args.child_value(1).get::<String>().unwrap_or_default();
                        (format!("Enter {pin} on {device_name}."), Input::Display)
                    }
                    _ => {
                        invocation.return_dbus_error(
                            "org.bluez.Error.Rejected",
                            "Unsupported pairing request.",
                        );
                        return;
                    }
                };
                if matches!(input, Input::Display) {
                    invocation.return_value(None);
                    if let Some(prompt) = prompts
                        .borrow()
                        .as_ref()
                        .filter(|prompt| prompt.display_only)
                    {
                        prompt.message.set_text(&message);
                        return;
                    }
                    let path = device_path.clone();
                    let owner = owner.clone();
                    show_prompt(&parent, &prompts, &message, input, None, move || {
                        let bus = bus.clone();
                        let path = path.clone();
                        let owner = owner.clone();
                        glib::spawn_future_local(async move {
                            let _ = bus
                                .call_future(
                                    Some(&owner),
                                    &path,
                                    "org.bluez.Device1",
                                    "CancelPairing",
                                    None,
                                    None,
                                    gio::DBusCallFlags::NONE,
                                    4000,
                                )
                                .await;
                        });
                    });
                } else {
                    show_prompt(&parent, &prompts, &message, input, Some(invocation), || {});
                }
            })
            .build()
            .map_err(|error| error.to_string())?;
        let agent = Agent {
            bus,
            id: Some(id),
            dialog,
        };
        let path = ObjectPath::try_from(AGENT_PATH).expect("valid object path");
        agent
            .manager_call("RegisterAgent", (path, "KeyboardDisplay").to_variant())
            .await?;
        Ok(agent)
    }

    async fn manager_call(&self, method: &str, args: Variant) -> Result<(), String> {
        self.bus
            .call_future(
                Some(BLUEZ),
                "/org/bluez",
                MANAGER,
                method,
                Some(&args),
                None,
                gio::DBusCallFlags::NONE,
                5000,
            )
            .await
            .map(|_| ())
            .map_err(|error| {
                error
                    .message()
                    .splitn(3, ':')
                    .nth(2)
                    .unwrap_or(error.message())
                    .trim()
                    .to_owned()
            })
    }

    pub async fn release(self) {
        close_prompt(&self.dialog);
        let path = ObjectPath::try_from(AGENT_PATH).expect("valid object path");
        let _ = self
            .manager_call("UnregisterAgent", (path,).to_variant())
            .await;
    }
}

impl Drop for Agent {
    fn drop(&mut self) {
        close_prompt(&self.dialog);
        if let Some(id) = self.id.take() {
            let _ = self.bus.unregister_object(id);
        }
    }
}

fn close_prompt(prompts: &RefCell<Option<Prompt>>) {
    let prompt = prompts.borrow_mut().take();
    if let Some(prompt) = prompt {
        if let Some(invocation) = prompt.reply.borrow_mut().take() {
            invocation.return_dbus_error("org.bluez.Error.Canceled", "Pairing cancelled.");
        }
        prompt.window.destroy();
    }
}

fn show_prompt(
    parent: &gtk::Window,
    prompts: &RefCell<Option<Prompt>>,
    message: &str,
    input: Input,
    invocation: Option<gio::DBusMethodInvocation>,
    cancel_display: impl Fn() + 'static,
) {
    close_prompt(prompts);
    let window = gtk::Window::builder()
        .transient_for(parent)
        .modal(true)
        .destroy_with_parent(true)
        .title("Bluetooth pairing")
        .default_width(360)
        .build();
    window.add_css_class("fs-dialog");
    crate::ui::widgets::close_on_escape(&window);
    let body = gtk::Box::new(gtk::Orientation::Vertical, 12);
    body.add_css_class("fs-dialog-card");
    let label = gtk::Label::new(Some(message));
    label.set_xalign(0.0);
    label.set_wrap(true);
    body.append(&label);
    let entry = gtk::Entry::new();
    entry.set_activates_default(true);
    if matches!(input, Input::Pin | Input::Passkey) {
        let pin = matches!(input, Input::Pin);
        entry.set_max_length(if pin { 16 } else { 6 });
        entry.set_placeholder_text(Some(if pin { "PIN" } else { "Passkey" }));
        entry.set_input_purpose(if pin {
            gtk::InputPurpose::FreeForm
        } else {
            gtk::InputPurpose::Digits
        });
        body.append(&entry);
    }
    let buttons = gtk::Box::new(gtk::Orientation::Horizontal, 8);
    buttons.set_halign(gtk::Align::End);
    let cancel = gtk::Button::with_label("Cancel");
    let pair = gtk::Button::with_label("Pair");
    pair.add_css_class("fs-primary");
    let display_only = matches!(input, Input::Display);
    buttons.append(&cancel);
    if !display_only {
        buttons.append(&pair);
        window.set_default_widget(Some(&pair));
    }
    body.append(&buttons);
    window.set_child(Some(&body));
    let reply = Rc::new(RefCell::new(invocation));
    let pending = reply.clone();
    window.connect_close_request(move |_| {
        if let Some(invocation) = pending.borrow_mut().take() {
            invocation.return_dbus_error("org.bluez.Error.Canceled", "Pairing cancelled.");
        } else if display_only {
            cancel_display();
        }
        glib::Propagation::Proceed
    });
    let dialog = window.downgrade();
    cancel.connect_clicked(move |_| {
        if let Some(window) = dialog.upgrade() {
            window.close();
        }
    });
    let dialog = window.downgrade();
    let entry_ref = entry.downgrade();
    let answer = reply.clone();
    pair.connect_clicked(move |_| {
        let value = match input {
            Input::Pin => {
                let Some(entry) = entry_ref.upgrade() else {
                    return;
                };
                let text = entry.text();
                if text.is_empty() {
                    return;
                }
                Some((text.as_str(),).to_variant())
            }
            Input::Passkey => {
                let Some(entry) = entry_ref.upgrade() else {
                    return;
                };
                let Ok(value) = entry.text().parse::<u32>() else {
                    return;
                };
                Some((value,).to_variant())
            }
            _ => None,
        };
        if let Some(invocation) = answer.borrow_mut().take() {
            invocation.return_value(value.as_ref());
        }
        if let Some(window) = dialog.upgrade() {
            window.destroy();
        }
    });
    let weak = pair.downgrade();
    if matches!(input, Input::Pin | Input::Passkey) {
        pair.set_sensitive(false);
        let pin = matches!(input, Input::Pin);
        entry.connect_changed(move |entry| {
            if let Some(pair) = weak.upgrade() {
                let value = entry.text();
                pair.set_sensitive(
                    !value.is_empty() && (pin || value.bytes().all(|c| c.is_ascii_digit())),
                );
            }
        });
    }
    window.present();
    if matches!(input, Input::Pin | Input::Passkey) {
        entry.grab_focus();
    } else {
        cancel.grab_focus();
    }
    prompts.replace(Some(Prompt {
        window,
        message: label,
        display_only,
        reply,
    }));
}
