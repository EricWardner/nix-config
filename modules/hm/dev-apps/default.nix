# The programs this user's projects run (from their own dev shells, not
# this config), named and drawn for the islands battery page's lists
{
  modules.islands.apps = [
    # The browser tests, and the browsers they run, by their runner
    {
      command = "^playwright$";
      name = "Playwright";
      icon = ./playwright.svg;
    }
    # The browser tests start from a terminal, with no window
    # (chrome-headless-shell, cut short)
    {
      command = "^chrome-headless$";
      name = "Headless Chrome";
      icon = "chromium";
    }
    # air, which rebuilds and restarts a Go server as its files change, by
    # the cloud its project goes by
    {
      command = "^air$";
      glyph = "☁️";
    }
    {
      command = "^process-compose$";
      name = "Process Compose";
      icon = ./process-compose.svg;
    }
    # Go: the parts of a build as one, a package's tests by their binary's
    # name ("handlers.test"), and its tools under their own
    {
      command = "^(compile|link|asm|cgo|vet)$";
      name = "Go build";
      icon = ./gopher.svg;
    }
    {
      command = "\\.test$";
      name = "Go tests";
      icon = ./gopher.svg;
    }
    {
      command = "^(go|gopls|gofmt|golangci-lint|staticcheck|dlv)$";
      icon = ./gopher.svg;
    }
    # Rust, likewise: the compiler and the crates' build scripts
    # ("build-script-build", cut short) as one
    {
      command = "^(rustc|build-script-bu)$";
      name = "Rust build";
      icon = ./ferris.svg;
    }
    {
      command = "^rust-analyzer-p$";
      name = "rust-analyzer";
      icon = ./ferris.svg;
    }
    {
      command = "^(cargo|rust-analyzer|rustfmt|rustdoc|clippy-driver|cargo-clippy|rustup)$";
      icon = ./ferris.svg;
    }
    # Node with no script to name it by (top shows its main thread's name
    # for the process)
    {
      command = "^(node|MainThread)$";
      name = "Node.js";
      icon = ./nodejs.png;
    }
    # A package manager at work of its own ("npm ci"), not running a script
    {
      command = "^(npm|pnpm|yarn|corepack)$";
      icon = ./nodejs.png;
    }
  ];
}
