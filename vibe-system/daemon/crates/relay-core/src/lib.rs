// Broadcasts a line-oriented child process's stdout to Unix-socket clients.

use std::os::fd::FromRawFd;
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::UnixListener as StdUnixListener;
use std::process::{ExitCode, Stdio};
use std::sync::Arc;
use std::time::Duration;
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixStream};
use tokio::process::Command;
use tokio::signal::unix::{signal, SignalKind};
use tokio::sync::{broadcast, Semaphore};

const MAX_CLIENTS: usize = 64;
const MAX_LINE_BYTES: usize = 64 * 1024;
const WRITE_TIMEOUT: Duration = Duration::from_secs(5);
const ACCEPT_ERROR_BACKOFF: Duration = Duration::from_millis(100);

const MAX_LISTEN_FDS: i32 = 1024;

// Resolves XDG_RUNTIME_DIR or /run/user/<uid> via libc::getuid().
pub fn default_runtime_dir() -> String {
    if let Ok(dir) = std::env::var("XDG_RUNTIME_DIR") {
        if !dir.is_empty() {
            return dir;
        }
    }
    let uid = unsafe { libc::getuid() };
    format!("/run/user/{uid}")
}

// Adopts systemd activation FDs single-threaded and runs the async relay.
pub fn run_main(
    name: &str,
    command: Command,
    socket_path_arg: Option<String>,
    default_socket_path: &str,
) -> ExitCode {
    let adopted = match adopt_systemd_listener(name) {
        Ok(listener) => listener,
        Err(()) => return ExitCode::FAILURE,
    };

    let rt = match tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
    {
        Ok(rt) => rt,
        Err(e) => {
            eprintln!("{name}: failed to build tokio runtime: {e}");
            return ExitCode::FAILURE;
        }
    };

    rt.block_on(run_async(
        name,
        command,
        adopted,
        socket_path_arg,
        default_socket_path,
    ))
}

// Runs the relay event loop and tears down the child cleanly on exit.
async fn run_async(
    name: &str,
    mut command: Command,
    adopted: Option<StdUnixListener>,
    socket_path_arg: Option<String>,
    default_socket_path: &str,
) -> ExitCode {
    let mut manual_socket_path: Option<String> = None;
    let listener = match adopted {
        Some(std_listener) => match UnixListener::from_std(std_listener) {
            Ok(l) => l,
            Err(e) => {
                eprintln!("{name}: failed to adopt systemd socket: {e}");
                return ExitCode::FAILURE;
            }
        },
        None => {
            let socket_path = socket_path_arg.unwrap_or_else(|| default_socket_path.to_string());
            let tmp_path = format!("{socket_path}.tmp.{}", std::process::id());
            let _ = std::fs::remove_file(&tmp_path);
            let listener = match UnixListener::bind(&tmp_path) {
                Ok(l) => l,
                Err(e) => {
                    eprintln!("{name}: failed to bind socket at {tmp_path}: {e}");
                    return ExitCode::FAILURE;
                }
            };
            if let Err(e) =
                std::fs::set_permissions(&tmp_path, std::fs::Permissions::from_mode(0o600))
            {
                eprintln!("{name}: failed to set 0600 on {tmp_path}: {e}");
                let _ = std::fs::remove_file(&tmp_path);
                return ExitCode::FAILURE;
            }
            if let Err(e) = std::fs::rename(&tmp_path, &socket_path) {
                eprintln!("{name}: failed to install socket at {socket_path}: {e}");
                let _ = std::fs::remove_file(&tmp_path);
                return ExitCode::FAILURE;
            }
            manual_socket_path = Some(socket_path);
            listener
        }
    };

    let (tx, _rx) = broadcast::channel::<String>(64);
    let tx = Arc::new(tx);
    let client_slots = Arc::new(Semaphore::new(MAX_CLIENTS));

    let mut child = match command.stdout(Stdio::piped()).kill_on_drop(true).spawn() {
        Ok(c) => c,
        Err(e) => {
            eprintln!("{name}: failed to spawn child process: {e}");
            cleanup_socket(&manual_socket_path);
            return ExitCode::FAILURE;
        }
    };

    let stdout = match child.stdout.take() {
        Some(s) => s,
        None => {
            eprintln!("{name}: child stdout was not piped");
            let _ = child.kill().await;
            let _ = child.wait().await;
            cleanup_socket(&manual_socket_path);
            return ExitCode::FAILURE;
        }
    };
    let mut reader = BufReader::new(stdout);

    // Accepts Unix-socket clients with concurrency cap and error backoff.
    let accept_name = name.to_string();
    let accept_tx = tx.clone();
    let accept_slots = client_slots.clone();
    let accept_task = tokio::spawn(async move {
        loop {
            match listener.accept().await {
                Ok((stream, _addr)) => match accept_slots.clone().try_acquire_owned() {
                    Ok(permit) => {
                        let rx = accept_tx.subscribe();
                        let client_name = accept_name.clone();
                        tokio::spawn(async move {
                            let _permit = permit;
                            serve_client(client_name, stream, rx).await;
                        });
                    }
                    Err(_) => {
                        eprintln!("{accept_name}: max clients ({MAX_CLIENTS}) reached");
                    }
                },
                Err(e) => {
                    eprintln!("{accept_name}: accept() failed: {e}");
                    tokio::time::sleep(ACCEPT_ERROR_BACKOFF).await;
                }
            }
        }
    });

    let mut sigterm = signal(SignalKind::terminate()).ok();
    let mut sigint = signal(SignalKind::interrupt()).ok();
    let mut raw_buf = Vec::with_capacity(256);

    let exit_code = loop {
        raw_buf.clear();
        tokio::select! {
            res = reader.read_until(b'\n', &mut raw_buf) => match res {
                Ok(0) => {
                    eprintln!("{name}: child process closed its stdout, exiting");
                    break ExitCode::FAILURE;
                }
                Ok(_) => {
                    let line = decode_lossy_line(&raw_buf);
                    let _ = tx.send(line);
                }
                Err(e) => {
                    eprintln!("{name}: error reading from child process: {e}");
                    break ExitCode::FAILURE;
                }
            },
            _ = async {
                match sigterm.as_mut() {
                    Some(s) => { s.recv().await; }
                    None => std::future::pending::<()>().await,
                }
            } => {
                eprintln!("{name}: received SIGTERM, shutting down");
                break ExitCode::SUCCESS;
            }
            _ = async {
                match sigint.as_mut() {
                    Some(s) => { s.recv().await; }
                    None => std::future::pending::<()>().await,
                }
            } => {
                eprintln!("{name}: received SIGINT, shutting down");
                break ExitCode::SUCCESS;
            }
        }
    };

    accept_task.abort();
    let _ = child.kill().await;
    let _ = child.wait().await;
    cleanup_socket(&manual_socket_path);
    exit_code
}

// Removes a manually-bound socket file on shutdown.
fn cleanup_socket(path: &Option<String>) {
    if let Some(p) = path {
        let _ = std::fs::remove_file(p);
    }
}

// Decodes a raw byte line lossily, capping length and stripping CRLF.
fn decode_lossy_line(raw: &[u8]) -> String {
    let trimmed = if raw.len() > MAX_LINE_BYTES {
        &raw[..MAX_LINE_BYTES]
    } else {
        raw
    };
    let s = String::from_utf8_lossy(trimmed);
    s.trim_end_matches(['\r', '\n']).to_string()
}

// Adopts systemd fd 3 before spawning threads and clears activation env vars.
fn adopt_systemd_listener(name: &str) -> Result<Option<StdUnixListener>, ()> {
    let pid_matches = std::env::var("LISTEN_PID")
        .ok()
        .and_then(|s| s.parse::<u32>().ok())
        .is_some_and(|pid| pid == std::process::id());
    if !pid_matches {
        return Ok(None);
    }
    let n: i32 = std::env::var("LISTEN_FDS")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(0);
    if !(1..=MAX_LISTEN_FDS).contains(&n) {
        return Ok(None);
    }
    let Some(end_fd) = 3i32.checked_add(n) else {
        return Ok(None);
    };
    set_cloexec(name, 3)?;
    if n > 1 {
        eprintln!("{name}: LISTEN_FDS={n} > 1, adopting fd 3 and closing rest");
        for extra_fd in 4..end_fd {
            unsafe {
                libc::close(extra_fd);
            }
        }
    }

    // Clears activation env vars before any worker threads exist.
    std::env::remove_var("LISTEN_PID");
    std::env::remove_var("LISTEN_FDS");
    std::env::remove_var("LISTEN_FDNAMES");

    let std_listener = unsafe { StdUnixListener::from_raw_fd(3) };
    if let Err(e) = std_listener.set_nonblocking(true) {
        eprintln!("{name}: failed to set systemd socket non-blocking: {e}");
        return Err(());
    }
    Ok(Some(std_listener))
}

// Sets FD_CLOEXEC on an inherited socket descriptor.
fn set_cloexec(name: &str, fd: i32) -> Result<(), ()> {
    unsafe {
        let flags = libc::fcntl(fd, libc::F_GETFD);
        if flags < 0 {
            eprintln!(
                "{name}: fcntl(F_GETFD) failed on fd {fd}: {}",
                std::io::Error::last_os_error()
            );
            return Err(());
        }
        let rc = libc::fcntl(fd, libc::F_SETFD, flags | libc::FD_CLOEXEC);
        if rc < 0 {
            eprintln!(
                "{name}: fcntl(F_SETFD) failed on fd {fd}: {}",
                std::io::Error::last_os_error()
            );
            return Err(());
        }
    }
    Ok(())
}

// Forwards broadcast lines with write timeout and idle EOF detection.
async fn serve_client(
    name: String,
    mut stream: UnixStream,
    mut rx: broadcast::Receiver<String>,
) {
    let mut eof_buf = [0u8; 64];
    loop {
        tokio::select! {
            msg = rx.recv() => match msg {
                Ok(line) => {
                    let mut data = line.into_bytes();
                    data.push(b'\n');
                    match tokio::time::timeout(WRITE_TIMEOUT, stream.write_all(&data)).await {
                        Ok(Ok(())) => {}
                        _ => {
                            eprintln!("{name}: client write failed or timed out");
                            return;
                        }
                    }
                }
                Err(broadcast::error::RecvError::Lagged(_)) => continue,
                Err(broadcast::error::RecvError::Closed) => return,
            },
            read_res = stream.read(&mut eof_buf) => match read_res {
                Ok(0) | Err(_) => return,
                Ok(_) => {}
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decode_lossy_line_handles_non_utf8_and_crlf() {
        let raw = b"preset-\xff-name\r\n";
        let decoded = decode_lossy_line(raw);
        assert!(decoded.starts_with("preset-"));
        assert!(decoded.ends_with("-name"));
        assert!(!decoded.contains('\n'));
    }

    #[test]
    fn decode_lossy_line_truncates_oversized_input() {
        let raw = vec![b'a'; MAX_LINE_BYTES + 128];
        assert_eq!(decode_lossy_line(&raw).len(), MAX_LINE_BYTES);
    }
}
