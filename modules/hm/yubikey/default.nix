{ config, pkgs, ... }:
let
  # `oath SERIAL`: pick one of that YubiKey's OTP accounts and copy its code
  oath = pkgs.writeShellApplication {
    name = "oath";
    runtimeInputs = with pkgs; [
      config.programs.vicinae.package
      wl-clipboard-rs
      libnotify
      yubikey-manager
    ];
    text = builtins.readFile ./oath;
  };

  # Lets Chrome (and anything else on NSS) use the YubiKey's PIV certificate
  # as a smart card. Run once per home.
  setupBrowserCac = pkgs.writeShellScriptBin "setup-browser-CAC" ''
    NSSDB="''${HOME}/.pki/nssdb"
    mkdir -p ''${NSSDB}

    ${pkgs.nssTools}/bin/modutil -force -dbdir sql:$NSSDB -add yubi-smartcard \
      -libfile ${pkgs.opensc}/lib/opensc-pkcs11.so
  '';
in
{
  home.packages = with pkgs; [
    oath
    setupBrowserCac
    yubikey-manager
    yubioath-flutter
    pcsc-tools
    # Installed as well as run (below): the notification names its icon,
    # which is found through the profile's share/icons
    yubikey-touch-detector
  ];

  # A notification while the YubiKey waits for a touch: a commit being
  # signed, an SSH login. Both use the FIDO2 key in ~/.ssh directly, with no
  # agent in between.
  systemd.user.services.yubikey-touch-detector = {
    Unit.Description = "YubiKey touch detector";
    Service = {
      ExecStart = "${pkgs.yubikey-touch-detector}/bin/yubikey-touch-detector --notify";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
