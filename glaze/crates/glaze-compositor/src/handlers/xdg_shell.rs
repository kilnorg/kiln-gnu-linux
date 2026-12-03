//! `xdg_wm_base`: toplevels and popups.

use smithay::desktop::{
    find_popup_root_surface, get_popup_toplevel_coords, layer_map_for_output, PopupKeyboardGrab,
    PopupKind, PopupPointerGrab, PopupUngrabStrategy, Window, WindowSurfaceType,
};
use smithay::input::pointer::Focus;
use smithay::input::Seat;
use smithay::reexports::wayland_protocols::xdg::shell::server::xdg_toplevel::ResizeEdge;
use smithay::reexports::wayland_server::protocol::{wl_output, wl_seat};
use smithay::utils::{Rectangle, Serial, SERIAL_COUNTER};
use smithay::wayland::shell::xdg::{
    PopupSurface, PositionerState, ToplevelSurface, XdgShellHandler, XdgShellState,
};
use tracing::{debug, warn};

use crate::frame::Edges;
use crate::state::{State, WindowEntry};

impl XdgShellHandler for State {
    fn xdg_shell_state(&mut self) -> &mut XdgShellState {
        &mut self.xdg_shell_state
    }

    fn new_toplevel(&mut self, surface: ToplevelSurface) {
        debug!("new toplevel");
        let kde_ssd = self.kde_ssd.iter().any(|s| s == surface.wl_surface());
        let mut entry = WindowEntry::new(Window::new_wayland_window(surface));
        entry.ssd = kde_ssd;
        self.windows.push(entry);
    }

    fn toplevel_destroyed(&mut self, surface: ToplevelSurface) {
        self.unmanage_window(&surface);
    }

    fn title_changed(&mut self, surface: ToplevelSurface) {
        self.refresh_metadata(&surface);
    }

    fn app_id_changed(&mut self, surface: ToplevelSurface) {
        self.refresh_metadata(&surface);
    }

    fn new_popup(&mut self, surface: PopupSurface, _positioner: PositionerState) {
        self.unconstrain_popup(&surface);
        if let Err(e) = self.popups.track_popup(PopupKind::Xdg(surface)) {
            warn!(%e, "failed to track popup");
        }
    }

    fn popup_destroyed(&mut self, surface: PopupSurface) {
        // A client that destroys the role before unmapping still has its
        // last frame here.
        self.ghost_popup(&surface);
        self.popups.cleanup();
        let Some(grab) = self.popup_grab.take_if(|grab| grab.has_ended()) else {
            return;
        };
        let serial = SERIAL_COUNTER.next_serial();
        if let Some(pointer) = self.seat.get_pointer() {
            if pointer.has_grab(grab.serial()) {
                pointer.unset_grab(self, serial, self.now().as_millis() as u32);
            }
        }
        if let Some(keyboard) = self.seat.get_keyboard() {
            if keyboard.has_grab(grab.serial()) {
                keyboard.unset_grab(self);
            }
        }
        self.restore_window_keyboard_focus();
    }

    fn reposition_request(
        &mut self,
        surface: PopupSurface,
        positioner: PositionerState,
        token: u32,
    ) {
        surface.with_pending_state(|state| {
            state.geometry = positioner.get_geometry();
            state.positioner = positioner;
        });
        self.unconstrain_popup(&surface);
        surface.send_repositioned(token);
        let _ = surface.send_configure();
    }

    fn grab(&mut self, surface: PopupSurface, seat: wl_seat::WlSeat, serial: Serial) {
        if self.locked {
            return; // no popup may take the keyboard from the locker
        }
        let Some(seat) = Seat::<State>::from_resource(&seat) else {
            return;
        };
        // Menus grab; tooltips never do. Only menus get a close animation.
        smithay::wayland::compositor::with_states(surface.wl_surface(), |st| {
            st.data_map.insert_if_missing(|| GrabbedPopup);
        });
        let kind = PopupKind::Xdg(surface);
        let Ok(root) = find_popup_root_surface(&kind) else {
            return;
        };
        let Ok(mut grab) = self.popups.grab_popup(root, kind, &seat, serial) else {
            return;
        };
        let keyboard = seat.get_keyboard();
        let pointer = seat.get_pointer();
        let previous = grab.previous_serial().unwrap_or(serial);
        let keyboard_busy = keyboard.as_ref().is_some_and(|keyboard| {
            keyboard.is_grabbed() && !keyboard.has_grab(serial) && !keyboard.has_grab(previous)
        });
        let pointer_busy = pointer.as_ref().is_some_and(|pointer| {
            pointer.is_grabbed() && !pointer.has_grab(serial) && !pointer.has_grab(previous)
        });
        if keyboard_busy || pointer_busy {
            grab.ungrab(PopupUngrabStrategy::All);
            return;
        }
        if let Some(keyboard) = keyboard {
            keyboard.set_focus(self, grab.current_grab(), serial);
            keyboard.set_grab(self, PopupKeyboardGrab::new(&grab), serial);
        }
        if let Some(pointer) = pointer {
            pointer.set_grab(self, PopupPointerGrab::new(&grab), serial, Focus::Keep);
        }
        self.popup_grab = Some(grab);
    }

    fn move_request(&mut self, surface: ToplevelSurface, seat: wl_seat::WlSeat, serial: Serial) {
        let Some(id) = self
            .entry_for_surface(surface.wl_surface())
            .and_then(|i| self.windows[i].id.clone())
        else {
            return;
        };
        let Some(seat) = Seat::<State>::from_resource(&seat) else {
            return;
        };
        crate::input::start_move(self, &seat, &id, serial);
    }

    fn resize_request(
        &mut self,
        surface: ToplevelSurface,
        seat: wl_seat::WlSeat,
        serial: Serial,
        edges: ResizeEdge,
    ) {
        let Some(id) = self
            .entry_for_surface(surface.wl_surface())
            .and_then(|i| self.windows[i].id.clone())
        else {
            return;
        };
        let Some(seat) = Seat::<State>::from_resource(&seat) else {
            return;
        };
        let e = Edges {
            top: matches!(
                edges,
                ResizeEdge::Top | ResizeEdge::TopLeft | ResizeEdge::TopRight
            ),
            bottom: matches!(
                edges,
                ResizeEdge::Bottom | ResizeEdge::BottomLeft | ResizeEdge::BottomRight
            ),
            left: matches!(
                edges,
                ResizeEdge::Left | ResizeEdge::TopLeft | ResizeEdge::BottomLeft
            ),
            right: matches!(
                edges,
                ResizeEdge::Right | ResizeEdge::TopRight | ResizeEdge::BottomRight
            ),
        };
        crate::input::start_resize(self, &seat, &id, e, serial);
    }

    fn maximize_request(&mut self, surface: ToplevelSurface) {
        match self
            .entry_for_surface(surface.wl_surface())
            .and_then(|i| self.windows[i].id.clone())
        {
            Some(id) => self.set_maximized(&id, true),
            None => {
                if surface.is_initial_configure_sent() {
                    surface.send_configure();
                }
            }
        }
    }

    fn unmaximize_request(&mut self, surface: ToplevelSurface) {
        if let Some(id) = self
            .entry_for_surface(surface.wl_surface())
            .and_then(|i| self.windows[i].id.clone())
        {
            self.set_maximized(&id, false);
        }
    }

    fn fullscreen_request(
        &mut self,
        surface: ToplevelSurface,
        _output: Option<wl_output::WlOutput>,
    ) {
        match self
            .entry_for_surface(surface.wl_surface())
            .and_then(|i| self.windows[i].id.clone())
        {
            Some(id) => self.set_fullscreen(&id, true),
            None => {
                if surface.is_initial_configure_sent() {
                    surface.send_configure();
                }
            }
        }
    }

    fn unfullscreen_request(&mut self, surface: ToplevelSurface) {
        if let Some(id) = self
            .entry_for_surface(surface.wl_surface())
            .and_then(|i| self.windows[i].id.clone())
        {
            self.set_fullscreen(&id, false);
        }
    }

    fn minimize_request(&mut self, surface: ToplevelSurface) {
        if let Some(id) = self
            .entry_for_surface(surface.wl_surface())
            .and_then(|i| self.windows[i].id.clone())
        {
            self.minimize_window(&id);
        }
    }
}

impl State {
    /// Keep popups on screen (anvil's `unconstrain_popup`).
    pub fn unconstrain_popup(&self, popup: &PopupSurface) {
        let kind = PopupKind::Xdg(popup.clone());
        let Ok(root) = find_popup_root_surface(&kind) else {
            return;
        };
        let Some(output) = self.output.as_ref() else {
            return;
        };
        let Some(output_geo) = self.space.output_geometry(output) else {
            return;
        };
        // Where is the root surface in global coordinates?
        let root_loc = if let Some(window) = self
            .space
            .elements()
            .find(|w| w.toplevel().is_some_and(|t| t.wl_surface() == &root))
        {
            match self.space.element_location(window) {
                Some(loc) => loc + window.geometry().loc,
                None => return,
            }
        } else {
            let map = layer_map_for_output(output);
            match map.layer_for_surface(&root, WindowSurfaceType::TOPLEVEL) {
                Some(layer) => match map.layer_geometry(layer) {
                    Some(geo) => geo.loc + output_geo.loc,
                    None => return,
                },
                None => return,
            }
        };
        let mut target = Rectangle::new(output_geo.loc, output_geo.size);
        target.loc -= get_popup_toplevel_coords(&kind);
        target.loc -= root_loc;
        popup.with_pending_state(|state| {
            state.geometry = state.positioner.get_unconstrained_geometry(target);
        });
    }
}

/// Marks a popup that asked for an xdg_popup grab (a menu, not a tooltip).
struct GrabbedPopup;

impl State {
    /// Fade and sink out a shell popup (Start menu, taskbar menus) from its
    /// last frame. GTK hides an autohide popover itself on an outside click,
    /// before the shell can animate it, so the close animation lives here.
    /// Called on the unmapping commit and on role destruction; whichever
    /// comes first still has the texture, the other captures nothing.
    pub fn ghost_popup(&mut self, popup: &PopupSurface) {
        let grabbed = smithay::wayland::compositor::with_states(popup.wl_surface(), |st| {
            st.data_map.get::<GrabbedPopup>().is_some()
        });
        if !grabbed {
            return;
        }
        let kind = PopupKind::Xdg(popup.clone());
        let Ok(root) = find_popup_root_surface(&kind) else {
            return;
        };
        let Some(output) = self.output.clone() else {
            return;
        };
        let layer_loc = {
            let map = layer_map_for_output(&output);
            let Some(layer) = map.layer_for_surface(&root, WindowSurfaceType::TOPLEVEL) else {
                return;
            };
            match map.layer_geometry(layer) {
                Some(g) => g.loc,
                None => return,
            }
        };
        let out_loc = self
            .space
            .output_geometry(&output)
            .map(|o| o.loc)
            .unwrap_or_default();
        let at = smithay::wayland::compositor::with_states(popup.wl_surface(), |st| {
            st.data_map
                .get::<smithay::wayland::shell::xdg::XdgPopupSurfaceData>()
                .map(|d| d.lock().unwrap().current.geometry.loc)
        });
        let Some(at) = at else { return };
        let origin =
            out_loc + layer_loc + get_popup_toplevel_coords(&kind) + at - kind.geometry().loc;
        let surfaces = self
            .backend
            .as_mut()
            .map(|b| b.capture_surface(popup.wl_surface()))
            .unwrap_or_default();
        let (w, h) = surfaces.iter().fold((1, 1), |(w, h), s| {
            (w.max(s.offset.x + s.size.w), h.max(s.offset.y + s.size.h))
        });
        if surfaces.is_empty() {
            return;
        }
        let rest = glaze_wm::Rect::new(origin.x, origin.y, w, h);
        let now = self.now();
        let anim = crate::anim::WindowAnim::close_popup(rest, now, &self.motion);
        if anim.is_done(now) {
            return;
        }
        debug!(w, h, "popup close animation");
        self.ghosts.push(crate::state::Ghost {
            rest,
            insets: crate::frame::Insets::NONE,
            surfaces,
            title_buffer: None,
            parts: Default::default(),
            anim,
        });
        self.needs_redraw = true;
    }
}
