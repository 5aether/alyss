use std::fs::File;
use std::os::fd::{AsRawFd, FromRawFd};
use std::os::unix::process::CommandExt;
use std::process::{Command, ExitStatus, Stdio};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, RecvTimeoutError, Sender, TryRecvError};
use std::thread;
use std::time::{Duration, Instant};

use crate::sources::{Source, SourceKey, container_update_command, which};

pub(crate) struct RunControl {
    pub(crate) cancel: AtomicBool,
    pub(crate) pgid: Mutex<Option<i32>>,
}

pub(crate) fn kill_group(pid: i32, signal: i32) {
    unsafe {
        libc::kill(-pid, signal);
    }
}

pub(crate) fn rooted(argv: &[&str]) -> Vec<String> {
    let mut out = Vec::new();
    if unsafe { libc::geteuid() } != 0 {
        if which("pkexec").is_some() {
            out.push("pkexec".to_string());
        } else {
            // No graphical askpass: fail at once instead of hanging.
            out.push("sudo".to_string());
            out.push("-n".to_string());
        }
    }
    out.extend(argv.iter().map(|s| s.to_string()));
    out
}

pub(crate) struct PlannedStep {
    pub(crate) argv: Vec<String>,
    pub(crate) env: Vec<(&'static str, &'static str)>,
}

pub(crate) fn plan_steps(source: &Source) -> Vec<PlannedStep> {
    match source.key {
        SourceKey::Image => vec![PlannedStep {
            argv: rooted(&["bootc", "upgrade"]),
            env: Vec::new(),
        }],
        SourceKey::Flatpak => vec![
            PlannedStep {
                argv: rooted(&["flatpak", "update", "--system", "-y"]),
                env: Vec::new(),
            },
            PlannedStep {
                argv: vec!["flatpak".into(), "update".into(), "-y".into()],
                env: Vec::new(),
            },
        ],
        SourceKey::Brew => {
            let brew = source.brew.clone().unwrap_or_else(|| "brew".to_string());
            let env = vec![
                ("HOMEBREW_NO_AUTO_UPDATE", "1"),
                ("HOMEBREW_NO_ENV_HINTS", "1"),
            ];
            vec![
                PlannedStep {
                    argv: vec![brew.clone(), "update".into()],
                    env: env.clone(),
                },
                PlannedStep {
                    argv: vec![brew, "upgrade".into()],
                    env,
                },
            ]
        }
        SourceKey::Container(_) => {
            let container = match &source.container {
                Some(container) => container,
                None => return Vec::new(),
            };
            let command = container_update_command(&container.pm);
            vec![PlannedStep {
                argv: vec![
                    "distrobox".into(),
                    "enter".into(),
                    "--no-tty".into(),
                    container.name.clone(),
                    "--".into(),
                    "sh".into(),
                    "-lc".into(),
                    command,
                ],
                env: Vec::new(),
            }]
        }
    }
}

pub(crate) enum RunEvent {
    Line(String),
    Progress(String),
    Done {
        cancelled: bool,
        failed: Vec<String>,
        image_updated: bool,
    },
}

enum StepOutcome {
    Success,
    Failed(String),
    Cancelled,
}

enum LineUpdate {
    Append(String),
    Replace(String),
}

fn emit_line(tx: &Sender<LineUpdate>, text: String, visible: &mut bool, finalize: bool) {
    let update = if *visible {
        LineUpdate::Replace(text)
    } else {
        LineUpdate::Append(text)
    };
    *visible = !finalize;
    let _ = tx.send(update);
}

/// Read the merged stdout/stderr of a command. Lines end with `\n`. A `\r`
/// (used by progress bars such as `bootc upgrade`) replaces the current line
/// in place, and a line without a newline is shown after a short pause.
fn read_stream(file: File, tx: Sender<LineUpdate>) {
    let fd = file.as_raw_fd();
    let mut buf = [0u8; 4096];
    let mut pending: Vec<u8> = Vec::new();
    let mut visible = false;
    loop {
        let mut pfd = libc::pollfd {
            fd,
            events: libc::POLLIN,
            revents: 0,
        };
        let ready = unsafe { libc::poll(&mut pfd, 1, 100) };
        if ready > 0 {
            let n = unsafe {
                libc::read(fd, buf.as_mut_ptr() as *mut libc::c_void, buf.len())
            };
            if n <= 0 {
                break;
            }
            let mut start = 0usize;
            for i in 0..n as usize {
                match buf[i] {
                    b'\n' => {
                        pending.extend_from_slice(&buf[start..i]);
                        start = i + 1;
                        if pending.is_empty() {
                            if !visible {
                                let _ = tx.send(LineUpdate::Append(String::new()));
                            }
                        } else {
                            let text = String::from_utf8_lossy(&pending).into_owned();
                            pending.clear();
                            emit_line(&tx, text, &mut visible, true);
                        }
                        visible = false;
                    }
                    b'\r' => {
                        pending.extend_from_slice(&buf[start..i]);
                        start = i + 1;
                        if !pending.is_empty() {
                            let text = String::from_utf8_lossy(&pending).into_owned();
                            pending.clear();
                            emit_line(&tx, text, &mut visible, false);
                        }
                    }
                    _ => {}
                }
            }
            pending.extend_from_slice(&buf[start..n as usize]);
        } else if ready == 0 {
            // Nothing new for a moment: show a line that has no newline yet.
            if !pending.is_empty() {
                let text = String::from_utf8_lossy(&pending).into_owned();
                pending.clear();
                emit_line(&tx, text, &mut visible, false);
            }
        } else {
            break;
        }
    }
    if !pending.is_empty() {
        let text = String::from_utf8_lossy(&pending).into_owned();
        emit_line(&tx, text, &mut visible, true);
    }
}

struct StepResult {
    outcome: StepOutcome,
    captured: String,
}

fn spawn_and_wait(step: &PlannedStep, ctrl: &RunControl, tx: &Sender<RunEvent>) -> StepResult {
    let mut cmd = Command::new(&step.argv[0]);
    cmd.args(&step.argv[1..])
        .envs(step.env.iter().map(|(k, v)| (*k, *v)))
        .stdin(Stdio::null());
    // Own process group, so Cancel can kill the command and its children.
    cmd.process_group(0);

    // One pipe for stdout and stderr, so progress updates stay in order.
    let mut fds = [0 as libc::c_int; 2];
    if unsafe { libc::pipe(fds.as_mut_ptr()) } != 0 {
        return StepResult {
            outcome: StepOutcome::Failed("could not create output pipe".into()),
            captured: String::new(),
        };
    }
    let (read_fd, write_fd) = (fds[0], fds[1]);
    let write_fd_err = unsafe { libc::dup(write_fd) };
    if write_fd_err < 0 {
        unsafe {
            libc::close(read_fd);
            libc::close(write_fd);
        }
        return StepResult {
            outcome: StepOutcome::Failed("could not create output pipe".into()),
            captured: String::new(),
        };
    }
    cmd.stdout(unsafe { Stdio::from_raw_fd(write_fd) });
    cmd.stderr(unsafe { Stdio::from_raw_fd(write_fd_err) });

    let mut child = match cmd.spawn() {
        Ok(child) => {
            drop(cmd);
            child
        }
        Err(err) => {
            drop(cmd);
            unsafe { libc::close(read_fd) };
            return StepResult {
                outcome: StepOutcome::Failed(format!("could not start command: {err}")),
                captured: String::new(),
            };
        }
    };
    let pid = child.id() as i32;
    *ctrl.pgid.lock().unwrap() = Some(pid);

    let (line_tx, line_rx) = mpsc::channel::<LineUpdate>();
    let read_file = unsafe { File::from_raw_fd(read_fd) };
    thread::spawn(move || read_stream(read_file, line_tx));

    let mut captured_lines: Vec<String> = Vec::new();
    let forward = |update: LineUpdate, captured_lines: &mut Vec<String>| match update {
        LineUpdate::Append(line) => {
            captured_lines.push(line.clone());
            let _ = tx.send(RunEvent::Line(line));
        }
        LineUpdate::Replace(line) => {
            if let Some(last) = captured_lines.last_mut() {
                *last = line.clone();
            } else {
                captured_lines.push(line.clone());
            }
            let _ = tx.send(RunEvent::Progress(line));
        }
    };

    let mut status: Option<ExitStatus> = None;
    let mut wait_error: Option<String> = None;
    let mut term_sent = false;
    let mut kill_sent = false;
    let mut term_time: Option<Instant> = None;

    loop {
        loop {
            match line_rx.try_recv() {
                Ok(update) => forward(update, &mut captured_lines),
                Err(TryRecvError::Empty) | Err(TryRecvError::Disconnected) => break,
            }
        }

        if status.is_none() && wait_error.is_none() {
            match child.try_wait() {
                Ok(Some(s)) => status = Some(s),
                Ok(None) => {}
                Err(err) => wait_error = Some(err.to_string()),
            }
        }

        if status.is_some() || wait_error.is_some() {
            // Give the readers a short moment to flush the last lines.
            let deadline = Instant::now() + Duration::from_millis(150);
            loop {
                match line_rx.recv_timeout(Duration::from_millis(20)) {
                    Ok(update) => forward(update, &mut captured_lines),
                    Err(RecvTimeoutError::Timeout) => {
                        if Instant::now() >= deadline {
                            break;
                        }
                    }
                    Err(RecvTimeoutError::Disconnected) => break,
                }
            }
            break;
        }

        if ctrl.cancel.load(Ordering::SeqCst) {
            if !term_sent {
                kill_group(pid, libc::SIGTERM);
                term_sent = true;
                term_time = Some(Instant::now());
            } else if !kill_sent
                && term_time
                    .map(|t| t.elapsed() >= Duration::from_secs(2))
                    .unwrap_or(false)
            {
                kill_group(pid, libc::SIGKILL);
                kill_sent = true;
            }
        }
        thread::sleep(Duration::from_millis(30));
    }

    // The reader thread ends on EOF. Do not join it: a background grandchild
    // can keep the pipe open and block the update forever.

    {
        let mut guard = ctrl.pgid.lock().unwrap();
        if *guard == Some(pid) {
            *guard = None;
        }
    }

    let outcome = if ctrl.cancel.load(Ordering::SeqCst) {
        StepOutcome::Cancelled
    } else if let Some(err) = wait_error {
        StepOutcome::Failed(format!("wait failed: {err}"))
    } else {
        match status {
            Some(s) if s.success() => StepOutcome::Success,
            Some(s) => StepOutcome::Failed(match s.code() {
                Some(code) => format!("exited with code {code}"),
                None => "was terminated by a signal".to_string(),
            }),
            None => StepOutcome::Failed("did not finish".to_string()),
        }
    };

    let captured = if captured_lines.is_empty() {
        String::new()
    } else {
        format!("{}\n", captured_lines.join("\n"))
    };
    StepResult { outcome, captured }
}

/// Returns true only when `bootc upgrade` clearly staged a new system image.
fn image_output_shows_update(output: &str) -> bool {
    let lower = output.to_lowercase();
    let no_change = [
        "no changes in",
        "no update available",
        "image specification is unchanged",
        "staged update present, not changed",
        "update already staged",
    ];
    if no_change.iter().any(|marker| lower.contains(marker)) {
        return false;
    }
    let changed = [
        "queued for next boot",
        "update available for",
        "staged deployment will now be applied",
    ];
    changed.iter().any(|marker| lower.contains(marker))
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum ImageCheck {
    /// A new image is already downloaded and waiting for a reboot.
    Staged,
    /// A newer image can be downloaded now.
    Available,
    /// The system image is already the latest.
    UpToDate,
}

/// Read `ostree admin status` output and tell if an image is staged.
fn staged_from_ostree_status(output: &str) -> bool {
    output.lines().any(|line| line.contains("(staged)"))
}

/// True when a new system image is downloaded but not applied yet.
fn staged_image_present() -> bool {
    if which("ostree").is_some() {
        if let Ok(out) = Command::new("ostree")
            .args(["admin", "status"])
            .stdin(Stdio::null())
            .output()
        {
            if out.status.success() {
                let text = String::from_utf8_lossy(&out.stdout);
                return staged_from_ostree_status(&text);
            }
        }
    }
    let argv = rooted(&["bootc", "status", "--format", "json"]);
    if let Ok(out) = Command::new(&argv[0])
        .args(&argv[1..])
        .stdin(Stdio::null())
        .output()
    {
        if out.status.success() {
            let text = String::from_utf8_lossy(&out.stdout);
            if let Ok(value) = serde_json::from_str::<serde_json::Value>(&text) {
                return value
                    .get("status")
                    .and_then(|s| s.get("staged"))
                    .map(|s| !s.is_null())
                    .unwrap_or(false);
            }
        }
    }
    false
}

/// Read the output of `bootc upgrade --check`.
fn classify_image_check(output: &str) -> ImageCheck {
    let lower = output.to_lowercase();
    let no_change = [
        "no changes in",
        "no update available",
        "image specification is unchanged",
        "already up to date",
    ];
    if no_change.iter().any(|marker| lower.contains(marker)) {
        return ImageCheck::UpToDate;
    }
    let changed = [
        "update available",
        "queued for next boot",
        "staged deployment will now be applied",
    ];
    if changed.iter().any(|marker| lower.contains(marker)) {
        return ImageCheck::Available;
    }
    ImageCheck::UpToDate
}

/// Check the state of the system image: staged, update available or latest.
pub(crate) fn check_image_update() -> Result<ImageCheck, String> {
    if staged_image_present() {
        return Ok(ImageCheck::Staged);
    }
    let argv = rooted(&["bootc", "upgrade", "--check"]);
    let out = Command::new(&argv[0])
        .args(&argv[1..])
        .stdin(Stdio::null())
        .output()
        .map_err(|e| format!("Could not check the system image: {e}"))?;
    let output = format!(
        "{}\n{}",
        String::from_utf8_lossy(&out.stdout),
        String::from_utf8_lossy(&out.stderr)
    );
    if !out.status.success() {
        if matches!(out.status.code(), Some(126) | Some(127)) {
            return Err("Could not check the system image: authentication was canceled.".into());
        }
        let detail = output
            .lines()
            .rev()
            .find(|line| !line.trim().is_empty())
            .map(|line| line.trim().to_string())
            .unwrap_or_else(|| "unknown error".to_string());
        return Err(format!("Could not check the system image: {detail}"));
    }
    Ok(classify_image_check(&output))
}

pub(crate) fn run_update(
    selected: Vec<SourceKey>,
    sources: Vec<Source>,
    ctrl: std::sync::Arc<RunControl>,
    tx: Sender<RunEvent>,
) {
    let chosen: Vec<Source> = sources
        .into_iter()
        .filter(|s| s.available && selected.contains(&s.key))
        .collect();

    let _ = tx.send(RunEvent::Line("Alyss Updater".into()));
    let _ = tx.send(RunEvent::Line(
        "Update all of your system in a second.".into(),
    ));
    let _ = tx.send(RunEvent::Line(String::new()));

    let mut failed: Vec<String> = Vec::new();
    let mut image_updated = false;
    let mut cancelled = false;

    for source in &chosen {
        if ctrl.cancel.load(Ordering::SeqCst) {
            cancelled = true;
            break;
        }
        let _ = tx.send(RunEvent::Line(format!(
            "▸ {} — {}",
            source.name, source.desc
        )));
        let mut errors = 0;
        let mut image_captured = String::new();
        for step in plan_steps(source) {
            if ctrl.cancel.load(Ordering::SeqCst) {
                cancelled = true;
                break;
            }
            let _ = tx.send(RunEvent::Line(format!("  $ {}", step.argv.join(" "))));
            let result = spawn_and_wait(&step, &ctrl, &tx);
            if source.key == SourceKey::Image {
                image_captured.push_str(&result.captured);
            }
            match result.outcome {
                StepOutcome::Success => {}
                StepOutcome::Failed(msg) => {
                    let _ = tx.send(RunEvent::Line(format!("  ✗ {msg}")));
                    errors += 1;
                }
                StepOutcome::Cancelled => {
                    cancelled = true;
                    break;
                }
            }
        }
        if cancelled || ctrl.cancel.load(Ordering::SeqCst) {
            cancelled = true;
            break;
        }
        if errors == 0 {
            let _ = tx.send(RunEvent::Line(format!("  ✓ {} updated", source.name)));
            if source.key == SourceKey::Image && image_output_shows_update(&image_captured) {
                image_updated = true;
            }
        } else {
            let _ = tx.send(RunEvent::Line(format!(
                "  ✗ {} finished with errors",
                source.name
            )));
            failed.push(source.name.to_string());
        }
        let _ = tx.send(RunEvent::Line(String::new()));
    }

    if cancelled {
        image_updated = false;
        let _ = tx.send(RunEvent::Line(String::new()));
        let _ = tx.send(RunEvent::Line("Update canceled.".into()));
    } else {
        if image_updated {
            let _ = tx.send(RunEvent::Line(
                "If a new system image was staged, reboot to use it.".into(),
            ));
            let _ = tx.send(RunEvent::Line(String::new()));
        }
        if failed.is_empty() {
            let _ = tx.send(RunEvent::Line(
                "All selected sources are up to date.".into(),
            ));
        } else {
            let _ = tx.send(RunEvent::Line(format!(
                "Finished with errors: {}",
                failed.join(", ")
            )));
        }
    }
    let _ = tx.send(RunEvent::Done {
        cancelled,
        failed,
        image_updated,
    });
}

/// Rebase the system to the stable or unstable image and stream the logs.
pub(crate) fn run_switch(
    stable: bool,
    ctrl: std::sync::Arc<RunControl>,
    tx: Sender<RunEvent>,
) {
    let argv = crate::settings::switch_command(stable);
    let target = if stable { "Stable" } else { "Unstable" };
    let _ = tx.send(RunEvent::Line("Alyss Updater".into()));
    let _ = tx.send(RunEvent::Line(format!("Switch to Alyss {target}")));
    let _ = tx.send(RunEvent::Line(String::new()));
    let _ = tx.send(RunEvent::Line(format!("  $ {}", argv.join(" "))));

    let step = PlannedStep {
        argv,
        env: Vec::new(),
    };
    let result = spawn_and_wait(&step, &ctrl, &tx);
    let cancelled = matches!(result.outcome, StepOutcome::Cancelled)
        || ctrl.cancel.load(Ordering::SeqCst);
    let mut failed = Vec::new();
    let mut image_updated = false;
    if cancelled {
        let _ = tx.send(RunEvent::Line(String::new()));
        let _ = tx.send(RunEvent::Line("Switch canceled.".into()));
    } else {
        match result.outcome {
            StepOutcome::Success => {
                image_updated = true;
                let _ = tx.send(RunEvent::Line("  ✓ Alyss switched".into()));
                let _ = tx.send(RunEvent::Line(String::new()));
                let _ = tx.send(RunEvent::Line(
                    "Reboot to boot into the new version.".into(),
                ));
            }
            StepOutcome::Failed(msg) => {
                let _ = tx.send(RunEvent::Line(format!("  ✗ {msg}")));
                failed.push(format!("Switch to {target}"));
                let _ = tx.send(RunEvent::Line(format!(
                    "Finished with errors: {}",
                    failed.join(", ")
                )));
            }
            StepOutcome::Cancelled => {}
        }
    }
    let _ = tx.send(RunEvent::Done {
        cancelled,
        failed,
        image_updated,
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;

    fn step(argv: &[&str]) -> PlannedStep {
        PlannedStep {
            argv: argv.iter().map(|s| s.to_string()).collect(),
            env: Vec::new(),
        }
    }

    #[test]
    fn step_finishes_and_captures_output() {
        let ctrl = RunControl {
            cancel: AtomicBool::new(false),
            pgid: Mutex::new(None),
        };
        let (tx, _rx) = mpsc::channel();
        let result = spawn_and_wait(
            &step(&["sh", "-c", "echo out; echo err >&2"]),
            &ctrl,
            &tx,
        );
        assert!(matches!(result.outcome, StepOutcome::Success));
        assert!(result.captured.contains("out"));
        assert!(result.captured.contains("err"));
    }

    #[test]
    fn cancel_stops_running_command() {
        let ctrl = Arc::new(RunControl {
            cancel: AtomicBool::new(false),
            pgid: Mutex::new(None),
        });
        let (tx, _rx) = mpsc::channel();
        let cancel = ctrl.clone();
        let handle = thread::spawn(move || {
            thread::sleep(Duration::from_millis(200));
            cancel.cancel.store(true, Ordering::SeqCst);
        });
        let started = Instant::now();
        let result = spawn_and_wait(&step(&["sh", "-c", "sleep 30"]), &ctrl, &tx);
        handle.join().unwrap();
        assert!(matches!(result.outcome, StepOutcome::Cancelled));
        assert!(started.elapsed() < Duration::from_secs(3));
    }

    #[test]
    fn progress_updates_replace_current_line() {
        let ctrl = RunControl {
            cancel: AtomicBool::new(false),
            pgid: Mutex::new(None),
        };
        let (tx, rx) = mpsc::channel();
        let result = spawn_and_wait(
            &step(&[
                "sh",
                "-c",
                "printf 'start\\n10%%\\r20%%\\r30%%\\ndone'",
            ]),
            &ctrl,
            &tx,
        );
        assert!(matches!(result.outcome, StepOutcome::Success));
        let mut lines: Vec<String> = Vec::new();
        while let Ok(event) = rx.try_recv() {
            match event {
                RunEvent::Line(line) => lines.push(line),
                RunEvent::Progress(line) => {
                    if let Some(last) = lines.last_mut() {
                        *last = line;
                    } else {
                        lines.push(line);
                    }
                }
                RunEvent::Done { .. } => {}
            }
        }
        assert_eq!(lines, vec!["start", "30%", "done"]);
        assert!(result.captured.contains("30%"));
        assert!(result.captured.contains("done"));
        assert!(!result.captured.contains("10%"));
    }

    #[test]
    fn image_check_classification() {
        assert_eq!(
            classify_image_check("No changes in: quay.io/alyss:latest"),
            ImageCheck::UpToDate
        );
        assert_eq!(
            classify_image_check("Update available for: quay.io/alyss:latest"),
            ImageCheck::Available
        );
        assert_eq!(
            classify_image_check("Queued for next boot: quay.io/alyss:latest"),
            ImageCheck::Available
        );
        assert!(staged_from_ostree_status(
            "  default abc.0 (staged)\n* default def.0"
        ));
        assert!(!staged_from_ostree_status("* default def.0"));
    }

    #[test]
    fn image_update_detection() {
        assert!(image_output_shows_update("Queued for next boot: quay.io/alyss:latest"));
        assert!(!image_output_shows_update("No changes in: quay.io/alyss:latest"));
        assert!(!image_output_shows_update("No update available."));
        assert!(!image_output_shows_update("Staged update present, not changed"));
    }
}
