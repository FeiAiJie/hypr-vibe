use std::process::ExitCode;
use tokio::process::Command;

// Resolves default pactl relay socket path under XDG_RUNTIME_DIR or UID dir.
fn default_socket_path() -> String {
    format!("{}/pactl-relay.sock", relay_core::default_runtime_dir())
}

// Runs the pactl subscribe Unix-socket broadcast relay.
fn main() -> ExitCode {
    let socket_path_arg = std::env::args().nth(1);
    let default_path = default_socket_path();
    let mut command = Command::new("pactl");
    command.arg("subscribe");
    relay_core::run_main("pactl-relay", command, socket_path_arg, &default_path)
}
