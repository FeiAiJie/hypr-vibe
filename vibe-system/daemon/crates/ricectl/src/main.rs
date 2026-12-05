use clap::{Parser, Subcommand};

mod audio;
mod bt;
mod ime;
mod misc;
mod window;

#[derive(Parser)]
#[command(name = "ricectl", about = "Consolidated rice utility commands")]
struct Cli {
    #[command(subcommand)]
    category: Category,
}

#[derive(Subcommand)]
enum Category {
    /// Audio routing/endpoint commands
    Audio {
        #[command(subcommand)]
        cmd: AudioCmd,
    },
    /// Bluetooth device commands
    Bt {
        #[command(subcommand)]
        cmd: BtCmd,
    },
    /// Window/workspace commands
    Window {
        #[command(subcommand)]
        cmd: WindowCmd,
    },
    /// Input method commands
    Ime {
        #[command(subcommand)]
        cmd: ImeCmd,
    },
    /// Miscellaneous commands
    Misc {
        #[command(subcommand)]
        cmd: MiscCmd,
    },
}

#[derive(Subcommand)]
enum AudioCmd {
    /// Resolve the real hardware sink or source currently in use (mode: sink|source)
    ResolveEndpoint { mode: String },
    /// Switch EasyEffects' output to the given sink
    SwitchOutput { target: String },
}

#[derive(Subcommand)]
enum BtCmd {
    /// List all known Bluetooth devices (mac|name|connected|paired)
    Devices,
}

#[derive(Subcommand)]
enum WindowCmd {
    /// Move the focused window to a workspace without switching to it
    SmartMoveSilent { workspace: String },
}

#[derive(Subcommand)]
enum ImeCmd {
    /// Set or toggle the active input method (lang: english|japanese|chinese|toggle, default toggle)
    Set { lang: Option<String> },
}

#[derive(Subcommand)]
enum MiscCmd {
    /// List nearby wifi networks (inUse|ssid|signal|secured)
    WifiList,
}

fn main() {
    let cli = Cli::parse();
    match cli.category {
        Category::Audio { cmd } => match cmd {
            AudioCmd::ResolveEndpoint { mode } => audio::resolve_endpoint(&mode),
            AudioCmd::SwitchOutput { target } => audio::switch_output(&target),
        },
        Category::Bt { cmd } => match cmd {
            BtCmd::Devices => bt::devices(),
        },
        Category::Window { cmd } => match cmd {
            WindowCmd::SmartMoveSilent { workspace } => window::smart_move_silent(&workspace),
        },
        Category::Ime { cmd } => match cmd {
            ImeCmd::Set { lang } => ime::set(&lang.unwrap_or_else(|| "toggle".to_string())),
        },
        Category::Misc { cmd } => match cmd {
            MiscCmd::WifiList => misc::wifi_list(),
        },
    }
}
