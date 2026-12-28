use std::fs;
use std::path::PathBuf;
use std::process::{Command, Stdio};

use crate::runner::rooted;
use crate::sources::which;

const REPO: &str = "5aether/alyss";
const REGISTRY: &str = "ghcr.io/5aether";
const AUTO_TIMER: &str = "bootc-fetch-apply-updates.timer";
const AUTO_SERVICE: &str = "bootc-fetch-apply-updates.service";
const CHECK_TIMER: &str = "alyss-update-check.timer";

#[derive(Clone, Copy)]
pub(crate) struct Settings {
    pub(crate) auto_updates: bool,
    pub(crate) auto_check: bool,
    pub(crate) stable: bool,
}

fn run_ok(argv: &[String]) -> bool {
    Command::new(&argv[0])
        .args(&argv[1..])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

fn run_checked(argv: &[String]) -> Result<(), String> {
    let output = Command::new(&argv[0])
        .args(&argv[1..])
        .stdin(Stdio::null())
        .output()
        .map_err(|e| format!("could not run {}: {e}", argv[0]))?;
    if output.status.success() {
        return Ok(());
    }
    let detail = String::from_utf8_lossy(&output.stderr)
        .lines()
        .chain(String::from_utf8_lossy(&output.stdout).lines())
        .rev()
        .find(|line| !line.trim().is_empty())
        .map(|line| line.trim().to_string())
        .unwrap_or_else(|| format!("command failed: {}", argv.join(" ")));
    Err(detail)
}

fn rooted_owned(args: &[&str]) -> Vec<String> {
    rooted(args)
}

fn systemctl_user(args: &[&str]) -> Vec<String> {
    let mut out = vec!["systemctl".to_string(), "--user".to_string()];
    out.extend(args.iter().map(|s| s.to_string()));
    out
}

fn unit_enabled(owner: &str, unit: &str) -> Option<bool> {
    let output = Command::new("systemctl")
        .args([owner, "is-enabled", unit])
        .stdin(Stdio::null())
        .output()
        .ok()?;
    let text = String::from_utf8_lossy(&output.stdout);
    let state = text.trim();
    if state.is_empty() {
        return None;
    }
    Some(state == "enabled" || state == "enabled-runtime")
}

/// True when the running image has the NVIDIA driver.
pub(crate) fn is_nvidia() -> bool {
    if let Ok(text) = fs::read_to_string("/usr/lib/alyss/variant") {
        if text.to_lowercase().contains("nvidia") {
            return true;
        }
    }
    if let Ok(output) = Command::new("bootc")
        .args(["status", "--json"])
        .stdin(Stdio::null())
        .output()
    {
        let text = String::from_utf8_lossy(&output.stdout);
        if text.contains("alyss-nvidia") {
            return true;
        }
    }
    if let Ok(output) = Command::new("ostree")
        .args(["admin", "status"])
        .stdin(Stdio::null())
        .output()
    {
        let text = String::from_utf8_lossy(&output.stdout);
        if text.contains("alyss-nvidia") {
            return true;
        }
    }
    false
}

fn detect_stable() -> bool {
    if let Ok(output) = Command::new("bootc")
        .args(["status", "--json"])
        .stdin(Stdio::null())
        .output()
    {
        let text = String::from_utf8_lossy(&output.stdout);
        if text.contains(":unstable") {
            return false;
        }
        if text.contains(":stable") {
            return true;
        }
    }
    if let Ok(output) = Command::new("ostree")
        .args(["admin", "status"])
        .stdin(Stdio::null())
        .output()
    {
        let text = String::from_utf8_lossy(&output.stdout);
        if text.contains(":unstable") {
            return false;
        }
    }
    true
}

pub(crate) fn load_settings() -> Settings {
    // Automatic updates are on only when the bootc update timer is enabled
    // and not masked.
    let auto_updates = unit_enabled("--system", AUTO_TIMER).unwrap_or(false);
    // The image enables the user timer by default. If it cannot be queried,
    // keep the default on.
    let auto_check = unit_enabled("--user", CHECK_TIMER).unwrap_or(true);
    Settings {
        auto_updates,
        auto_check,
        stable: detect_stable(),
    }
}

/// Enable or disable the automatic bootc updates of the image.
pub(crate) fn apply_auto_updates(enabled: bool) -> Result<(), String> {
    if enabled {
        run_checked(&rooted_owned(&["systemctl", "unmask", AUTO_TIMER, AUTO_SERVICE]))?;
        run_checked(&rooted_owned(&["systemctl", "enable", "--now", AUTO_TIMER]))
    } else {
        // Stop the timer first; it may be masked already.
        let _ = run_ok(&rooted_owned(&["systemctl", "disable", "--now", AUTO_TIMER]));
        run_checked(&rooted_owned(&["systemctl", "mask", AUTO_TIMER, AUTO_SERVICE]))
    }
}

/// Enable or disable the per-user automatic update check timer.
pub(crate) fn apply_auto_check(enabled: bool) -> Result<(), String> {
    let action = if enabled { "enable" } else { "disable" };
    run_checked(&systemctl_user(&[action, "--now", CHECK_TIMER]))
}

/// Image reference for the selected version, taking NVIDIA into account.
pub(crate) fn image_reference(stable: bool) -> String {
    let image = if is_nvidia() { "alyss-nvidia" } else { "alyss" };
    let tag = if stable { "stable" } else { "unstable" };
    format!("{REGISTRY}/{image}:{tag}")
}

/// Command that rebases the system to the selected version.
pub(crate) fn switch_command(stable: bool) -> Vec<String> {
    let reference = image_reference(stable);
    rooted(&["bootc", "switch", &reference])
}

fn parse_version(text: &str) -> Option<(u32, u32)> {
    let mut digits = String::new();
    let mut seen_dot = false;
    let mut second = String::new();
    for ch in text.chars() {
        if ch.is_ascii_digit() {
            if seen_dot {
                second.push(ch);
            } else {
                digits.push(ch);
            }
        } else if ch == '.' && !digits.is_empty() && !seen_dot {
            seen_dot = true;
        } else if !digits.is_empty() {
            break;
        } else if ch == 'v' || ch == 'V' {
            continue;
        } else {
            break;
        }
    }
    if digits.is_empty() {
        return None;
    }
    let major = digits.parse().ok()?;
    let minor = if second.is_empty() {
        0
    } else {
        second.parse().ok()?
    };
    Some((major, minor))
}

fn current_version() -> (u32, u32) {
    if let Ok(text) = fs::read_to_string("/etc/os-release") {
        for line in text.lines() {
            let Some((key, value)) = line.split_once('=') else {
                continue;
            };
            if matches!(key.trim(), "ALYSS_VERSION" | "IMAGE_VERSION" | "VERSION_ID") {
                let value = value.trim().trim_matches('"').trim_matches('\'');
                if let Some(version) = parse_version(value) {
                    return version;
                }
            }
        }
    }
    (0, 0)
}

fn latest_version() -> Option<(u32, u32)> {
    let output = Command::new("curl")
        .args([
            "--proto",
            "=https",
            "--tlsv1.2",
            "-fsSL",
            "--max-time",
            "15",
            &format!("https://github.com/{REPO}/releases.atom"),
        ])
        .stdin(Stdio::null())
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let atom = String::from_utf8_lossy(&output.stdout);
    let marker = "/releases/tag/";
    let mut best: Option<(u32, u32)> = None;
    let mut rest: &str = &atom;
    while let Some(pos) = rest.find(marker) {
        rest = &rest[pos + marker.len()..];
        let end = rest
            .find(|c: char| !(c.is_ascii_digit() || c == '.' || c == 'v'))
            .unwrap_or(rest.len());
        if let Some(version) = parse_version(&rest[..end]) {
            if best.map(|b| version > b).unwrap_or(true) {
                best = Some(version);
            }
        }
    }
    best
}

fn notified_path() -> PathBuf {
    let base = std::env::var("XDG_STATE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|_| {
            let home = std::env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
            PathBuf::from(home).join(".local/state")
        });
    base.join("alyss-updater").join("notified")
}

fn send_notification(summary: &str, body: &str) -> bool {
    Command::new("notify-send")
        .args(["-a", "Alyss Updater", "-i", "alyss-alt", summary, body])
        .stdin(Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

/// Entry point for `alyss-updater --check`. Sends a notification when a newer
/// Alyss release exists. Does nothing when automatic checking is disabled.
pub(crate) fn run_check() -> i32 {
    if which("curl").is_none() {
        return 0;
    }
    // Respect the setting: a disabled timer must not send anything.
    let settings = load_settings();
    if !settings.auto_check {
        return 0;
    }
    let Some(latest) = latest_version() else {
        return 0;
    };
    let current = current_version();
    if latest <= current {
        return 0;
    }
    let latest_text = format!("{}.{}", latest.0, latest.1);
    let path = notified_path();
    if let Ok(previous) = fs::read_to_string(&path) {
        if previous.trim() == latest_text {
            return 0;
        }
    }
    let summary = format!("New Alyss update: {latest_text}");
    let body = format!(
        "Version {latest_text} is available. Open Alyss Updater to install it."
    );
    if send_notification(&summary, &body) {
        if let Some(parent) = path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        let _ = fs::write(&path, format!("{latest_text}\n"));
    }
    0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_versions() {
        assert_eq!(parse_version("45.123"), Some((45, 123)));
        assert_eq!(parse_version("v45.51"), Some((45, 51)));
        assert_eq!(parse_version("45"), Some((45, 0)));
        assert_eq!(parse_version("nope"), None);
    }

    #[test]
    fn picks_latest_atom_tag() {
        let atom = "href=\"https://github.com/5aether/alyss/releases/tag/v45.50\" \
                    href=\"https://github.com/5aether/alyss/releases/tag/v45.51\" \
                    href=\"https://github.com/5aether/alyss/releases/tag/v45.9\"";
        let marker = "/releases/tag/";
        let mut best: Option<(u32, u32)> = None;
        let mut rest = atom;
        while let Some(pos) = rest.find(marker) {
            rest = &rest[pos + marker.len()..];
            let end = rest
                .find(|c: char| !(c.is_ascii_digit() || c == '.' || c == 'v'))
                .unwrap_or(rest.len());
            if let Some(version) = parse_version(&rest[..end]) {
                if best.map(|b| version > b).unwrap_or(true) {
                    best = Some(version);
                }
            }
        }
        assert_eq!(best, Some((45, 51)));
    }
}
