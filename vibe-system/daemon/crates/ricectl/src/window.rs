use std::num::NonZeroU32;
use std::process::Command;

// Moves the focused window silently to a validated positive workspace ID.
pub fn smart_move_silent(workspace: &str) {
    let Ok(ws) = workspace.trim().parse::<NonZeroU32>() else {
        eprintln!("ricectl: invalid workspace ID '{workspace}'");
        std::process::exit(1);
    };
    match Command::new("hyprctl")
        .args([
            "dispatch",
            &format!("hl.dsp.window.move({{workspace = {ws}, follow = false}})"),
        ])
        .status()
    {
        Ok(status) if status.success() => {}
        Ok(status) => {
            eprintln!("ricectl: hyprctl exited with {status}");
            std::process::exit(1);
        }
        Err(e) => {
            eprintln!("ricectl: failed to invoke hyprctl: {e}");
            std::process::exit(1);
        }
    }
}
