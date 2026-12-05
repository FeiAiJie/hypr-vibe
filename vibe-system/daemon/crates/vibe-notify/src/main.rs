// Sends a desktop notification when the active vibe changes.
use clap::Parser;
use std::process::Command;

#[derive(Parser)]
struct Args {
    old: String,
    new: String,
    #[arg(default_value = "update")]
    reason: String,
}

fn main() {
    let args = Args::parse();
    if args.old == args.new {
        return;
    }

    let title = format!("Vibe: {} → {}", args.old, args.new);
    let body = format!("Switched to {} vibe ({})", args.new, args.reason);

    match Command::new("notify-send")
        .args(["-u", "low", "-t", "3000", "--"])
        .arg(&title)
        .arg(&body)
        .status()
    {
        Ok(status) if !status.success() => {
            eprintln!("[vibe-notify] notify-send exited with {}", status);
        }
        Err(e) => eprintln!("[vibe-notify] failed to run notify-send: {}", e),
        Ok(_) => {}
    }
}
