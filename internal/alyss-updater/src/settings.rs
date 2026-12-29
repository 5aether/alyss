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

#[derive(Default)]
struct SavedSettings {
    auto_updates: Option<bool>,
    auto_check: Option<bool>,
    stable: Option<bool>,
}

fn config_path() -> PathBuf {
    let base = std::env::var("XDG_CONFIG_HOME")
        .ok()
        .filter(|value| !value.trim().is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            let home = std::env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
            PathBuf::from(home).join(".config")
        });
    base.join("alyss").join("updater.toml")
}

fn parse_bool(value: &str) -> Option<bool> {
    match value.trim().trim_matches('"').to_ascii_lowercase().as_str() {
        "true" => Some(true),
        "false" => Some(false),
        _ => None,
    }
}

fn parse_saved(text: &str) -> SavedSettings {
    let mut saved = SavedSettings::default();
    for raw in text.lines() {
        let line = raw.split('#').next().unwrap_or("").trim();
        if line.is_empty() {
            continue;
        }
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };
        let parsed = parse_bool(value);
        match key.trim() {
            "auto_updates" => saved.auto_updates = parsed,
            "auto_check" => saved.auto_check = parsed,
            "stable" => saved.stable = parsed,
            _ => {}
        }
    }
    saved
}

fn read_saved() -> SavedSettings {
    fs::read_to_string(config_path())
        .map(|text| parse_saved(&text))
        .unwrap_or_default()
}

/// Save all updater settings to ~/.config/alyss/updater.toml.
pub(crate) fn save_settings(settings: &Settings) -> Result<(), String> {
    let path = config_path();
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)
            .map_err(|e| format!("could not create {}: {e}", parent.display()))?;
    }
    let text = format!(
        "# Alyss Updater settings\nauto_updates = {}\nauto_check = {}\nstable = {}\n",
        settings.auto_updates, settings.auto_check, settings.stable
    );
    let tmp = path.with_extension("toml.tmp");
    fs::write(&tmp, text).map_err(|e| format!("could not write {}: {e}", tmp.display()))?;
    fs::rename(&tmp, &path).map_err(|e| format!("could not write {}: {e}", path.display()))
}

pub(crate) fn load_settings() -> Settings {
    let saved = read_saved();
    // Use the saved value when it exists. Otherwise fall back to the system:
    // automatic updates are on only when the bootc update timer is enabled
    // and not masked.
    let auto_updates = saved
        .auto_updates
        .unwrap_or_else(|| unit_enabled("--system", AUTO_TIMER).unwrap_or(false));
    // The image enables the user timer by default. If it cannot be queried,
    // keep the default on.
    let auto_check = saved
        .auto_check
        .unwrap_or_else(|| unit_enabled("--user", CHECK_TIMER).unwrap_or(true));
    let stable = saved.stable.unwrap_or_else(detect_stable);
    Settings {
        auto_updates,
        auto_check,
        stable,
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

fn parse_latest_release(json: &str, stable: bool) -> Option<(u32, u32)> {
    let value: serde_json::Value = serde_json::from_str(json).ok()?;
    let items = value.as_array()?;
    let mut best: Option<(u32, u32)> = None;
    for item in items {
        if item.get("draft").and_then(|v| v.as_bool()).unwrap_or(false) {
            continue;
        }
        let prerelease = item
            .get("prerelease")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        // Stable releases are normal releases; unstable releases are prereleases.
        if prerelease == stable {
            continue;
        }
        let tag = item.get("tag_name").and_then(|v| v.as_str()).unwrap_or("");
        if let Some(version) = parse_version(tag) {
            if best.map(|b| version > b).unwrap_or(true) {
                best = Some(version);
            }
        }
    }
    best
}

fn latest_version(stable: bool) -> Option<(u32, u32)> {
    let output = Command::new("curl")
        .args([
            "--proto",
            "=https",
            "--tlsv1.2",
            "-fsSL",
            "--max-time",
            "15",
            "-H",
            "Accept: application/vnd.github+json",
            "-H",
            "User-Agent: alyss-updater",
            &format!("https://api.github.com/repos/{REPO}/releases?per_page=100"),
        ])
        .stdin(Stdio::null())
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&output.stdout);
    parse_latest_release(&text, stable)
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
    let Some(latest) = latest_version(settings.stable) else {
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
    fn picks_latest_release_for_channel() {
        let json = r#"[
            {"tag_name":"v45.50-stable","draft":false,"prerelease":false},
            {"tag_name":"v45.51-unstable","draft":false,"prerelease":true},
            {"tag_name":"v45.49-stable","draft":false,"prerelease":false},
            {"tag_name":"v99.1-stable","draft":true,"prerelease":false}
        ]"#;
        assert_eq!(parse_latest_release(json, true), Some((45, 50)));
        assert_eq!(parse_latest_release(json, false), Some((45, 51)));
    }

    #[test]
    fn parses_saved_settings() {
        let saved = parse_saved("# comment\nauto_updates = true\nauto_check = false\nstable = true\n");
        assert_eq!(saved.auto_updates, Some(true));
        assert_eq!(saved.auto_check, Some(false));
        assert_eq!(saved.stable, Some(true));
        let empty = parse_saved("unknown = 1\n");
        assert!(empty.auto_updates.is_none());
    }
}
