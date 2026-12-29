use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, TryRecvError};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;
use std::process::Command;

use gpui::prelude::*;
use gpui::{
    Context, Div, FontWeight, IntoElement, Render, ScrollHandle, Stateful, Window, div, img, px, rgb, rgba,
};

use crate::assets::{AppImage, rendered_image};
use crate::releases::{ReleasesState, fetch_releases};
use crate::runner::{
    ImageCheck, RunControl, RunEvent, check_image_update, kill_group, run_update,
};
use crate::sources::{Container, Source, SourceKey, build_sources, distrobox_containers, which};
use crate::theme::{Theme, read_mandara_theme, refresh_theme, t};
use crate::ui::{ButtonKind, button, overlay};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum Screen {
    Main,
    Settings,
    ImageStaged,
    ImageLatest,
    Select,
    Terminal,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum RunStatus {
    Idle,
    Running,
    Finished,
    Cancelled,
}

pub(crate) struct AppView {
    pub(crate) screen: Screen,
    pub(crate) checking: bool,
    /// When true the system image cannot be selected in the checklist.
    pub(crate) image_locked: bool,
    image_lock_status: String,
    sources: Vec<Source>,
    selected: Vec<bool>,
    containers: Vec<Container>,
    select_scroll: ScrollHandle,
    status: RunStatus,
    output: Vec<String>,
    last_result: Option<String>,
    reboot_needed: bool,
    reboot_prompt: bool,
    expanded_release: Option<usize>,
    settings_auto_updates: bool,
    settings_auto_check: bool,
    settings_stable: bool,
    settings_orig_auto_updates: bool,
    settings_orig_auto_check: bool,
    settings_orig_stable: bool,
    settings_loaded: bool,
    settings_dirty: bool,
    releases: ReleasesState,
    releases_scroll: ScrollHandle,
    scroll: ScrollHandle,
    ctrl: Arc<RunControl>,
}

impl AppView {
    pub(crate) fn new() -> Self {
        Self {
            screen: Screen::Main,
            checking: false,
            image_locked: false,
            image_lock_status: String::new(),
            sources: Vec::new(),
            selected: Vec::new(),
            containers: Vec::new(),
            select_scroll: ScrollHandle::new(),
            status: RunStatus::Idle,
            output: Vec::new(),
            last_result: None,
            reboot_needed: false,
            reboot_prompt: false,
            expanded_release: None,
            settings_auto_updates: false,
            settings_auto_check: true,
            settings_stable: true,
            settings_orig_auto_updates: false,
            settings_orig_auto_check: true,
            settings_orig_stable: true,
            settings_loaded: false,
            settings_dirty: false,
            releases: ReleasesState::Loading,
            releases_scroll: ScrollHandle::new(),
            scroll: ScrollHandle::new(),
            ctrl: Arc::new(RunControl {
                cancel: AtomicBool::new(false),
                pgid: Mutex::new(None),
            }),
        }
    }

    fn source_selectable(&self, source: &Source) -> bool {
        source.available && !(source.key == SourceKey::Image && self.image_locked)
    }

    fn open_select(&mut self, cx: &mut Context<Self>) {
        self.image_locked = false;
        self.image_lock_status.clear();
        self.open_select_inner(cx);
    }

    /// Open the checklist with the system image locked (not selectable).
    fn open_select_locked(&mut self, status: &str, cx: &mut Context<Self>) {
        self.image_locked = true;
        self.image_lock_status = status.to_string();
        self.open_select_inner(cx);
    }

    fn open_select_inner(&mut self, cx: &mut Context<Self>) {
        if !matches!(self.status, RunStatus::Idle) {
            return;
        }
        self.sources = build_sources(&self.containers);
        self.selected = self
            .sources
            .iter()
            .map(|s| self.source_selectable(s))
            .collect();
        self.select_scroll = ScrollHandle::new();
        self.screen = Screen::Select;
        cx.notify();
        // Pick up containers added or removed since the last check.
        self.load_containers(cx);
    }

    /// Check the system image first, then show the right popup or checklist.
    fn check_updates(&mut self, cx: &mut Context<Self>) {
        if !matches!(self.status, RunStatus::Idle) || self.checking {
            return;
        }
        if which("bootc").is_none() {
            self.open_select(cx);
            return;
        }
        self.checking = true;
        self.last_result = None;
        cx.notify();
        let (tx, rx) = mpsc::channel();
        thread::spawn(move || {
            let _ = tx.send(check_image_update());
        });
        cx.spawn(async move |this, cx| {
            let mut result: Option<Result<ImageCheck, String>> = None;
            while result.is_none() {
                match rx.try_recv() {
                    Ok(r) => result = Some(r),
                    Err(TryRecvError::Empty) => {
                        cx.background_executor()
                            .timer(Duration::from_millis(50))
                            .await;
                    }
                    Err(TryRecvError::Disconnected) => {
                        result = Some(Err("Could not check the system image.".to_string()));
                    }
                }
            }
            let result = result.unwrap();
            let _ = this.update(cx, |view, cx| {
                view.checking = false;
                match result {
                    Ok(ImageCheck::Staged) => {
                        view.screen = Screen::ImageStaged;
                        cx.notify();
                    }
                    Ok(ImageCheck::Available) => view.open_select(cx),
                    Ok(ImageCheck::UpToDate) => {
                        view.screen = Screen::ImageLatest;
                        cx.notify();
                    }
                    Err(err) => {
                        view.last_result = Some(err);
                        cx.notify();
                    }
                }
            });
        })
        .detach();
    }

    /// Rebuild the source list, keeping the current selections by key.
    fn rebuild_select_sources(&mut self) {
        let old: Vec<(SourceKey, bool)> = self
            .sources
            .iter()
            .zip(self.selected.iter())
            .filter(|(s, _)| s.available)
            .map(|(s, sel)| (s.key, *sel))
            .collect();
        let sources = build_sources(&self.containers);
        let locked = self.image_locked;
        let selected = sources
            .iter()
            .map(|s| {
                let selectable = s.available && !(s.key == SourceKey::Image && locked);
                match old.iter().find(|(key, _)| *key == s.key) {
                    Some((_, was_selected)) => *was_selected && selectable,
                    None => selectable,
                }
            })
            .collect();
        self.sources = sources;
        self.selected = selected;
    }

    /// List distrobox containers and their package managers in the background.
    pub(crate) fn load_containers(&mut self, cx: &mut Context<Self>) {
        let (tx, rx) = mpsc::channel();
        thread::spawn(move || {
            let _ = tx.send(distrobox_containers());
        });
        cx.spawn(async move |this, cx| {
            let mut result: Option<Vec<Container>> = None;
            while result.is_none() {
                match rx.try_recv() {
                    Ok(list) => result = Some(list),
                    Err(TryRecvError::Empty) => {
                        cx.background_executor()
                            .timer(Duration::from_millis(100))
                            .await;
                    }
                    Err(TryRecvError::Disconnected) => result = Some(Vec::new()),
                }
            }
            let containers = result.unwrap();
            let _ = this.update(cx, |view, cx| {
                let changed = view.containers.len() != containers.len()
                    || view
                        .containers
                        .iter()
                        .zip(containers.iter())
                        .any(|(a, b)| a.name != b.name || a.pm != b.pm || a.status != b.status);
                view.containers = containers;
                if changed && matches!(view.screen, Screen::Select) {
                    view.rebuild_select_sources();
                }
                cx.notify();
            });
        })
        .detach();
    }

    fn close_select(&mut self, cx: &mut Context<Self>) {
        self.screen = Screen::Main;
        cx.notify();
    }

    fn close_popup(&mut self, cx: &mut Context<Self>) {
        if matches!(self.screen, Screen::ImageStaged | Screen::ImageLatest) {
            self.screen = Screen::Main;
            cx.notify();
        }
    }

    fn open_settings(&mut self, cx: &mut Context<Self>) {
        if !self.settings_loaded {
            let settings = crate::settings::load_settings();
            self.settings_auto_updates = settings.auto_updates;
            self.settings_auto_check = settings.auto_check;
            self.settings_stable = settings.stable;
            self.settings_orig_auto_updates = settings.auto_updates;
            self.settings_orig_auto_check = settings.auto_check;
            self.settings_orig_stable = settings.stable;
            self.settings_loaded = true;
        }
        self.settings_dirty = false;
        self.screen = Screen::Settings;
        cx.notify();
    }

    pub(crate) fn load_settings(&mut self, cx: &mut Context<Self>) {
        let settings = crate::settings::load_settings();
        self.settings_auto_updates = settings.auto_updates;
        self.settings_auto_check = settings.auto_check;
        self.settings_stable = settings.stable;
        self.settings_orig_auto_updates = settings.auto_updates;
        self.settings_orig_auto_check = settings.auto_check;
        self.settings_orig_stable = settings.stable;
        self.settings_loaded = true;
        cx.notify();
    }

    fn close_settings(&mut self, cx: &mut Context<Self>) {
        self.screen = Screen::Main;
        cx.notify();
    }

    fn toggle_auto_updates(&mut self, cx: &mut Context<Self>) {
        self.settings_auto_updates = !self.settings_auto_updates;
        self.settings_dirty = true;
        cx.notify();
    }

    fn toggle_auto_check(&mut self, cx: &mut Context<Self>) {
        self.settings_auto_check = !self.settings_auto_check;
        self.settings_dirty = true;
        cx.notify();
    }

    fn update_also(&mut self, cx: &mut Context<Self>) {
        self.open_select_locked("already downloaded · reboot to apply", cx);
    }

    fn update_others(&mut self, cx: &mut Context<Self>) {
        self.open_select_locked("already up to date", cx);
    }

    fn start_update(&mut self, cx: &mut Context<Self>) {
        if !matches!(self.status, RunStatus::Idle) {
            return;
        }
        let chosen: Vec<SourceKey> = self
            .sources
            .iter()
            .zip(self.selected.iter())
            .filter(|(s, sel)| **sel && self.source_selectable(s))
            .map(|(s, _)| s.key)
            .collect();
        if chosen.is_empty() {
            return;
        }

        let sources = self.sources.clone();
        self.run_in_terminal(cx, move |ctrl, tx| {
            run_update(chosen, sources, ctrl, tx);
        });
    }

    /// Open the terminal window inside the updater and run a job in it.
    fn run_in_terminal<F>(&mut self, cx: &mut Context<Self>, worker: F)
    where
        F: FnOnce(Arc<RunControl>, mpsc::Sender<RunEvent>) + Send + 'static,
    {
        if !matches!(self.status, RunStatus::Idle) {
            return;
        }
        let ctrl = self.ctrl.clone();
        ctrl.cancel.store(false, Ordering::SeqCst);
        *ctrl.pgid.lock().unwrap() = None;

        self.status = RunStatus::Running;
        self.output.clear();
        self.last_result = None;
        self.reboot_needed = false;
        self.reboot_prompt = false;
        self.screen = Screen::Terminal;
        self.scroll = ScrollHandle::new();
        cx.notify();

        let (tx, rx) = mpsc::channel();
        thread::spawn(move || worker(ctrl, tx));

        cx.spawn(async move |this, cx| {
            let mut done = false;
            while !done {
                loop {
                    match rx.try_recv() {
                        Ok(RunEvent::Line(line)) => {
                            let _ = this.update(cx, |view, cx| {
                                view.output.push(line);
                                view.scroll.scroll_to_bottom();
                                cx.notify();
                            });
                        }
                        Ok(RunEvent::Progress(line)) => {
                            let _ = this.update(cx, |view, cx| {
                                if let Some(last) = view.output.last_mut() {
                                    *last = line;
                                } else {
                                    view.output.push(line);
                                }
                                view.scroll.scroll_to_bottom();
                                cx.notify();
                            });
                        }
                        Ok(RunEvent::Done {
                            cancelled,
                            failed,
                            image_updated,
                        }) => {
                            let _ = this.update(cx, |view, cx| {
                                view.handle_done(cancelled, failed, image_updated);
                                view.scroll.scroll_to_bottom();
                                cx.notify();
                            });
                            done = true;
                            break;
                        }
                        Err(TryRecvError::Empty) => break,
                        Err(TryRecvError::Disconnected) => {
                            let _ = this.update(cx, |view, cx| {
                                view.handle_done(true, Vec::new(), false);
                                view.scroll.scroll_to_bottom();
                                cx.notify();
                            });
                            done = true;
                            break;
                        }
                    }
                }
                if !done {
                    cx.background_executor()
                        .timer(Duration::from_millis(50))
                        .await;
                }
            }
        })
        .detach();
    }

    /// Apply the settings. Toggles are applied silently. A version change
    /// opens the terminal window with the switch logs.
    fn apply_settings(&mut self, cx: &mut Context<Self>) {
        if !matches!(self.status, RunStatus::Idle) {
            return;
        }
        let auto_updates = if self.settings_auto_updates != self.settings_orig_auto_updates {
            Some(self.settings_auto_updates)
        } else {
            None
        };
        let auto_check = if self.settings_auto_check != self.settings_orig_auto_check {
            Some(self.settings_auto_check)
        } else {
            None
        };
        let version = if self.settings_stable != self.settings_orig_stable {
            Some(self.settings_stable)
        } else {
            None
        };
        let new_settings = crate::settings::Settings {
            auto_updates: self.settings_auto_updates,
            auto_check: self.settings_auto_check,
            stable: self.settings_stable,
        };
        let save_error = crate::settings::save_settings(&new_settings).err();
        self.settings_orig_auto_updates = self.settings_auto_updates;
        self.settings_orig_auto_check = self.settings_auto_check;
        self.settings_orig_stable = self.settings_stable;
        self.settings_dirty = false;
        if version.is_some() {
            // Show the releases of the newly selected channel.
            self.load_releases(cx);
        }
        cx.notify();

        if auto_updates.is_none() && auto_check.is_none() && version.is_none() {
            return;
        }

        if let Some(stable) = version {
            self.run_in_terminal(cx, move |ctrl, tx| {
                if let Some(err) = save_error {
                    let _ = tx.send(RunEvent::Line(format!(
                        "  ✗ Could not save settings: {err}"
                    )));
                }
                if let Some(enabled) = auto_updates {
                    if let Err(err) = crate::settings::apply_auto_updates(enabled) {
                        let _ = tx.send(RunEvent::Line(format!("  ✗ {err}")));
                    }
                }
                if let Some(enabled) = auto_check {
                    if let Err(err) = crate::settings::apply_auto_check(enabled) {
                        let _ = tx.send(RunEvent::Line(format!("  ✗ {err}")));
                    }
                }
                crate::runner::run_switch(stable, ctrl, tx);
            });
        } else {
            let (tx, rx) = mpsc::channel();
            thread::spawn(move || {
                let mut errors = Vec::new();
                if let Some(err) = save_error {
                    errors.push(format!("Could not save settings: {err}"));
                }
                if let Some(enabled) = auto_updates {
                    if let Err(err) = crate::settings::apply_auto_updates(enabled) {
                        errors.push(err);
                    }
                }
                if let Some(enabled) = auto_check {
                    if let Err(err) = crate::settings::apply_auto_check(enabled) {
                        errors.push(err);
                    }
                }
                let _ = tx.send(errors);
            });
            cx.spawn(async move |this, cx| {
                let mut result: Option<Vec<String>> = None;
                while result.is_none() {
                    match rx.try_recv() {
                        Ok(errors) => result = Some(errors),
                        Err(TryRecvError::Empty) => {
                            cx.background_executor()
                                .timer(Duration::from_millis(50))
                                .await;
                        }
                        Err(TryRecvError::Disconnected) => {
                            result = Some(vec!["Could not apply the settings.".to_string()]);
                        }
                    }
                }
                let errors = result.unwrap();
                let _ = this.update(cx, |view, cx| {
                    if errors.is_empty() {
                        view.last_result = Some("Settings applied.".into());
                    } else {
                        view.last_result =
                            Some(format!("Could not apply settings: {}", errors.join(", ")));
                    }
                    cx.notify();
                });
            })
            .detach();
        }
    }

    fn handle_done(&mut self, cancelled: bool, failed: Vec<String>, image_updated: bool) {
        if cancelled {
            self.status = RunStatus::Cancelled;
            self.last_result = Some("Update canceled.".into());
            self.reboot_needed = false;
        } else if failed.is_empty() {
            self.status = RunStatus::Finished;
            self.last_result = Some("All selected sources are up to date.".into());
            self.reboot_needed = image_updated;
        } else {
            self.status = RunStatus::Finished;
            self.last_result = Some(format!("Finished with errors: {}", failed.join(", ")));
            self.reboot_needed = image_updated;
        }
    }

    fn cancel_update(&mut self, cx: &mut Context<Self>) {
        if !matches!(self.status, RunStatus::Running) {
            return;
        }
        // The worker thread sees this flag within ~30 ms, kills the running
        // command, prints "Update canceled." and reports Done.
        self.ctrl.cancel.store(true, Ordering::SeqCst);
        cx.notify();
    }

    fn finish_update(&mut self, cx: &mut Context<Self>) {
        if matches!(self.status, RunStatus::Running) {
            return;
        }
        self.screen = Screen::Main;
        self.status = RunStatus::Idle;
        self.reboot_prompt = self.reboot_needed;
        cx.notify();
    }

    pub(crate) fn load_releases(&mut self, cx: &mut Context<Self>) {
        self.releases = ReleasesState::Loading;
        self.expanded_release = None;
        cx.notify();
        let stable = self.settings_stable;
        let (tx, rx) = mpsc::channel();
        thread::spawn(move || {
            let _ = tx.send(fetch_releases(stable));
        });
        cx.spawn(async move |this, cx| {
            let mut result: Option<Result<Vec<crate::releases::Release>, String>> = None;
            while result.is_none() {
                match rx.try_recv() {
                    Ok(r) => result = Some(r),
                    Err(TryRecvError::Empty) => {
                        cx.background_executor()
                            .timer(Duration::from_millis(50))
                            .await;
                    }
                    Err(TryRecvError::Disconnected) => {
                        result = Some(Err("Could not load releases from GitHub.".to_string()));
                    }
                }
            }
            let state = match result.unwrap() {
                Ok(list) => ReleasesState::Loaded(list),
                Err(err) => ReleasesState::Failed(err),
            };
            let _ = this.update(cx, |view, cx| {
                view.releases = state;
                cx.notify();
            });
        })
        .detach();
    }

    /// Follow Mandara's generated GTK colors and update the UI when they change.
    pub(crate) fn watch_theme(&mut self, cx: &mut Context<Self>) {
        refresh_theme();
        cx.spawn(async move |this, cx| {
            let mut current = t();
            loop {
                cx.background_executor()
                    .timer(Duration::from_secs(2))
                    .await;
                let next = read_mandara_theme().unwrap_or_else(Theme::default_palette);
                if next != current {
                    current = next;
                    crate::theme::set_theme(next);
                    let _ = this.update(cx, |_view, cx| cx.notify());
                }
            }
        })
        .detach();
    }

    fn dismiss_reboot_prompt(&mut self, cx: &mut Context<Self>) {
        self.reboot_prompt = false;
        cx.notify();
    }

    fn reboot_now(&mut self, cx: &mut Context<Self>) {
        let mut cmd = Command::new("systemctl");
        cmd.arg("reboot");
        if let Err(err) = cmd.spawn() {
            self.last_result = Some(format!("Could not reboot: {err}"));
        } else {
            self.last_result = Some("Reboot requested.".into());
        }
        self.reboot_prompt = false;
        self.screen = Screen::Main;
        cx.notify();
    }
}

impl Drop for AppView {
    fn drop(&mut self) {
        self.ctrl.cancel.store(true, Ordering::SeqCst);
        if let Some(pid) = *self.ctrl.pgid.lock().unwrap() {
            kill_group(pid, libc::SIGKILL);
        }
    }
}

// ---------------------------------------------------------------------------
// Rendering
// ---------------------------------------------------------------------------

impl AppView {
    fn render_main(&self, scale: f32, cx: &mut Context<Self>) -> Div {
        let busy = !matches!(self.status, RunStatus::Idle);
        let mut root = div()
            .size_full()
            .flex()
            .flex_col()
            .items_center()
            .gap_4()
            .px_6()
            .pt_6()
            .pb_4()
            .bg(rgba(t().bg))
            .text_color(rgba(t().text))
            .child(
                div()
                    .w_full()
                    .max_w(px(680.0))
                    .flex()
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap_5()
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .items_center()
                            .gap_5()
                            .child(img(rendered_image(AppImage::Icon, 92.0, scale)).size(px(92.0)))
                            .child(
                                div()
                                    .flex()
                                    .flex_col()
                                    .gap_1()
                                    .child(
                                        div()
                                            .text_3xl()
                                            .font_weight(FontWeight::BOLD)
                                            .child("Alyss Updater"),
                                    )
                                    .child(
                                        div()
                                            .text_sm()
                                            .text_color(rgba(t().dim))
                                            .child("Update all of your system in a second."),
                                    ),
                            ),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .items_center()
                            .gap_2()
                            .child(button(
                                "update-button",
                                "Check Updates",
                                ButtonKind::Primary,
                                !busy && !self.checking,
                                cx.listener(|this, _ev, _window, cx| this.check_updates(cx)),
                            ))
                            .child(
                                div()
                                    .id("settings-button")
                                    .size(px(40.0))
                                    .flex()
                                    .items_center()
                                    .justify_center()
                                    .rounded_xl()
                                    .border_1()
                                    .border_color(rgba(t().border))
                                    .bg(rgba(t().panel))
                                    .cursor_pointer()
                                    .hover(|s| s.bg(rgba(t().panel_hover)))
                                    .on_click(cx.listener(|this, _ev, _window, cx| this.open_settings(cx)))
                                    .child(img(rendered_image(AppImage::Settings, 20.0, scale)).size(px(20.0))),
                            ),
                    ),
            );

        if self.checking {
            root = root.child(
                div()
                    .mt_2()
                    .text_sm()
                    .text_color(rgba(t().dim))
                    .child("Checking for updates…"),
            );
        }

        if let Some(result) = self.last_result.clone() {
            let color = if result.starts_with("Finished with errors")
                || result.starts_with("Could not")
            {
                t().red
            } else {
                t().dim
            };
            root = root.child(div().mt_2().text_sm().text_color(rgb(color)).child(result));
        }

        if self.reboot_prompt {
            root = root.child(
                div()
                    .mt_3()
                    .flex()
                    .flex_row()
                    .items_center()
                    .gap_3()
                    .p_3()
                    .rounded_xl()
                    .border_1()
                    .border_color(rgba(t().yellow_border))
                    .bg(rgba(t().yellow_bg))
                    .child(
                        div()
                            .text_sm()
                            .text_color(rgba(t().yellow))
                            .child("A reboot is recommended to use the new system image."),
                    )
                    .child(button(
                        "reboot-later",
                        "Later",
                        ButtonKind::Secondary,
                        true,
                        cx.listener(|this, _ev, _window, cx| this.dismiss_reboot_prompt(cx)),
                    ))
                    .child(button(
                        "reboot-now",
                        "Reboot now",
                        ButtonKind::Primary,
                        true,
                        cx.listener(|this, _ev, _window, cx| this.reboot_now(cx)),
                    )),
            );
        }

        let mut releases_list = div()
            .id("releases-list")
            .w_full()
            .max_w(px(680.0))
            .flex_1()
            .min_h_0()
            .flex()
            .flex_col()
            .gap_2()
            .overflow_y_scroll()
            .track_scroll(&self.releases_scroll.clone());

        match &self.releases {
            ReleasesState::Loading => {
                releases_list = releases_list.child(
                    div()
                        .text_sm()
                        .text_color(rgba(t().dim))
                        .child("Loading releases…"),
                );
            }
            ReleasesState::Failed(err) => {
                releases_list = releases_list.child(
                    div().text_sm().text_color(rgba(t().dim)).child(err.clone()),
                );
            }
            ReleasesState::Loaded(list) => {
                if list.is_empty() {
                    releases_list = releases_list.child(
                        div()
                            .text_sm()
                            .text_color(rgba(t().dim))
                            .child("No releases found."),
                    );
                }
                for (index, release) in list.iter().enumerate() {
                    let expanded = self.expanded_release == Some(index);
                    let title = if release.name.is_empty() {
                        release.tag.clone()
                    } else {
                        release.name.clone()
                    };
                    let mut card = div()
                        .id(("release-card", index))
                        .flex()
                        .flex_col()
                        .rounded_xl()
                        .border_1()
                        .border_color(rgba(if expanded { t().border_strong } else { t().border }))
                        .bg(rgba(if expanded { t().panel_hover } else { t().panel }))
                        .cursor_pointer()
                        .hover(|s| s.bg(rgba(t().panel_hover)))
                        .on_click(cx.listener(move |this, _ev, _window, cx| {
                            this.expanded_release = if this.expanded_release == Some(index) {
                                None
                            } else {
                                Some(index)
                            };
                            cx.notify();
                        }))
                        .child(
                            div()
                                .flex()
                                .flex_row()
                                .items_center()
                                .gap_3()
                                .px(px(14.0))
                                .py(px(10.0))
                                .child(
                                    div()
                                        .flex_1()
                                        .min_w_0()
                                        .text_sm()
                                        .font_weight(FontWeight::BOLD)
                                        .child(title),
                                )
                                .child(
                                    div()
                                        .text_xs()
                                        .text_color(rgba(t().dim))
                                        .child(release.date.clone()),
                                )
                                .child(
                                    div()
                                        .text_xs()
                                        .text_color(rgba(t().dim))
                                        .child(if expanded { "▾" } else { "▸" }),
                                ),
                        );
                    if expanded {
                        let mut details = div()
                            .flex()
                            .flex_col()
                            .gap_1()
                            .px(px(14.0))
                            .pb(px(12.0))
                            .pt(px(2.0));
                        if !release.tag.is_empty() && release.tag != release.name {
                            details = details.child(
                                div()
                                    .text_xs()
                                    .text_color(rgba(t().accent_hover))
                                    .child(release.tag.clone()),
                            );
                        }
                        for line in release.body.lines() {
                            let text = if line.trim().is_empty() {
                                " ".to_string()
                            } else {
                                line.trim_end().to_string()
                            };
                            details = details
                                .child(div().text_sm().text_color(rgba(t().dim)).child(text));
                        }
                        card = card.child(details);
                    }
                    releases_list = releases_list.child(card);
                }
            }
        }

        let root = root
            .child(
                div()
                    .w_full()
                    .max_w(px(680.0))
                    .flex()
                    .flex_row()
                    .items_center()
                    .gap_2()
                    .child(
                        div()
                            .text_base()
                            .font_weight(FontWeight::BOLD)
                            .child("Releases"),
                    ),
            )
            .child(releases_list);

        root
    }

    fn render_select(&mut self, scale: f32, cx: &mut Context<Self>) -> Div {
        let available_count = self.sources.iter().filter(|s| s.available).count();
        let selected_count = self
            .sources
            .iter()
            .zip(self.selected.iter())
            .filter(|(s, sel)| s.available && **sel)
            .count();

        let scroll = self.select_scroll.clone();
        let mut list = div().flex().flex_col().gap_2().w_full();

        for index in 0..self.sources.len() {
            let source = self.sources[index].clone();
            let selectable = source.available && !(source.key == SourceKey::Image && self.image_locked);
            let is_selected = self.selected[index] && selectable;

            let checkbox = if selectable && is_selected {
                div()
                    .size(px(22.0))
                    .flex()
                    .items_center()
                    .justify_center()
                    .rounded_xl()
                    .border_1()
                    .border_color(rgba(t().accent))
                    .bg(rgba(t().accent))
                    .text_color(rgba(t().accent_fg))
                    .text_sm()
                    .child("✓")
            } else {
                div()
                    .size(px(22.0))
                    .rounded_xl()
                    .border_1()
                    .border_color(rgba(if selectable { t().border_strong } else { t().border }))
                    .bg(rgba(t().check_off))
            };

            let name_color = if selectable { t().text } else { t().dim };
            let desc_color = if selectable { t().dim } else { t().dim_faint };

            let mut card = div()
                .id(("source-card", index))
                .flex()
                .flex_row()
                .items_center()
                .gap_3()
                .p_3()
                .rounded_xl()
                .border_1()
                .border_color(rgba(t().border))
                .bg(rgba(t().panel))
                .child(checkbox)
                .child(
                    div()
                        .flex()
                        .flex_col()
                        .flex_1()
                        .min_w_0()
                        .gap_1()
                        .child(
                            div()
                                .text_base()
                                .font_weight(FontWeight::BOLD)
                                .text_color(rgba(name_color))
                                .child(source.name.clone()),
                        )
                        .child(
                            div()
                                .text_sm()
                                .text_color(rgba(desc_color))
                                .child(source.desc.clone()),
                        ),
                );

            // Show the status when the source is not available or is locked.
            let status_text = if !source.available {
                Some(source.status.clone())
            } else if source.key == SourceKey::Image && self.image_locked {
                Some(self.image_lock_status.clone())
            } else {
                None
            };
            if let Some(text) = status_text {
                card = card.child(
                    div()
                        .text_xs()
                        .text_color(rgba(t().dim))
                        .child(text),
                );
            }

            let card = if selectable {
                card.cursor_pointer()
                    .hover(|s| s.bg(rgba(t().panel_hover)))
                    .on_click(cx.listener(move |this, _ev, _window, cx| {
                        this.selected[index] = !this.selected[index];
                        cx.notify();
                    }))
            } else {
                card
            };

            list = list.child(card);
        }

        div()
            .w(px(580.0))
            .max_w_full()
            .flex()
            .flex_col()
            .gap_4()
            .p_6()
            .text_color(rgba(t().text))
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .gap_3()
                    .child(img(rendered_image(AppImage::Icon, 40.0, scale)).size(px(40.0)))
                    .child(
                        div()
                            .flex()
                            .flex_col()
                            .gap_1()
                            .child(
                                div()
                                    .text_xl()
                                    .font_weight(FontWeight::BOLD)
                                    .child("Choose what to update"),
                            )
                            .child(
                                div()
                                    .text_sm()
                                    .text_color(rgba(t().dim))
                                    .child("Alyss Updater — select the sources to update."),
                            ),
                    ),
            )
            .child(
                div()
                    .id("select-list")
                    .w_full()
                    .max_h(px(400.0))
                    .flex()
                    .flex_col()
                    .overflow_y_scroll()
                    .track_scroll(&scroll)
                    .child(list),
            )
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap_3()
                    .child(
                        div()
                            .text_sm()
                            .text_color(rgba(t().dim))
                            .child(format!(
                                "{selected_count} of {available_count} available sources selected"
                            )),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .items_center()
                            .gap_3()
                            .child(button(
                                "selection-cancel",
                                "Cancel",
                                ButtonKind::Secondary,
                                true,
                                cx.listener(|this, _ev, _window, cx| this.close_select(cx)),
                            ))
                            .child(button(
                                "selection-start",
                                "Start the update",
                                ButtonKind::Primary,
                                selected_count > 0,
                                cx.listener(|this, _ev, _window, cx| this.start_update(cx)),
                            )),
                    ),
            )
    }

    fn render_image_staged(&self, scale: f32, cx: &mut Context<Self>) -> Div {
        div()
            .w(px(520.0))
            .max_w_full()
            .flex()
            .flex_col()
            .gap_4()
            .p_6()
            .text_color(rgba(t().text))
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .gap_3()
                    .child(img(rendered_image(AppImage::Icon, 40.0, scale)).size(px(40.0)))
                    .child(
                        div()
                            .text_xl()
                            .font_weight(FontWeight::BOLD)
                            .child("System image already downloaded"),
                    ),
            )
            .child(
                div()
                    .text_sm()
                    .text_color(rgba(t().dim))
                    .child("The new system image is already downloaded. Reboot to apply it."),
            )
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .gap_3()
                    .child(button(
                        "staged-close",
                        "Close",
                        ButtonKind::Secondary,
                        true,
                        cx.listener(|this, _ev, _window, cx| this.close_popup(cx)),
                    ))
                    .child(button(
                        "staged-reboot",
                        "Reboot now",
                        ButtonKind::Secondary,
                        true,
                        cx.listener(|this, _ev, _window, cx| this.reboot_now(cx)),
                    ))
                    .child(button(
                        "staged-update-also",
                        "Update Also…",
                        ButtonKind::Primary,
                        true,
                        cx.listener(|this, _ev, _window, cx| this.update_also(cx)),
                    )),
            )
    }

    fn render_image_latest(&self, scale: f32, cx: &mut Context<Self>) -> Div {
        div()
            .w(px(500.0))
            .max_w_full()
            .flex()
            .flex_col()
            .gap_4()
            .p_6()
            .text_color(rgba(t().text))
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .gap_3()
                    .child(img(rendered_image(AppImage::Icon, 40.0, scale)).size(px(40.0)))
                    .child(
                        div()
                            .text_xl()
                            .font_weight(FontWeight::BOLD)
                            .child("System image is up to date"),
                    ),
            )
            .child(
                div()
                    .text_sm()
                    .text_color(rgba(t().dim))
                    .child("The system image is already the latest. You can update the other sources."),
            )
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .gap_3()
                    .child(button(
                        "latest-close",
                        "Close",
                        ButtonKind::Secondary,
                        true,
                        cx.listener(|this, _ev, _window, cx| this.close_popup(cx)),
                    ))
                    .child(button(
                        "latest-update",
                        "Update…",
                        ButtonKind::Primary,
                        true,
                        cx.listener(|this, _ev, _window, cx| this.update_others(cx)),
                    )),
            )
    }

    fn render_terminal(&mut self, cx: &mut Context<Self>) -> Div {
        let status = self.status;
        let running = matches!(status, RunStatus::Running);
        let last_result = self.last_result.clone();

        let (title, title_color) = match status {
            RunStatus::Running => ("Updating…", t().accent),
            RunStatus::Cancelled => ("Update canceled", t().yellow),
            RunStatus::Finished => {
                if last_result
                    .as_deref()
                    .map(|r| r.starts_with("Finished with errors"))
                    .unwrap_or(false)
                {
                    ("Update finished with errors", t().red)
                } else {
                    ("Update finished", t().green)
                }
            }
            RunStatus::Idle => ("Update finished", t().dim),
        };

        let start_line = self.output.len().saturating_sub(2000);
        let lines: Vec<String> = self.output[start_line..]
            .iter()
            .map(|line| {
                if line.is_empty() {
                    " ".to_string()
                } else {
                    line.clone()
                }
            })
            .collect();

        let scroll = self.scroll.clone();

        div()
            .w(px(700.0))
            .h(px(460.0))
            .max_w_full()
            .max_h_full()
            .flex()
            .flex_col()
            .gap_4()
            .p_5()
            .text_color(rgba(t().text))
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .gap_2()
                    .child(div().size(px(10.0)).rounded_full().bg(rgba(title_color)))
                    .child(
                        div()
                            .text_lg()
                            .font_weight(FontWeight::BOLD)
                            .child(title),
                    ),
            )
            .child(
                div()
                    .id("terminal-output")
                    .flex()
                    .flex_col()
                    .gap_1()
                    .flex_1()
                    .min_h_0()
                    .w_full()
                    .overflow_y_scroll()
                    .track_scroll(&scroll)
                    .bg(rgba(t().term_bg))
                    .border_1()
                    .border_color(rgba(t().border))
                    .rounded_xl()
                    .p_3()
                    .font_family("monospace")
                    .text_sm()
                    .text_color(rgba(t().term_text))
                    .children(lines.into_iter().map(|line| div().child(line))),
            )
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .gap_3()
                    .child(button(
                        "terminal-cancel",
                        "Cancel Update",
                        ButtonKind::Danger,
                        running,
                        cx.listener(|this, _ev, _window, cx| this.cancel_update(cx)),
                    ))
                    .child(button(
                        "terminal-finish",
                        "Finish",
                        ButtonKind::Primary,
                        !running,
                        cx.listener(|this, _ev, _window, cx| this.finish_update(cx)),
                    )),
            )
    }
}

impl AppView {
    fn render_settings(&self, scale: f32, cx: &mut Context<Self>) -> Div {
        let auto_updates = self.settings_auto_updates;
        let auto_check = self.settings_auto_check;
        let stable_selected = self.settings_stable;
        let dirty = self.settings_dirty;

        let toggle = |id: &'static str, enabled: bool, on_click: Box<dyn Fn(&gpui::ClickEvent, &mut Window, &mut gpui::App) + 'static>| -> Stateful<Div> {
            let track = div()
                .id(id)
                .w(px(44.0))
                .h(px(24.0))
                .rounded_full()
                .bg(rgba(if enabled { t().accent } else { t().border }))
                .cursor_pointer()
                .px(px(3.0))
                .flex()
                .items_center();
            let track = if enabled { track.justify_end() } else { track.justify_start() };
            track
                .on_click(on_click)
                .child(
                    div()
                        .size(px(18.0))
                        .rounded_full()
                        .bg(rgba(t().accent_fg)),
                )
        };

        div()
            .w(px(420.0))
            .max_w_full()
            .flex()
            .flex_col()
            .gap_4()
            .p_6()
            .text_color(rgba(t().text))
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .gap_3()
                    .child(img(rendered_image(AppImage::Settings, 32.0, scale)).size(px(32.0)))
                    .child(
                        div()
                            .text_xl()
                            .font_weight(FontWeight::BOLD)
                            .child("Settings"),
                    ),
            )
            .child(
                div()
                    .flex()
                    .flex_col()
                    .gap_2()
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .items_center()
                            .justify_between()
                            .child(div().text_sm().child("Automatic Updates"))
                            .child(toggle(
                                "settings-auto-updates",
                                auto_updates,
                                Box::new(cx.listener(|this, _ev, _window, cx| this.toggle_auto_updates(cx))),
                            )),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .items_center()
                            .justify_between()
                            .child(div().text_sm().child("Automatic Check For Updates"))
                            .child(toggle(
                                "settings-auto-check",
                                auto_check,
                                Box::new(cx.listener(|this, _ev, _window, cx| this.toggle_auto_check(cx))),
                            )),
                    ),
            )
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .justify_between()
                    .gap_3()
                    .child(
                        div()
                            .text_sm()
                            .text_color(rgba(t().text))
                            .child("Alyss Version"),
                    )
                    .child(
                        div()
                            .flex()
                            .flex_row()
                            .gap_1()
                            .p_1()
                            .rounded_xl()
                            .border_1()
                            .border_color(rgba(t().border))
                            .bg(rgba(t().panel))
                            .child(
                                button(
                                    "settings-stable",
                                    "Stable",
                                    if stable_selected { ButtonKind::Primary } else { ButtonKind::Secondary },
                                    true,
                                                                            cx.listener(|this, _ev, _window, cx| {
                                        this.settings_stable = true;
                                        this.settings_dirty = true;
                                        cx.notify();
                                    }),
                                )
                                .px(px(10.0))
                                .py(px(6.0))
                                .text_xs(),
                            )
                            .child(
                                button(
                                    "settings-unstable",
                                    "Unstable",
                                    if stable_selected { ButtonKind::Secondary } else { ButtonKind::Primary },
                                    true,
                                                                            cx.listener(|this, _ev, _window, cx| {
                                        this.settings_stable = false;
                                        this.settings_dirty = true;
                                        cx.notify();
                                    }),
                                )
                                .px(px(10.0))
                                .py(px(6.0))
                                .text_xs(),
                            ),
                    ),
            )
            .child(
                div()
                    .flex()
                    .flex_row()
                    .items_center()
                    .justify_end()
                    .gap_2()
                    .child(
                        button(
                            "settings-apply",
                            "Apply",
                            ButtonKind::Primary,
                            dirty,
                            cx.listener(|this, _ev, _window, cx| this.apply_settings(cx)),
                        )
                        .flex()
                        .flex_row()
                        .items_center()
                        .gap_2()
                        .px(px(12.0))
                        .py(px(6.0))
                        .child(img(rendered_image(AppImage::Apply, 16.0, scale)).size(px(16.0))),
                    )
                    .child(
                        div()
                            .id("settings-close")
                            .flex()
                            .flex_row()
                            .items_center()
                            .gap_2()
                            .px(px(12.0))
                            .py(px(6.0))
                            .rounded_xl()
                            .border_1()
                            .border_color(rgba(t().border))
                            .bg(rgba(t().panel))
                            .cursor_pointer()
                            .hover(|s| s.bg(rgba(t().panel_hover)))
                            .on_click(cx.listener(|this, _ev, _window, cx| this.close_settings(cx)))
                            .child(img(rendered_image(AppImage::Close, 16.0, scale)).size(px(16.0)))
                            .child(div().text_sm().child("Close")),
                    ),
            )
    }
}

impl Render for AppView {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let scale = window.scale_factor();
        let base = self.render_main(scale, cx);
        match self.screen {
            Screen::Main => base,
            Screen::Settings => base.child(overlay(self.render_settings(scale, cx))),
            Screen::ImageStaged => base.child(overlay(self.render_image_staged(scale, cx))),
            Screen::ImageLatest => base.child(overlay(self.render_image_latest(scale, cx))),
            Screen::Select => base.child(overlay(self.render_select(scale, cx))),
            Screen::Terminal => base.child(overlay(self.render_terminal(cx))),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use gpui::{Bounds, Modifiers, WindowBounds, WindowOptions, point, size};

    async fn open_terminal_window(
        cx: &mut gpui::TestAppContext,
        status: RunStatus,
    ) -> (gpui::VisualTestContext, gpui::Entity<AppView>, f32, f32) {
        let window = cx
            .update(|cx| {
                let bounds = Bounds::centered(None, size(px(760.0), px(560.0)), cx);
                cx.open_window(
                    WindowOptions {
                        window_bounds: Some(WindowBounds::Windowed(bounds)),
                        ..Default::default()
                    },
                    move |_w, cx| {
                        cx.new(move |_| {
                            let mut v = AppView::new();
                            v.screen = Screen::Terminal;
                            v.status = status;
                            v.output = vec!["$ brew upgrade".into(), "Already up-to-date.".into()];
                            v
                        })
                    },
                )
            })
            .await
            .unwrap();
        let mut vcx = gpui::VisualTestContext::from_window(window.into(), cx);
        let view = window.root(&mut vcx).unwrap();
        let bounds = vcx
            .update_window(window.into(), |_, window, _| window.bounds())
            .unwrap();
        (vcx, view, bounds.size.width.as_f32(), bounds.size.height.as_f32())
    }

    #[gpui::test]
    async fn cancel_button_click_works(cx: &mut gpui::TestAppContext) {
        let (mut vcx, view, w, h) = open_terminal_window(cx, RunStatus::Running).await;
        // Card is 700x460 centered; buttons sit at the bottom right with 20px padding.
        let card_right = (w + 700.0) / 2.0;
        let card_bottom = (h + 460.0) / 2.0;
        let cancel_x = card_right - 20.0 - 85.0 - 12.0 - 70.0;
        let y = card_bottom - 20.0 - 19.0;
        vcx.simulate_click(gpui::point(px(cancel_x), px(y)), Modifiers::none());
        let canceled = view.read_with(&vcx, |v, _| v.ctrl.cancel.load(Ordering::SeqCst));
        assert!(canceled, "Cancel Update click did not set the cancel flag (window {w}x{h})");
    }

    #[gpui::test]
    async fn finish_button_click_works(cx: &mut gpui::TestAppContext) {
        let (mut vcx, view, w, h) = open_terminal_window(cx, RunStatus::Finished).await;
        let card_right = (w + 700.0) / 2.0;
        let card_bottom = (h + 460.0) / 2.0;
        let finish_x = card_right - 20.0 - 42.0;
        let y = card_bottom - 20.0 - 19.0;
        vcx.simulate_click(point(px(finish_x), px(y)), Modifiers::none());
        let (screen, status) = view.read_with(&vcx, |v, _| (v.screen, v.status));
        assert!(
            matches!(screen, Screen::Main) && matches!(status, RunStatus::Idle),
            "Finish click did not close the terminal (window {w}x{h}, screen {screen:?}, status {status:?})"
        );
    }
}
